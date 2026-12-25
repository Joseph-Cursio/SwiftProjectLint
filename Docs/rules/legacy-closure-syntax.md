[<- Back to Rules](RULES.md)

## Legacy Closure Syntax

**Identifier:** `Legacy Closure Syntax`
**Category:** Modernization
**Severity:** Info *(opt-in)*

### Rationale
Explicitly typing closure parameters when the types can be inferred adds noise without improving clarity. Swift's type inference handles closure parameter types in most contexts, especially standard library higher-order functions.

### Discussion
`LegacyClosureSyntaxVisitor` detects closures with explicit type annotations on parameters when used as trailing closures or arguments to known inferrable functions (`.map`, `.filter`, `.reduce`, `.sorted`, etc.). Closures with more than 10 statements are suppressed since explicit types aid readability in long closures. Statements inside loops, branches and nested closures count too.

The rule leaves out types that the code can need, because without them it may not compile, or a literal may get another type:
- **The first value of `reduce` doesn't say its type**, as with `[:]`, `[]`, `nil`, `.init()` or `Set()`, or is a literal of another type, such as `0` for a `Double`. It is still reported when the result goes into a variable declared with the same type.
- **The method is called on a literal, a range or a stride**, unless the types are `Int`, `String` or `Bool`. `[1, 2]` holds integers without `Double`, and `[Circle(), Square()]` doesn't compile without `any Shape`.
- **A type is a tuple with labels**, since the body can use them.

Only the parameters' types are redundant. A return type can still be needed, for example when one branch returns `nil`.

### Known Limitation
The rule doesn't know the types of what it reads. It also reports a type that is wider than the element's, such as `Any` or an optional, and one that decides a generic function's result, as in `decode(data).map { (user: User) in user.name }`.

This rule is opt-in because some teams prefer explicit closure types for documentation purposes.

### Non-Violating Examples
```swift
// Inferred types — clean
let names = users.map { user in user.name }
let adults = users.filter { $0.age >= 18 }

// Simple input without types
let sorted = items.sorted { lhs, rhs in lhs.date < rhs.date }

// The types say what `[:]` holds
let counts = words.reduce(into: [:]) { (result: inout [String: Int], word: String) in
    result[word, default: 0] += 1
}

// The type makes the literals floating-point numbers
let halves = [1, 2].map { (value: Double) in value / 2 }

// Long closure — explicit types aid readability (suppressed)
orders.forEach { (order: Order) in
    // ... more than 10 statements
}
```

### Violating Examples
```swift
// Redundant type annotations in inferrable context
let names = users.map { (user: User) -> String in
    return user.name
}

let adults = users.filter { (user: User) -> Bool in
    user.age >= 18
}
```

---
