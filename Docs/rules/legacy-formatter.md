[<- Back to Rules](RULES.md)

## Legacy Formatter

**Identifier:** `Legacy Formatter`
**Category:** Modernization
**Severity:** Info

### Rationale
`DateFormatter`, `NumberFormatter`, and `MeasurementFormatter` are expensive to create — they allocate internal caches and parse locale data on initialization. Swift 5.5+ introduced `FormatStyle` (`.formatted()`) which is the modern replacement. When `FormatStyle` is not an option, formatters should be cached as static properties rather than instantiated repeatedly.

### Discussion
`LegacyFormatterVisitor` inspects `FunctionCallExprSyntax` nodes for direct instantiation of `DateFormatter`, `NumberFormatter`, or `MeasurementFormatter`. To avoid double-flagging with the existing `formatterInViewBody` rule (which fires at `.warning` severity), this rule skips the `body` computed property of View-conforming structs.

It also skips a formatter that is created for the initial value of a stored static property, since that happens once. That covers `static let medium = DateFormatter()` and a closure that is called on the spot, `static let medium = { … }()`. A computed static property, a static function and a stored closure are still reported, because they create a formatter each time.

### Non-Violating Examples
```swift
// Modern FormatStyle API
let formatted = date.formatted(.dateTime.month().day().year())
let price = amount.formatted(.currency(code: "USD"))

// Cached as static property
extension DateFormatter {
    static let medium: DateFormatter = {
        let fmt = DateFormatter()
        fmt.dateStyle = .medium
        return fmt
    }()
}

// Inside view body — handled by formatterInViewBody rule
struct MyView: View {
    var body: some View {
        Text(DateFormatter().string(from: date))
    }
}
```

### Violating Examples
```swift
// Instantiation outside a view body and a static property
let formatter = DateFormatter()
formatter.dateStyle = .medium

func format(_ value: Double) -> String {
    let fmt = NumberFormatter()
    fmt.numberStyle = .decimal
    return fmt.string(from: NSNumber(value: value)) ?? ""
}

extension DateFormatter {
    // Computed, so each use creates a formatter
    static var short: DateFormatter {
        let fmt = DateFormatter()
        fmt.dateStyle = .short
        return fmt
    }
}

class DataExporter {
    func export(_ measurement: Measurement<UnitLength>) -> String {
        let fmt = MeasurementFormatter()
        return fmt.string(from: measurement)
    }
}
```

---
