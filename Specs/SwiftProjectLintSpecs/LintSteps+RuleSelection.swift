import Gherkin
import SwiftProjectLintConfig
import SwiftProjectLintModels

/// Steps about which rules a configuration file and `--categories` choose.
extension LintSteps {
    static func defineRuleSelectionSteps(in registry: inout StepRegistry<LintWorld>) throws {
        try registry.define("the rules to run are worked out") { world, _ in
            world.plan(try rulesToRun(in: world.project, categories: nil))
        }
        try registry.define("the rules to run are worked out with --categories {word}") { world, context in
            let name = context.arguments[0].text
            guard let category = PatternCategory.allCases.first(where: { String(describing: $0) == name }) else {
                throw StepFailure("No category is called \"\(name)\".")
            }
            world.plan(try rulesToRun(in: world.project, categories: [category]))
        }
        try registry.define("every rule that is on by default runs") { world, _ in
            try expectDefaultRules(in: world, except: [])
        }
        try registry.define("every rule that is on by default runs, except:") { world, context in
            try expectDefaultRules(in: world, except: rules(in: context))
        }
        try registry.define("these rules run:") { world, context in
            let expected = try rules(in: context).map(\.rawValue)
            try expectSame(world.requireRulesToRun().map(\.rawValue), as: expected, what: "The rules that run")
        }
        try registry.define("the rules that run include:") { world, context in
            let running = try world.requireRulesToRun()
            for rule in try rules(in: context) {
                try expect(running.contains(rule), "\(rule.rawValue) doesn't run.")
            }
        }
        try registry.define("no rules run") { world, _ in
            try expectSame(world.requireRulesToRun().map(\.rawValue), as: [], what: "The rules that run")
        }
        try registry.define("these rules don't run:") { world, context in
            let running = try world.requireRulesToRun()
            for rule in try rules(in: context) {
                try expect(running.contains(rule) == false, "\(rule.rawValue) runs.")
            }
        }
    }

    private static func rulesToRun(
        in project: LintedProject,
        categories: [PatternCategory]?
    ) throws -> Set<RuleIdentifier> {
        // nil is the linter's way of saying every rule there is, opt-in ones included.
        try project.loadedConfiguration().resolveRules(cliCategories: categories).map(Set.init)
            ?? RuleIdentifier.selectableRules
    }

    private static func rules(in context: StepContext) throws -> [RuleIdentifier] {
        try context.dataTable().singleColumn().map(rule(named:))
    }

    private static func expectDefaultRules(in world: LintWorld, except turnedOff: [RuleIdentifier]) throws {
        let onByDefault = RuleIdentifier.selectableRules.subtracting(LintConfiguration.optInRules)
        for rule in turnedOff {
            try expect(onByDefault.contains(rule), "\(rule.rawValue) isn't on by default, so it is no exception.")
        }
        let expected = onByDefault.subtracting(turnedOff)
        let running = try world.requireRulesToRun()
        // Only the difference: the whole list is some two hundred rules.
        try expectSame(
            running.symmetricDifference(expected).map { rule in
                running.contains(rule) ? "\(rule.rawValue) runs" : "\(rule.rawValue) doesn't run"
            },
            as: [],
            what: "How the rules that run differ from those expected"
        )
    }
}
