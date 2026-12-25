import SwiftSyntax

/// What an address starts with, which says where it is: `server` in `"\(server)/profile"` and in `server + path`.
struct AddressStart {
    /// The names in it, without those in the arguments of its calls. Empty when it starts with text.
    private(set) var names: [String] = []

    /// Known when it starts with a scheme or a URL.
    private(set) var place = LocalURLHeuristic.Place.unknown

    init(of address: ExprSyntax) {
        var current: ExprSyntax? = address
        while let expression = current {
            current = next(after: LocalURLHeuristic.unwrapped(expression))
        }
    }

    /// Takes in what `expression` says itself, and returns the part of it that comes first.
    private mutating func next(after expression: ExprSyntax) -> ExprSyntax? {
        switch expression.as(ExprSyntaxEnum.self) {
        case .stringLiteralExpr(let literal):
            return next(after: literal)

        case .functionCallExpr(let call):
            return next(after: call)

        case .memberAccessExpr(let member):
            names.append(member.declName.baseName.text)
            return member.base

        case .declReferenceExpr(let reference):
            names.append(reference.baseName.text)
            return nil

        case .sequenceExpr(let sequence):
            let ternary = sequence.elements.lazy.compactMap { $0.as(UnresolvedTernaryExprSyntax.self) }.first
            return ternary?.thenExpression ?? sequence.elements.first

        case .optionalChainingExpr(let chain):
            return chain.expression

        case .subscriptCallExpr(let subscripted):
            return subscripted.calledExpression

        case .arrayExpr(let array):
            return array.elements.first?.expression

        default:
            return nil
        }
    }

    private mutating func next(after literal: StringLiteralExprSyntax) -> ExprSyntax? {
        // Members of a literal, as in `"…".addingPercentEncoding(…)`, don't name anything.
        names = []
        place = LocalURLHeuristic.place(of: literal)
        let first = literal.segments.first { $0.as(StringSegmentSyntax.self)?.content.text.isEmpty != true }
        return first?.as(ExpressionSegmentSyntax.self)?.expressions.first?.expression
    }

    private mutating func next(after call: FunctionCallExprSyntax) -> ExprSyntax? {
        if let url = LocalURLHeuristic.place(ofURL: call) {
            place = url
            return nil
        }
        // String(format: "https://example.com/%d", id), or "%@/%d" with the start in the next argument
        if call.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text == "String",
           let first = call.arguments.first {
            let format = first.expression.as(StringLiteralExprSyntax.self)?.segments.first
            let isStartGiven = format?.as(StringSegmentSyntax.self)?.content.text.hasPrefix("%@") == true
            return isStartGiven ? call.arguments.dropFirst().first?.expression : first.expression
        }
        return call.calledExpression
    }
}
