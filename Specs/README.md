# Specs: living documentation

What SwiftProjectLint does, written as Gherkin scenarios that run as tests, so the documentation can't quietly become wrong. Each scenario gives some Swift code, a configuration file or a command, and says exactly what the linter makes of it.

**Status: executed by `swift test`.** Every scenario is a test case of the `SwiftProjectLintSpecs` target, and `Scripts/check.sh` runs them in a step of their own. A file that doesn't parse fails the run, naming its file and line, rather than being left out.

**To see what the linter is meant to do for people, and what is missing,** read [OUTCOMES.md](OUTCOMES.md). It lists every feature by the outcome it serves, and says what to work on next.

**When you change a behaviour a feature describes,** change its scenario in the same commit. A scenario for a known bug or an open question is tagged `@wip` or `@undecided` and names its GitHub issue. A new feature goes on the outcomes page too, and a test fails until it does.

## Running them

```bash
swift test --filter '^SwiftProjectLintSpecs\.'
```

That runs the scenarios, and the tests of their steps. Each scenario's test case is named by its file, line and name, such as `force_try.feature:8 The violating examples`; an outline's line is its example row's. A failure says which step failed and why, with the feature's rows beside the actual ones, and points at the step's line in the `.feature` file, so Xcode opens the feature there. A step no definition matches fails too, with the definition to write, and so does a scenario with no steps.

## Layout

| Path | Holds |
| --- | --- |
| [Features/suppression/inline_suppression.feature](Features/suppression/inline_suppression.feature) | Which issues a `// swiftprojectlint:` comment hides |
| [Features/configuration/excluded_paths.feature](Features/configuration/excluded_paths.feature) | Which files an `excluded_paths` pattern leaves out, at the top level and under a rule |
| [Features/configuration/excluded_filenames.feature](Features/configuration/excluded_filenames.feature) | Which files an `excluded_filenames` entry leaves out |
| [Features/configuration/skipped_files.feature](Features/configuration/skipped_files.feature) | Which files are never linted: build output, generated code and nested packages |
| [Features/configuration/rule_selection.feature](Features/configuration/rule_selection.feature) | Which rules run for a given `disabled_rules`, `enabled_only` and `--categories` |
| [Features/configuration/severity_overrides.feature](Features/configuration/severity_overrides.feature) | What a `severity` under `rules:` changes |
| [Features/configuration/architectural_layers.feature](Features/configuration/architectural_layers.feature) | What the files of each layer in `architectural_layers` may use |
| [Features/configuration/target_type.feature](Features/configuration/target_type.feature) | What changes between an app and a library |
| [Features/cli/exit_codes.feature](Features/cli/exit_codes.feature) | What the command line tool exits with |
| [Features/cli/warnings.feature](Features/cli/warnings.feature) | What it warns about in a configuration file or a suppression comment |
| [Features/cli/reports.feature](Features/cli/reports.feature) | What the text and JSON reports say, and in what order |
| [Features/cli/nothing_to_check.feature](Features/cli/nothing_to_check.feature) | What it says when it had no Swift file to check |
| [Features/rules/](Features/rules) | The examples on a rule's page in `Docs/rules/`, one feature per rule, by category |
| [Features/rules/debug_only_code.feature](Features/rules/debug_only_code.feature) | Which code the five rules that leave out debug-only code leave out |
| [OUTCOMES.md](OUTCOMES.md) | What people should be able to do with the linter, the features that serve each outcome, and what is missing |
| [STEPS.md](STEPS.md) | The step vocabulary: every phrase a feature may use, and what it does |
| [SwiftProjectLintSpecs/](SwiftProjectLintSpecs) | The test target: the step definitions, their own tests, and the tests that run every feature |

The parser and runner are [SwiftGherkin](https://github.com/Joseph-Cursio/SwiftGherkin)'s, not Cucumber's: a package with no dependencies of its own, which only this test target uses. It reads English keywords only, and its step phrases are a subset of Cucumber Expressions (STEPS.md says which). It is stricter than Cucumber wherever a slip would let a scenario pass having checked nothing: a scenario with no steps fails, an outline needs at least one example row, and a line that looks like a step or keyword written wrongly (`then` in lower case, `Scenario` without its colon) is a parse error, not description.

## Reading a feature

- A `Rule:` groups the scenarios that show one rule of the behaviour. It isn't a lint rule.
- A comment above a scenario says where the docs say otherwise, or what used to happen.
- `@undecided` marks a scenario that states what happens today, which may not be what should happen. It runs like any other.
- `@wip` marks a scenario that isn't expected to pass yet. Its failure is recorded as a known issue, and once it passes the test fails at the scenario's line, saying to take the tag off.
- `@issue:` and a number is the GitHub issue that settles it. Every `@wip` and `@undecided` scenario needs one, and a test fails without it. To list them:

```bash
grep -rn '@issue:' Specs/Features
```
