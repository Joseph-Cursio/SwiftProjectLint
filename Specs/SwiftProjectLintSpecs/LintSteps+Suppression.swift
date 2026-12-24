import Gherkin
import SwiftProjectLintConfig
import SwiftProjectLintModels

/// Steps about `// swiftprojectlint:` comments.
extension LintSteps {
    private static let issueColumns = ["line", "rule"]

    static func defineSuppressionSteps(in registry: inout StepRegistry<LintWorld>) throws {
        try registry.define("the issues found are:") { world, context in
            let lineCount = try world.requireSwiftFile().sourceLines.count
            world.find(try rows(of: context.dataTable(), header: issueColumns).map { row in
                try issue(line: row[0], rule: row[1], lineCount: lineCount)
            })
        }
        try registry.define("inline suppression is applied") { world, _ in
            world.report(InlineSuppressionFilter.filter(
                try world.requireIssuesFound(),
                fileContent: try world.requireSwiftFile()
            ))
        }
        try registry.define("the issues left are:") { world, context in
            let expected = try rows(of: context.dataTable(), header: issueColumns)
            try expectIssuesLeft(in: world, expected)
        }
        try registry.define("no issues are left") { world, _ in
            // With no issues to begin with, none being left would say nothing.
            try expect(try world.requireIssuesFound().isEmpty == false, "No issues were found to begin with.")
            try expectIssuesLeft(in: world, [])
        }
    }

    private static func expectIssuesLeft(in world: LintWorld, _ expected: [[String]]) throws {
        let actual = try world.requireIssues().map { [String($0.lineNumber), $0.ruleName.rawValue] }
        try expectEqual(rows: actual, expected, what: "The issues left", header: issueColumns)
    }

    private static func issue(line: String, rule name: String, lineCount: Int) throws -> LintIssue {
        guard let lineNumber = Int(line), (1...lineCount).contains(lineNumber) else {
            throw StepFailure("There is no line \"\(line)\": the Swift file has \(lineCount).")
        }
        return LintIssue(
            severity: .warning,
            message: "An issue the scenario lists.",
            filePath: "File.swift",
            lineNumber: lineNumber,
            suggestion: nil,
            ruleName: try rule(named: name)
        )
    }
}
