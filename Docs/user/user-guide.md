# SwiftProjectLint User Guide

SwiftProjectLint is a static analysis tool for SwiftUI projects. It uses SwiftSyntax to parse your Swift source files into an abstract syntax tree and then runs specialized visitors across that tree to detect anti-patterns, architectural issues, and code quality problems.

---

## Installation

SwiftProjectLint is distributed as a Swift Package. Clone the repository and build the CLI tool:

```bash
git clone https://github.com/Joseph-Cursio/SwiftProjectLint.git
cd SwiftProjectLint
swift build -c release
```

The compiled binary is at `.build/release/CLI`. Copy it somewhere on your `PATH` or invoke it directly.

---

## Basic Usage

Point the tool at any Swift project directory:

```bash
swiftprojectlint /path/to/MyApp
```

It will recursively find all `.swift` files, analyze them, and print a report to stdout. The exit code is `0` when no issues at or above the threshold are found, non-zero otherwise — making it suitable for CI scripts.

### Running from the Project Root

```bash
cd /path/to/MyApp
swiftprojectlint .
```

---

## Output Formats

### Text (default)

Human-readable output grouped by severity:

```
ExampleView.swift:14 [Warning] Force Try: Avoid force try expressions that can crash at runtime.
  → Use do/catch to handle errors gracefully.
```

### JSON

Machine-readable output for integration with other tools:

```bash
swiftprojectlint /path/to/MyApp --format json
```

```json
{
  "issues" : [
    {
      "category" : "codeQuality",
      "kind" : "defect",
      "locations" : [
        {
          "filePath" : "ExampleView.swift",
          "lineNumber" : 14
        }
      ],
      "message" : "Force Try: Avoid force try expressions...",
      "ruleIdentifier" : "forceTry",
      "ruleName" : "Force Try",
      "severity" : "warning",
      "suggestion" : "Use do/catch to handle errors gracefully."
    }
  ],
  "schemaVersion" : 1,
  "summary" : {
    "errorCount" : 0,
    "infoCount" : 0,
    "totalIssues" : 1,
    "warningCount" : 1
  },
  "tool" : {
    "name" : "SwiftProjectLint",
    "version" : "1.1.0"
  }
}
```

- `schemaVersion` changes whenever a field is added, removed or changes meaning.
- `tool.version` is the release that wrote the report, the same string `--version` prints.
- `ruleIdentifier` is the rule's case name, stable when its display name (`ruleName`) is edited.
- `kind` is `census` for rules whose findings state a fact about the code rather than claim something is wrong (the property-test candidates and `impureClosureInventory`); any suggestion they carry is optional. Every other rule is `defect`: each finding claims something is wrong at that place.
- `symbol` appears when the rule names the declaration a finding is about.

---

## Filtering by Category

Analyze only specific rule categories using `--categories`:

```bash
swiftprojectlint /path/to/MyApp --categories stateManagement performance
```

Available categories: `stateManagement`, `performance`, `animation`, `architecture`, `codeQuality`, `security`, `accessibility`, `memoryManagement`, `networking`, `uiPatterns`, `modernization`.

---

## Exit Code Threshold

Control the severity that triggers a non-zero exit code:

```bash
# Fail only on errors (default: fail on warnings and above)
swiftprojectlint /path/to/MyApp --threshold error

# Fail on any issue including info
swiftprojectlint /path/to/MyApp --threshold info
```

---

## Configuration File

Place a `.swiftprojectlint.yml` file in your project root to persist configuration. It is loaded automatically. See the [Reference Guide](reference.md) for the full schema.

Quick example:

```yaml
disabled_rules:
  - "Print Statement"
  - "Missing Documentation"

excluded_paths:
  - "Tests/"
  - "Generated/"

rules:
  "Hardcoded Strings":
    severity: info
    excluded_paths:
      - "Resources/"
```

---

## Inline Suppression

Suppress individual violations directly in source code using comments, similar to SwiftLint:

```swift
// swiftprojectlint:disable:next force-try
let data = try! Data(contentsOf: url)

let threshold = 42 // swiftprojectlint:disable:this magic-number

// swiftprojectlint:disable force-try force-unwrap
let a = try! loadConfig()
let b = result!
// swiftprojectlint:enable force-try force-unwrap
```

**Directives:**

| Directive | Effect |
|-----------|--------|
| `// swiftprojectlint:disable rule-name` | Suppress from this line forward |
| `// swiftprojectlint:enable rule-name` | Re-enable a suppressed rule |
| `// swiftprojectlint:disable:next rule-name` | Suppress the next line of code only (blank lines and comments are skipped) |
| `// swiftprojectlint:disable:this rule-name` | Suppress this line only |

Put `disable:this` at the end of the line of code it is for. The others go on a line of their own, and are ignored after code.

Rule keys are the doc file name under `Docs/rules/` — the lowercased display name with
spaces replaced by hyphens, which is not always the spelling you would guess
(`legacy-observableobject`, not `legacy-observable-object`). A name that matches no rule
suppresses nothing and is reported on stderr with the key it probably meant. See
[reference.md](reference.md#getting-the-spelling-right).

Omit the rule name to target all rules. Multiple rule names can appear space-separated on one line. Rule names use kebab-case (e.g. `force-try`, `magic-number`, `fat-view-detection`).

---

## What Gets Skipped Automatically

SwiftProjectLint never analyzes:

- Build output: `.build/`, `DerivedData/`
- Dependencies: `.swiftpm/`, `Pods/`, `Carthage/`
- Version control: `.git/`, `.hg/`, `.svn/`
- Node modules: `node_modules/`
- Hidden files and folders: any name that starts with `.`
- Nested Swift packages: directories containing their own `Package.swift` (unless `include_nested_packages` is on)
- Generated files: `.pb.swift`, `.generated.swift`, or files whose first five lines say so, in upper or lower case: `DO NOT EDIT`, `Code generated`, `Generated from`, `Generated by`, `Auto-generated`, `Autogenerated` or `This file was automatically generated`

---

## macOS App

In addition to the CLI, the project includes a native macOS app (`Sources/App/`) with a SwiftUI interface for interactive analysis. Open the package in Xcode and run the `App` scheme to use it.
