import SwiftSyntax

/// Which closures run in a retry context of their own, so that what they do isn't counted for
/// the function around them.
///
/// These are the closures given to structured concurrency's task functions and to SwiftUI's
/// `.task { }`, which runs again when the view's identity changes. See
/// `IdempotencyViolationVisitor` for the full rationale.
///
/// The idempotency rules and `ContextSymbolTable`'s once-reach inference both ask here, so that
/// direct calls and inferred reach stop at the same places. SwiftEffectInference has its own
/// check, which isn't public at the revision pinned here. Once the pin has a public one, use
/// that and delete this.
public enum EscapingClosurePolicy {

    /// Whether `closure` runs in a retry context of its own: whether the *nearest* call around it
    /// is a boundary. A closure deep inside a call that isn't one belongs to the function.
    public static func isEscaping(_ closure: ClosureExprSyntax) -> Bool {
        var node = Syntax(closure).parent
        while let current = node {
            if let call = current.as(FunctionCallExprSyntax.self) {
                return isBoundary(call)
            }
            node = current.parent
        }
        return false
    }

    /// Whether `call` runs its closures in a retry context of their own: `Task { }`, or one of
    /// its other spellings, such as `Task.init { }` and `Task<Void, Never> { }`, a task group,
    /// or `.task { }`. One that takes its type from the context, such as `.init { }`, isn't seen.
    public static func isBoundary(_ call: FunctionCallExprSyntax) -> Bool {
        guard let name = baseName(of: call.calledExpression) else { return false }
        if calleeNames.contains(name) { return true }
        guard taskMemberNames.contains(name),
              let base = withoutGenericArguments(call.calledExpression)
                .as(MemberAccessExprSyntax.self)?.base else { return false }
        return baseName(of: base) == "Task"
    }

    /// The last name in `foo` or `x.foo`, without generic arguments.
    private static func baseName(of expression: ExprSyntax) -> String? {
        let callee = withoutGenericArguments(expression)
        if let reference = callee.as(DeclReferenceExprSyntax.self) {
            return reference.baseName.text
        }
        return callee.as(MemberAccessExprSyntax.self)?.declName.baseName.text
    }

    private static func withoutGenericArguments(_ expression: ExprSyntax) -> ExprSyntax {
        expression.as(GenericSpecializationExprSyntax.self)?.expression ?? expression
    }

    private static let calleeNames: Set<String> = [
        "Task",
        "detached",
        "withTaskGroup",
        "withThrowingTaskGroup",
        "withDiscardingTaskGroup",
        "withThrowingDiscardingTaskGroup",
        "task",
    ]

    /// Members of `Task` that start one. Any type can have members with these names, so they
    /// count only with `Task` in front.
    private static let taskMemberNames: Set<String> = ["init", "immediate", "immediateDetached"]
}
