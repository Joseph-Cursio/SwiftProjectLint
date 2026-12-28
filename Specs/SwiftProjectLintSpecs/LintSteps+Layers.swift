import Gherkin
import SwiftProjectLintModels

/// Steps about the two rules that read `architectural_layers`.
extension LintSteps {
    private static let layerRules: Set<RuleIdentifier> = [.architecturalBoundary, .layerDependency]
    private static let layerColumns = ["file", "line", "problem"]

    static func defineLayerSteps(in registry: inout StepRegistry<LintWorld>) throws {
        try registry.define("the layer rules report:") { world, context in
            let expected = try rows(of: context.dataTable(), header: layerColumns)
            try expect(expected.isEmpty == false, "For no rows, say \"the layer rules report nothing\".")
            try expectLayerIssues(in: world, are: expected)
        }
        try registry.define("the layer rules report nothing") { world, _ in
            try expectLayerIssues(in: world, are: [])
        }
    }

    /// Compares what the two rules report with `expected`, by file and then by line.
    private static func expectLayerIssues(in world: LintWorld, are expected: [[String]]) throws {
        let actual = try world.requireIssues()
            .filter { layerRules.contains($0.ruleName) }
            .sorted { ($0.filePath, $0.lineNumber) < ($1.filePath, $1.lineNumber) }
            .map { [$0.filePath, String($0.lineNumber), $0.message] }
        try expectEqual(rows: actual, expected, what: "What the layer rules report", header: layerColumns)
    }
}
