import SwiftParser
import SwiftProjectLintModels
@testable import SwiftProjectLintRules
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

@Suite
struct SwiftProjectLintSuppressionVisitorTests {

    private func makeVisitor() -> SwiftProjectLintSuppressionVisitor {
        let pattern = SwiftProjectLintSuppression().pattern
        return SwiftProjectLintSuppressionVisitor(pattern: pattern)
    }

    private func runVisitor(_ visitor: SwiftProjectLintSuppressionVisitor, source: String) {
        let sourceFile = Parser.parse(source: source)
        visitor.walk(sourceFile)
    }

    // MARK: - Detailed Property Validation

    @Test
    func detectsBlockDisableWithFullProperties() throws {
        let source = """
        // swiftprojectlint:disable force-try
        let val = try! something()
        """

        let visitor = makeVisitor()
        runVisitor(visitor, source: source)

        #expect(visitor.detectedIssues.count == 1)

        let issue = try #require(visitor.detectedIssues.first)
        #expect(issue.ruleName == .swiftprojectlintSuppression)
        #expect(issue.severity == .warning)
        #expect(issue.message.contains("swiftprojectlint:disable"))
        #expect(issue.message.contains("force-try"))
    }

    // MARK: - Parameterized Positive Cases

    @Test("Detects suppression comment", arguments: [
        ("// swiftprojectlint:disable force-try\nlet val = 1",
         "swiftprojectlint:disable", "force-try"),
        ("// swiftprojectlint:disable:next line-length\nlet val = 1",
         "swiftprojectlint:disable:next", "line-length"),
        ("// swiftprojectlint:disable:this could-be-private\nlet val = 1",
         "swiftprojectlint:disable:this", "could-be-private"),
        ("/* swiftprojectlint:disable magic-number */\nlet val = 1",
         "swiftprojectlint:disable", "magic-number"),
    ])
    func detectsSuppressionComment(
        source: String, directive: String, rule: String
    ) throws {
        let visitor = makeVisitor()
        runVisitor(visitor, source: source)
        #expect(visitor.detectedIssues.count == 1)
        let issue = try #require(visitor.detectedIssues.first)
        #expect(issue.ruleName == .swiftprojectlintSuppression)
        #expect(issue.message.contains(directive))
        #expect(issue.message.contains(rule))
    }

    // MARK: - After code

    @Test("disable:this after code is reported on its own line", arguments: [
        ("let one = 1\nlet two = 42 // swiftprojectlint:disable:this magic-number\n\n\nlet three = 3", 2),
        ("let text = \"\"\"\n    one\n    \"\"\" // swiftprojectlint:disable:this magic-number", 3),
        ("func run() {\n} // swiftprojectlint:disable:this magic-number", 2),
        ("let two = 42 /* a\n b */ // swiftprojectlint:disable:this magic-number\nlet three = 3", 2),
    ])
    func detectsDisableThisAfterCode(source: String, line: Int) throws {
        let visitor = makeVisitor()
        let tree = Parser.parse(source: source)
        visitor.setSourceLocationConverter(SourceLocationConverter(fileName: "File.swift", tree: tree))
        visitor.walk(tree)
        let issue = try #require(visitor.detectedIssues.first)
        #expect(visitor.detectedIssues.count == 1)
        #expect(issue.message.contains("swiftprojectlint:disable:this magic-number"))
        #expect(issue.lineNumber == line)
    }

    @Test("the directives that do nothing after code aren't reported there", arguments: [
        "let two = 42 // swiftprojectlint:disable magic-number",
        "let two = 42 // swiftprojectlint:disable:next magic-number",
        "let two = 42 // see swiftprojectlint:disable:this magic-number",
        "let two = 42 /* swiftprojectlint:disable:this magic-number */",
        "let two = 42 //swiftprojectlint:disable:this magic-number",
        "let two = 42 //  swiftprojectlint:disable:this magic-number",
    ])
    func ignoresDirectivesWithoutEffect(source: String) {
        let visitor = makeVisitor()
        runVisitor(visitor, source: source + "\nlet three = 3")
        #expect(visitor.detectedIssues.isEmpty)
    }

    // MARK: - Multiple Rules on One Line

    @Test
    func detectsMultipleRulesOnOneLine() {
        let source = """
        // swiftprojectlint:disable force-try force-unwrap magic-number
        let val = 1
        """

        let visitor = makeVisitor()
        runVisitor(visitor, source: source)

        #expect(visitor.detectedIssues.count == 3)
        let messages = visitor.detectedIssues.map(\.message)
        #expect(messages.contains { $0.contains("force-try") })
        #expect(messages.contains { $0.contains("force-unwrap") })
        #expect(messages.contains { $0.contains("magic-number") })
    }

    // MARK: - Parameterized Negative Cases

    @Test("No issue for non-suppression comment", arguments: [
        "// This is a normal comment\nlet value = 42",
        "// swiftlint:disable force_cast\nlet val = 1",
        "let disable = \"swiftprojectlint:disable\"\nlet val = 1",
        "// swiftprojectlint:enable force-try\nlet val = 1",
        // Prose that mentions a directive is not a directive. `InlineSuppressionParser`
        // requires the comment to start with one before it will suppress anything, so
        // inventorying these was reporting suppressions that suppress nothing — and every
        // word after the token counted as a separate "suppressed rule".
        "// A note about swiftprojectlint:disable:next force-try written in prose.\nlet val = 1",
        "// See swiftprojectlint:disable force-try for the reasoning.\nlet val = 1",
    ])
    func noIssueForNonSuppressionComment(source: String) {
        let visitor = makeVisitor()
        runVisitor(visitor, source: source)
        #expect(visitor.detectedIssues.isEmpty)
    }
}
