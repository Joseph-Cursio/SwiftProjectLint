import SwiftProjectLintModels
import SwiftProjectLintRegistry
import SwiftProjectLintVisitors

/// A registrar for the expensive-operation-in-view-body pattern: sorting, filtering and the like
/// in a SwiftUI view's `body`, which runs again on each redraw.
struct ExpensiveOperationInViewBody: PatternRegistrarProtocol {

    var pattern: SyntaxPattern {
        SyntaxPattern(
            name: .expensiveOperationInViewBody,
            visitor: ExpensiveOperationInViewBodyVisitor.self,
            severity: .warning,
            category: .performance,
            messageTemplate: "Expensive operation '{operation}' in view body may cause performance issues",
            suggestion: "Move expensive operations outside of view body or use lazy evaluation",
            description: "Detects expensive operations that should not be performed in view bodies"
        )
    }
}
