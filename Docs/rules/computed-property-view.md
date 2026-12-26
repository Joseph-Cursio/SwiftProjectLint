[<- Back to Rules](RULES.md)

## Computed Property View

**Identifier:** `Computed Property View`
**Category:** Architecture
**Severity:** Warning (Info if `@ViewBuilder` is present)

### Rationale
Computed properties that return `some View` are a common pattern for breaking up `body`, but they defeat SwiftUI's structural identity. SwiftUI can only diff views at the `body` boundary; sub-views expressed as computed properties get re-evaluated on every parent update with no diffing. Separate `struct` views give SwiftUI a stable identity boundary and can independently hold `@State`.

### Discussion
`ComputedPropertyViewVisitor` inspects `VariableDeclSyntax` nodes inside types that conform to `View`
(or have a `var body: some View` property), and considers any computed property other than `body`
whose type annotation is `some View`. Properties annotated with `@ViewBuilder` are reported at
`.info` severity since they at least get result-builder behaviour, though they still lack a stable
identity boundary.

**It does not report all of them.** The mechanism above is real but its benefit is *conditional*,
and the rule used to report it unconditionally — 341 findings across nine repositories, of which a
hand audit found many that could not benefit at all. Four gates now stand between a property and a
finding, and every one of them was measured against a 26-repository corpus rather than argued for.

**The corpus count is 0.** 341 → 63 by narrowing, then 63 → 0 in one pass across seven
repositories: the toolbar half of Gate 2 removed 6 and the whole of Gate 4 removed 5, all 11 the
rule's fault; **48** properties were extracted into `View` structs or inlined at their call sites;
and **4** were declined in place, each with a written reason and a `swiftprojectlint:disable:next`
marker. No other rule's count moved in any of the seven, so the refactoring introduced nothing.

The split is worth reading beside the four rules worked before this one, which averaged about half
their findings being the rule's fault. Here it is **17%** — the lowest yet — and the reason is that
this rule had already been narrowed four times before anyone applied it.

#### Gate 1 — the property must take a narrower input than its parent

A child `View` only skips an update when its inputs are *narrower* than its parent's. Extract
`SummaryRow(issue:)` out of a view that re-renders whenever `issue` changes and the child re-renders
in lockstep: the same work, one more type.

So a property is reported only when its transitive dependency on the enclosing type's stored inputs
is a **strict subset** of them. A view with no inputs yields nothing — its value already compares
equal to itself, so SwiftUI can skip it unaided.

Dependencies are followed **transitively** through the type's other computed properties: a property
that reads nothing itself but calls one that reads `isExpanded` depends on `isExpanded`. Without
that, every wrapper property looks input-free and all of them fire.

A dependency is an input the property reads, bare or through `self`. A key-path component or
another value's member that shares an input's name is not one: in `List(messages, id: \.title)`
or `Text(message.title)`, `title` is the message's. Counting it made such a property look as if it
read every input, so the one most worth extracting went unreported.

This is a *necessary* condition for the diffing benefit, not a sufficient one — a two-line `Text`
gains little either way — but it is the condition the rule can check. A property depending on four
of five inputs still passes and its benefit is marginal; no threshold has a principled defence, so
none was invented.

#### Gate 2 — containers that decompose their contents are left alone

Two families, one argument. `confirmationDialog(actions:)`, `alert(actions:)` and `Menu(content:)`
read a *collection of buttons* out of the closure they are handed. `ToolbarItem(content:)`,
`ToolbarItemGroup(content:)` and `.toolbar` read a *collection of toolbar items* out of theirs. In
both cases a `View` struct wrapping the contents is a container the API is not specified to accept,
so following this rule there could change **what the app does** rather than only how it redraws.
These are the shapes with that risk, and they are now silent.

The toolbar half is visible in the corpus rather than argued. `ViolationInspectorView` composes
five properties into one `ToolbarItemGroup`; one of them, `navigationButtons`, is a `Group` of two
`Button`s and therefore places **two** items. Wrapped in a `View` struct it is one view, and the
group places **one**. `actionsMenu` is worse — an `if` around a `Menu`, so the item count already
varies with the condition.

The search covers a builder's arguments and trailing closures but never the called expression —
for a modifier that holds the receiver, which is the entire view it is applied to. It is
deliberately coarse in one direction: a name appearing in `alert`'s `message:` closure is spared
along with the ones in `actions:`, and a property that happens to be the *only* view in its
`ToolbarItem` — `GraphSheetView.searchField` is the corpus's one instance — is spared along with
the groups. Sparing a property costs a finding; reporting one whose extraction breaks a dialog or
drops a toolbar button costs a working app.

Measured before it shipped: **6 findings across two repositories, 0 newly reported.**

#### Gate 3 — a child that requires capture cannot be skipped

**This one is measured.** A harness counted `body` evaluations while changing state no child reads
(iOS 26.5, three changes):

| Child holds | Re-renders |
|---|---|
| No inputs, a value input, or a *non-capturing* closure | **0** |
| A `@Binding`, or a *capturing* closure | **3** — once per change |

Three is exactly as often as the inlined property it replaced, so extracting those is a new type for
no benefit. **The distinction is capture, not closures**: `action: { }` compiles to one static
function and compares equal, while `action: { showingSheet = true }` allocates a fresh context on
every parent body run, so the child value never compares equal. A `Binding` carries a getter and
setter and behaves the same way.

That correction came out of the measurement itself. The harness's first version used `action: { }`
and reported the opposite conclusion — a shape no real app contains would otherwise have decided
the design.

Six shapes force capture: reading a stored property's projected value (`$name`), assigning to one
(`=`, or `+=` and the like) or passing it `inout` (`&selection`), calling `toggle()` on one, [changing one with another mutating
method](#mutating-methods), calling one of the type's own methods, or **forwarding a stored closure
input**. Followed transitively, since a property composing children that each need a binding has to
pass those bindings down.

The last of those is the callback a view is *handed* rather than one it makes:

```swift
let onConfirm: () -> Void
private var footer: some View { Button("ok", action: onConfirm) }   // not reported
```

It is the same closure crossing the same boundary, arriving by a different route. Whether the child
can ever compare equal is decided by the call site that supplied the closure — invisible from
inside the view, and in every instance the corpus contains, it captures. `() -> Void`,
`(() -> Void)?` and `@escaping (T) -> Void` all count; an optional wraps a *parenthesised* function
type, which parses as a one-element tuple, so all three spellings resolve to the same test.

Measured before it shipped: **13 findings across six repositories, 0 newly reported.** Two of the
thirteen had already been declined by hand, in comments written into the code they name, by a
reader working the rule earlier the same day — the gate silences exactly the properties someone had
independently judged not worth extracting.

> **`toggle()` was in the gate from the start and never fired.** The helper that resolved its
> receiver inspected a node's children and not the node itself, so it was handed `isExpanded` and
> returned nothing — `isExpanded = true` was gated while `isExpanded.toggle()` was reported, the
> same mutation under two spellings. Found by re-classifying the file the gate was calibrated
> against and noticing one property still fired.

##### Mutating methods

`selection.insert(id)` and `selection.remove(id)` on a `@State` `Set` write to it just as `toggle()` does,
and so does `filters.tags.append(tag)` on a struct in `@State`. The same call on an object writes nothing
to the view's state: a child can be handed `viewModel` as it is and call `viewModel.remove(id)`. So all
of these have to hold:

- The method has the name of a mutating one: one of the standard library's (`insert`, `remove`, `append`,
  `removeAll`, `formUnion`, `sort` and so on), or a `mutating func` declared anywhere in the project.
- The receiver starts at a property in `@State`, `@Binding`, `@AppStorage` or `@SceneStorage`, and not at
  a local or a closure's parameter of the same name.
- That property's type isn't a class or an actor of the project's. The type is the written one, or the one
  that the initial value constructs (`Model()`, `Model.shared`). `Recipe.samples` and
  `Recipe.loadAll()` don't tell the type when `Recipe` is a struct. An object that a plain function makes,
  as in `makeStore()`, is taken for a value.
- When the type is another one of the project's, a struct or a protocol, a method called on the property
  itself is one that the project declares `mutating`. `filters.remove(tag)` isn't enough by its name;
  `filters.tags.remove(tag)` is.

An object of a class from outside the project, held in `@State` and changed with such a method, is taken
for a value, and the property isn't reported.

#### Gate 4 — a type split across files is only partly known

Gate 1's premise is that the dependency set is **known**. For a type whose members live in
`Foo.swift` and `Foo+Sections.swift` it is not, and the failure runs one way: an unseen sibling
contributes no dependencies, so a property that forwards to one reads as depending on *nothing* —
the strongest possible pass of the gate. **The rule was at its most confident exactly where it knew
least.**

`ExtensionMemberCatalog`, a project pre-scan, records the member names each type declares in
`extension` blocks. The visitor merges the extensions it can see in the file under analysis and
declines any property whose transitive reference closure reaches one of the rest. Precise rather
than blanket: a property in a split type that touches nothing unseen is still reported.

Measured on SwiftLintRuleStudio, the corpus's worst case: **7 of 20 findings sat in types split
across files, and the catalog removed 5** — the other two reach no hidden member and still fire.
`RuleAuditView.auditResultsView` is the clearest. It composes two properties from
`RuleAuditView+Subviews.swift` that between them read six stored properties and call four instance
methods, so with the whole type in view Gate 3 declines it outright.

**An extension's own view properties are still not reported.** Merging feeds the dependency walk;
it does not put the extension's members in scope for reporting, because `isInsideViewType` is set
by entering the type declaration. That is a coverage *increase* on a rule this pass was narrowing,
so it is pinned as a decision by `extensionDeclaredPropertyIsNotItselfReported` rather than made
silently.

#### Open, and why

One shape is recorded rather than closed. It would take a measurement this project cannot make from
source alone.

**Another was recorded and should not have been.** `TemplateLibraryView.projectTypeSection` was
declined here on the theory that a `View` struct between a `.tag()` and its `List(selection:)`
breaks selection — the Gate 2 argument, reached by analogy. **That question had already been
settled by a harness**: three lists (tags inline, tags inside an extracted `View`, a tagless
negative control) with tag values 101 and 202 rather than 1 and 2, so a SwiftUI falling back to
positional identity could not have produced the right answer by accident. An extracted tag resolves
exactly as an inline one does. The property is extracted and the marker is gone.

That is the fifth time a decline on this rule has been wrong in the same direction — assuming a
finding is less useful than it is — and the first where the measurement that refuted it already
existed. Reaching for the analogy was cheaper than looking, which is precisely the failure the rest
of this document is a record of avoiding.

**Whether a property whose body is a *single view value* benefits at all.** `emptyState` returning
one `ContentUnavailableView(…)` already produces a node with its own identity, and SwiftUI's own
value diffing skips an unchanged subtree without help. If that is enough, the extraction saves only
the construction of one struct and roughly a dozen corpus findings were never worth reporting; if
it is not, they were. **The `body`-evaluation harness that settled Gate 3 was not kept**, and
rebuilding it is the only way to answer this. Two of the corpus instances need no harness and were
handled by deleting the property instead: `ConfigDiffPreviewView.fullDiffView` and
`RuleBrowserListView.searchAndFiltersSection` were one-line aliases for `View` structs the app
already declares, so the boundary the rule asks for was already there and the suggested extraction
would have produced a struct whose body is the same call.

#### What the rule still cannot see

It fires on the return type, so a property returning `String` or `Color` is invisible to it — and
those are often the ones holding a decision. Lifting three of them out of one view (a severity icon,
colour and accessibility label) stated two laws no per-case example could: no two severities may
share an icon or a colour, and none may share a VoiceOver label. Worth looking for by hand while
you are in the file.

### Non-Violating Examples
```swift
// body is never flagged
struct ContentView: View {
    var body: some View {
        VStack { HeaderView() }
    }
}

// Separate View struct — correct pattern
struct HeaderView: View {
    var body: some View {
        Text("Title").font(.largeTitle)
    }
}

// Non-View type — not flagged
struct Utility {
    var helper: some View {
        Text("Not in a View type")
    }
}
```

### Violating Examples
```swift
struct ArticleView: View {
    let title: String
    let text: String

    // Warning: computed property returning some View, which reads only one of the view's two inputs
    var header: some View {
        Text(title).font(.largeTitle)
    }

    // Info: @ViewBuilder mitigates slightly
    @ViewBuilder
    var footer: some View {
        Text("\(text.count) characters")
    }

    var body: some View {
        VStack {
            header
            Text(text)
            footer
        }
    }
}
```

---
