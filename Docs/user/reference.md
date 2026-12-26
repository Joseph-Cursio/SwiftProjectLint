# SwiftProjectLint Reference Guide

---

## CLI

### Synopsis

```
swiftprojectlint <project-path> [options]
```

### Arguments

| Argument | Description |
|----------|-------------|
| `<project-path>` | Path to the Swift project directory to analyze. Required. |

### Options

| Option | Values | Default | Description |
|--------|--------|---------|-------------|
| `--format` | `text`, `json` | `text` | Output format. |
| `--threshold` | `error`, `warning`, `info` | `warning` | Minimum severity that causes a non-zero exit code. |
| `--categories` | See below | all | One category name. **Repeat the flag or comma-separate** for several: `--categories a,b` or `--categories a --categories b`. Restricts analysis to those categories. |
| `--config` | file path | `.swiftprojectlint.yml` in project root | Path to a configuration file. |
| `--target-type` | `auto`, `app`, `library` | `auto` | Whether the analyzed code is an app target or a library (see [Target Type](#target-type)). `auto` treats a directory containing `Package.swift` as a library and everything else as an app. |
| `--include-nested-packages` | — | off | Analyze nested first-party Swift packages instead of skipping them (see [Nested Packages](#nested-packages)). Overrides `include_nested_packages` in the config when present. |
| `--version` | — | — | Print the version number and exit. |
| `--help` | — | — | Print usage information and exit. |

### Category Names

Used with `--categories`:

| Name | Description |
|------|-------------|
| `stateManagement` | Property wrappers, duplicate state, state ownership |
| `performance` | Expensive view body operations, ForEach misuse, large views |
| `animation` | Deprecated APIs, excessive springs, animation anti-patterns |
| `architecture` | MVVM, dependency injection, coupling |
| `codeQuality` | Magic numbers, hardcoded strings, force try/unwrap, naming |
| `security` | Hardcoded secrets, unsafe URLs |
| `accessibility` | Missing labels/hints, color contrast, font sizes |
| `memoryManagement` | Retain cycles, large objects in state |
| `networking` | Missing error handling, synchronous calls |
| `uiPatterns` | Navigation structure, previews, styling consistency |
| `modernization` | Deprecated APIs, legacy concurrency patterns |
| `idempotency` | Effect-annotation contracts, retry-context safety, idempotency-key routing |

### Exit Codes

| Code | Meaning |
|------|---------|
| `0` | No issues at or above the threshold |
| `1` | One or more issues at or above the threshold |
| `2` | Invalid arguments |

### Output Order

Findings are emitted in a fixed order — by file path, then line number, then rule name — in every
format. Two runs over unchanged sources produce byte-identical output, so a report can be diffed
against an earlier one to see what a change actually fixed:

```bash
swiftprojectlint /path/to/MyApp > before.txt
# ...make a change...
swiftprojectlint /path/to/MyApp > after.txt
diff before.txt after.txt
```

Analysis itself is concurrent, so this ordering is applied to the results rather than being a
by-product of the order files happened to finish in.

### Examples

```bash
# Analyze with defaults
swiftprojectlint /path/to/MyApp

# JSON output, fail only on errors
swiftprojectlint /path/to/MyApp --format json --threshold error

# Analyze only state management and security rules
swiftprojectlint /path/to/MyApp --categories stateManagement,security

# The flag may also be repeated, and the path may go anywhere. The old
# space-separated form (`--categories stateManagement security`) no longer
# parses: it consumed the path as a category name when the path came last.
swiftprojectlint --categories stateManagement --categories security /path/to/MyApp

# Use a custom config file
swiftprojectlint /path/to/MyApp --config ~/configs/strict.yml
```

---

## Configuration File

Place `.swiftprojectlint.yml` in the project root. It is loaded automatically. Pass `--config` to use a different location.

### Full Schema

```yaml
# Disable specific rules entirely.
# Values are the rule's display name (see Docs/rules/RULES.md).
# Mutually exclusive with enabled_only; disabled_rules takes precedence if both appear.
disabled_rules:
  - "Print Statement"
  - "Missing Documentation"

# Run only these rules. All others are skipped.
# Mutually exclusive with disabled_rules.
# Listing only rules that read no package purity makes the run faster.
# See "Narrow Runs" below.
enabled_only:
  - "Force Try"
  - "Force Unwrap"
  - "Hardcoded Secret"

# Exclude file path patterns from all rules.
# Matched against the path relative to the project root.
# Supports: plain substrings, glob patterns (*), and **/ prefix globs.
excluded_paths:
  - "Tests/"
  - "Generated/"
  - "**/*Mocks.swift"

# Exclude files by name, wherever they appear in the tree.
# Matched against the file's basename only, and compared exactly —
# no substring or glob matching. See "Excluded Filenames" below.
excluded_filenames:
  - "Deprecations.swift"
  - "Constants.swift"

# Analyze nested first-party Swift packages (directories with their own
# Package.swift) in the same run instead of skipping them. Default: false.
# See "Nested Packages" below for the trade-offs.
include_nested_packages: false

# Architectural layers, read by Architectural Boundary and Layer Dependency.
# Each layer maps path prefixes to what its files may not use. A layer with
# no paths is ignored; files outside every layer are never judged. When a file
# matches several layers, the longest matching path wins.
# See Docs/rules/architectural-boundary.md and Docs/rules/layer-dependency.md.
architectural_layers:
  domain:
    paths: ["Domain/", "UseCases/"]
    forbidden_imports: ["CoreData", "UIKit", "SwiftUI"]   # these modules are reported
    forbidden_types: ["URLSession", "UserDefaults"]       # these type names are reported
    allowed_imports: ["Foundation"]   # optional allowlist: any other import is reported;
                                      # [] allows none, omitting the key sets no allowlist
    may_depend_on: []                 # optional: the other layers this one may reference;
                                      # omitting the key leaves the layer unchecked by Layer Dependency
  presentation:
    paths: ["Presentation/"]
    may_depend_on: ["domain"]

# Which frameworks' call classifications the idempotency rules may use.
# Absent (the default): every framework is active, each one only in files that
# import its module. A list: only the listed frameworks are active. Names are
# module names: Foundation, NIOCore, AWSLambdaEvents, AWSLambdaRuntime, Logging,
# os, Metrics, FluentKit, Hummingbird, Vapor, ComposableArchitecture,
# HttpPipeline, and SwiftConcurrency (active without an import, since no such
# module exists). Leave one out to stop its names classifying, e.g. a project's
# own `class Counter` read as Metrics' observational counter.
enabled_framework_allowlists:
  - "Foundation"
  - "NIOCore"
  - "Logging"

# Per-rule overrides: change severity or exclude specific paths for a single rule.
rules:
  "Fat View":
    severity: info                  # error | warning | info

  "Hardcoded Strings":
    severity: warning
    excluded_paths:
      - "Resources/"
      - "Localizable/"

  "Force Try":
    excluded_paths:
      - "LegacyViews/"
```

### Path Matching Rules

The top-level `excluded_paths` and a rule's own read a pattern the same way:

| Pattern | Behavior |
|---------|----------|
| `Tests/` | Substring match — excludes any path containing `Tests/` |
| `Sources/*Mocks.swift` | Glob match against the full relative path. A `*` also matches `/`, so it reaches into subfolders |
| `**/*Mocks.swift` | Strip `**/`, then glob match against the filename only |

A pattern with a `*` has to match a file. Matching only a folder leaves nothing out: write `Mocks/`, not `**/Mocks`.

### Target Type

A few rules assume the single-target app model. `public-in-app-target` is the
clearest: in an app, a `public` declaration is over-exposure, because nothing
outside the target can consume it; in a library, `public` **is** the API. The same
declaration is a finding in one and the point of the code in the other.

By default (`--target-type auto`) the tool looks for a `Package.swift` in the
directory you point it at. That answers correctly for a Swift package linted at its
root, and says "app" for everything else — including two cases where it is wrong:

- a **framework or library target in an Xcode project**, which has no manifest at all
- a **package linted from a subdirectory**, where the manifest sits further up

In both, every `public` in a deliberately public API is flagged. Pass
`--target-type library` to state the answer instead:

```bash
swift run CLI /path/to/MyFramework --target-type library
```

`--target-type app` forces the opposite, keeping app-only rules on even when a
`Package.swift` is present — useful for an executable package where `public` really
is unnecessary.

The flag only overrides this app-versus-library judgement. It does not change which
files are discovered, and it is independent of nested-package handling below.

### Excluded Filenames

`excluded_paths` answers "where": everything under `Generated/`, or — through its
`**/` form — everything matching a filename glob. `excluded_filenames` answers a
narrower question: *this filename, wherever it appears*.

```yaml
excluded_filenames:
  - "Deprecations.swift"
  - "Constants.swift"
```

Matching is against the file's **basename only** and is **exact**. `"Constants"`
excludes nothing, and neither does `"Sources/Alpha/Constants.swift"` — a path
pattern belongs in `excluded_paths`.

Reach for it when the same filename recurs across a tree and the violations in it
are intended wherever it appears. Listing directories would mean enumerating them
all and revisiting the list whenever one is added.

An excluded file is excluded from **reporting**, not from **evidence**. Cross-file
rules reason about whole-project usage, so the file is still parsed and still
counts as a use — otherwise a type referenced only from `Constants.swift` would
start looking unused. This is the same treatment `excluded_paths` gets.

### Nested Packages

By default, any subdirectory containing its own `Package.swift` is treated as a
separate Swift package and skipped — you lint it by pointing the tool at that
directory. This keeps un-owned third-party code out of your results and lets each
package apply its own configuration.

Set `include_nested_packages: true` (or pass `--include-nested-packages`) to keep
those packages in scope for the parent run instead. This is useful when your app
is split into first-party local packages and you want **cross-file** rules to
correlate declarations that live on opposite sides of a package boundary (for
example, a base type in a `Core` package and a test double in the app target).

Trade-offs to be aware of when enabling it:

- **Resolved dependencies stay excluded.** Build/dependency directories
  (`.build`, `Pods`, `Carthage`, …) are pruned first, so third-party code you
  don't own is still skipped. If you *vendor* third-party packages as source,
  exclude them with `excluded_paths`.
- **One configuration governs everything.** Nested packages are linted under the
  parent's configuration, not their own `.swiftprojectlint.yml`.
- **Avoid double-reporting.** If CI already lints each package at its own root,
  enabling this in the parent run will report their files twice.

### Opt-In Rules

These rules are **off by default** and must be listed under `enabled_only` to run:

| Rule | Reason |
|------|--------|
| `Flag Optional Pair State` | A refactor suggestion: the flag + optional pairs it finds are usually not buggy |
| `Mutually Exclusive Presentation State` | A refactor suggestion: UI modality already keeps "two modals at once" unreachable |
| `Redundant Derived Property` | A refactor suggestion: make a stored string derived from sibling fields a computed property |
| `Wide Reach-Through` | A wide but legitimate aggregate (a parsed manifest, a decoded response) still fires |
| `Duplicate Struct Shape` | Some structurally identical types are kept apart on purpose (a wire DTO vs. a domain model) |
| `Shared Domain-Enum Field` | Two types may share a domain enum yet be kept apart on purpose |
| `Primitive Bypassing Its Domain Type` | Value types are matched as text, so common ones (`Bool`, `Int`) can match by coincidence |
| `Primitive Named For Its Domain Type` | The name heuristic has a false-positive tail; separate so the keying rule can be adopted alone |
| `Scattered Enum Mapping` | Matched by case name, so two unrelated enums sharing 3+ case names can group |
| `Duplicate Enum Mapping` | Implicit-member values (`.red`) are compared as bare text, even across result types |
| `Parallel Enum Shape` | Distinct domains can share case names (a compass and a wind direction) |
| `Could Adopt Protocol` | Two unrelated concepts can share a property set |
| `Unused Protocol Requirement` | Calls are resolved by name, not type, and any value it cannot follow silences the protocol; its precision has been read only on the author's projects |
| `Hoistable Conformer Member` | A deliberately type-specific implementation that only *looks* identical may be flagged |
| `Hoistable Sequence Operation` | A heuristic, not a proof: a member set can match a protocol by coincidence |
| `Magic Layout Number` | Inline layout numbers like `.padding(16)` are idiomatic SwiftUI; enable it to enforce design tokens |
| `Hardcoded Strings` | False positives with String Catalogs (`.xcstrings`) — localization keys look like hardcoded text |
| `Non-Actor Agent Suffix` | Many codebases give plain classes agent-noun names intentionally and without confusion |
| `Protocol Naming Suffix` | Team naming convention; Swift's guidelines name a role-noun protocol `OrderStore`, not `OrderStoreProtocol` |
| `Test Missing Require` | A test-style rule (`try #require` over a trapping `!`, `try!` or `as!`), opt-in like its two siblings |
| `Test Missing Assertion` | A "does it crash" test is occasionally intentional (setup that must not throw) |
| `Test Missing Expect` | Enforces the design-by-contract style (`#require` and `#expect` in every test), which not every team uses |
| `Missing Dynamic Type Support` | `.lineLimit(1)` is legitimate in many UI designs |
| `Decorative Image Missing Trait` | Determining "decorative" from AST alone is heuristic |
| `Animation Without Reduce Motion` | Most views animate and few consult Reduce Motion, so a first run would be buried in findings |
| `Unlabeled Control` | `Slider(value:in:)` is the ordinary spelling, so it would fire across most codebases |

### Precedence

1. `disabled_rules` takes precedence over `enabled_only` if both keys appear and `disabled_rules` names at least one known rule (the `enabled_only` key is then ignored). Unknown names are dropped first, so a `disabled_rules` list of only unknown names leaves `enabled_only` in force.
2. CLI `--categories` further restricts whatever the config file produces.
3. Swift Package projects automatically disable `Public in App Target`.
4. Executable targets in Swift Packages automatically exclude `Print Statement` for their source paths.

### Configuration Warnings

The CLI checks the configuration file before the run and writes a warning to stderr for each mistake that changes which rules run. None of them stops the run, and the results go to stdout as usual:

- **A rule name that matches no rule**, under `disabled_rules`, `enabled_only` or `rules:`. The name is ignored, and the warning suggests the rule it probably meant (`magic-number` → `Magic Number`).
- **An `enabled_only` that names no known rule**, including `enabled_only:` with nothing after it, or one listing only `Unknown` or `File Parsing Error` (identifiers the linter uses internally, not rules). It runs no rules at all, so the run reports nothing and exits 0.
- **`enabled_only` beside a `disabled_rules` that names a known rule**: `enabled_only` is ignored (see Precedence above).
- **A rule list written as one string** (`disabled_rules: "Magic Number"`), which is read as an empty list.
- **A file passed with `--config` that does not exist, or a file that is not valid YAML or not a mapping.** The default configuration is used instead. A file holding only comments, or only `---`, is an empty configuration and draws no warning.

A removed rule's name is reported like any other unknown name, so a configuration that still lists it says so instead of quietly checking less.

### Narrow Runs

Eleven rules read the *package purity* — what constructing each of the project's types runs: Pure
Function Property-Test Candidate, Pure Closure Property-Test Candidate, Pure Mutator Property-Test
Candidate, Missing Equatable on Pure Function Result, Impure Closure Inventory, Extractable Total
Kernel, Unreachable Effect Closure, Could Be Private, Could Be Private Member, Direct Instantiation
and Concrete Type Usage. Building it means walking every Swift file the root
compiles, parsing the manifests of the nested packages it depends on, parsing the files no run
reports on — generated files, and nested packages left out of scope — and resolving the whole
package, which is a large share of a narrow run's time. (Files under `excluded_paths` are parsed
either way: cross-file rules read them as evidence.)

A run that executes none of the eleven skips all of that: `enabled_only` listing only other rules,
`disabled_rules` naming all eleven, or a `--categories` selection that contains none of them, such as
`--categories security`. A run that executes any of them builds it, so a default run always does:
all eleven are on by default. The findings do not depend on it. A run that skips the work reports
exactly what the full run would. (Every run still scans each nested manifest's text for a default
`MainActor` isolation setting, which the main-actor rules use; that is a text search, not a parse.)

The rules that read the package purity report nothing on a file whose types it leaves out: anything
under a `test/`, `tests/` or `validation-test/` folder, any file named `Package.swift` or
`Package@swift-*.swift`, and a file that is not strict UTF-8. They would judge such a file without the
types it declares, and building a type they do not know looks pure. Every other rule reports on
those files as usual. A file under one of those folders is still judged when a production link
points to it, even a link under `excluded_paths`. See
[Pure Function Property-Test Candidate](../rules/pure-function-candidate.md#constructions-what-building-a-value-runs).

---

## Inline Suppression

Suppress violations directly in source using structured comments.

### Syntax

```swift
// swiftprojectlint:disable rule-name [rule-name ...]
// swiftprojectlint:enable rule-name [rule-name ...]
// swiftprojectlint:disable:next rule-name [rule-name ...]
// swiftprojectlint:disable:this rule-name [rule-name ...]
```

### Directives

| Directive | Scope |
|-----------|-------|
| `disable` | From this line to the next matching `enable`, or end of file |
| `enable` | Closes a `disable` region opened earlier in the same file |
| `disable:next` | The next line of code after the comment. Blank lines and comments of every kind, doc comments included, are skipped |
| `disable:this` | The line containing the comment. Write it at the end of the line it is for |

`disable:this` can follow code. The other three need a line of their own, and are ignored at the end of a line of code: a `disable` there most likely means that line, and would otherwise hide the rest of the file.

```swift
let threshold = 42 // swiftprojectlint:disable:this magic-number
```

Only a comment that starts with exactly `// swiftprojectlint:`, with one space after the slashes, counts. The same text inside a string, or inside a `/* */` comment, suppresses nothing.

### Rule Name Format

Rule names in suppression comments use **kebab-case** derived from the rule's display name:

| Display name | Suppression key |
|---|---|
| `Force Try` | `force-try` |
| `Magic Number` | `magic-number` |
| `Fat View Detection` | `fat-view-detection` |
| `Missing Accessibility Label` | `missing-accessibility-label` |

The general pattern: lowercase the display name and replace spaces with hyphens. Existing hyphens are preserved (e.g. `Non-Actor Agent Suffix` → `non-actor-agent-suffix`).

### Multiple Rules

Space-separate multiple rule names on one directive:

```swift
// swiftprojectlint:disable:next force-try force-unwrap
```

### Suppress All Rules

Omit the rule name to target every rule:

```swift
// swiftprojectlint:disable
// ... suppressed block ...
// swiftprojectlint:enable
```

### An unrecognised rule name suppresses nothing, and says so

A directive whose names all fail to resolve targets **no** rule:

```swift
// swiftprojectlint:disable:next totally-fictional-rule
try! riskyCall()          // still reported
```

and the run writes a notice to stderr naming the file, the line, the token, and the
key it thinks you meant:

```
Warning: 1 suppression comment names a rule that does not exist.
  Sources/App/Model.swift:28: unknown rule 'legacy-observable-object' — did you mean
  'legacy-observableobject'? This directive now suppresses nothing.
```

A name that resolves alongside one that doesn't still works: the resolved rules are
suppressed, the unknown one is reported. That keeps a file naming a rule from a newer
build working on an older one, which is why unknown names are ignored rather than fatal.

**This used to be the opposite.** An empty rule set meant "all rules", and a directive
whose every name failed to resolve produced an empty set — so it silenced *everything*
on its target line, silently. Five such comments existed in this repository, and one of
them was hiding [SwiftProjectLint Suppression](../rules/swiftprojectlint-suppression.md),
the rule whose whole job is to report suppression comments.

### Getting the spelling right

The key is the lowercased display name with spaces replaced by hyphens — which is the
doc file name under `Docs/rules/`. It is **not** always what you would guess: the display
name decides where the hyphens fall, so `Legacy ObservableObject` gives
`legacy-observableobject`, not `legacy-observable-object`. 26 of the 208 keys differ from
the kebab-case of the rule's own identifier this way.

Both real mistakes found in this codebase were hyphen placement alone, which is why the
notice above can suggest an exact key rather than a near miss.

### Scope

Inline suppression applies to the line an issue is reported on, cross-file issues included. A cross-file rule reports in one file, so its directive goes there: for `Related Duplicate State Variable`, on the child view's declaration.

---

## Rule Reference

See [Docs/rules/RULES.md](../rules/RULES.md) for the complete list of rules organized by category, with links to per-rule documentation.

Each rule doc includes:
- Display name and identifier
- Category and default severity
- Rationale
- Discussion of detection logic
- Non-violating and violating code examples
