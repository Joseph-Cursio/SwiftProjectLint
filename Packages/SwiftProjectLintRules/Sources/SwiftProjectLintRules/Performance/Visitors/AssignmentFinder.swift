import SwiftSyntax

/// Looks for an assignment, `items = []` or `count += 1`, outside any closure or function within.
final class AssignmentFinder: SyntaxVisitor {
    private(set) var found = false

    override func visit(_ _: AssignmentExprSyntax) -> SyntaxVisitorContinueKind {
        found = true
        return .skipChildren
    }

    override func visit(_ node: BinaryOperatorExprSyntax) -> SyntaxVisitorContinueKind {
        found = found || ["+=", "-=", "*=", "/="].contains(node.operator.text)
        return .skipChildren
    }

    override func visit(_ _: ClosureExprSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

    override func visit(_ _: FunctionDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
}
