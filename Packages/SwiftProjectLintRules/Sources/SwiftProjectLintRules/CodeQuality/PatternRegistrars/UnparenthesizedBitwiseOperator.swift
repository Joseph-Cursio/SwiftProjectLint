import SwiftProjectLintModels
import SwiftProjectLintRegistry
import SwiftProjectLintVisitors

/// A registrar for the unparenthesized-bitwise-operator pattern: `1 << n - 1` or `x + 7 & ~7`,
/// which Swift groups one way and C, Java and Python another.
struct UnparenthesizedBitwiseOperator: PatternRegistrarProtocol {

    var pattern: SyntaxPattern {
        SyntaxPattern(
            name: .unparenthesizedBitwiseOperator,
            visitor: UnparenthesizedBitwiseOperatorVisitor.self,
            severity: .info,
            category: .codeQuality,
            messageTemplate: "A bitwise operator relies on Swift's operator precedence",
            suggestion: "Parenthesize the group that is meant to come first.",
            description: "Detects a bitwise operator (`<<`, `>>`, `&`, `|`, `^`, `&<<`, `&>>`) mixed "
                + "with arithmetic or another bitwise operator, without parentheses, where Swift and "
                + "the C family group the expression differently. Swift ranks shifts above `*`, `&` "
                + "with `*`, and `|` and `^` with `+`; C, Java, JavaScript and Python rank them all "
                + "below arithmetic."
        )
    }
}
