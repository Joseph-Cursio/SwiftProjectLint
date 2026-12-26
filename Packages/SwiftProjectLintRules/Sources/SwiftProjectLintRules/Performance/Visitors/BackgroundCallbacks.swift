import SwiftSyntax

/// The functions, initializers and function-type aliases that a file declares.
private final class CallbackDeclarationCollector: SyntaxVisitor {
    private(set) var declarations: [CallbackDeclaration] = []
    private(set) var aliases: [String: [TypeSyntax]] = [:]
    private(set) var actors = ActorNames()
    /// `queue` for `let queue = DispatchQueue.main` and for the parameter `queue: DispatchQueue = .main`, which often
    /// sets a property of that name.
    private(set) var mainQueues: Set<String> = []
    private let defaultsToMainActor: Bool

    init(defaultsToMainActor: Bool) {
        self.defaultsToMainActor = defaultsToMainActor
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: PatternBindingSyntax) -> SyntaxVisitorContinueKind {
        if let name = node.pattern.as(IdentifierPatternSyntax.self)?.identifier.text,
           let value = node.initializer?.value, CallbackDeclaration.namesMainQueue(value) {
            mainQueues.insert(name)
        }
        return .visitChildren
    }

    override func visit(_ node: FunctionParameterSyntax) -> SyntaxVisitorContinueKind {
        if let value = node.defaultValue?.value, CallbackDeclaration.namesMainQueue(value) {
            mainQueues.insert((node.secondName ?? node.firstName).text)
        }
        return .visitChildren
    }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.name.text, node.attributes)
        actors.actors.insert(node.name.text)
        return .visitChildren
    }

    // A global actor needn't be an actor itself: it can be an enum with a shared one.
    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind { record(node.name.text, node.attributes) }
    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.name.text, node.attributes)
    }
    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.name.text, node.attributes)
    }

    @discardableResult
    private func record(_ name: String, _ attributes: AttributeListSyntax) -> SyntaxVisitorContinueKind {
        if MainActorTypeTable.hasAttribute(attributes, named: "globalActor") { actors.globalActors.insert(name) }
        return .visitChildren
    }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        declarations.append(CallbackDeclaration(node, defaultsToMainActor: defaultsToMainActor))
        return .visitChildren
    }

    override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        if let declaration = CallbackDeclaration(node, defaultsToMainActor: defaultsToMainActor) {
            declarations.append(declaration)
        }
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
    static let inPlaceMethods: Set<String> = [
        // Sequences and collections
        "allSatisfy", "compactMap", "compactMapValues", "contains", "drop", "filter", "first", "firstIndex", "flatMap",
        "forEach", "last", "lastIndex", "map", "mapValues", "max", "min", "partition", "prefix", "reduce", "removeAll",
        "sort", "sorted",
        // Locks and queues that the caller waits for
        "sync", "withLock",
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
        let isAsync: Bool
        /// Whether the function's body shows that it calls the closure on the main actor.
        var isCalledOnMainActor = false

        /// Whether a closure for it leaves the actor it is written on. One that doesn't escape runs before the call
        /// returns, on the caller's thread.
        var leavesActor: Bool {
            isEscaping && attributes.contains("Sendable")
                && attributes.isDisjoint(with: ["MainActor", "_inheritActorContext"])
                // An async closure leaves the main actor when it is awaited there.
                && (isAsync || isCalledOnMainActor == false)
        }
    }

    /// The closure parameters of each function by its base name, and of each initializer by its type, by label. Two
    /// parameters can both have no label.
    private var signatures: [String: [[String: [ClosureType]]]] = [:]
    /// Every alias of a name: `Completion` is often declared in more than one type.
    private var functionTypeAliases: [String: [TypeSyntax]] = [:]
    private var declarations: [CallbackDeclaration] = []
    private var actors = ActorNames()

    mutating func collect(from tree: SourceFileSyntax, defaultsToMainActor: Bool) {
        let collector = CallbackDeclarationCollector(defaultsToMainActor: defaultsToMainActor)
        collector.walk(tree)
        declarations += collector.declarations.map { declaration in
            var declaration = declaration
            declaration.mainQueues = collector.mainQueues
            return declaration
        }
        actors.formUnion(collector.actors)
        functionTypeAliases.merge(collector.aliases, uniquingKeysWith: +)
    }

    /// Reads the parameters, once every file's aliases and types are known.
    mutating func settle(table: MainActorTypeTable) {
        for declaration in declarations {
            var closures: [String: [ClosureType]] = [:]
            for parameter in declaration.signature.parameterClause.parameters {
                let types = closureTypes(of: parameter.type, attributes: Self.names(in: parameter.attributes))
                guard types.isEmpty == false else { continue }
                let isOnMainActor = declaration.mayCallOnMainActor(parameter, table: table, actors: actors)
                closures[parameter.firstName.text, default: []] += types.map { type in
                    var type = type
                    type.isCalledOnMainActor = isOnMainActor
                    return type
                }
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
        if let function = type.as(FunctionTypeSyntax.self) {
            let closure = ClosureType(
                attributes: attributes,
                isEscaping: isEscaping || attributes.contains("escaping"),
                isAsync: function.effectSpecifiers?.asyncSpecifier != nil
            )
            return [closure]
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
