import Foundation
import SwiftParser
@testable import SwiftProjectLintEngine
import SwiftProjectLintModels
@testable import SwiftProjectLintRules
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

/// A finding that depends on how many lines something has must not depend on how those lines end.
///
/// `"\r\n"` is one `Character`, unequal to `"\n"`, and two members of `CharacterSet.newlines`. So
/// in a CRLF file `split(separator: "\n")` finds one line, and `components(separatedBy: .newlines)`
/// finds nearly twice as many. Both had happened.
@Suite
struct LineEndingIndependenceTests {

    private static func rows(_ count: Int) -> String {
        (0..<count).map { "            Text(\"Row \($0)\")" }.joined(separator: "\n")
    }

    /// The findings `visitor` makes on `source` as written, then with CRLF line endings.
    private func findings(
        of rule: RuleIdentifier,
        in source: String,
        by makeVisitor: () -> BasePatternVisitor
    ) -> (lineFeed: [String], carriageReturn: [String]) {
        let results = [source, source.replacing("\n", with: "\r\n")].map { text in
            let tree = Parser.parse(source: text)
            let visitor = makeVisitor()
            visitor.setFilePath("Listing.swift")
            visitor.setSourceLocationConverter(SourceLocationConverter(fileName: "Listing.swift", tree: tree))
            visitor.walk(tree)
            return visitor.detectedIssues.filter { $0.ruleName == rule }.map { "\($0.lineNumber): \($0.message)" }
        }
        return (results[0], results[1])
    }

    @Test("Large View Helper counts the same lines", arguments: [(35, 0), (60, 1)])
    func largeViewHelper(rowCount: Int, expected: Int) {
        let found = findings(of: .largeViewHelper, in: """
            struct Listing: View {
                var body: some View { details }

                private var details: some View {
                    VStack {
            \(Self.rows(rowCount))
                    }
                }
            }
            """) { PerformanceVisitor(patternCategory: .performance) }
        #expect(found.lineFeed.count == expected)
        #expect(found.carriageReturn == found.lineFeed)
    }

    @Test("ViewBuilder Complexity counts the same lines", arguments: [(20, 0), (40, 1)])
    func viewBuilderComplexity(rowCount: Int, expected: Int) {
        let found = findings(of: .viewBuilderComplexity, in: """
            struct Listing: View {
                @ViewBuilder
                func rows() -> some View {
                    VStack {
            \(Self.rows(rowCount))
                    }
                }
            }
            """) { ViewBuilderComplexityVisitor(pattern: ViewBuilderComplexity().pattern) }
        #expect(found.lineFeed.count == expected)
        #expect(found.carriageReturn == found.lineFeed)
    }

    @Test("Missing Preview sees the same body, trivial or not", arguments: [(0, 0), (10, 1)])
    func missingPreview(rowCount: Int, expected: Int) {
        let stack = "{\n        VStack {\n\(Self.rows(rowCount))\n        }\n    }"
        // Three lines and a blank one: just short of the four that stop a body being trivial.
        let trivial = "{\n\n        Text(\"Empty\")\n    }"
        let body = rowCount == 0 ? trivial : stack
        let found = findings(of: .missingPreview, in: """
            struct Listing: View {
                var body: some View \(body)
            }
            """) { UIVisitor(patternCategory: .uiPatterns) }
        #expect(found.lineFeed.count == expected)
        #expect(found.carriageReturn == found.lineFeed)
    }

    @Test("a generated-file marker counts on the first five lines and not the sixth", arguments: 1...6)
    func generatedFileHeader(markerLine: Int) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LineEndings-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let header = (1...6).map { $0 == markerLine ? "// DO NOT EDIT" : "//" }
        for ending in ["\n", "\r\n"] {
            let file = directory.appendingPathComponent("Client.swift")
            try Data((header.joined(separator: ending) + ending).utf8).write(to: file)
            #expect(ProjectLinter.isGeneratedFile(at: file.path) == (markerLine <= 5))
        }
    }
}
