import SwiftSyntax

/// How a function's body uses a closure it is given.
private final class ClosureParameterUse: SyntaxVisitor {
    private let name: String
    /// Called, or passed on, where the main actor runs it.
    private(set) var isOnMainActor = false
    /// Called by the function itself.
    private(set) var isCalledInPlace = false
    /// Called in a `Task { }`, which runs on the function's actor.
    private(set) var isCalledInTask = false
    /// Stored, passed on, or called in another function's closure.
    private(set) var isHandedOver = false

    init(of name: String, in body: CodeBlockSyntax) {
        self.name = name
        super.init(viewMode: .sourceAccurate)
        walk(body)
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        guard node.baseName.text == name else { return .visitChildren }
        var isInTask = false
        var isInClosure = false
        var ancestor = node.parent
        while let current = ancestor, current.is(FunctionDeclSyntax.self) == false {
            if let closure = current.as(ClosureExprSyntax.self) {
                if let attributes = closure.signature?.attributes,
                   MainActorTypeTable.hasAttribute(attributes, named: "MainActor") {
                    isOnMainActor = true
                }
                if ClosureHandOff.classify(closure) == .task { isInTask = true } else { isInClosure = true }
            } else if let call = current.as(FunctionCallExprSyntax.self), ClosureHandOff.isMainActorCall(call) {
                isOnMainActor = true
            }
            ancestor = current.parent
        }
        if isInClosure || Self.isCalled(node) == false {
            isHandedOver = true
        } else if isInTask {
            isCalledInTask = true
        } else {
            isCalledInPlace = true
        }
        return .visitChildren
    }

    /// `completion()` and `completion?()`.
    private static func isCalled(_ node: DeclReferenceExprSyntax) -> Bool {
        let callee = node.parent?.as(OptionalChainingExprSyntax.self).map(Syntax.init) ?? Syntax(node)
        return callee.parent?.as(FunctionCallExprSyntax.self)?.calledExpression.id == callee.as(ExprSyntax.self)?.id
    }
}

/// A function or an initializer of the project that may take a completion handler.
struct CallbackDeclaration {
    /// An initializer has its type's name.
    let name: String
    let signature: FunctionSignatureSyntax
    private let body: CodeBlockSyntax?
    private let attributes: AttributeListSyntax
    private let typeName: String?
    private let isInActor: Bool

    init(_ function: FunctionDeclSyntax) {
        let type = Self.enclosingType(of: Syntax(function))
        name = function.name.text
        signature = function.signature
        body = function.body
        attributes = function.attributes
        typeName = type.map { MainActorTypeTable.declName($0) }
        isInActor = type?.is(ActorDeclSyntax.self) == true
    }

    init?(_ initializer: InitializerDeclSyntax) {
        guard let type = Self.enclosingType(of: Syntax(initializer)) else { return nil }
        name = MainActorTypeTable.declName(type)
        signature = initializer.signature
        body = initializer.body
        attributes = initializer.attributes
        typeName = name
        isInActor = type.is(ActorDeclSyntax.self)
    }

    /// Whether the body shows that a closure runs on the main actor, or on the caller's, which may be the main one:
    /// `DispatchQueue.main.async { completion() }`, or nothing but `completion()`.
    func mayCallOnMainActor(_ parameter: FunctionParameterSyntax, table: MainActorTypeTable) -> Bool {
        guard let body else { return false }
        let use = ClosureParameterUse(of: (parameter.secondName ?? parameter.firstName).text, in: body)
        if use.isOnMainActor { return true }
        if use.isHandedOver { return false }
        if isOnMainActor(table) { return use.isCalledInPlace || use.isCalledInTask }
        // An async function or an actor's method doesn't run on its caller's actor.
        let leavesCaller = isInActor || signature.effectSpecifiers?.asyncSpecifier != nil
        return use.isCalledInPlace && use.isCalledInTask == false && leavesCaller == false
    }

    private func isOnMainActor(_ table: MainActorTypeTable) -> Bool {
        if MainActorTypeTable.hasAttribute(attributes, named: "MainActor") { return true }
        if signature.parent?.asProtocol(WithModifiersSyntax.self)?.modifiers
            .contains(where: { $0.name.tokenKind == .keyword(.nonisolated) }) == true {
            return false
        }
        if case .mainActor = typeName.flatMap(table.isolation(of:)) { return true }
        return false
    }

    private static func enclosingType(of node: Syntax) -> (any DeclGroupSyntax)? {
        var ancestor = node.parent
        while let current = ancestor {
            if let type = current.asProtocol(DeclGroupSyntax.self) { return type }
            ancestor = current.parent
        }
        return nil
    }
}
