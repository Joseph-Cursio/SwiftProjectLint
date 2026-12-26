import SwiftSyntax

/// What a file declares that tells where a completion handler runs.
struct ActorNames {
    /// The project's actors, global ones included.
    var actors: Set<String> = []
    /// Attributes that isolate to a global actor other than the main one.
    var globalActors: Set<String> = []

    mutating func formUnion(_ other: Self) {
        actors.formUnion(other.actors)
        globalActors.formUnion(other.globalActors)
    }

    func isolates(_ attributes: AttributeListSyntax) -> Bool {
        attributes.contains { element in
            guard let name = element.as(AttributeSyntax.self).map({ MainActorTypeTable.simpleName($0.attributeName) })
            else { return false }
            return name != "MainActor" && (name.hasSuffix("Actor") || globalActors.contains(name))
        }
    }
}

/// How a function's body uses a closure it is given.
private final class ClosureParameterUse: SyntaxVisitor {
    /// The parameter, and the names that `if let handler = completion` gives it.
    private var names: Set<String>
    /// Variables that hold the main queue.
    private let mainQueues: Set<String>
    /// Called, or passed on, where the main actor runs it.
    private(set) var isOnMainActor = false
    /// Called by the function itself.
    private(set) var isCalledInPlace = false
    /// Called in a `Task { }`, which runs on the function's actor.
    private(set) var isCalledInTask = false
    /// Used in a closure that runs somewhere else.
    private(set) var isUsedElsewhere = false
    /// Used in a closure that nothing is known of.
    private(set) var isUsedInUnknownClosure = false
    /// Stored, or passed to another function as it is.
    private(set) var isPassedOn = false

    init(of name: String, in body: CodeBlockSyntax, mainQueues: Set<String>) {
        names = [name]
        self.mainQueues = mainQueues
        super.init(viewMode: .sourceAccurate)
        walk(body)
    }

    override func visit(_ node: OptionalBindingConditionSyntax) -> SyntaxVisitorContinueKind {
        rename(node.pattern, node.initializer)
    }

    override func visit(_ node: PatternBindingSyntax) -> SyntaxVisitorContinueKind {
        rename(node.pattern, node.initializer)
    }

    private func rename(_ pattern: PatternSyntax, _ value: InitializerClauseSyntax?) -> SyntaxVisitorContinueKind {
        guard let name = value?.value.as(DeclReferenceExprSyntax.self)?.baseName.text, names.contains(name),
              let newName = pattern.as(IdentifierPatternSyntax.self)?.identifier.text else {
            return .visitChildren
        }
        names.insert(newName)
        return .skipChildren
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        guard names.contains(node.baseName.text), Self.isComparedToNil(node) == false else { return .visitChildren }
        var passed: Set<Surrounding> = []
        var ancestor = node.parent
        // The innermost closure or call that says where it runs decides.
        while let current = ancestor, current.is(FunctionDeclSyntax.self) == false,
              passed.isDisjoint(with: [.mainActor, .elsewhere]) {
            passed.insert(surrounding(current))
            ancestor = current.parent
        }
        if passed.contains(.mainActor) {
            isOnMainActor = true
        } else if passed.contains(.elsewhere) {
            isUsedElsewhere = true
        } else if passed.contains(.unknownClosure) {
            isUsedInUnknownClosure = true
        } else if Self.isCalled(node) == false {
            isPassedOn = true
        } else if passed.contains(.task) {
            isCalledInTask = true
        } else {
            isCalledInPlace = true
        }
        return .visitChildren
    }

    /// What a node around a use says of where it runs.
    private enum Surrounding {
        case mainActor, elsewhere, task, unknownClosure, nothing
    }

    private func surrounding(_ node: Syntax) -> Surrounding {
        if let call = node.as(FunctionCallExprSyntax.self) { return runsOnMainActor(call) ? .mainActor : .nothing }
        guard let closure = node.as(ClosureExprSyntax.self) else { return .nothing }
        if let attributes = closure.signature?.attributes,
           MainActorTypeTable.hasAttribute(attributes, named: "MainActor") {
            return .mainActor
        }
        let call = ClosureHandOff.receivingCall(of: closure)
        if let call, runsOnMainActor(call) { return .mainActor }
        switch ClosureHandOff.classify(closure) {
        case .mainActor:
            return .mainActor

        case .elsewhere:
            return .elsewhere

        case .task:
            return .task

        case .inherits:
            let method = call?.calledExpression.as(MemberAccessExprSyntax.self)?.declName.baseName.text
            return method.map(BackgroundCallbacks.inPlaceMethods.contains) == true ? .nothing : .unknownClosure
        }
    }

    /// `DispatchQueue.main.async { }`, `group.notify(queue: .main) { }`, `publisher.receive(on: .main).sink { }`, and
    /// `queue.async { }` for a parameter that is the main queue by default.
    private func runsOnMainActor(_ call: FunctionCallExprSyntax) -> Bool {
        if ClosureHandOff.isMainActorCall(call) { return true }
        var current: ExprSyntax? = ExprSyntax(call)
        while let expression = current {
            if let link = expression.as(FunctionCallExprSyntax.self) {
                let isOnMain = link.arguments.contains { argument in
                    ["queue", "on", "scheduler"].contains(argument.label?.text) && isMainQueue(argument.expression)
                }
                if isOnMain { return true }
                current = link.calledExpression
            } else if let member = expression.as(MemberAccessExprSyntax.self) {
                if isMainQueue(expression) { return true }
                current = member.base
            } else {
                return isMainQueue(expression)
            }
        }
        return false
    }

    private func isMainQueue(_ expression: ExprSyntax) -> Bool {
        if let reference = expression.as(DeclReferenceExprSyntax.self) {
            return mainQueues.contains(reference.baseName.text)
        }
        // `self.callbackQueue`
        if let member = expression.as(MemberAccessExprSyntax.self),
           member.base?.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind == .keyword(.self),
           mainQueues.contains(member.declName.baseName.text) {
            return true
        }
        return CallbackDeclaration.namesMainQueue(expression)
    }

    /// `completion()` and `completion?()`.
    private static func isCalled(_ node: DeclReferenceExprSyntax) -> Bool {
        let callee = node.parent?.as(OptionalChainingExprSyntax.self).map(Syntax.init) ?? Syntax(node)
        return callee.parent?.as(FunctionCallExprSyntax.self)?.calledExpression.id == callee.as(ExprSyntax.self)?.id
    }

    private static func isComparedToNil(_ node: DeclReferenceExprSyntax) -> Bool {
        node.parent?.as(ExprListSyntax.self)?.contains { $0.is(NilLiteralExprSyntax.self) } == true
    }
}

/// A function or an initializer of the project that may take a completion handler.
struct CallbackDeclaration {
    /// An initializer has its type's name.
    let name: String
    let signature: FunctionSignatureSyntax
    private let body: CodeBlockSyntax?
    private let attributes: AttributeListSyntax
    private let modifiers: DeclModifierListSyntax
    private let type: (any DeclGroupSyntax)?
    private let defaultsToMainActor: Bool
    /// The names of the file's variables, properties and parameters that are the main queue from the start.
    var mainQueues: Set<String> = []

    init(_ function: FunctionDeclSyntax, defaultsToMainActor: Bool) {
        name = function.name.text
        signature = function.signature
        body = function.body
        attributes = function.attributes
        modifiers = function.modifiers
        type = Self.enclosingType(of: Syntax(function))
        self.defaultsToMainActor = defaultsToMainActor
    }

    init?(_ initializer: InitializerDeclSyntax, defaultsToMainActor: Bool) {
        guard let enclosing = Self.enclosingType(of: Syntax(initializer)) else { return nil }
        name = MainActorTypeTable.declName(enclosing)
        signature = initializer.signature
        body = initializer.body
        attributes = initializer.attributes
        modifiers = initializer.modifiers
        type = enclosing
        self.defaultsToMainActor = defaultsToMainActor
    }

    /// Whether the body shows that a closure runs on the main actor, or on the caller's, which may be the main one:
    /// `DispatchQueue.main.async { completion() }`, or nothing but `completion()`.
    func mayCallOnMainActor(
        _ parameter: FunctionParameterSyntax,
        table: MainActorTypeTable,
        actors: ActorNames
    ) -> Bool {
        guard let body else { return false }
        let use = ClosureParameterUse(
            of: (parameter.secondName ?? parameter.firstName).text, in: body, mainQueues: mainQueues
        )
        if use.isOnMainActor { return true }
        if use.isUsedElsewhere { return false }
        switch isolation(table: table, actors: actors) {
        case .mainActor:
            // One that it stores, as a button's view does with its action, or calls in the closure of a button or an
            // alert, likely runs there too.
            return use.isCalledInPlace || use.isCalledInTask || use.isPassedOn || use.isUsedInUnknownClosure

        case .elsewhere:
            return false

        case .caller:
            return use.isCalledInPlace && use.isCalledInTask == false && use.isPassedOn == false
                && use.isUsedInUnknownClosure == false
        }
    }

    /// `.main`, `DispatchQueue.main` and `OperationQueue.main`.
    static func namesMainQueue(_ expression: ExprSyntax) -> Bool {
        guard let member = expression.as(MemberAccessExprSyntax.self), member.declName.baseName.text == "main" else {
            return false
        }
        guard let base = member.base else { return true }
        return ["DispatchQueue", "OperationQueue", "RunLoop"]
            .contains(base.as(DeclReferenceExprSyntax.self)?.baseName.text)
    }

    private enum Isolation {
        case mainActor, elsewhere, caller
    }

    /// Where the function's own code runs.
    private func isolation(table: MainActorTypeTable, actors: ActorNames) -> Isolation {
        let unisolated: Isolation = signature.effectSpecifiers?.asyncSpecifier == nil ? .caller : .elsewhere
        if MainActorTypeTable.hasAttribute(attributes, named: "MainActor") { return .mainActor }
        if modifiers.contains(where: { $0.name.tokenKind == .keyword(.nonisolated) }) { return unisolated }
        if MainActorTypeTable.hasAttribute(attributes, named: "concurrent") || actors.isolates(attributes) {
            return .elsewhere
        }
        guard let enclosing = type else { return defaultsToMainActor ? .mainActor : unisolated }
        let typeName = MainActorTypeTable.declName(enclosing)
        if actors.actors.contains(typeName) || actors.isolates(enclosing.attributes) { return .elsewhere }
        if MainActorTypeTable.hasAttribute(enclosing.attributes, named: "MainActor") { return .mainActor }
        if case .mainActor = table.isolation(of: typeName) { return .mainActor }
        return unisolated
    }

    private static func enclosingType(of node: Syntax) -> (any DeclGroupSyntax)? {
        var ancestor = node.parent
        while let current = ancestor {
            if let enclosing = current.asProtocol(DeclGroupSyntax.self) { return enclosing }
            ancestor = current.parent
        }
        return nil
    }
}
