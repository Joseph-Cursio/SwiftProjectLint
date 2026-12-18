import SwiftProjectLintConfig
import SwiftProjectLintModels
import Testing

/// Suppression comments in files that don't end every line with `\n`. Splitting on `\n` alone kept
/// a `\r` on every line of a CRLF file: on the end of a directive it became part of the rule's name,
/// and on a blank line it made that line look like code. It also missed a `\r` with no `\n`, where
/// SwiftSyntax starts a new line, so every directive below one acted a line too high.
@Suite
struct InlineSuppressionLineEndingTests {

    private func forceTry(line: Int) -> LintIssue {
        LintIssue(
            severity: .warning,
            message: "test",
            filePath: "/test.swift",
            lineNumber: line,
            suggestion: nil,
            ruleName: .forceTry
        )
    }

    @Test("a directive reads the same in a file with CRLF line endings", arguments: [
        "// swiftprojectlint:disable force-try\nlet value = 1\n",
        "// swiftprojectlint:disable\nlet value = 1\n",
        "let value = 1\n    // swiftprojectlint:disable:next force-try fat-view\nlet other = 2",
        "// swiftprojectlint:disable:next\nlet value = 1\n",
        "// swiftprojectlint:disable:this force-try\n",
        "let value = 1\n// swiftprojectlint:enable force-try\n",
    ])
    func parsesTheSame(source: String) throws {
        let expected = try #require(InlineSuppressionParser.parse(fileContent: source).first)
        let directives = InlineSuppressionParser.parse(fileContent: source.replacing("\n", with: "\r\n"))
        let directive = try #require(directives.first)
        #expect(directives.count == 1)
        #expect(directive.kind == expected.kind)
        #expect(directive.rules == expected.rules)
        #expect(directive.unrecognizedNames.isEmpty)
        #expect(directive.line == expected.line)
    }

    @Test("a directive suppresses the same line in a file with CRLF line endings", arguments: [
        ("// swiftprojectlint:disable:next force-try\r\ntry! riskyCall()\r\n", 2),
        ("// swiftprojectlint:disable:next\r\ntry! riskyCall()\r\n", 2),
        ("// swiftprojectlint:disable:next force-try\r\n\r\n    \r\ntry! riskyCall()\r\n", 4),
        ("// swiftprojectlint:disable:this force-try\r\n", 1),
        ("// swiftprojectlint:disable force-try\r\nlet value = 1\r\ntry! riskyCall()\r\n", 3),
    ])
    func suppressesTheSameLine(source: String, suppressedLine: Int) {
        let issues = [forceTry(line: suppressedLine), forceTry(line: 99)]
        let result = InlineSuppressionFilter.filter(issues, fileContent: source)
        #expect(result.map(\.lineNumber) == [99])
    }

    @Test("an enable directive closes the region in a file with CRLF line endings")
    func enableClosesTheRegion() {
        let source = "// swiftprojectlint:disable force-try\r\ntry! first()\r\n"
            + "// swiftprojectlint:enable force-try\r\ntry! second()\r\n"
        let issues = [forceTry(line: 2), forceTry(line: 4)]
        let result = InlineSuppressionFilter.filter(issues, fileContent: source)
        #expect(result.map(\.lineNumber) == [4])
    }

    @Test("a directive keeps its line below a carriage return with no line feed", arguments: [
        ("// one\r// two\n// swiftprojectlint:disable:next force-try\ntry! riskyCall()\n", 4),
        ("// one\r\r\n// swiftprojectlint:disable:next force-try\r\r\ntry! riskyCall()\r\r\n", 5),
        ("// one\r// swiftprojectlint:disable:next force-try\rtry! riskyCall()\r", 3),
    ])
    func loneCarriageReturn(source: String, suppressedLine: Int) {
        let issues = [forceTry(line: suppressedLine - 1), forceTry(line: suppressedLine), forceTry(line: 99)]
        let result = InlineSuppressionFilter.filter(issues, fileContent: source)
        #expect(result.map(\.lineNumber) == [suppressedLine - 1, 99])
    }
}
