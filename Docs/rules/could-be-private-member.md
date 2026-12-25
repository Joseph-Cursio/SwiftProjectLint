[← Back to Rules](RULES.md)

## Could Be Private Member

**Identifier:** `Could Be Private Member`
**Category:** Code Quality
**Severity:** Info

### Rationale
Methods and properties with default (`internal`) access that are only used within their declaring file have a wider scope than necessary. Narrowing them to `private` communicates intent, reduces the type's public interface, and lets the compiler optimize.

### Discussion
This is a **cross-file rule**. It scans all project files in two phases:

1. **Collection phase:** Records all non-private member declarations (functions and properties) with their declaring type and file, and records every identifier reference per file.
2. **Analysis phase:** Flags members whose name does not appear in any file other than the one where they are declared.

Because SwiftSyntax has no type resolution, the rule uses a conservative strategy: a member is only flagged when its name is **unique across the entire project** (does not appear in any other file). This avoids false positives from same-named members on different types (e.g., `name` on `Rule` vs `name` on `User`), at the cost of missing common names.

### Scope
- Flags `internal` (default access) functions and properties only referenced in their declaring file
- Does **not** flag members with explicit access modifiers (`private`, `fileprivate`, `public`, `open`, `internal`)
- Does **not** flag `override` members — they implement a superclass requirement
- Does **not** flag `@objc` members — they may be invoked via selectors
- Does **not** flag properties with property wrappers (`@State`, `@Binding`, etc.) — accessed by the SwiftUI framework
- Does **not** flag struct stored properties without default values — these are part of the memberwise initializer and must remain accessible to callers
- Does **not** flag operator conformances (`==`, `<`, `>`) — typically protocol requirements
- Does **not** flag members inside already-private types — they are already inaccessible outside the file
- Does **not** flag local variables inside function bodies, closures, or computed property accessors
- Does **not** flag framework delegate hooks (`body`, `init`, `makeBody`, `sizeThatFits`, `applicationDidFinishLaunching`, `userNotificationCenter`, etc.)
- Does **not** flag members in test files
- Does **not** flag members in example/fixture directories (`ExampleCode/`, `Fixtures/`, `Resources/`, `Examples/`, `Samples/`)
- Does **not** flag members in a file the construction universe leaves out — anything under a `test/`, `tests/` or `validation-test/` folder, a manifest, and a file that is not strict UTF-8. Telling a property-test candidate takes the package purity, which knows none of such a file's types, so this rule, like every rule that reads it, reports nothing there (see [a file the universe leaves out](pure-function-candidate.md#constructions-what-building-a-value-runs)). A reference written in such a file still counts as a use
- Does **not** flag members on types conforming to project-defined protocols — these may be protocol requirements that cannot be private. That includes a conformance written through a composition `typealias` (`struct DiskStore: Store`, with `typealias Store = Saving & Sendable`); read by the alias's own name, `DiskStore.save()` was suggested as `private`, which would not compile

### Testability: what narrowing costs

`private` is not free. A Swift test target reaches its subject with `@testable import`, which
exposes `internal` — and stops there. It does not expose `private` or `fileprivate`. So a
declaration narrowed to `private` **cannot be called by any test**, and `swift-infer` will not
index it as a property candidate either.

That matters here because this rule and [Pure Function Property-Test Candidate](pure-function-candidate.md)
routinely fire **on the same declaration**. A pure helper used only in its own file is exactly what
each of them is looking for:

```
Pricing.swift:8: [Pure Function Property-Test Candidate] `discounted(…)` … a good candidate
Pricing.swift:8: [Could Be Private Member]  'Pricing.discounted' … could be private
```

Both findings are right. Composed, they are advice to test a function and to hide it — and hiding
wins.

So when the member is a property-test candidate, this rule **says so**, and names the resolution.
Telling a candidate takes the purity oracle, so this rule reads the package purity: enabling it
builds the construction universe and the facts (see [when the facts are built](pure-function-candidate.md#constructions-what-building-a-value-runs)).

> `'Pricing.discounted'` is only used in its declaring file and could be private — but it is a
> property-based-test candidate, and `private` puts it beyond `@testable import`, which reaches
> `internal` and no further. Narrowing it means no test can call it.

The finding is **not suppressed**. Least privilege is a real principle and the choice is yours;
what you should not have to do is weigh a cost nobody mentioned. Three ways to resolve it:

| you want | do this |
|---|---|
| the property test | leave it `internal` |
| the narrow scope, and no test | add `private` — the finding is telling you the truth |
| **both** | **extract the logic into a type of its own** — the new type is a small, `internal`, testable surface, and the original type's interface shrinks anyway |

The third is usually the right answer, and it is the same refactor that makes the function easier to
property-test in the first place: a pure function wants to live somewhere it can be reached.

### Non-Violating Examples
```swift
// File: Service.swift
struct Service {
    func fetchData() -> [String] { [] }   // used in Consumer.swift
}

// File: Consumer.swift
struct Consumer {
    private let service = Service()       // used only here, so private

    init() { load() }

    private func load() { print(service.fetchData()) }
}
```

### See Also
For more thorough access-level analysis with full type resolution, consider [Periphery](https://github.com/peripheryapp/periphery). It uses SourceKit's build index to track member references precisely, catching cases this rule misses due to name ambiguity. The tradeoff is it requires a full build step, while this rule runs instantly alongside other SwiftProjectLint checks.

### Violating Examples
```swift
// File: MyView.swift
struct MyView: View {
    func buildAttributedTitle() -> AttributedString { ... }  // only used here
    var body: some View { Text(buildAttributedTitle()) }
}
```

---
