import Gherkin
import SwiftProjectLintConfig
import SwiftProjectLintModels

/// Steps that lint a project, or a file as the only one of a project.
extension LintSteps {
    static func defineProjectSteps(in registry: inout StepRegistry<LintWorld>) throws {
        try registry.define("the Swift file:") { world, context in
            try world.write(swiftFile: context.docString().content)
        }
        try registry.define("a project with a force try in each of these files:") { world, context in
            for path in try context.dataTable().singleColumn() {
                world.project.files[path] = "let value = try! load()\n"
            }
        }
        try registry.define("the configuration file:") { world, context in
            world.project.configuration = try context.docString().content
        }
        try registry.define("the project is linted") { world, _ in
            world.report(try await world.project.lint())
        }
        try registry.define("the file is checked for {string}") { world, context in
            let rule = try rule(named: context.arguments[0].text)
            // The rule alone, listed so that an opt-in one runs too.
            let project = LintedProject(
                files: ["File.swift": try world.requireSwiftFile()],
                configuration: "enabled_only: [\"\(rule.rawValue)\"]"
            )
            world.report(try await project.lint())
        }
        try registry.define("force tries are reported in these files:") { world, context in
            let files = try world.requireIssues().filter { $0.ruleName == .forceTry }.map(\.filePath)
            try expectSame(files, as: context.dataTable().singleColumn(), what: "The files with a force try reported")
        }
        try registry.define("force tries are reported with these severities:") { world, context in
            let header = ["file", "severity"]
            let actual = try world.requireIssues()
                .filter { $0.ruleName == .forceTry }
                .map { [$0.filePath, $0.severity.rawValue] }
            let expected = try rows(of: context.dataTable(), header: header)
            try expectEqual(rows: actual, expected, what: "The force tries reported", header: header)
        }
        try registry.define("these issues are reported:") { world, context in
            let header = ["line", "severity"]
            let actual = try world.requireIssues().map { [String($0.lineNumber), $0.severity.rawValue] }
            let expected = try rows(of: context.dataTable(), header: header)
            try expectEqual(rows: actual, expected, what: "The issues reported", header: header)
        }
        try registry.define("nothing is reported") { world, _ in
            let actual = try world.requireIssues().map { [String($0.lineNumber), $0.ruleName.rawValue] }
            try expectEqual(rows: actual, [], what: "The issues reported", header: ["line", "rule"])
        }
    }
}
