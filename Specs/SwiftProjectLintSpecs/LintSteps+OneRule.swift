import Gherkin
import SwiftProjectLintModels

/// Steps that check a whole project for one rule, for a mistake that takes several files to see.
extension LintSteps {
    static func defineOneRuleSteps(in registry: inout StepRegistry<LintWorld>) throws {
        try registry.define("the project is checked for {string}") { world, context in
            let rule = try rule(named: context.arguments[0].text)
            try expect(
                world.project.configuration == nil,
                "Checking for one rule writes a configuration file, and the project has one. Lint the project instead."
            )
            try expect(
                world.project.files.isEmpty == false,
                "The project has no files. \"Given the file … in \(LintedProject.name):\" adds one."
            )
            var project = world.project
            project.configuration = "enabled_only: [\"\(rule.rawValue)\"]"
            world.report(try await project.lint())
        }
        try registry.define("these places are reported:") { world, context in
            let header = ["file", "line"]
            let actual = try world.requireIssues().map { [$0.filePath, String($0.lineNumber)] }
            let expected = try rows(of: context.dataTable(), header: header)
            try expect(expected.isEmpty == false, "For no rows, say \"nothing is reported\".")
            try expectEqual(rows: actual, expected, what: "The places reported", header: header)
        }
    }
}
