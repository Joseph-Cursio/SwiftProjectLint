# Step vocabulary

The phrases the feature files in `Features/` may use, what each one means to a reader, and what its step definition does. Keep the list small: a new phrase belongs here only when no existing one can say it. Steps describe what a user sees (the code, the configuration, the report), never how the linter is built, so no step names a visitor or a registry.

The step definitions are in `SwiftProjectLintSpecs/LintSteps.swift` and its extensions, exactly the phrases below, and the state a scenario builds up is in `LintWorld.swift`. `LintStepsTests.swift` runs each Then against a scenario that says something false, so a check that stopped checking would fail there. Each scenario gets a world of its own and any project it lints is written to a new temporary folder, so scenarios run in parallel.

A phrase is literal text with four parameters: `{int}`, `{float}`, `{word}` (anything up to whitespace) and `{string}` (in double or single quotes, which the value leaves out). That is SwiftGherkin's subset of Cucumber Expressions: `(s)` and `/` are literal, not optional text or alternatives, and `\{` stands for a brace. A phrase matches a step's whole text, whatever its keyword. A step two phrases match fails as ambiguous.

Rules go by their display names (`Force Try`), as in a report and a configuration file. A name no rule has fails the step, except inside a doc string.

## Given

| Phrase | Means | Step definition |
|---|---|---|
| `Given the Swift file:` and a doc string | The one file the scenario is about. Code that doesn't parse fails the step, as the rules would read a repaired version of it. For code that holds `"""`, write the doc string between ` ``` ` lines. | Kept as text, after `Parser.parse(source:)` finds no error. |
| `Given the issues found are:` and a `line`, `rule` table | What the rules found in the Swift file, before its comments are applied. A line the file doesn't have fails. | A `LintIssue` for each row. |
| `Given a project with a force try in each of these files:` and a one-column table | A project of those files, by path from its root, each with one `try!`. | Written when the project is linted. |
| `Given the configuration file:` and a doc string | The project's `.swiftprojectlint.yml`. Without this step it has none. | Written when the project is used, and read by `LintConfigurationLoader.load(projectRoot:)`. |
| `Given the file {word} in MyApp:` and a doc string | One more file in the project, by path from its root. A Swift file that doesn't parse fails the step. | Written when the project is used. |
| `Given a project MyApp whose issues are {string}` | A folder `MyApp` with one issue of each severity listed, such as `"info, warning"`, or `"none"`. | A file for each, of a rule whose severity the configuration sets. The project is linted first, to check that it has those issues and no others. A later `the configuration file:` replaces the one this writes. |

## When

| Phrase | Means | Step definition |
|---|---|---|
| `When inline suppression is applied` | The file's `// swiftprojectlint:` comments hide the issues they cover. | `InlineSuppressionFilter.filter(_:fileContent:)`. |
| `When the project is linted` | A run on the project's folder with no options. | `ProjectLinter.analyzeProject`, with the arguments the command line tool gives it. |
| `When the file is checked for {string}` | A run on a project of the Swift file alone, with only that rule on. An opt-in rule can be named too. | The same, with the rule under `enabled_only`. |
| `When the project is checked for {string}` | A run on the project with only that rule on, for a mistake that takes several files to see. A project with a configuration file fails, as does one with no files: lint the first instead. | The same, with the rule under `enabled_only`. |
| `When the rules to run are worked out` | The rules a run with this configuration would use. | `LintConfiguration.resolveRules()`. |
| `When the rules to run are worked out with --categories {word}` | The same, with one category given on the command line. | `resolveRules(cliCategories:)`. |
| `When {string} is run` | The command line tool, run in the folder that holds `MyApp`: `"swiftprojectlint MyApp --threshold error"`. Words are split at spaces, with no quoting. | The `CLI` executable built with the tests, in a process of its own. |

## Then

| Phrase | Means | Step definition |
|---|---|---|
| `Then the issues left are:` and a `line`, `rule` table | Every issue still reported, in the order they were found. | The filter's result. |
| `Then no issues are left` | All of them are hidden. It fails if there were none to begin with. | The same. |
| `Then force tries are reported in these files:` and a one-column table | Every file with its `try!` reported, in any order. | The Force Try issues' file paths. |
| `Then force tries are reported with these severities:` and a `file`, `severity` table | Every file with its `try!` reported, and how severe the report says it is. | The Force Try issues, in the order of the report. |
| `Then these issues are reported:` and a `line`, `severity` table | Every issue the checked rule reports, by line. | The run's issues. |
| `Then these places are reported:` and a `file`, `line` table | Everything the run reports, in the order of the report. | The run's issues. |
| `Then nothing is reported` | The rule finds nothing. | The same. |
| `Then the layer rules report:` and a `file`, `line`, `problem` table | Everything Architectural Boundary and Layer Dependency report, by file and then by line, with the message as the report has it. | Those two rules' issues. |
| `Then the layer rules report nothing` | Neither finds anything. Other rules may. | The same. |
| `Then these rules run:` and a one-column table | These and no others, in any order. | The resolved rules. |
| `Then these rules don't run:` and a one-column table | None of these, whatever else does. | The same. |
| `Then the rules that run include:` and a one-column table | All of these, whatever else does. | The same. |
| `Then no rules run` | The run checks nothing. | The same. |
| `Then every rule that is on by default runs` | Every rule but the opt-in ones, and no others. | The resolved rules against `RuleIdentifier.selectableRules` less `LintConfiguration.optInRules`. A failure lists only the difference. |
| `Then every rule that is on by default runs, except:` and a one-column table | The same, less these. Naming a rule that isn't on by default fails. | The same. |
| `Then the exit code is {int}` | What the command exited with. A crash fails, whatever its signal's number. | The process's `terminationStatus`. |
| `Then the tool warns:` and a one-column table | Every line of its warnings that names a mistake, in order. The lines around them, which introduce or explain, aren't listed. | The indented lines of standard error, with a path into the project shortened to start at `MyApp/`. |
| `Then the tool prints:` and a doc string | The whole report, line for line. | Standard output, less the blank lines at its ends. |
| `Then the JSON report lists:` and a `file`, `line`, `rule`, `severity`, `kind` table | A row for each place of each issue, in the order of the report. A table with only its header means that there are none. | Standard output, decoded. An issue with no place fails. |
| `Then the tool gives no warnings` | It writes nothing to standard error, warnings or anything else. | Standard error is empty. |

## Tags

| Tag | Means |
|---|---|
| `@undecided` | The scenario states what happens today, which may not be what should happen. Its comment or its issue says what the question is. It runs like any other scenario, and its test case's name ends in `[@undecided]`. |
| `@wip` | The scenario isn't expected to pass yet. Its failure is recorded as a known issue, and once it passes the test fails at the scenario's line, saying to take the tag off. |
| `@issue:{number}` | The GitHub issue in this repository that settles the scenario. `FeatureSpecs.everyOpenScenarioNamesItsIssue` fails for a `@wip` or `@undecided` scenario without one. |
