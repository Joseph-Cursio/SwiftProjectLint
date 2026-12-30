# Desired outcomes

What people should be able to do with SwiftProjectLint, the features that serve each outcome, and what is missing. **Two things matter most. A clean report doesn't yet mean clean code: a live key passed to a call isn't seen. And of 65 findings read in real apps, spread over the rules, only 7 were worth fixing.**

SwiftProjectLint is for a developer who wants problems in a SwiftUI app pointed out before they ship, mostly with the command-line tool, on their own Mac or in CI. The Mac app comes second and the library third. The [README](../README.md) calls the project an experiment, and this page doesn't change that. Two smaller groups are served without an outcome of their own: people who write code that is run again after a failure, such as webhook handlers, for whom there are rules and no feature, and people who pass the list of testable functions to `swift-infer`.

Each feature is listed once, under the outcome it mainly serves. A *gap* is something the docs promise that no scenario shows. A *mismatch* is something they promise that isn't so. *Not met* means that the tool does what its docs say, and that isn't enough. All of it was found on 29 December 2026, by trying what the guides say, linting small samples and [six real apps](#how-this-was-measured), and trying the examples on the rules' pages. The Mac app was only read, not run. Most rules have no feature, and the text of most rule pages was only skimmed, so there are more mismatches than these.

**Wrong docs:** the guides show [commands, output and suppression keys that don't work](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/422), and the reference and the tool [disagree on the exit codes](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/357).

## What to work on next

The most serious first, as judged from this page on 29 December 2026. The order is a suggestion.

1. **A live key can be in the code and the report is clean.** Hardcoded Secret looks only at the value a variable starts with, so a key passed to an SDK isn't seen. And no rule says that an `http://` address with an id in it is unencrypted. *Two fixes, small to medium: each is in one visitor, and the values to look for are already listed.* Issues [404](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/404) and [406](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/406), outcome 4.
2. **A run that checked nothing says "No issues found" and passes.** So does a run on one file, or on the wrong folder, and a CI job never notices. *Decision first:* is that an error, or a warning? [Issue 411](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/411), outcome 9.
3. **Five rules that are on by default are wrong most of the time.** They gave 350 of the 3,896 findings in six real apps, and 307 of those were wrong, so people stop reading. *Two decisions:* should ForEach Without ID and Macro Negation stay at all? *Then three small fixes, one in each visitor, and a fourth for a smaller rule, SwiftLint Suppression.* Issues [416](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/416), [407](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/407) and [417](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/417), outcome 8.
4. **The rule the project was started for has yet to find a real mistake in a real app.** All nine of its findings that were read were views with an alert, a sheet or a focus flag of their own. Its advice, a binding, would make a child's error open its parent's alert. *Decision first:* what tells a copy from a namesake? [Issue 408](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/408), outcome 2.
5. **The tutorial doesn't end in the clean build it promises.** The issue it suppresses doesn't happen, and the comment it teaches adds a warning, so a run with the defaults still fails. *Decision first:* should suppressing cost a warning? *Then the docs, small.* Issues [413](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/413) and [422](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/422), outcome 1.

After these, the choice that opens the tool to the most projects is whether it can [accept today's issues and report only new ones](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/419).

## 1. I can get from the README to a first real finding in my app

- **Features:** none. The steps are in the docs, and a scenario can't follow them.
- **Works:** a fresh clone built as the [user guide](../Docs/user/user-guide.md#installation) says, in under four minutes, and ran.
- **Mismatches:**
  - the [tutorial](../Docs/user/tutorial.md#step-4-suppress-a-legitimate-false-positive) suppresses an issue that isn't reported, and [its JSON step for CI](../Docs/user/tutorial.md#step-6-add-to-ci) writes an empty file and passes. [Issue 422](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/422).
- **Not met:**
  - nothing says that it needs macOS 26 and Swift 6.2 (also issue 422).
  - it has to be built from source, as there is no release to download.
- **Met when:** someone who has never seen the project gets there in one sitting, without help. Not measured.

## 2. I find the mistakes that only show when my files are read together

Most of SwiftLint's rules read one file at a time and can't do this. It is [why the project exists](../README.md#swift-project-linter).

- **Features:** [the same state in a view and the view that shows it](Features/rules/state_management/related_duplicate_state_variable.feature), and [types that hold each other](Features/rules/architecture/circular_dependency.feature). Several of the scenarios in the second are unfinished.
- **Not met:** on real apps, the first rule reported [only views with state of their own](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/408), where its advice would do harm. A view with the same name in the tests turns it off without a word.
- **Mismatch:** [common cycles are missed](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/409). SwiftData's two-way relationships are reported as cycles, which the rule's page doesn't rule out.
- **Gaps:**
  - most rules that read several files have no scenario, such as [Unused Protocol Requirement](../Docs/rules/unused-protocol-requirement.md) and [Parallel List Drift](../Docs/rules/parallel-list-drift.md). A simple example of each of these worked.
- **Met when:** someone fixes a mistake they say they wouldn't have found otherwise. That hasn't happened in the apps tried. What the rules miss is harder to see, and needs mistakes planted on purpose.

## 3. My app doesn't crash, freeze or slow down because of a mistake the code shows

- **Features:**
  - crashes: [force unwraps](Features/rules/code_quality/force_unwrap.feature), [force tries](Features/rules/code_quality/force_try.feature), [force casts](Features/rules/code_quality/force_cast.feature) and [conformances the compiler no longer checks](Features/rules/code_quality/preconcurrency_conformance.feature).
  - freezes and leaks: [network calls that wait](Features/rules/networking/synchronous_network_call.feature) and [retain cycles](Features/rules/memory_management/potential_retain_cycle.feature).
  - slow or wrong drawing: [work in a view's body](Features/rules/performance/expensive_operation_in_view_body.feature), [calls that reach outside the view](Features/rules/testability/impure_call_in_view_body.feature), [formatters](Features/rules/modernization/legacy_formatter.feature), [objects made again on each drawing](Features/rules/state_management/observed_object_inline.feature), lists [with no id](Features/rules/performance/for_each_without_id.feature) or [with themselves as id](Features/rules/performance/for_each_self_id.feature), and [long animations](Features/rules/animation/long_animation_duration.feature).
- **Mismatches:**
  - [four animation rules never report anything](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/405) in a run with the defaults, though each works alone.
  - a semaphore inside `Task { }` [isn't seen](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/421).
- **Not met:** two rules report [classes that are already on the main actor](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/349), as when `@MainActor` is on a class further up, and a variable set in `init` is [reported as never set](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/421). The rules' pages give both as limits.

## 4. I don't ship my keys or my users' private data

- **Features:** [keys and passwords in the code](Features/rules/security/hardcoded_secret.feature), [private data in the user defaults](Features/rules/security/user_defaults_sensitive_data.feature) and [addresses that aren't encrypted](Features/rules/security/insecure_transport.feature).
- **Mismatch:** a key is seen only as the first value of a variable, [not in a call, an assignment or a dictionary](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/404). The [rule's page](../Docs/rules/hardcoded-secret.md) gives no such limit.
- **Not met:** no rule says that an `http://` address [with a value put into it](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/406) is unencrypted. Unsafe URL warns about the value, and only inside `URL(string:)`.
- **Met when:** known keys planted in an app, in the places people really write them, are all reported. Seven places were tried, and one was.

## 5. Everyone can use my app

- **Features:** [images with no name for VoiceOver](Features/rules/accessibility/missing_accessibility_label.feature), [controls with an empty one](Features/rules/accessibility/control_missing_accessibility_label.feature) and [text that can't be translated](Features/rules/code_quality/hardcoded_strings.feature).
- **Mismatch:** images that are hidden or named in other correct ways are reported, and [some controls with no name aren't](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/415). One rule's advice, for a view that is hidden only sometimes, takes away a name that VoiceOver needs.
- **Gap:** no scenario shows the rules about text size, contrast, tap targets and motion, under [Accessibility](../Docs/rules/RULES.md#accessibility).
- **Works:** Icon-Only Button Missing Label. About 30 of its findings in the six apps were read, and all but one were right.

## 6. My code stays arranged the way I decided

- **Features:** [what each layer may use](Features/configuration/architectural_layers.feature).
- **Mismatches:** an import of [part of a forbidden module](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/399) isn't seen, and a type is judged [without what is in front of its name](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/400).
- **Open question:** should the tool warn about [a layer it can't read](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/401)?

## 7. My code stays tidy and keeps up with Swift

- **Features:** [types that could be private](Features/rules/code_quality/could_be_private.feature), [numbers with no name](Features/rules/code_quality/magic_number.feature), [prints left behind](Features/rules/code_quality/print_statement.feature), [views with no preview](Features/rules/ui_patterns/missing_preview.feature) and [old ways to write a closure](Features/rules/modernization/legacy_closure_syntax.feature).
- **Mismatches in Print Statement:** what a command-line tool prints [is reported when its commands are in a library](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/348), and a commented-out line in Package.swift [can turn the rule off](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/381).
- **Mismatch:** the rules about `private` [suggest changes that don't compile](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/410). In one app, 38 of 123 suggestions for members broke the build.
- **Not met:** an app that supports older systems is told to use [APIs it doesn't have](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/420). That was one finding in seven in the three such apps.
- **Gaps:**
  - most rules about [newer ways to write things](../Docs/rules/RULES.md#modernization), and [three of the four attributes](../README.md#features) whose misuse the README says is reported.
- **Open question:** should [a repeated comparison](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/360) count as a magic number?

## 8. What it reports is worth my time, and I can settle what isn't

- **Features:**
  - which rules run: [the lists in the configuration](Features/configuration/rule_selection.feature), [how severe each is](Features/configuration/severity_overrides.feature) and [apps and libraries](Features/configuration/target_type.feature).
  - which code is left out: [folders](Features/configuration/excluded_paths.feature), [files by name](Features/configuration/excluded_filenames.feature), [what nobody wrote by hand](Features/configuration/skipped_files.feature) and [debug-only code](Features/rules/debug_only_code.feature).
  - one issue at a time: [suppression comments](Features/suppression/inline_suppression.feature), and [the rule that reports them](Features/rules/code_quality/swiftprojectlint_suppression.feature).
- **Not met:**
  - of 65 findings from [six apps](#how-this-was-measured), spread over the rules, 7 were worth fixing and 20 were wrong.
  - rules that are wrong most of the time: [four with simple causes](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/416), [ForEach Without ID](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/407) and, on Swift 6.4, [Macro Negation](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/417).
- **Mismatches:**
  - some [generated files are checked](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/345), though they say what they are.
  - a comment on a modifier [hides nothing](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/418), as the issue is reported where the view starts.
  - for 29 rules, the key isn't [the name of the page](../Docs/user/reference.md#getting-the-spelling-right), as the reference says it is ([issue 422](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/422)).
- **Open questions:** should [suppressing an issue add a warning](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/413)? Should [nine rules whose pages say they are opt-in](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/361) run by default? Issue 361 lists seven, and [issue 421](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/421) the other two.
- **Gap:** the setting for [which frameworks the rules about repeated work know](../Docs/user/reference.md#full-schema).
- **Met when:** most of the first twenty findings in an app are ones its developer acts on. Not measured.

## 9. When the report is clean, I know what was checked

- **Features:** [warnings about the setup](Features/cli/warnings.feature) and [runs that check nothing](Features/cli/nothing_to_check.feature).
- **Not met:** [a run says nothing about what it didn't read](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/411): one file instead of a folder, a linked folder, or a file that doesn't parse. The JSON report doesn't mention a nested package that was left out.
- **Mismatch:** [a misspelled setting](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/412) is ignored without the warning that the [reference](../Docs/user/reference.md#configuration-warnings) promises. For [an unknown severity](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/362) it is an open question.
- **Open question:** should an `enable` end a `disable` [that names different rules](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/355)? Today the rule stays off to the end of the file, and nothing says so. A `disable` that names no rule hides them all, [also without a word](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/413).
- **Met when:** no wrong path, setting or comment gives a clean report without a word about it. Several do today.

## 10. My build stops for new problems, and only for those

- **Features:** [exit codes](Features/cli/exit_codes.feature) and [the report](Features/cli/reports.feature), whose order is fixed so that two can be compared.
- **Works:** in the six apps, the text report was the same each time, whatever folder it was run from. A run left nothing behind, and took 0.4 seconds or less for the five smaller apps and 4 for the largest, with 92,000 lines.
- **Not met:**
  - a project with old issues [can't accept them and hear only about new ones](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/419).
  - nothing says what a new version changes in the rules, so an update can stop a build with no warning.
- **Mismatch:** the Mac app [doesn't check what the command line checks](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/414). It ignores the project's lists of rules, so the two disagree about the same project. That comes from reading the code.
- **Gaps:** no scenario shows the Mac app or the library, two of the [three things the README offers](../README.md#features), nor the version, `ruleIdentifier` and `symbol` that [scripts read from the JSON](../Docs/user/user-guide.md#json). The guides don't mention the CSV and HTML reports.
- **Open question:** [which exit code](https://github.com/Joseph-Cursio/SwiftProjectLint/issues/357) stands for an error.

## How this was measured

Six open source apps by six authors were linted with the release build and no options on 29 December 2026: 3,896 findings, from 123 rules. SwiftUMLStudio has a configuration of its own, which adds its nested packages and leaves out its samples. Without it, it has 386 findings, not 1,418, and Macro Negation 13 in it, not 165. The other five ran with the defaults. Then 70 findings were drawn at random with a fixed seed, two from each of the 8 most frequent rules and one from each of the next 54, and each was read in the source.

- 5 came from rules that only state a fact: 4 functions or closures that could be tested, and 1 closure that can't be yet.
- Of the other 65, 7 were worth fixing, 38 were true but small, or no use to that app, and 20 were wrong.

One reader (an AI agent) judged them once, and nobody who works on those apps was asked, so take the shares as rough. The sample is spread over the rules, so it doesn't give the share of all findings. For the rules in the table below, every finding was checked, not a sample.

<details><summary>The apps, and the rules that were most often wrong</summary>

| App | Commit | Findings |
| --- | --- | --- |
| [Applite](https://github.com/milanvarady/Applite) | `cf9712a` | 407 |
| [clean-architecture-swiftui](https://github.com/nalexn/clean-architecture-swiftui) | `9eca97b` | 84 |
| [ControlRoom](https://github.com/twostraws/ControlRoom) | `9f06362` | 584 |
| [RedditOS](https://github.com/Dimillian/RedditOS) | `525cd24` | 564 |
| [reminders-menubar](https://github.com/DamascenoRafael/reminders-menubar) | `f5330cb` | 839 |
| [SwiftUMLStudio](https://github.com/Joseph-Cursio/SwiftUMLStudio) | `bf2ac3b` | 1,418, with its own configuration |

| Rule | Wrong, of all its findings |
| --- | --- |
| Macro Negation, on Swift 6.4 | 170 of 170 |
| Missing Preview | 71 of 114 |
| ForEach Without ID | 34 of 34 |
| ObservedObject Inline | 21 of 21 |
| Impure Call in View Body | 11 of 11 |
| SwiftLint Suppression, in SwiftUMLStudio | 65 of 73 |

SwiftProjectLint was at `cebaa6fd`. The nine findings of Related Duplicate State Variable are the five in these apps and four in two more of the author's.

</details>
