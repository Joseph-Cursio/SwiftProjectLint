import Foundation
import SwiftProjectLintModels
import SwiftProjectLintVisitors
import SwiftSyntax

/// Shared base for visitors that flag lint-suppression comments.
///
/// Walks line- and block-comment trivia looking for any of the subclass-supplied
/// ``directives``. Each space-separated rule name following a matched directive
/// produces a separate issue. Subclasses configure the directive set, tool name,
/// suggestion text, and rule identifier; the traversal and parsing live here.
class SuppressionVisitorBase: BasePatternVisitor {

    /// Suppression directives to match, **most-specific first**.
    ///
    /// Order matters: a bare `…:disable` is a prefix of `…:disable:next`, so the
    /// qualified forms must precede it or `disable:next foo` would be parsed as a
    /// bare disable of the rules `:next` and `foo`.
    var directives: [String] { [] }

    /// The directives to match in a comment that follows code on its line too, most-specific first.
    ///
    /// Such a comment is trailing trivia, which is read for these alone. Empty by default.
    var directivesAfterCode: [String] { [] }

    /// Human-readable tool name used in the issue message (e.g. `"SwiftLint"`).
    var toolName: String { "" }

    /// Suggestion text attached to each issue.
    var suggestion: String { "" }

    /// Rule identifier reported for each issue. Subclasses must override.
    var ruleIdentifier: RuleIdentifier {
        fatalError("Subclasses must override ruleIdentifier")
    }

    required init(pattern: SyntaxPattern, viewMode: SyntaxTreeViewMode = .sourceAccurate) {
        super.init(pattern: pattern, viewMode: viewMode)
    }

    override func visit(_ node: TokenSyntax) -> SyntaxVisitorContinueKind {
        for piece in node.leadingTrivia {
            switch piece {
            case .lineComment(let text), .blockComment(let text):
                checkForSuppression(text, directives: directives, node: node, line: getLineNumber(for: Syntax(node)))

            default:
                break
            }
        }
        checkAfterCode(node)
        return .visitChildren
    }

    /// Checks the comments that follow `token` on its line.
    ///
    /// Each is reported on the line it is on, which a block comment before it can set apart from the
    /// token's. Only the spelling that takes effect counts: `//`, one space, the directive.
    private func checkAfterCode(_ token: TokenSyntax) {
        guard directivesAfterCode.isEmpty == false else { return }
        var position = token.endPositionBeforeTrailingTrivia
        for piece in token.trailingTrivia {
            if case .lineComment(let text) = piece,
               directivesAfterCode.contains(where: { text.hasPrefix("// " + $0) }) {
                let line = sourceLocationConverter?.location(for: position).line ?? 1
                checkForSuppression(text, directives: directivesAfterCode, node: token, line: line)
            }
            position += piece.sourceLength
        }
    }

    private func checkForSuppression(_ text: String, directives: [String], node: TokenSyntax, line: Int) {
        // Strip comment delimiters so block comments (/* ... */) work cleanly
        var cleaned = text.trimmingCharacters(in: .whitespaces)
        if cleaned.hasPrefix("//") {
            cleaned = String(cleaned.dropFirst(2))
        } else if cleaned.hasPrefix("/*") {
            cleaned = String(cleaned.dropFirst(2))
            if cleaned.hasSuffix("*/") {
                cleaned = String(cleaned.dropLast(2))
            }
        }
        cleaned = cleaned.trimmingCharacters(in: .whitespaces)

        // Check most-specific directives first — "disable" alone would also match
        // the qualified forms.
        //
        // The directive must START the comment, which is the same line `InlineSuppressionParser`
        // draws: it requires a comment to start with `// swiftprojectlint:` before it will suppress anything.
        // This used to be a `range(of:)` search, so a comment that merely *mentioned* a directive
        // in prose was inventoried as one — and prose about suppression directives is written by
        // exactly the people who go looking for this rule's output. Every following word became a
        // "suppressed rule": one sentence produced four entries, none of which suppressed anything.
        for directive in directives {
            guard cleaned.hasPrefix(directive) else { continue }
            let remainder = cleaned.dropFirst(directive.count)
                .trimmingCharacters(in: .whitespaces)
            guard remainder.isEmpty == false else { continue }

            // Each space-separated token is a suppressed rule name
            let rules = remainder.split(separator: " ").map(String.init)
            for rule in rules {
                addIssue(
                    severity: .warning,
                    message: "\(toolName) suppression: \(directive) \(rule)",
                    filePath: getFilePath(for: Syntax(node)),
                    lineNumber: line,
                    suggestion: suggestion,
                    ruleName: ruleIdentifier
                )
            }
            return
        }
    }
}
