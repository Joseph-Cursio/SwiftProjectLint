import Foundation
import Gherkin
import SwiftProjectLintModels

/// Steps that run the command line tool.
extension LintSteps {
    /// A file with one issue, of a rule that finds nothing in the other two.
    private struct Sample {
        let rule: RuleIdentifier
        let code: String
    }

    private static let samples: [IssueSeverity: Sample] = [
        .error: Sample(rule: .forceTry, code: "let first = try! load()\n"),
        .warning: Sample(rule: .forceUnwrap, code: "let second = optional!\n"),
        .info: Sample(rule: .printStatement, code: "func show() { print(second) }\n"),
    ]

    static func defineToolSteps(in registry: inout StepRegistry<LintWorld>) throws {
        try registry.define("a project \(LintedProject.name) whose issues are {string}") { world, context in
            let severities = try severities(in: context.arguments[0].text)
            world.project = try project(withIssuesOf: severities)
            // A sample its rule stopped reporting would leave the exit code right for the wrong reason.
            let reported = try await world.project.lint().map(\.severity.rawValue)
            try expectSame(reported, as: severities.map(\.rawValue), what: "The issues in the project")
        }
        try registry.define("the file {word} in \(LintedProject.name):") { world, context in
            let path = context.arguments[0].text
            let text = try context.docString().content
            if path.hasSuffix(".swift") {
                try LintWorld.expectParses(text)
            }
            world.project.files[path] = text + "\n"
        }
        try registry.define("{string} is run") { world, context in
            let words = context.arguments[0].text.split(separator: " ").map(String.init)
            try expect(words.first == CommandLineTool.name, "A command starts with \(CommandLineTool.name).")
            world.finish(try await world.project.runTool(with: Array(words.dropFirst())))
        }
        try registry.define("the exit code is {int}") { world, context in
            try expectEqual(
                String(world.requireToolRun().exitCode),
                context.arguments[0].text,
                what: "The exit code"
            )
        }
        try registry.define("the tool warns:") { world, context in
            let expected = try context.dataTable().singleColumn().map { [$0] }
            let actual = mistakes(in: try world.requireToolRun().standardError).map { [$0] }
            try expectEqual(rows: actual, expected, what: "The mistakes the tool warns about")
        }
        try registry.define("the tool gives no warnings") { world, _ in
            try expectEqual(world.requireToolRun().standardError, "", what: "What the tool wrote to standard error")
        }
    }

    /// The lines of the tool's warnings that name a mistake, which are the indented ones. A path into the project
    /// starts at its folder, as the one above that is temporary.
    private static func mistakes(in standardError: String) -> [String] {
        standardError.split(separator: "\n").filter { $0.hasPrefix("  ") }.map { line in
            line.drop { $0 == " " }
                .split(separator: " ", omittingEmptySubsequences: false)
                .map { word in
                    word.range(of: "/\(LintedProject.name)/").map { LintedProject.name + "/" + word[$0.upperBound...] }
                        ?? String(word)
                }
                .joined(separator: " ")
        }
    }

    /// The severities in a list such as `info, warning`, or none for `none`.
    private static func severities(in list: String) throws -> [IssueSeverity] {
        guard list != "none" else { return [] }
        return try list.split { $0 == "," || $0 == " " }.map { name in
            guard let severity = IssueSeverity.allCases.first(where: { $0.rawValue == name }) else {
                throw StepFailure("No severity is called \"\(name)\". They are error, warning and info, or none.")
            }
            return severity
        }
    }

    /// A project with one issue of each of `severities`, set by its configuration file, and no other.
    private static func project(withIssuesOf severities: [IssueSeverity]) throws -> LintedProject {
        var project = LintedProject()
        let chosen = severities.compactMap { severity in samples[severity].map { (severity, $0) } }
        for (severity, sample) in chosen {
            project.files["\(severity.rawValue).swift"] = sample.code
        }
        let names = samples.values.map { "  - \"\($0.rule.rawValue)\"" }
        let overrides = samples.map { "  \"\($1.rule.rawValue)\":\n    severity: \($0.rawValue)" }
        project.configuration = (["enabled_only:"] + names + ["rules:"] + overrides).joined(separator: "\n")
        return project
    }
}
