import SwiftParser
import SwiftProjectLintConfig
import SwiftProjectLintModels
@testable import SwiftProjectLintRules
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

/// What `disable:next` takes for the next line of code: the one the next token is on, whatever kind of
/// comment comes before it.
@Suite
struct InlineSuppressionNextLineTests {

    private func issue(rule: RuleIdentifier, line: Int) -> LintIssue {
        LintIssue(
            severity: .warning,
            message: "test",
            filePath: "/test.swift",
            lineNumber: line,
            suggestion: nil,
            ruleName: rule
        )
    }

    /// Block comments were taken for code, so one between the directive and its
    /// declaration used the suppression up.
    @Test("disable:next reaches the code below a block comment", arguments: [
        (["/** Doc. */", "try! riskyCall()"], 3),
        (["/* Note. */", "try! riskyCall()"], 3),
        (["/**", " Doc.", "", " let old = 1", "*/", "try! riskyCall()"], 7),
        (["/* a /* b */", "c */", "try! riskyCall()"], 4),
        (["/* a */ /* b */ // c", "/// Doc.", "try! riskyCall()"], 4),
        (["/* a", "b */ try! riskyCall()"], 3),
        (["/* a */ try! riskyCall()"], 2),
        (["#if DEBUG", "try! riskyCall()", "#endif"], 2),
    ])
    func testDisableNextSkipsBlockComments(below: [String], target: Int) {
        let source = (["// swiftprojectlint:disable:next force-try"] + below + ["done()"]).joined(separator: "\n")
        let everyLine = 1...(below.count + 2)
        let result = InlineSuppressionFilter.filter(
            everyLine.map { issue(rule: .forceTry, line: $0) },
            fileContent: source
        )
        #expect(result.map(\.lineNumber) == everyLine.filter { $0 != target })
    }

    @Test("two directives above one declaration both reach it")
    func testStackedDisableNextDirectives() {
        let source = """
        // swiftprojectlint:disable:next force-try
        /** Doc. */
        // swiftprojectlint:disable:next magic-number
        /* Note. */
        try! riskyCall(42)
        """
        let issues = [issue(rule: .forceTry, line: 5), issue(rule: .magicNumber, line: 5)]
        let result = InlineSuppressionFilter.filter(issues, fileContent: source)
        #expect(result.isEmpty)
    }

    /// Swift accepts a non-breaking space with a warning, and the parser files it under text it can't
    /// read. It is a space here, both before the directive and on the lines below it.
    @Test("non-breaking spaces are blank", arguments: [
        "\u{A0}// swiftprojectlint:disable:next force-try\n\ntry! riskyCall()\n",
        "// swiftprojectlint:disable:next force-try\n\u{A0}\u{A0}\ntry! riskyCall()\n",
        "// swiftprojectlint:disable:next force-try\n\u{A0}/// Doc.\ntry! riskyCall()\n",
        "// swiftprojectlint:disable:next force-try\n/* Doc. */\u{A0}\ntry! riskyCall()\n",
    ])
    func testNonBreakingSpacesAreBlank(source: String) {
        let issues = [1, 2, 3].map { issue(rule: .forceTry, line: $0) }
        let result = InlineSuppressionFilter.filter(issues, fileContent: source)
        #expect(result.map(\.lineNumber) == [1, 2])
    }

    /// A rule that reports a comment does so on the line of the token below it, which for the last
    /// comment of a file is the end of the file.
    @Test("disable:next covers a comment that ends the file", arguments: [
        "let value = 1\n// swiftprojectlint:disable:next todo-comment\n// TODO: later",
        "let value = 1\n// swiftprojectlint:disable:next todo-comment\n// TODO: later\n",
        "let value = 1\n// swiftprojectlint:disable:next todo-comment\n/* TODO: later */\n\n",
    ])
    func testDisableNextCoversTheLastComment(source: String) {
        let visitor = TodoCommentVisitor(pattern: TodoComment().pattern)
        let tree = Parser.parse(source: source)
        visitor.setSourceLocationConverter(SourceLocationConverter(fileName: "test.swift", tree: tree))
        visitor.walk(tree)
        #expect(visitor.detectedIssues.count == 1)
        let result = InlineSuppressionFilter.filter(visitor.detectedIssues, fileContent: source, tree: tree)
        #expect(result.isEmpty)
    }
}
