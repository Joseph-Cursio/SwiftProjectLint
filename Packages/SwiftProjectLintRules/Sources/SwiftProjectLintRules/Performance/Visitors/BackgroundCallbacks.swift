import SwiftSyntax

/// The functions, initializers and function-type aliases that a file declares.
private final class CallbackDeclarationCollector: SyntaxVisitor {
    private(set) var declarations: [CallbackDeclaration] = []
    private(set) var aliases: [String: [TypeSyntax]] = [:]

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        declarations.append(CallbackDeclaration(node))
        return .visitChildren
    }

    override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        if let declaration = CallbackDeclaration(node) { declarations.append(declaration) }
        return .visitChildren
    }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        aliases[node.name.text, default: []].append(node.initializer.value)
        return .visitChildren
    }
}

/// The completion handlers that don't run on the main actor, wherever they are written.
///
/// Two sources say so. A function of the project does with its parameter's type: a closure passed for an `@escaping
/// @Sendable` parameter isn't isolated to the actor around it, unless the parameter is `@_inheritActorContext`, as
/// `Task`'s is. The function's body can still show that it calls the closure on the main actor. For the SDK, whose
/// declarations aren't in the run, it's a list of APIs documented to call back on a background or unspecified queue.
struct BackgroundCallbacks {

    /// SDK methods, with names distinctive enough not to need the receiver's type. URLSession's are in
    /// `ClosureHandOff`.
    private static let sdkMethods: Set<String> = [
        // NSItemProvider
        "loadDataRepresentation", "loadFileRepresentation", "loadInPlaceFileRepresentation", "loadItem", "loadObject",
        // Permission requests: contacts, calendars, camera, notifications, photos, Face ID
        "requestAccess", "requestAuthorization", "getNotificationSettings", "evaluatePolicy",
        // Photos, Core Data
        "performChanges", "performBackgroundTask",
    ]

    /// Names that the standard library, SwiftUI and Combine give to functions that run their closure where they are
    /// called, or on the main actor. A project's function with one of these names doesn't speak for them.
    private static let inPlaceMethods: Set<String> = [
        // Sequences and collections
        "allSatisfy", "compactMap", "compactMapValues", "contains", "drop", "filter", "first", "firstIndex", "flatMap",
        "forEach", "last", "lastIndex", "map", "mapValues", "max", "min", "partition", "prefix", "reduce", "removeAll",
        "sort", "sorted",
        // SwiftUI
        "alert", "background", "onAppear", "onChange", "onDisappear", "onDrop", "onOpenURL", "onReceive", "onSubmit",
        "onTapGesture", "overlay", "refreshable", "sheet", "task", "toolbar", "withAnimation",
        // Combine
        "handleEvents", "sink", "tryMap",
    ]

    /// Properties of `Process` and `FileHandle` that hold a handler.
    private static let sdkHandlers: Set<String> = ["terminationHandler", "readabilityHandler", "writeabilityHandler"]

    /// How a parameter takes a closure.
    private struct ClosureType {
        let attributes: Set<String>
        let isEscaping: Bool

        /// Whether a closure for it leaves the actor it is written on. One that doesn't escape runs before the call
        /// returns, on the caller's thread.
        var leavesActor: Bool {
            isEscaping && attributes.contains("Sendable")
                && attributes.isDisjoint(with: ["MainActor", "_inheritActorContext"])
        }
    }

    /// The closure parameters of each function by its base name, and of each initializer by its type, by label. Two
    /// parameters can both have no label.
    private var signatures: [String: [[String: [ClosureType]]]] = [:]
    /// Every alias of a name: `Completion` is often declared in more than one type.
    private var functionTypeAliases: [String: [TypeSyntax]] = [:]
    private var declarations: [CallbackDeclaration] = []

    mutating func collect(from tree: SourceFileSyntax) {
        let collector = CallbackDeclarationCollector(viewMode: .sourceAccurate)
        collector.walk(tree)
        declarations += collector.declarations
        functionTypeAliases.merge(collector.aliases, uniquingKeysWith: +)
    }

    /// Reads the parameters, once every file's aliases and types are known.
    mutating func settle(table: MainActorTypeTable) {
        for declaration in declarations {
            var closures: [String: [ClosureType]] = [:]
            for parameter in declaration.signature.parameterClause.parameters {
                var attributes = Self.names(in: parameter.attributes)
                // One that the function calls on the main actor is as good as `@MainActor`.
                if declaration.mayCallOnMainActor(parameter, table: table) { attributes.insert("MainActor") }
                let types = closureTypes(of: parameter.type, attributes: attributes)
                guard types.isEmpty == false else { continue }
                closures[parameter.firstName.text, default: []] += types
            }
            guard closures.isEmpty == false else { continue }
            signatures[declaration.name, default: []].append(closures)
        }
        declarations = []
    }

    /// Whether the closure is handed to something that calls it off the main actor.
    func receives(_ closure: ClosureExprSyntax) -> Bool {
        if let handler = Self.assignedProperty(of: closure) {
            return Self.sdkHandlers.contains(handler)
        }
        guard let call = ClosureHandOff.receivingCall(of: closure), let name = Self.calleeName(of: call) else {
            return false
        }
        guard Self.inPlaceMethods.contains(name) == false else { return false }
        // Functions that share a name all have to agree, since the receiver's type isn't known.
        let label = Self.label(of: closure)
        let candidates = (signatures[name] ?? []).compactMap { closures in
            label.map { closures[$0] } ?? Array(closures.values.joined())
        }
        guard candidates.isEmpty == false else {
            return call.calledExpression.is(MemberAccessExprSyntax.self) && Self.sdkMethods.contains(name)
        }
        return candidates.joined().allSatisfy(\.leavesActor)
    }

    // MARK: - Reading a parameter's type

    /// How a parameter takes a closure; empty for one that doesn't take one. There are several answers when its type is
    /// an alias declared more than once.
    private func closureTypes(
        of type: TypeSyntax, attributes: Set<String>, isEscaping: Bool = false, expanding: Set<String> = []
    ) -> [ClosureType] {
        if type.is(FunctionTypeSyntax.self) {
            return [ClosureType(attributes: attributes, isEscaping: isEscaping || attributes.contains("escaping"))]
        }
        if let attributed = type.as(AttributedTypeSyntax.self) {
            return closureTypes(
                of: attributed.baseType, attributes: attributes.union(Self.names(in: attributed.attributes)),
                isEscaping: isEscaping, expanding: expanding
            )
        }
        if let optional = type.as(OptionalTypeSyntax.self) {
            return closureTypes(
                of: optional.wrappedType, attributes: attributes, isEscaping: true, expanding: expanding
            )
        }
        if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1, let only = tuple.elements.first {
            return closureTypes(of: only.type, attributes: attributes, isEscaping: isEscaping, expanding: expanding)
        }
        let name = MainActorTypeTable.simpleName(type)
        guard expanding.contains(name) == false else { return [] }
        return (functionTypeAliases[name] ?? []).flatMap {
            closureTypes(of: $0, attributes: attributes, isEscaping: isEscaping, expanding: expanding.union([name]))
        }
    }

    private static func names(in attributes: AttributeListSyntax) -> Set<String> {
        Set(attributes.compactMap {
            $0.as(AttributeSyntax.self).map { MainActorTypeTable.simpleName($0.attributeName) }
        })
    }

    // MARK: - Reading a call

    private static func calleeName(of call: FunctionCallExprSyntax) -> String? {
        var callee = call.calledExpression
        if let generic = callee.as(GenericSpecializationExprSyntax.self) {
            callee = generic.expression
        }
        if let reference = callee.as(DeclReferenceExprSyntax.self) { return reference.baseName.text }
        guard let member = callee.as(MemberAccessExprSyntax.self) else { return nil }
        guard member.declName.baseName.text == "init" else { return member.declName.baseName.text }
        return member.base?.as(DeclReferenceExprSyntax.self)?.baseName.text
    }

    /// The label the closure is passed with; nil for the first trailing closure, whose label isn't written.
    private static func label(of closure: ClosureExprSyntax) -> String? {
        if let argument = closure.parent?.as(LabeledExprSyntax.self) { return argument.label?.text ?? "_" }
        return closure.parent?.as(MultipleTrailingClosureElementSyntax.self)?.label.text
    }

    /// `terminationHandler` for the closure in `process.terminationHandler = { … }`.
    private static func assignedProperty(of closure: ClosureExprSyntax) -> String? {
        guard let sequence = closure.parent?.parent?.as(SequenceExprSyntax.self) else { return nil }
        let elements = Array(sequence.elements)
        guard elements.count == 3, elements[1].is(AssignmentExprSyntax.self), elements[2].id == closure.id else {
            return nil
        }
        return elements[0].as(MemberAccessExprSyntax.self)?.declName.baseName.text
    }
}
