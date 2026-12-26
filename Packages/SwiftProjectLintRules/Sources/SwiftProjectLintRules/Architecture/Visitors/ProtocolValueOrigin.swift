import SwiftSyntax

/// The names that a file binds in a `for`, a `case`, a `catch` or a tuple.
final class PatternNameCollector: SyntaxVisitor {
    /// `catch` without a pattern binds `error`.
    private(set) var names: Set<String> = ["error"]

    static func names(in tree: SourceFileSyntax) -> Set<String> {
        let collector = PatternNameCollector(viewMode: .sourceAccurate)
        collector.walk(tree)
        return collector.names
    }

    override func visit(_ node: IdentifierPatternSyntax) -> SyntaxVisitorContinueKind {
        if node.parent?.is(PatternBindingSyntax.self) == false,
           node.parent?.is(OptionalBindingConditionSyntax.self) == false {
            names.insert(node.identifier.text)
        }
        return .visitChildren
    }
}

/// Tells whether a value comes from something that the run doesn't declare, so that nothing here says what its type
/// is: `registry.lookup()`, with `registry` in a file or a package that isn't in the run.
///
/// Asked only of an expression that isn't known to be a protocol value. So when the run does declare what the value
/// comes from, its type isn't a protocol's.
struct ProtocolValueOrigin {

    let members: ProtocolMemberScan
    /// The type whose `self` this is.
    let typeName: String?
    /// Names that a `for`, a `case` or a tuple binds in this file. They aren't in any scope, so their type isn't
    /// known, but they do come from the file.
    var patternNames: Set<String> = []
    /// The parameters and locals in scope.
    let local: (String) -> ProtocolBinding?

    /// Members of the standard library's types whose value is a collection, a string, a number or a `Bool`, or that
    /// the compiler writes for the project's own.
    private static let standardResults: Set<String> = [
        "allCases", "allSatisfy", "compactMap", "components", "contains", "count", "description", "distance",
        "dropFirst", "dropLast", "enumerated", "filter", "firstIndex", "flatMap", "hasPrefix", "hasSuffix", "hashValue",
        "indices", "isEmpty", "joined", "keys", "lowercased", "map", "mapValues", "prefix", "rawValue",
        "replacingOccurrences", "reversed", "self", "shuffled", "sorted", "split", "suffix", "trimmingCharacters",
        "uppercased", "values",
    ]

    /// Members of the standard collections whose value is an element.
    private static let elementAccessors: Set<String> = [
        "first", "last", "max", "min", "popFirst", "popLast", "randomElement", "reduce", "remove", "removeFirst",
        "removeLast", "removeValue",
    ]

    /// Members of a collection whose value is a collection of the same elements.
    private static let sameElements: Set<String> = [
        "dropFirst", "dropLast", "filter", "prefix", "reversed", "shuffled", "sorted", "suffix", "values",
    ]

    /// Members of Apple's frameworks whose value is of their own type, and used with common names: Core Data's and
    /// SwiftData's `context.save()`, a session's `task.cancel()`, an encoder's `data.write(to:)`.
    private static let frameworkResults: Set<String> = [
        "dataTask", "downloadTask", "encode", "mainContext", "managedObjectContext", "modelContext",
        "newBackgroundContext", "uploadTask", "viewContext",
    ]

    /// Labels of an argument that names the type of a call's result, as in `decode(Order.self, from: data)`.
    private static let resultTypeLabels: Set<String?> = [nil, "as", "of", "ofClass", "type"]

    func isUndeclared(_ expression: ExprSyntax) -> Bool {
        let value = ProtocolValueShape.peel(expression)
        if let optional = value.as(OptionalChainingExprSyntax.self) { return isUndeclared(optional.expression) }
        if let reference = value.as(DeclReferenceExprSyntax.self) { return isUndeclared(reference) }
        if let call = value.as(FunctionCallExprSyntax.self) { return isUndeclared(call) }
        if let access = value.as(MemberAccessExprSyntax.self) { return isUndeclared(access) }
        if let subscriptCall = value.as(SubscriptCallExprSyntax.self) {
            return isUndeclaredElement(of: subscriptCall.calledExpression)
        }
        return Self.branches(of: value).contains(where: isUndeclared)
    }

    private func isUndeclared(_ reference: DeclReferenceExprSyntax) -> Bool {
        guard case .identifier(let name) = reference.baseName.tokenKind else { return false }
        if let binding = binding(of: name) { return binding == .unknown }
        // A type's name isn't a value, and `$store` is a binding.
        guard Self.isTypeName(name) == false, name.hasPrefix("$") == false else { return false }
        return patternNames.contains(name) == false && isDeclaredAnywhere(name) == false
    }

    private func isUndeclared(_ call: FunctionCallExprSyntax) -> Bool {
        // `decoder.decode(Order.self, from: data)` names the type of its result.
        let namesResult = call.arguments.contains {
            Self.resultTypeLabels.contains($0.label?.text) && Self.isMetatype($0.expression)
        }
        if namesResult { return false }
        var callee = ProtocolValueShape.peel(call.calledExpression)
        if let generic = callee.as(GenericSpecializationExprSyntax.self) { callee = generic.expression }
        if let closure = callee.as(ClosureExprSyntax.self), closure.statements.count == 1 {
            return Self.lastExpression(of: closure.statements).contains(where: isUndeclared)
        }
        if let access = callee.as(MemberAccessExprSyntax.self) {
            return access.declName.baseName.text != "init" && isUndeclared(access)
        }
        // `Order(…)` constructs its type, and so does `[Int](…)`.
        return callee.is(DeclReferenceExprSyntax.self) && isUndeclared(callee)
    }

    private func isUndeclared(_ access: MemberAccessExprSyntax) -> Bool {
        let name = access.declName.baseName.text
        // `.shared` takes its type from where it is used, and `Module.Order` is a type.
        guard let base = access.base, Self.isTypeName(name) == false, Self.standardResults.contains(name) == false,
              Self.frameworkResults.contains(name) == false else {
            return false
        }
        if Self.elementAccessors.contains(name) || Self.isTupleIndex(access.declName) {
            return isUndeclaredElement(of: base)
        }
        if let type = Self.typeName(of: base) {
            // `Tab.home` is a value of `Tab`.
            guard type == "Self" || isDeclaredType(type) else { return true }
            return members.enumCases[type]?.contains(name) != true && isUndeclaredMember(name)
        }
        if base.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind == .keyword(.self) {
            let member = typeName.flatMap { members.member(named: name, in: $0) }
            return member.map { $0 == .unknown } ?? isUndeclaredMember(name)
        }
        return isUndeclared(base) || isUndeclaredMember(name)
    }

    /// `stores.filter { … }.first` is an element of `stores`.
    private func isUndeclaredElement(of collection: ExprSyntax) -> Bool {
        var current = ProtocolValueShape.peel(collection)
        while true {
            let access = (current.as(FunctionCallExprSyntax.self)?.calledExpression ?? current)
                .as(MemberAccessExprSyntax.self)
            guard let access, let base = access.base, Self.sameElements.contains(access.declName.baseName.text) else {
                return isUndeclared(current)
            }
            current = ProtocolValueShape.peel(base)
        }
    }

    /// Whether no type of the run has a function or property of this name, or one that has is of unknown type itself.
    private func isUndeclaredMember(_ name: String) -> Bool {
        members.unknownMemberNames.contains(name) || isDeclaredAnywhere(name) == false
    }

    private func isDeclaredAnywhere(_ name: String) -> Bool {
        members.callables[name] != nil || members.globals[name] != nil || members.propertyNames.contains(name)
    }

    private func isDeclaredType(_ name: String) -> Bool {
        members.declarations.typeNames.contains(name) || members.declarations.aliases[name] != nil
    }

    private func binding(of name: String) -> ProtocolBinding? {
        local(name) ?? typeName.flatMap { members.member(named: name, in: $0) } ?? members.globals[name]
    }

    // MARK: - Shapes

    private static func isTypeName(_ name: String) -> Bool {
        name.first?.isUppercase == true
    }

    /// `Tab` for `Tab` and `Screen.Tab`; nil for a value.
    private static func typeName(of expression: ExprSyntax) -> String? {
        if let reference = expression.as(DeclReferenceExprSyntax.self) {
            return isTypeName(reference.baseName.text) ? reference.baseName.text : nil
        }
        if let generic = expression.as(GenericSpecializationExprSyntax.self) { return typeName(of: generic.expression) }
        // The last name first: a long chain of members ends here instead of at its root.
        guard let access = expression.as(MemberAccessExprSyntax.self), let base = access.base,
              isTypeName(access.declName.baseName.text), typeName(of: base) != nil else {
            return nil
        }
        return access.declName.baseName.text
    }

    /// The `0` of `pair.0`.
    private static func isTupleIndex(_ name: DeclReferenceExprSyntax) -> Bool {
        if case .integerLiteral = name.baseName.tokenKind { return true }
        return false
    }

    private static func isMetatype(_ expression: ExprSyntax) -> Bool {
        expression.as(MemberAccessExprSyntax.self)?.declName.baseName.tokenKind == .keyword(.self)
    }

    /// The expressions that one of several gives its value: the sides of `a ?? b ?? c`, the branches of `c ? a : b`,
    /// and those of an `if` or `switch` used as an expression.
    private static func branches(of value: ExprSyntax) -> [ExprSyntax] {
        if let sequence = value.as(SequenceExprSyntax.self) { return operands(of: Array(sequence.elements)[...]) }
        if let conditional = value.as(IfExprSyntax.self) {
            let failure: [ExprSyntax] = switch conditional.elseBody {
            case .codeBlock(let block): lastExpression(of: block.statements)
            case .ifExpr(let next): [ExprSyntax(next)]
            case nil: []
            }
            return lastExpression(of: conditional.body.statements) + failure
        }
        return (value.as(SwitchExprSyntax.self)?.cases ?? []).flatMap { element in
            element.as(SwitchCaseSyntax.self).map { lastExpression(of: $0.statements) } ?? []
        }
    }

    private static func lastExpression(of statements: CodeBlockItemListSyntax) -> [ExprSyntax] {
        guard let item = statements.last?.item else { return [] }
        if let result = item.as(ReturnStmtSyntax.self) { return [result.expression].compactMap(\.self) }
        if let statement = item.as(ExpressionStmtSyntax.self) { return [statement.expression] }
        return [item.as(ExprSyntax.self)].compactMap(\.self)
    }

    private static func operands(of elements: ArraySlice<ExprSyntax>) -> [ExprSyntax] {
        if let index = elements.firstIndex(where: { $0.is(UnresolvedTernaryExprSyntax.self) }),
           let ternary = elements[index].as(UnresolvedTernaryExprSyntax.self) {
            return [ternary.thenExpression] + operands(of: elements[(index + 1)...])
        }
        if elements.count == 1 { return Array(elements) }
        let parts = Array(elements)
        let operators = stride(from: 1, to: parts.count, by: 2).map { parts[$0] }
        guard operators.allSatisfy({ $0.as(BinaryOperatorExprSyntax.self)?.operator.text == "??" }) else { return [] }
        return stride(from: 0, to: parts.count, by: 2).map { parts[$0] }
    }
}
