import Foundation
import Gherkin

/// Steps about what the command line tool prints.
extension LintSteps {
    static func defineReportSteps(in registry: inout StepRegistry<LintWorld>) throws {
        try registry.define("the tool prints:") { world, context in
            let printed = try world.requireToolRun().standardOutput.trimmingCharacters(in: .newlines)
            try expectEqual(
                rows: lines(of: printed),
                lines(of: context.docString().content),
                what: "The lines the tool printed"
            )
        }
        try registry.define("the JSON report lists:") { world, context in
            let header = ["file", "line", "rule", "severity", "kind"]
            let printed = try Data(world.requireToolRun().standardOutput.utf8)
            let report = try JSONDecoder().decode(JSONReport.self, from: printed)
            try expect(
                report.issues.allSatisfy { $0.locations.isEmpty == false },
                "An issue in the report has no place, so the table couldn't show it."
            )
            let actual = report.issues.flatMap { issue in
                issue.locations.map { place in
                    [place.filePath, String(place.lineNumber), issue.ruleName, issue.severity, issue.kind]
                }
            }
            let expected = try rows(of: context.dataTable(), header: header)
            try expectEqual(rows: actual, expected, what: "The issues in the JSON report", header: header)
        }
    }

    private static func lines(of text: String) -> [[String]] {
        text.split(separator: "\n", omittingEmptySubsequences: false).map { [String($0)] }
    }
}
