import Foundation
import SwiftProjectLintModels
import SwiftSyntax

/// Filters lint issues according to inline suppression comments in the source file.
///
/// Works per-file: callers supply issues *for a single file* plus that file's source
/// text. Per-file rules go through `analyzeFile`; cross-file rules are grouped by
/// their primary file (first `LintIssue.locations` entry) and filtered via
/// `ProjectLinter.applyInlineSuppression(to:files:trees:)`.
///
/// Multi-location issues (a single diagnostic pointing at several files — rare for
/// idempotency rules, more common for duplicate-state rules) are filtered against
/// the primary file only. If you want suppression to respect every location, place a
/// `swiftprojectlint:disable`-shaped comment at the primary file's site.
public enum InlineSuppressionFilter {

    /// Returns `issues` with any suppressed violations removed.
    ///
    /// - Parameters:
    ///   - issues:      Issues detected for a single file.
    ///   - fileContent: The raw source text of that file.
    ///   - tree:        That file's syntax tree, if there is one, which saves parsing it again.
    public static func filter(
        _ issues: [LintIssue],
        fileContent: String,
        tree: SourceFileSyntax? = nil
    ) -> [LintIssue] {
        guard !issues.isEmpty else { return issues }

        let directives = InlineSuppressionParser.parse(fileContent: fileContent, tree: tree)
        guard !directives.isEmpty else { return issues }

        let ranges = buildSuppressedRanges(from: directives, lineCount: fileContent.sourceLines.count)

        return issues.filter { !isSuppressed(line: $0.lineNumber, rule: $0.ruleName, in: ranges) }
    }

    // MARK: - Private

    /// Maps a rule (nil = all rules) to the closed line ranges where it is suppressed.
    typealias SuppressedRanges = [RuleIdentifier?: [(start: Int, end: Int)]]

    private static func buildSuppressedRanges(
        from directives: [SuppressionDirective],
        lineCount: Int
    ) -> SuppressedRanges {
        var ranges: SuppressedRanges = [:]
        // Open disable regions: key → start line. nil key means "all rules".
        var openDisables: [RuleIdentifier?: Int] = [:]

        for directive in directives.sorted(by: { $0.line < $1.line }) {
            // A directive that named nothing targets all rules, represented by a nil
            // dictionary key. One whose every name failed to resolve targets nothing
            // and yields no keys, so it suppresses nothing — `SuppressionAudit` is
            // what tells the user their comment is inert.
            let keys: [RuleIdentifier?] = directive.targetsAllRules
                ? [nil]
                : directive.rules.map { Optional($0) }
            applyDirective(
                directive,
                keys: keys,
                ranges: &ranges,
                openDisables: &openDisables
            )
        }

        // Close any regions still open at end of file
        for (key, start) in openDisables {
            appendRange(to: &ranges, key: key, start: start, end: lineCount)
        }

        return ranges
    }

    private static func applyDirective(
        _ directive: SuppressionDirective,
        keys: [RuleIdentifier?],
        ranges: inout SuppressedRanges,
        openDisables: inout [RuleIdentifier?: Int]
    ) {
        switch directive.kind {
        case .disable:
            for key in keys where openDisables[key] == nil {
                openDisables[key] = directive.line
            }

        case .enable:
            closeDisableRegions(keys: keys, endLine: directive.line - 1, ranges: &ranges, openDisables: &openDisables)

        case .disableNext:
            // The line of the next code, not `line + 1`: that missed any documented declaration, whose
            // doc comment took the suppression. Swapping the two comments is no way out, because
            // SwiftLint's `orphaned_doc_comment` wants a doc comment to touch its declaration.
            appendSingleLineRange(keys: keys, line: directive.nextCodeLine, ranges: &ranges)

        case .disableThis:
            appendSingleLineRange(keys: keys, line: directive.line, ranges: &ranges)
        }
    }

    private static func closeDisableRegions(
        keys: [RuleIdentifier?],
        endLine: Int,
        ranges: inout SuppressedRanges,
        openDisables: inout [RuleIdentifier?: Int]
    ) {
        for key in keys {
            if let start = openDisables.removeValue(forKey: key) {
                appendRange(to: &ranges, key: key, start: start, end: endLine)
            }
        }
    }

    private static func appendSingleLineRange(
        keys: [RuleIdentifier?],
        line: Int,
        ranges: inout SuppressedRanges
    ) {
        for key in keys {
            appendRange(to: &ranges, key: key, start: line, end: line)
        }
    }

    private static func appendRange(
        to ranges: inout SuppressedRanges,
        key: RuleIdentifier?,
        start: Int,
        end: Int
    ) {
        guard start <= end else { return }
        ranges[key, default: []].append((start: start, end: end))
    }

    static func isSuppressed(
        line: Int,
        rule: RuleIdentifier,
        in ranges: SuppressedRanges
    ) -> Bool {
        if let allRanges = ranges[nil],
           allRanges.contains(where: { line >= $0.start && line <= $0.end }) {
            return true
        }
        if let ruleRanges = ranges[rule],
           ruleRanges.contains(where: { line >= $0.start && line <= $0.end }) {
            return true
        }
        return false
    }
}
