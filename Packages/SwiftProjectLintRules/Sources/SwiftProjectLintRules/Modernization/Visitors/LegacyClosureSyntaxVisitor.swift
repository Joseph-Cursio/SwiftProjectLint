import SwiftProjectLintModels
import SwiftProjectLintVisitors
import SwiftSyntax

/// Detects closures with explicit type annotations on parameters where types
/// are inferrable from context (e.g., standard library higher-order functions).
/// `ClosureTypeNeed` leaves out the ones that the code needs.
///
/// Opt-in rule — some teams prefer explicit closure types for documentation.
final class LegacyClosureSyntaxVisitor: BasePatternVisitor {

    /// Higher-order functions where closure parameter types are always inferrable.
    private static let inferrableContexts: Set<String> = [
        "map", "flatMap", "compactMap", "filter", "first", "contains",
        "allSatisfy", "reduce", "sorted", "sort", "forEach",
        "prefix", "drop", "removeAll", "partition",
        "min", "max",
    ]

    /// The most statements in a closure that is reported. In a longer one, explicit types aid readability.
    private static let maxBodyStatements = 10

    required init(pattern: SyntaxPattern, viewMode: SyntaxTreeViewMode = .sourceAccurate) {
        super.init(pattern: pattern, viewMode: viewMode)
    }

    override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
        guard let signature = node.signature,
              case .parameterClause(let clause) = signature.parameterClause,
              clause.parameters.contains(where: { $0.type != nil }),
              let call = inferrableCall(with: node),
              ClosureTypeNeed.needsTypes(clause, in: call) == false,
              isLong(node) == false else {
            return .visitChildren
        }

        addIssue(
            severity: .info,
            message: "Closure parameter types can be inferred "
                + "— explicit type annotations are redundant",
            filePath: getFilePath(for: Syntax(node)),
            lineNumber: getLineNumber(for: Syntax(signature)),
            suggestion: "Remove the types from the closure's parameters and let Swift infer them. "
                + "Keep its return type if the body needs it.",
            ruleName: .legacyClosureSyntax
        )
        return .visitChildren
    }

    // MARK: - Helpers

    /// The call to a known inferrable method that the closure is an argument of.
    private func inferrableCall(with closure: ClosureExprSyntax) -> FunctionCallExprSyntax? {
        let isTrailing = closure.parent?.is(FunctionCallExprSyntax.self) == true
        let user = isTrailing ? closure.parent : closure.parent?.as(LabeledExprSyntax.self)?.parent?.parent
        guard let call = user?.as(FunctionCallExprSyntax.self),
              let method = call.calledExpression.as(MemberAccessExprSyntax.self),
              Self.inferrableContexts.contains(method.declName.baseName.text) else { return nil }
        return call
    }

    /// Whether the closure has more statements than the limit, those inside its other statements included.
    private func isLong(_ closure: ClosureExprSyntax) -> Bool {
        let counter = StatementCounter(viewMode: .sourceAccurate)
        counter.walk(closure.statements)
        return counter.count > Self.maxBodyStatements
    }

    /// Counts statements at every depth. Every closure, `case` and `{ … }` block has one such list.
    private final class StatementCounter: SyntaxVisitor {
        private(set) var count = 0

        override func visit(_ node: CodeBlockItemListSyntax) -> SyntaxVisitorContinueKind {
            count += node.count
            return .visitChildren
        }
    }
}
