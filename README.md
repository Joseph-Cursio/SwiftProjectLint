# THIS IS AN EXPERIMENT IN VIBE-CODING.
I'm letting AI do nearly all the work in generating code and tests.
I have tested examining rules and simulations out with a real project only a few times.
I've never looked at what the YAML part does (or does not do).
I allowed different AIs to hallucinate the market potential of this experiment.

Many of these rules exist just so I can explore the effects. Some rules are bad ideas, some are poorly implemented, and some are bad ideas poorly implemented. I did not want to pollute SwiftLint with these ideas (and I don't know how to create a custom rule in SwiftLint anyway.)

# Swift Project Linter

A static analysis tool for SwiftUI projects that detects architectural issues, performance problems, and code quality concerns. Parses Swift source files using SwiftSyntax AST visitors to identify anti-patterns across 218 rules in 13 categories.

The origin of this project began with a limitation of SwiftLint: it processes a single file at a time and cannot identify cross-file issues.

Motivating example: I was watching the "Quality Coding" channel on YouTube. Jon Reid had a playlist in which he was exploring TDD with SwiftUI. ALong the way he ended up with a @State variable in a window, and the same @State variable in a child window. The second definition in the child window shadows the first definition, but it is not the same variable. To use the same variable, the child window needs @Binding instead. Jon remarked that this would be a good candicate for a SwiftLint rule. But the child window can be in a different file than the parent window... See [Docs/rules/related-duplicate-state-variable.md](Docs/rules/related-duplicate-state-variable.md)

## Features

- **SwiftSyntax AST Analysis**: Precise, AST-based pattern detection — no regex
- **Cross-File Analysis**: Detects issues spanning multiple files (duplicate state, view hierarchies)
- **218 Lint Rules** across 13 categories
- **Three delivery targets**: macOS app GUI, CLI for CI/CD, and a reusable Core library
- **YAML configuration**: `.swiftprojectlint.yml` for per-project rule customization
- **Inline suppression**: `// swiftprojectlint:disable` comments for per-line control
- **Type-safe rule system**: `RuleIdentifier` enum for all rules and categories
- **Architectural layer enforcement**: Declare layer boundaries in YAML; imports and type references that violate them are flagged
- **Warning-suppression detection**: Flags misuse of `@_disfavoredOverload`, `@retroactive`, `@preconcurrency`, and `@discardableResult`

## Targets

| Target | Type | Description |
|--------|------|-------------|
| `Core` | Library | Thin facade that re-exports all local packages |
| `App` | macOS App | SwiftUI interface with rule selection and results display |
| `CLI` | Executable | Command-line tool for CI/CD integration |

## CLI Usage

```bash
# Analyze a project (text output)
swift run CLI /path/to/project

# JSON output for CI integration
swift run CLI /path/to/project --format json

# Filter by category and severity threshold
swift run CLI /path/to/project --categories stateManagement,performance --threshold error
```

## Rules

218 rules across 13 categories. See [Docs/rules/RULES.md](Docs/rules/RULES.md) for the full reference.

| Category | Rules |
|----------|-------|
| State Management | 12 |
| Performance | 14 |
| Animation | 10 |
| Architecture | 37 |
| Code Quality | 58 |
| Security | 5 |
| Accessibility | 21 |
| Memory Management | 3 |
| Networking | 3 |
| UI Patterns | 7 |
| Modernization | 26 |
| Idempotency | 7 |
| Testability | 15 |

Rules marked **opt-in** are disabled by default and must be explicitly listed under `enabled_only` in `.swiftprojectlint.yml`.

## Architecture

### Package Structure

The project uses six local Swift packages under `Packages/`, with `Core` as a thin umbrella that re-exports them all via `@_exported import`.

```
SwiftProjectLint/
├── Package.swift
├── Sources/
│   ├── Core/              # Thin umbrella re-exporting all local packages
│   ├── App/               # macOS SwiftUI app
│   └── CLI/               # Command-line tool
├── Packages/
│   ├── SwiftProjectLintModels/    # Value types (LintIssue, RuleIdentifier, etc.)
│   ├── SwiftProjectLintVisitors/  # Base visitor infrastructure
│   ├── SwiftProjectLintRegistry/  # Pattern registration and detection engine
│   ├── SwiftProjectLintConfig/    # YAML config, file discovery, suppression
│   ├── SwiftProjectLintRules/     # All rule implementations by category
│   └── SwiftProjectLintEngine/    # Analysis pipeline orchestration
├── Tests/
│   ├── CoreTests/         # Lint rule unit tests
│   ├── AppTests/          # SwiftUI view tests (ViewInspector)
│   └── CLITests/          # CLI integration tests
├── Specs/                 # Living documentation: Gherkin features, run by swift test
└── Docs/
    ├── architecture.md    # Architecture deep-dive
    ├── reference.md       # CLI and configuration reference
    ├── user-guide.md      # User guide
    ├── tutorial.md        # Getting started tutorial
    └── rules/             # Per-rule documentation (one file per rule)
```

### Dependency Graph

```
SwiftProjectLintModels          (no dependencies)
        |
SwiftProjectLintVisitors        (+ SwiftSyntax)
        |
SwiftProjectLintRegistry        (+ SwiftSyntax)
    |           |
SwiftProjectLintConfig      SwiftProjectLintRules
    (+ Yams, SwiftSyntax)       (+ SwiftSyntax)
        |           |
SwiftProjectLintEngine
        |
       Core  <--  App / CLI
```

### Analysis Pipeline

```
1. File Discovery       -> FileAnalysisUtils finds all .swift files
2. Pre-scans            -> Collect cross-file type metadata
3. Per-file analysis    -> Concurrent task group, one task per file:
       Parser.parse()            parse source into AST
       SourcePatternDetector     run visitors against the AST
       InlineSuppressionFilter   remove suppressed issues
4. Cross-File Analysis  -> CrossFileAnalysisEngine detects multi-file issues
5. Configuration        -> Apply severity overrides and path exclusions
```

## Build & Test

```bash
# Build
swift build

# Run all tests
swift test

# Everything to pass before a push: SwiftLint, build, unit tests, specs, unused imports,
# SwiftLint's other analyzer rules, self-lint, doc drift. Needs SwiftLint, and
# https://github.com/Joseph-Cursio/SwiftLintConfig cloned beside this repo.
Scripts/check.sh

# Run a specific test suite
swift test --filter CoreTests.ArchitectureFatViewTests

# Run a specific test method
swift test --filter "CoreTests.ArchitectureFatViewTests/testFatViewDetection"

# Run with code coverage
swift test --enable-code-coverage
```

## Configuration

Create `.swiftprojectlint.yml` in your project root:

```yaml
# Disable specific rules
disabled_rules:
  - "Missing Documentation"
  - "TODO Comment"

# Or run only specific rules (mutually exclusive with disabled_rules)
enabled_only:
  - "Hardcoded Secret"
  - "Force Unwrap"
  - "Missing Accessibility Label"

# Exclude paths from all rules
excluded_paths:
  - "Tests/"
  - "Generated/"

# Per-rule overrides
rules:
  "Fat View":
    severity: info
  "Force Try":
    excluded_paths:
      - "LegacyViews/"

# Architectural layer boundaries — a map keyed by layer name
architectural_layers:
  domain:
    paths:
      - "Domain/"
    forbidden_imports:
      - CoreData
      - SwiftData
      - UIKit
      - SwiftUI
    forbidden_types:
      - URLSession
      - UserDefaults
      - NSManagedObject
    allowed_imports:        # optional: any other import is reported
      - Foundation
    may_depend_on: []       # optional: see the Layer Dependency rule
  presentation:
    paths:
      - "ViewModels/"
    forbidden_imports:
      - CoreData
    may_depend_on:
      - domain
```

## Inline Suppression

```swift
// swiftprojectlint:disable:next force-try
let data = try! Data(contentsOf: url)

let threshold = 42 // swiftprojectlint:disable:this magic-number

// swiftprojectlint:disable force-try force-unwrap
let a = try! loadConfig()
let b = result!
// swiftprojectlint:enable force-try force-unwrap
```

## Severity Levels

- **Error**: Critical issues (e.g., hardcoded secrets, synchronous network calls)
- **Warning**: Issues that should be addressed (e.g., fat views, force unwrap, variable shadowing)
- **Info**: Style suggestions and best practices

## Dependencies

- [swift-syntax](https://github.com/apple/swift-syntax) `603.0.2` — AST parsing
- [swift-argument-parser](https://github.com/apple/swift-argument-parser) `1.3.0+` — CLI
- [ViewInspector](https://github.com/nalexn/ViewInspector) `0.9.5+` — SwiftUI view testing
- [SwiftGherkin](https://github.com/Joseph-Cursio/SwiftGherkin) `0.1.0+` — runs the feature files in `Specs/` (tests only)
- [Yams](https://github.com/jpsim/Yams) `5.0.0+` — YAML config parsing

## Documentation

- [Specs/](Specs/README.md) — What the linter does, as Gherkin scenarios that run as tests
- [Docs/rules/RULES.md](Docs/rules/RULES.md) — Full rule reference
- [Docs/user/user-guide.md](Docs/user/user-guide.md) — User guide
- [Docs/architecture.md](Docs/architecture.md) — Architecture deep-dive
- [Docs/user/reference.md](Docs/user/reference.md) — CLI and configuration reference
- [Docs/user/tutorial.md](Docs/user/tutorial.md) — Getting started tutorial

## License

This project is for educational and demonstration purposes. Feel free to use and modify for your own projects.
