import PropertyBased
import SwiftParser
import SwiftProjectLintModels
import SwiftSyntax
import Testing

@Suite
struct SourceLinesTests {

    @Test("every line ending gives the same lines", arguments: ["\n", "\r\n", "\r"])
    func lineEndings(ending: String) {
        let text = ["let first = 1", "", "    ", "let last = 2"].joined(separator: ending)
        #expect(text.sourceLines == ["let first = 1", "", "    ", "let last = 2"])
    }

    @Test("a final line ending starts one more, empty line", arguments: ["\n", "\r\n"])
    func trailingLineEnding(ending: String) {
        #expect("let value = 1\(ending)".sourceLines == ["let value = 1", ""])
    }

    @Test("empty text is one empty line")
    func emptyText() {
        #expect("".sourceLines == [""])
    }

    @Test("other line breaks end no line", arguments: ["\u{2028}", "\u{2029}", "\u{85}", "\u{0C}", "\u{0B}"])
    func otherLineBreaks(separator: String) {
        #expect("one\(separator)two\nthree".sourceLines.count == 2)
    }

    private static let sourceGen = Gen<String?>
        .element(of: [
            "let value = 1", "// note", "/*", "*/", "\"", "\"\"\"", " ",
            "\n", "\r\n", "\r", "\u{2028}", "\u{0C}",
        ])
        .map { $0 ?? "\n" }
        .array(of: 0...12)
        .map { $0.joined() }

    /// Findings carry SwiftSyntax's line numbers, so a line counted here has to be the same line.
    @Test("agrees with SwiftSyntax on how many lines any text has")
    func agreesWithSwiftSyntax() async {
        await propertyCheck(count: 300, input: Self.sourceGen) { source in
            let tree = Parser.parse(source: source)
            let converter = SourceLocationConverter(fileName: "Any.swift", tree: tree)
            #expect(source.sourceLines.count == converter.location(for: tree.endPosition).line)
        }
    }
}
