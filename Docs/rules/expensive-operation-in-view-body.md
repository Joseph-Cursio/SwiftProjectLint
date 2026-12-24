[← Back to Rules](RULES.md)

## Expensive Operation in View Body

**Identifier:** `Expensive Operation in View Body`
**Category:** Performance
**Severity:** Warning

### Rationale
SwiftUI calls the `body` computed property every time state changes. Placing operations like `sorted`, `filter`, `map`, `reduce`, `flatMap`, or `compactMap` directly in `body` runs them on every redraw. For large collections this causes visible frame drops.

### Discussion
The rule reports the operations above in the `body` of a view, an app, a scene, toolbar content or commands, as a method (`items.sorted()`) or a function (`sorted(items)`). A `ViewModifier`'s `body(content:)` is for [Custom Modifier Performance](custom-modifier-performance.md). A chain such as `items.filter { … }.sorted()` is reported once, for its last operation. The fix is to move the transformation into the view model, or into a `@State` property that is updated only when the underlying data changes. A computed property that `body` reads silences the rule but doesn't help, as it does the same work on each redraw.

These are left out:

- **Code that runs later**, such as a `Button`'s action, the closure of `onAppear`, `task` or `onChange`, an argument named `action` or `on…`, or any closure that sets something (`PrimaryButton("Clear") { items = [] }`). What `onReceive` is given is a publisher, and is left out too.
- **A lazy chain**, `items.lazy.filter { … }`. Sorting or reducing one still goes through it, and is reported.
- **A size fixed in the source**: `Theme.allCases`, `["a", "b"]`, `1...5`, or a `let` of one in the same type.
- **`map` and `flatMap` on what may be an optional.** `subtitle.map { Text($0) }` handles one value. The rule sees no types, so it reports these two only when the code shows a collection, such as a property declared in the same type as an array, set or dictionary, a key path without a `??` after it (`items.map(\.name)`), or a result used as one, as in `items.map { … }.joined()` or `ForEach(items.map { … })`. So `Row(model.items.map { … })` is missed when `items` is declared elsewhere.

### Non-Violating Examples
```swift
class ItemViewModel: ObservableObject {
    @Published var sortedItems: [Item] = []

    func loadItems(_ raw: [Item]) {
        sortedItems = raw.sorted { $0.name < $1.name }
    }
}

struct ItemListView: View {
    @StateObject private var vm = ItemViewModel()
    var body: some View {
        List(vm.sortedItems) { Text($0.name) }
    }
}
```

### Violating Examples
```swift
struct ItemListView: View {
    let items: [Item]
    var body: some View {
        // sorted runs on every redraw
        List(items.sorted { $0.name < $1.name }) { Text($0.name) }
    }
}
```

---
