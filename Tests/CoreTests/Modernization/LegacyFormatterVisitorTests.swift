import Foundation
import SwiftParser
import SwiftProjectLintModels
@testable import SwiftProjectLintRules
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

@Suite
struct LegacyFormatterVisitorTests {

    // MARK: - Helper

    private func analyzeSource(
        _ source: String,
        filePath: String = "TestFile.swift"
    ) -> [LintIssue] {
        let visitor = LegacyFormatterVisitor(patternCategory: .modernization)
        let syntax = Parser.parse(source: source)
        let converter = SourceLocationConverter(fileName: filePath, tree: syntax)
        visitor.setSourceLocationConverter(converter)
        visitor.setFilePath(filePath)
        visitor.walk(syntax)
        return visitor.detectedIssues
    }

    private func filteredIssues(_ source: String) -> [LintIssue] {
        analyzeSource(source).filter { $0.ruleName == .legacyFormatter }
    }

    // MARK: - Positive: flags formatter instantiation

    @Test func testFlagsDateFormatter() throws {
        let source = """
        let fmt = DateFormatter()
        fmt.dateStyle = .medium
        """
        let issues = filteredIssues(source)
        let issue = try #require(issues.first)
        #expect(issues.count == 1)
        #expect(issue.severity == .info)
        #expect(issue.message.contains("DateFormatter"))
    }

    @Test func testFlagsNumberFormatter() {
        let source = """
        func format(_ val: Double) -> String {
            let fmt = NumberFormatter()
            fmt.numberStyle = .decimal
            return fmt.string(from: NSNumber(value: val)) ?? ""
        }
        """
        let issues = filteredIssues(source)
        #expect(issues.count == 1)
        #expect(issues.first?.message.contains("NumberFormatter") == true)
    }

    @Test func testFlagsMeasurementFormatter() {
        let source = """
        class Exporter {
            func export() -> String {
                let fmt = MeasurementFormatter()
                return fmt.string(from: Measurement(value: 1, unit: UnitLength.meters))
            }
        }
        """
        let issues = filteredIssues(source)
        #expect(issues.count == 1)
        #expect(issues.first?.message.contains("MeasurementFormatter") == true)
    }

    @Test func testFlagsMultipleFormatters() {
        let source = """
        let dateFmt = DateFormatter()
        let numFmt = NumberFormatter()
        """
        let issues = filteredIssues(source)
        #expect(issues.count == 2)
    }

    // MARK: - Negative: should NOT flag

    @Test func testSkipsViewBody() {
        let source = """
        struct MyView: View {
            var body: some View {
                Text(DateFormatter().string(from: Date()))
            }
        }
        """
        let issues = filteredIssues(source)
        #expect(issues.isEmpty)
    }

    @Test func testNoIssueForModernFormatStyle() {
        let source = """
        let formatted = Date().formatted(.dateTime.month().day())
        """
        let issues = filteredIssues(source)
        #expect(issues.isEmpty)
    }

    @Test("a formatter created once for a static property isn't reported", arguments: [
        "static let medium = DateFormatter()",
        "static var medium: DateFormatter = DateFormatter()",
        "private nonisolated(unsafe) static let medium = DateFormatter()",
        "static let medium: DateFormatter = { let fmt = DateFormatter(); fmt.dateStyle = .medium; return fmt }()",
        "static let medium: DateFormatter = { if isShort { return DateFormatter() }; return other }()",
        "static let stamp: String = { let fmt = DateFormatter(); return fmt.string(from: .now) }()",
        "static let medium = configured(DateFormatter())",
        "static let all = [NumberFormatter(), NumberFormatter()]",
    ])
    func staticProperty(_ member: String) {
        #expect(filteredIssues("struct Formats { \(member) }").isEmpty)
    }

    @Test("a formatter that a static member creates each time is reported", arguments: [
        "static var medium: DateFormatter { DateFormatter() }",
        "static var medium: DateFormatter { get { DateFormatter() } }",
        "static var style = Style.medium { didSet { apply(DateFormatter()) } }",
        "static func medium() -> DateFormatter { DateFormatter() }",
        "static let make: () -> DateFormatter = { DateFormatter() }",
        "static let make = Factory { DateFormatter() }",
        "static let make = { () -> DateFormatter in let fmt = { DateFormatter() }(); return fmt }",
        "let medium = DateFormatter()",
        "lazy var medium = { DateFormatter() }()",
        "init() { formatter = DateFormatter() }",
    ])
    func createdEachTime(_ member: String) {
        #expect(filteredIssues("struct Formats { \(member) }").count == 1)
    }

    @Test func testNoIssueForUnrelatedTypes() {
        let source = """
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        """
        let issues = filteredIssues(source)
        #expect(issues.isEmpty)
    }

    @Test func testFlagsFormatterOutsideViewBodyInViewStruct() {
        let source = """
        struct MyView: View {
            func helperFormat() -> String {
                let fmt = DateFormatter()
                return fmt.string(from: Date())
            }
            var body: some View {
                Text("Hello")
            }
        }
        """
        let issues = filteredIssues(source)
        #expect(issues.count == 1)
    }
}
