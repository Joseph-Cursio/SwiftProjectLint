import SwiftSyntax

/// What a collection's method is called on, read from the method back to where the chain starts: `[1, 2]` in
/// `[1, 2].enumerated().map { … }`.
struct ClosureReceiver {
    /// The types that a literal has when nothing else decides, apart from `Double`, which `1` can also become.
    private static let literalTypes: Set<String> = ["Int", "String", "Bool"]

    private static let floatingPointTypes: Set<String> = ["Double", "CGFloat", "Float"]

    /// Functions and types whose elements have the type of their arguments.
    private static let wrappers: Set<String> = [
        "Array", "ContiguousArray", "Set", "Optional", "AnySequence", "AnyCollection", "CollectionOfOne", "Just",
        "zip", "sequence", "repeatElement",
    ]

    private var isLiteral = false
    private var hasSplit = false
    private var hasUntypedClosure = false

    init(_ receiver: ExprSyntax) {
        var current: ExprSyntax? = receiver
        while let expression = current {
            current = next(after: expression)
        }
    }

    /// Whether the elements could have other types than these if the closure didn't say so.
    func leavesOpen(_ types: [String]) -> Bool {
        // `split` can return substrings or slices of characters.
        if hasSplit, types.contains("Substring") { return true }
        // Swift can give up on arithmetic with what an earlier closure of several statements returns.
        if hasUntypedClosure, types.contains(where: Self.floatingPointTypes.contains) { return true }
        return isLiteral && types.contains { Self.literalTypes.contains($0) == false }
    }

    /// Takes in one part of the chain, and returns what it is applied to.
    private mutating func next(after expression: ExprSyntax) -> ExprSyntax? {
        switch expression.as(ExprSyntaxEnum.self) {
        case .memberAccessExpr(let member):
            if member.declName.baseName.text == "split" { hasSplit = true }
            return member.base

        case .functionCallExpr(let call):
            return next(after: call)

        case .subscriptCallExpr(let element):
            return element.calledExpression

        case .optionalChainingExpr(let chain):
            return chain.expression

        case .forceUnwrapExpr(let forced):
            return forced.expression

        case .tupleExpr(let tuple) where tuple.elements.count == 1:
            return tuple.elements.first?.expression

        default:
            if ClosureTypeNeed.isLiteral(expression) { isLiteral = true }
            return nil
        }
    }

    private mutating func next(after call: FunctionCallExprSyntax) -> ExprSyntax? {
        let closure = call.trailingClosure ?? call.arguments.last?.expression.as(ClosureExprSyntax.self)
        if let closure, closure.signature?.returnClause == nil, Self.isHardToType(closure.statements) {
            hasUntypedClosure = true
        }
        guard let name = call.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text else {
            return call.calledExpression
        }
        let values = call.arguments.filter { $0.label?.text != "count" }.map(\.expression)
        if name == "stride" || Self.wrappers.contains(name) && values.contains(where: Self.startsWithLiteral) {
            isLiteral = true
        }
        return nil
    }

    private static func startsWithLiteral(_ value: ExprSyntax) -> Bool {
        Self(value).isLiteral
    }

    /// Whether a closure's result doesn't come from one expression with a type of its own.
    private static func isHardToType(_ statements: CodeBlockItemListSyntax) -> Bool {
        guard statements.count == 1, let result = statements.first?.item.as(ExprSyntax.self) else { return true }
        return result.is(IfExprSyntax.self) || result.is(SwitchExprSyntax.self) || ClosureTypeNeed.isLiteral(result)
    }
}
