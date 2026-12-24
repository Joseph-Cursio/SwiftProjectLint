[← Back to Rules](RULES.md)

## ForEach With Self ID (UI)

**Identifier:** `ForEach With Self ID`
**Category:** UI Patterns
**Severity:** Warning

### Rationale
This UI-category rule detects the same `ForEach(items, id: \.self)` anti-pattern as the performance-category ForEach Self ID rule. Using `\.self` as the identity breaks smooth list animations because mutated values hash to different identities, causing SwiftUI to remove and re-add rows rather than animate them in place.

### Discussion
This rule makes the same check as [ForEach Self ID](for-each-self-id.md), whose page describes it in detail. It is of use on its own in a run of the UI Patterns category.

**The two rules make one check.** With both on, as they are by default, each place is reported once, as ForEach Self ID. Turning only that one off leaves ForEach With Self ID to report the same places, so to stop the check, turn both off.

### Non-Violating Examples
```swift
ForEach(items, id: \.id) { item in
    Text(item.name)
}
```

### Violating Examples
```swift
ForEach(items, id: \.self) { item in
    Text(item.name)
}
```

---
