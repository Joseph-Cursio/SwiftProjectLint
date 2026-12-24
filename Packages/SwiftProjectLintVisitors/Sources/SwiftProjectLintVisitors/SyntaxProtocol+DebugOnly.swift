import SwiftSyntax

/// Whether code is compiled only when `DEBUG` is set, and so never ships.
///
/// Asked of a node by looking up from it, not tracked with a flag as a visitor walks. Five
/// visitors each kept their own flag, for the whole of an `#if` that had a `DEBUG` branch. That
/// let through whatever stood in the `#else`, which is the branch a release build compiles, and
/// most of the flags were cleared by the end of any nested `#if` (#359).
public extension SyntaxProtocol {

    /// Whether the node is in a branch of an `#if` that is compiled only when `DEBUG` is set.
    ///
    /// That is `#if DEBUG`, but not its `#else`, and the `#else` of `#if !DEBUG`. A branch nested
    /// in such a branch is one too, whatever its own condition.
    ///
    /// The answer is `false` when the condition doesn't settle it: `#if DEBUG || BETA` is compiled
    /// for a beta release. It is also `false` when only several conditions together settle it, as
    /// for the `#elseif os(iOS)` after `#if !DEBUG && os(iOS)`: each is judged on its own.
    var isInDebugOnlyCode: Bool {
        var current = Syntax(self)
        while let parent = current.parent {
            // The condition is in the clause, but isn't code that the clause holds.
            if let clause = parent.as(IfConfigClauseSyntax.self),
               clause.condition?.id != current.id,
               clause.isDebugOnly {
                return true
            }
            current = parent
        }
        return false
    }
}

private extension IfConfigClauseSyntax {

    /// Whether the clause is compiled only when `DEBUG` is set, by its own condition, or because
    /// an earlier clause takes every build where it isn't.
    var isDebugOnly: Bool {
        if let condition, condition.settlesDebug(whenItIs: true) { return true }
        guard let clauses = parent?.as(IfConfigClauseListSyntax.self) else { return false }
        return clauses
            .prefix { $0.id != id }
            .contains { $0.condition?.settlesDebug(whenItIs: false) == true }
    }
}

private extension ExprSyntax {

    /// Whether `DEBUG` must be set for this `#if` condition to have the value `outcome`.
    func settlesDebug(whenItIs outcome: Bool) -> Bool {
        if let flag = self.as(DeclReferenceExprSyntax.self) {
            return outcome && flag.baseName.text == "DEBUG"
        }
        if let negation = self.as(PrefixOperatorExprSyntax.self), negation.operator.text == "!" {
            return negation.expression.settlesDebug(whenItIs: !outcome)
        }
        if let tuple = self.as(TupleExprSyntax.self), let only = tuple.elements.first, tuple.elements.count == 1 {
            return only.expression.settlesDebug(whenItIs: outcome)
        }
        if let sequence = self.as(SequenceExprSyntax.self) {
            return Self.settlesDebug(sequence.elements.map(\.self)[...], whenItIs: outcome)
        }
        return false
    }

    /// The same for operands joined by `&&` and `||`. The parser leaves them as a flat list, in
    /// which `&&` binds tighter.
    static func settlesDebug(_ elements: ArraySlice<ExprSyntax>, whenItIs outcome: Bool) -> Bool {
        for (symbol, sharedOutcome) in [("||", false), ("&&", true)] {
            let operands = elements.split { $0.as(BinaryOperatorExprSyntax.self)?.operator.text == symbol }
            guard operands.count > 1 else { continue }
            // `a && b` is true only when both are, so one that settles it is enough. When it is
            // false either may be to blame, so both have to. `||` is the reverse.
            return outcome == sharedOutcome
                ? operands.contains { settlesDebug($0, whenItIs: outcome) }
                : operands.allSatisfy { settlesDebug($0, whenItIs: outcome) }
        }
        guard elements.count == 1, let only = elements.first else { return false }
        return only.settlesDebug(whenItIs: outcome)
    }
}
