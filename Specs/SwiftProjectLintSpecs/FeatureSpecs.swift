import Gherkin
import GherkinTesting
import Testing

/// Runs every scenario in Specs/Features against SwiftProjectLint, each as a test case of its own.
@Suite
struct FeatureSpecs {
    /// A file that doesn't parse would otherwise run none of its scenarios, and read as passing.
    @Test
    func everyFeatureFileParses() {
        FeatureFiles.shared.recordErrors()
    }

    /// One scenario. A `@wip` one is expected not to pass yet, and fails once it does, so the tag comes off.
    @Test(arguments: FeatureFiles.shared.scenarios)
    func scenario(_ scenario: FeatureScenario) async throws {
        let runner = ScenarioRunner(registry: try LintSteps.registry()) { LintWorld() }
        scenario.record(
            await runner.run(scenario.pickle),
            addStepsTo: "Specs/SwiftProjectLintSpecs/LintSteps.swift, and the phrase to Specs/STEPS.md"
        )
    }

    /// An open question or a known bug is easy to forget once its scenario runs green, so each has a GitHub issue.
    @Test(arguments: FeatureFiles.shared.scenarios.filter { OpenScenario.isOpen(tags: $0.pickle.tags) })
    func everyOpenScenarioNamesItsIssue(_ scenario: FeatureScenario) {
        #expect(
            OpenScenario.issueNumber(in: scenario.pickle.tags) != nil,
            "A @wip or @undecided scenario needs an @issue: tag with its GitHub issue's number, such as @issue:350.",
            sourceLocation: scenario.sourceLocation(line: scenario.pickle.line)
        )
    }
}
