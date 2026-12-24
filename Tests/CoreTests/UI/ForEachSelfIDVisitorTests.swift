import Core
import SwiftProjectLintModels
import SwiftProjectLintRegistry
import Testing

/// ForEach Self ID and ForEach With Self ID, which share `ForEachSelfIDVisitor`.
///
/// Run through the detector, as a lint run does. Calling a visitor directly is how the rules
/// came to report nothing on their own unnoticed: only `PerformanceVisitor`'s copy of the check
/// was tested (#363).
@Suite
struct ForEachSelfIDVisitorTests {

    private static let both: [RuleIdentifier] = [.forEachSelfID, .forEachWithSelfID]

    private func issues(_ source: String, rules: [RuleIdentifier]) -> [LintIssue] {
        PatternRegistryFactory.createConfiguredSystem().detector.detectPatterns(
            in: source, filePath: "ItemList.swift", ruleIdentifiers: rules
        )
    }

    private func rows(id: String, in collection: String = "items") -> String {
        "ForEach(\(collection), id: \(id)) { item in\n    Text(item.name)\n}"
    }

    // MARK: - Which rule reports

    @Test("each rule reports on its own", arguments: both)
    func alone(_ rule: RuleIdentifier) {
        let source = rows(id: "\\.self") + "\n" + rows(id: "\\.hashValue")
        let found = issues(source, rules: [rule])
        #expect(found.map(\.ruleName) == [rule, rule])
        #expect(found.map(\.lineNumber) == [1, 4])
        #expect(found.allSatisfy { $0.filePath == "ItemList.swift" && $0.severity == .warning })
    }

    /// The name matters: `disable:` comments and configuration files say ForEach Self ID.
    @Test("with both on, each place is reported once, as ForEach Self ID", arguments: [both, both.reversed()])
    func together(_ rules: [RuleIdentifier]) {
        #expect(issues(rows(id: "\\.self"), rules: rules).map(\.ruleName) == [.forEachSelfID])
    }

    @Test("a run of every rule reports each place once")
    func everyRule() {
        let found = issues(rows(id: "\\.self"), rules: Array(RuleIdentifier.selectableRules))
            .filter { Self.both.contains($0.ruleName) }
        #expect(found.map(\.ruleName) == [.forEachSelfID])
    }

    // MARK: - Which ids

    @Test("the whole element", arguments: [
        "\\.self", "\\Item.self", "\\Outer.Item.self", "\\[Item].self", "\\.self.self", "(\\.self)",
    ])
    func wholeElement(_ id: String) throws {
        let found = issues(rows(id: id), rules: [.forEachSelfID])
        #expect(try #require(found.first).message.contains("\\.self"))
        #expect(found.count == 1)
    }

    @Test("a hash, of the element or of a property", arguments: [
        "\\.hashValue", "\\Item.hashValue", "\\Outer.Item.hashValue", "(\\.hashValue)",
        "\\.name.hashValue", "\\.self.hashValue", "\\.hashValue.self",
    ])
    func hash(_ id: String) throws {
        let found = issues(rows(id: id), rules: [.forEachSelfID])
        #expect(try #require(found.first).message.contains("\\.hashValue"))
        #expect(found.count == 1)
    }

    /// Looking for the text `\.self` or `\.hashValue` would report some of these.
    @Test("any other property", arguments: [
        "\\.id", "\\Item.id", "\\Outer.Item.id", "(\\.id)", "\\.selfie", "\\.hashValueOfName",
        "\\.self.name", "\\.id.self",
        "\\.name?.self", "\\.[0]", "\\.hashValue.description",
    ])
    func property(_ id: String) {
        #expect(issues(rows(id: id), rules: [.forEachSelfID]).isEmpty)
    }

    // MARK: - Which collections

    @Test("a collection whose elements are their own ids", arguments: [
        "[1, 2, 3]", "Theme.allCases", "names.filter { $0.isEmpty == false }",
    ])
    func safeCollections(_ collection: String) {
        #expect(issues(rows(id: "\\.self", in: collection), rules: [.forEachSelfID]).isEmpty)
    }

    @Test("a ForEach inside a ForEach is reported too")
    func nested() {
        let source = """
        ForEach(rows, id: \\.self) { row in
            ForEach(row, id: \\.self) { item in
                Text(item)
            }
        }
        """
        #expect(issues(source, rules: [.forEachSelfID]).map(\.lineNumber) == [1, 2])
    }

    @Test("another call with an id is not")
    func otherCalls() {
        #expect(issues("List(items, id: \\.self) { Text($0) }", rules: Self.both).isEmpty)
    }
}
