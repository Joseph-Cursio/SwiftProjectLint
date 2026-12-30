import Gherkin
import SwiftParser
import SwiftProjectLintModels
import SwiftSyntax

/// What one scenario has set up and found. Each scenario gets its own, and nothing in it is shared, so scenarios can
/// run in parallel.
final class LintWorld {
    /// The project a scenario lints: its files' contents by path, and its configuration file's.
    var project = LintedProject()
    /// The one file `Given the Swift file:` wrote.
    private(set) var swiftFile: String?

    /// The issues `Given the issues found are:` listed.
    private(set) var issuesFound: [LintIssue]?
    /// What a When step left or reported.
    private(set) var issues: [LintIssue]?
    /// The rules a run would execute.
    private(set) var rulesToRun: Set<RuleIdentifier>?
    /// What running the command line tool gave back.
    private(set) var toolRun: CommandLineTool.Run?

    /// `Given the Swift file:`.
    func write(swiftFile text: String) throws {
        try Self.expectParses(text)
        swiftFile = text
    }

    /// Code that doesn't parse fails the step that gives it: the parser would repair it, and the rules would judge the
    /// repaired code, not the code the scenario shows.
    static func expectParses(_ text: String) throws {
        try expect(
            Parser.parse(source: text).hasError == false,
            "The Swift file doesn't parse, so the rules would read a repaired version of it."
        )
    }

    func find(_ found: [LintIssue]) {
        issuesFound = found
    }

    func report(_ reported: [LintIssue]) {
        issues = reported
    }

    func plan(_ rules: Set<RuleIdentifier>) {
        rulesToRun = rules
    }

    func finish(_ run: CommandLineTool.Run) {
        toolRun = run
    }

    func requireSwiftFile() throws -> String {
        try Self.require(swiftFile, "No Swift file yet: \"Given the Swift file:\" comes first.")
    }

    func requireIssuesFound() throws -> [LintIssue] {
        try Self.require(issuesFound, "No issues were found yet: \"Given the issues found are:\" comes first.")
    }

    func requireIssues() throws -> [LintIssue] {
        try Self.require(issues, "Nothing was checked yet: a When step comes before this.")
    }

    func requireRulesToRun() throws -> Set<RuleIdentifier> {
        try Self.require(rulesToRun, "The rules to run aren't worked out yet: a When step comes before this.")
    }

    func requireToolRun() throws -> CommandLineTool.Run {
        try Self.require(toolRun, "Nothing was run yet: a When step comes before this.")
    }

    private static func require<Value>(_ value: Value?, _ message: String) throws -> Value {
        guard let value else {
            throw StepFailure(message)
        }
        return value
    }
}
