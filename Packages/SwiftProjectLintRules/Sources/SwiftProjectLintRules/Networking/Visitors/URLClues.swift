import SwiftSyntax

/// The addresses in an expression, and the names around them.
final class URLClues: SyntaxVisitor {
    private(set) var names: [String] = []
    private var places: Set<LocalURLHeuristic.Place> = []

    /// Local when any address is, to avoid false positives.
    var place: LocalURLHeuristic.Place {
        if places.contains(.local) { return .local }
        return places.contains(.network) ? .network : .unknown
    }

    init(_ expression: ExprSyntax) {
        super.init(viewMode: .sourceAccurate)
        walk(expression)
    }

    override func visit(_ token: TokenSyntax) -> SyntaxVisitorContinueKind {
        if case .identifier = token.tokenKind { names.append(token.text) }
        return .skipChildren
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        guard let urlPlace = LocalURLHeuristic.place(ofURL: node) else { return .visitChildren }
        places.insert(urlPlace)
        return .skipChildren
    }

    override func visit(_ node: StringLiteralExprSyntax) -> SyntaxVisitorContinueKind {
        let addressPlace = LocalURLHeuristic.place(of: node)
        places.insert(addressPlace)
        return addressPlace == .unknown ? .visitChildren : .skipChildren
    }
}
