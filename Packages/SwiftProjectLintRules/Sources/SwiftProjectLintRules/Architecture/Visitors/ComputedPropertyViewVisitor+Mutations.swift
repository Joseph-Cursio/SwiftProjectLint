import SwiftProjectLintVisitors
import SwiftSyntax

/// Finds the state that a view property changes in place, as in `selection.insert(id)`.
///
/// Such a call writes to its receiver when the receiver is a value, so an extracted child would need a `Binding`. On
/// an object it doesn't: `viewModel.remove(id)` needs only the object. So the receiver has to be `@State` or
/// `@Binding`, which hold values, and not of a type that the project declares as a class or an actor.
struct StateMutations {

    /// The mutating methods of the standard library's and Foundation's value types. `toggle()` isn't one of these:
    /// only a `Bool` has it, so it needs no look at the receiver.
    static let libraryMethods: Set<String> = [
        "append", "insert", "remove", "removeAll", "removeFirst", "removeLast", "removeSubrange", "removeValue",
        "updateValue", "update", "merge", "replaceSubrange", "popFirst", "popLast", "swapAt", "sort", "reverse",
        "shuffle", "partition", "move", "formUnion", "formIntersection", "formSymmetricDifference", "subtract",
        "negate", "round",
    ]

    private static let valueWrappers: Set<String> = ["State", "Binding", "AppStorage", "SceneStorage"]

    /// What changing a stored property in place does.
    enum StoredValue {
        /// Any mutating method writes to it.
        case value
        /// Its type is one of the project's, so only a method that the project declares `mutating` writes to it.
        case projectValue
        /// Not state, or an object.
        case other
    }

    /// The names that a property writes to, besides its own locals.
    struct Writes {
        /// Assigned, toggled, passed `inout`, or used as a projected value.
        var captured: Set<String> = []
        /// Changed by a mutating method of the project's, or in a part, as in `filters.tags.insert(tag)`.
        var mutated: Set<String> = []
        /// Changed by a method with the name of a library one, called on the name itself.
        var mutatedByLibraryMethod: Set<String> = []
    }

    /// The names of the project's `mutating` methods.
    var projectMethods: Set<String> = []
    /// The project's classes and actors.
    var referenceTypes: Set<String> = []
    /// The project's structs, enums and protocols.
    var otherProjectTypes: Set<String> = []

    // MARK: - The receiver

    func storedValue(of binding: PatternBindingSyntax, in declaration: VariableDeclSyntax) -> StoredValue {
        let hasValueWrapper = declaration.attributes.contains { element in
            guard let name = element.as(AttributeSyntax.self)?.attributeName.as(IdentifierTypeSyntax.self) else {
                return false
            }
            return Self.valueWrappers.contains(name.name.text)
        }
        guard hasValueWrapper else { return .other }
        guard let name = typeName(of: binding) else { return .value }
        if referenceTypes.contains(name) { return .other }
        return otherProjectTypes.contains(name) ? .projectValue : .value
    }

    /// The name of the declared type, or of the one that the initial value constructs.
    private func typeName(of binding: PatternBindingSyntax) -> String? {
        if let type = binding.typeAnnotation?.type { return Self.name(of: type) }
        return binding.initializer.flatMap { constructedTypeName($0.value) }
    }

    private static func name(of type: TypeSyntax) -> String? {
        if let optional = type.as(OptionalTypeSyntax.self) { return name(of: optional.wrappedType) }
        if let forced = type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self) { return name(of: forced.wrappedType) }
        if let existential = type.as(SomeOrAnyTypeSyntax.self) { return name(of: existential.constraint) }
        if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1, let only = tuple.elements.first {
            return name(of: only.type)
        }
        return PlaceholderTypeCatalog.nameComponents(of: type).last
    }

    /// Static members that by convention are of the type itself. `Recipe.samples` is more likely a `[Recipe]`.
    private static let sharedInstances: Set<String> = ["current", "default", "main", "shared", "standard"]

    /// `Model` for `Model()`, `Model.init()`, `Feature.Model()`, `Model<Int>()`, `Model.shared`, and what is made of
    /// one of these, as in `Model().loaded()`. Not for `Recipe.samples` or
    /// `Recipe.loadAll()`, when `Recipe` is a value.
    private func constructedTypeName(_ value: ExprSyntax) -> String? {
        if let call = value.as(FunctionCallExprSyntax.self) {
            return Self.namedType(call.calledExpression) ?? constructedTypeName(call.calledExpression)
        }
        guard let member = value.as(MemberAccessExprSyntax.self), let base = member.base else { return nil }
        guard let type = Self.namedType(base) else { return constructedTypeName(base) }
        let name = member.declName.baseName.text
        // `Store.live` and `Store.make()` are likely a `Store`, since an array of objects is rarer.
        return name == "init" || Self.sharedInstances.contains(name) || referenceTypes.contains(type) ? type : nil
    }

    /// `Model` for `Model`, `Feature.Model` and `Model<Int>`; nil for a value.
    private static func namedType(_ expression: ExprSyntax) -> String? {
        if let generic = expression.as(GenericSpecializationExprSyntax.self) { return namedType(generic.expression) }
        let name = expression.as(DeclReferenceExprSyntax.self)?.baseName.text
            ?? expression.as(MemberAccessExprSyntax.self)?.declName.baseName.text
        return name?.first?.isUppercase == true ? name : nil
    }

    // MARK: - What a property writes to

    func writes(in accessor: AccessorBlockSyntax) -> Writes {
        var writes = Writes()
        collect(in: Syntax(accessor), shadowed: [], into: &writes)
        return writes
    }

    /// - Parameter outerNames: The names that a local or a closure's parameter around `node` has taken over from the
    ///   view's properties.
    private func collect(in node: Syntax, shadowed outerNames: Set<String>, into writes: inout Writes) {
        var shadowed = outerNames.union(Self.namesIntroduced(by: node))
        for child in node.children(viewMode: .sourceAccurate) {
            defer {
                // A variable or a `guard` binds its names for the statements after it.
                if let item = child.as(CodeBlockItemSyntax.self) { shadowed.formUnion(Self.namesBound(by: item)) }
                // An `if` binds them for its body, which comes before its `else`.
                if let conditional = node.as(IfExprSyntax.self) {
                    shadowed = child.id == Syntax(conditional.conditions).id
                        ? outerNames.union(Self.boundNames(in: conditional.conditions)) : outerNames
                }
            }
            if let reference = child.as(DeclReferenceExprSyntax.self), reference.baseName.text.hasPrefix("$") {
                writes.captured.insert(String(reference.baseName.text.dropFirst()))
            }
            // `showing = true` parses as an *unfolded* `SequenceExprSyntax` — the plain parser
            // does not fold operators, so `InfixOperatorExprSyntax` never appears here. The names
            // before the first `=` are the ones being written to.
            if let sequence = child.as(SequenceExprSyntax.self) {
                for target in Self.assignmentTargets(in: sequence) {
                    writes.captured.formUnion(Self.names(in: target, shadowed: shadowed))
                }
            }
            if let argument = child.as(InOutExprSyntax.self) {
                writes.captured.formUnion(Self.names(in: argument.expression, shadowed: shadowed))
            }
            if let call = child.as(FunctionCallExprSyntax.self) {
                collect(from: call, shadowed: shadowed, into: &writes)
            }
            collect(in: child, shadowed: shadowed, into: &writes)
        }
    }

    private func collect(from call: FunctionCallExprSyntax, shadowed: Set<String>, into writes: inout Writes) {
        guard let member = call.calledExpression.as(MemberAccessExprSyntax.self), let base = member.base else { return }
        let method = member.declName.baseName.text
        if method == "toggle" {
            writes.captured.formUnion(Self.names(in: base, shadowed: shadowed))
        }
        guard let root = Self.root(of: base), root.isMemberOfSelf || shadowed.contains(root.name) == false else {
            return
        }
        if projectMethods.contains(method) || (root.isPart && Self.libraryMethods.contains(method)) {
            writes.mutated.insert(root.name)
        } else if Self.libraryMethods.contains(method) {
            writes.mutatedByLibraryMethod.insert(root.name)
        }
    }

    /// The names an expression that is written to refers to.
    private static func names(in expression: ExprSyntax, shadowed: Set<String>) -> Set<String> {
        var names = ComputedPropertyViewVisitor.referencedNames(in: Syntax(expression))
        if let reference = expression.as(DeclReferenceExprSyntax.self) {
            names.insert(ComputedPropertyViewVisitor.stripped(reference.baseName.text))
        }
        if let member = expression.as(MemberAccessExprSyntax.self) {
            names.insert(member.declName.baseName.text)
        }
        names.subtract(shadowed)
        if let root = root(of: expression), root.isMemberOfSelf { names.insert(root.name) }
        return names
    }

    private struct Root {
        let name: String
        /// Whether it is written `self.name`.
        var isMemberOfSelf = false
        /// Whether the expression is a part of the property, as in `filters.tags` and `groups[id]`.
        var isPart = false
    }

    /// The property at the start of `filters.tags`, `groups[id]?` and `self.selection`. A call's result isn't
    /// followed: changing it changes a copy.
    private static func root(of expression: ExprSyntax) -> Root? {
        var current = expression
        var isPart = false
        while true {
            if let reference = current.as(DeclReferenceExprSyntax.self) {
                return Root(name: reference.baseName.text, isPart: isPart)
            }
            if let member = current.as(MemberAccessExprSyntax.self), let base = member.base {
                if base.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind == .keyword(.self) {
                    return Root(name: member.declName.baseName.text, isMemberOfSelf: true, isPart: isPart)
                }
                isPart = true
                current = base
            } else if let subscriptCall = current.as(SubscriptCallExprSyntax.self) {
                isPart = true
                current = subscriptCall.calledExpression
            } else if let optional = current.as(OptionalChainingExprSyntax.self) {
                current = optional.expression
            } else if let forced = current.as(ForceUnwrapExprSyntax.self) {
                current = forced.expression
            } else {
                return nil
            }
        }
    }

    // MARK: - Assignments

    /// What is on the left of the first `=`, or `+=` and the like, in an unfolded operator sequence.
    private static func assignmentTargets(in sequence: SequenceExprSyntax) -> [ExprSyntax] {
        let elements = Array(sequence.elements)
        guard let index = elements.firstIndex(where: isAssignment) else { return [] }
        return Array(elements[..<index])
    }

    /// `=`, or an operator that also assigns, such as `+=`.
    private static func isAssignment(_ element: ExprSyntax) -> Bool {
        if element.is(AssignmentExprSyntax.self) { return true }
        guard let name = element.as(BinaryOperatorExprSyntax.self)?.operator.text else { return false }
        return name.hasSuffix("=") && ["==", "!=", "<=", ">=", "===", "!==", "~="].contains(name) == false
    }

    // MARK: - Locals

    private static func namesBound(by item: CodeBlockItemSyntax) -> Set<String> {
        if let conditions = item.item.as(GuardStmtSyntax.self)?.conditions { return boundNames(in: conditions) }
        let bindings = item.item.as(VariableDeclSyntax.self)?.bindings ?? []
        return Set(bindings.flatMap { boundNames(in: Syntax($0.pattern)) })
    }

    /// The names that all of a node's children see instead of the view's properties: a closure's parameters, and what
    /// a loop binds.
    private static func namesIntroduced(by node: Syntax) -> Set<String> {
        if let loop = node.as(ForStmtSyntax.self) { return boundNames(in: Syntax(loop.pattern)) }
        switch node.as(ClosureExprSyntax.self)?.signature?.parameterClause {
        case .simpleInput(let parameters):
            return Set(parameters.map(\.name.text))

        case .parameterClause(let clause):
            return Set(clause.parameters.map { ($0.secondName ?? $0.firstName).text })

        case nil:
            return []
        }
    }

    private static func boundNames(in conditions: ConditionElementListSyntax) -> Set<String> {
        conditions.reduce(into: []) { names, element in
            switch element.condition {
            case .optionalBinding(let binding):
                names.formUnion(boundNames(in: Syntax(binding.pattern)))

            case .matchingPattern(let match):
                names.formUnion(boundNames(in: Syntax(match.pattern)))

            default:
                break
            }
        }
    }

    private static func boundNames(in pattern: Syntax) -> Set<String> {
        var names = Set([pattern.as(IdentifierPatternSyntax.self)?.identifier.text].compactMap(\.self))
        for child in pattern.children(viewMode: .sourceAccurate) {
            names.formUnion(boundNames(in: child))
        }
        return names
    }
}

extension ComputedPropertyViewVisitor {

    /// What the pre-scan knows of the project's types and their mutating methods.
    var mutations: StateMutations {
        StateMutations(
            projectMethods: knownMutatingMethods,
            referenceTypes: knownLocalTypeNames.subtracting(knownValueTypes),
            otherProjectTypes: knownValueTypes.union(knownProtocolTypes)
        )
    }
}
