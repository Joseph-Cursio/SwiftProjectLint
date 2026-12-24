[← Back to Rules](RULES.md)

## Preconcurrency Conformance

**Identifier:** `Preconcurrency Conformance`
**Category:** Code Quality
**Severity:** Warning

### Rationale

`@preconcurrency` exists to ease migration of code that predates Swift Concurrency. On an `import` statement, it softens isolation errors from a third-party library that hasn't adopted `Sendable` annotations yet — a legitimate use outside your control.

On a **conformance of your own type**, it grandfathers in isolation errors that belong to you. Those errors are not noise — they point to real actor isolation or `Sendable` problems in your design. Silencing them delays the fix and leaves potential data races unaddressed.

### Discussion

`PreconcurrencyConformanceVisitor` distinguishes the two forms:

| Form | Flagged? |
|---|---|
| `@preconcurrency import SomeLegacySDK` | No — legitimate third-party migration aid |
| `final class MyType: @preconcurrency Store`, and the same on a struct, an enum or an actor | Yes |
| `extension MyType: @preconcurrency Store` where `MyType` is project-defined | Yes |

Each conformance with the attribute is reported, on its own line. To suppress one, put the `disable:next` comment directly above that line.

Whose protocol it is makes no difference to the rule. If a library's protocol refines `Sendable`, though, a conformance to it can't be isolated to an actor. When the member also needs the actor's state, what is left is a `nonisolated` member with `MainActor.assumeIsolated`, or keeping the attribute and suppressing the finding.

For extensions, detection uses `knownLocalTypeNames`, a project-wide pre-scan of all class, struct, enum, and actor declarations. If the extended type is found in that set, it's yours to fix.

```swift
// Before — silences isolation errors you own. A call from another thread traps in Swift 6 mode, and just runs in Swift 5 mode
@MainActor
final class MyViewModel: @preconcurrency Store {
    func load() {}
}

// After — the conformance is on the main actor too, and the compiler checks it (Swift 6.2)
@MainActor
final class MyViewModel: @MainActor Store {
    func load() {}
}

// Or — the member can be called from anywhere
@MainActor
final class MyViewModel: Store {
    nonisolated func load() {}
}
```

A conformance on the main actor can only be used there. An actor's conformance can't be isolated to a global actor: make its members `nonisolated`, or the protocol's requirements `async`.

### Not Flagged

```swift
// Import form — third-party SDK, legitimate
@preconcurrency import SomeLegacySDK

// Conformance of a type not recognized as local (treat as third-party)
extension ExternalLibraryType: @preconcurrency MyProtocol {}

// The attribute has no effect here, and the compiler says so
struct Settings: @preconcurrency Sendable {}

// On the declaration itself — eases the type's own callers, and silences nothing in it
@preconcurrency @MainActor
final class MyController {}
```

### Scope

This rule is most precise for **single-target monoliths** where all types are visible to the pre-scan. An extension is missed when its type's name isn't in `knownLocalTypeNames`:

- a type of another package that the run doesn't include;
- a name that is qualified with its module (`extension MyApp.ViewModel`), or a type alias.

The pre-scan compares names only. An extension of a library's type is reported if the project has a type of the same name, such as a nested `Data` of its own.

---
