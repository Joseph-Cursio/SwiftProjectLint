import Gherkin
import Testing

/// The step definitions themselves. Each scenario here says something false, so the step that checks it must fail: if
/// it passed, a feature that said the same would pass too, and the documentation would be wrong unnoticed.
@Suite
struct LintStepsTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let testDescription: String
        /// The scenario's steps.
        let steps: String
        /// The text of the step that must stop it.
        let failingStep: String
        /// Words its failure must hold.
        let message: String
    }

    private static let allCases: [Case] = [suppression, projects, layers, ruleSelection, tool, reports].flatMap(\.self)

    @Test(arguments: allCases)
    func aFalseStepFails(_ example: Case) async throws {
        let source = "Feature: Steps\n\nScenario: \(example.testDescription)\n\(example.steps)\n"
        let document = try GherkinParser.parse(source, uri: "steps.feature")
        let pickle = try #require(PickleCompiler.compile(document).first)
        let runner = ScenarioRunner(registry: try LintSteps.registry()) { LintWorld() }

        let failure = try #require(await runner.run(pickle).failure, "Every step passed.")

        #expect(failure.step.text == example.failingStep)
        guard case let .failed(message) = failure.status else {
            Issue.record("The step didn't run: \(failure.status)")
            return
        }
        #expect(message.contains(example.message))
    }

    /// The features show each phrase passing, so between them and the cases above every phrase is seen to do both.
    @Test
    func everyPhraseThatChecksHasACaseThatFails() throws {
        let checked = Self.allCases.map(\.failingStep)
        let checks = [
            "the issues left are:", "no issues are left", "force tries are reported in these files:",
            "these issues are reported:", "nothing is reported", "every rule that is on by default runs",
            "every rule that is on by default runs, except:", "these rules run:", "no rules run",
            "these rules don't run:", "the rules that run include:", "the exit code is 0", "the tool warns:",
            "the tool gives no warnings", "force tries are reported with these severities:",
            "the layer rules report:", "the layer rules report nothing", "these places are reported:",
            "the tool prints:", "the JSON report lists:",
        ]
        let unchecked = Set(checks).subtracting(checked)
        #expect(unchecked.isEmpty)
    }

    @Test(arguments: [
        (["@wip", "@issue:350"], 350),
        (["@issue:7", "@undecided"], 7),
        (["@wip"], nil),
        (["@wip", "@issue:"], nil),
        (["@wip", "@issue:soon"], nil),
        (["@wip", "@issue:0"], nil),
    ] as [([String], Int?)])
    func anOpenScenariosIssueIsTheNumberInItsTag(tags: [String], number: Int?) {
        #expect(OpenScenario.isOpen(tags: tags))
        #expect(OpenScenario.issueNumber(in: tags) == number)
    }

    @Test
    func aScenarioWithNeitherTagIsntOpen() {
        #expect(OpenScenario.isOpen(tags: ["@issue:350", "@slow"]) == false)
    }
}
