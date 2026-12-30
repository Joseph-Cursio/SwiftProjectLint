import Gherkin
import SwiftProjectLintModels

/// The steps the features in Specs/Features use, exactly those Specs/STEPS.md lists. A new phrase goes in both.
enum LintSteps {
    static func registry() throws -> StepRegistry<LintWorld> {
        var registry = StepRegistry<LintWorld>()
        try defineProjectSteps(in: &registry)
        try defineOneRuleSteps(in: &registry)
        try defineLayerSteps(in: &registry)
        try defineSuppressionSteps(in: &registry)
        try defineRuleSelectionSteps(in: &registry)
        try defineToolSteps(in: &registry)
        try defineReportSteps(in: &registry)
        return registry
    }

    /// The rule whose display name is `name`, as a configuration file and a report write it.
    static func rule(named name: String) throws -> RuleIdentifier {
        guard let rule = RuleIdentifier.selectableRules.first(where: { $0.rawValue == name }) else {
            throw StepFailure("No rule is called \"\(name)\". Rules go by their display names, such as Force Try.")
        }
        return rule
    }

    /// The table's rows under its header, which must be `header`.
    static func rows(of table: DataTable, header: [String]) throws -> [[String]] {
        try expect(
            table.header == header,
            "The table's columns are \(header.joined(separator: " and ")), named in its first row."
        )
        return Array(table.rows.dropFirst())
    }

    /// Checks that `actual` is `expected`, whatever the order of either.
    static func expectSame(_ actual: [String], as expected: [String], what: String) throws {
        try expectEqual(rows: actual.sorted().map { [$0] }, expected.sorted().map { [$0] }, what: what)
    }
}
