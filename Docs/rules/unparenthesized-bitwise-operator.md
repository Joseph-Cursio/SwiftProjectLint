[← Back to Rules](RULES.md)

## Unparenthesized Bitwise Operator

**Identifier:** `Unparenthesized Bitwise Operator`
**Category:** Code Quality
**Severity:** Info

### Rationale

When an expression mixes a bitwise operator with arithmetic, parentheses should say which comes
first:

```swift
let mask = 1 << width - 1
let aligned = size + 7 & ~7
```

Swift and the C family answer differently:

| Expression | Swift | C, C++, Java, JavaScript, Python |
|---|---|---|
| `1 << width - 1` | `(1 << width) - 1` | `1 << (width - 1)` |
| `size + 7 & ~7` | `size + (7 & ~7)`, which is just `size` | `(size + 7) & ~7` |

With `width = 8` the first is 255 in Swift and 128 in C. The second rounds up to a multiple of 8 in
C and does nothing in Swift.

Clang warns about the first in C by default (`-Wshift-op-parentheses`). The Swift compiler says
nothing about either, so a reviewer has to know which table applies, and code ported from another
language changes its answer without changing its text. Parentheses cost two characters and remove the
question.

### What is read

`UnparenthesizedBitwiseOperatorVisitor` groups each expression twice, once by each table, and
reports it when the two disagree. Operators on one line bind equally, and higher lines bind tighter:

| Swift | C family |
|---|---|
| `<<` `>>` `&<<` `&>>` | `*` `/` `%` `&*` |
| `*` `/` `%` `&*` `&` | `+` `-` `&+` `&-` |
| `+` `-` `&+` `&-` `\|` `^` | `<<` `>>` `&<<` `&>>` |
| | `&` |
| | `^` |
| | `\|` |

The overflow operators exist only in Swift, and are given the rank of the operator each is spelled
after.

The expression is cut at every looser operator, such as a comparison or `??`, and each piece the
tables group differently is one finding. The message quotes the piece with both readings. The Swift
reading is what the code does today, so writing it out does not change the result, and either reading
is enough to satisfy the rule. The finding is on the line of the first operator whose group the Swift
reading puts in parentheses.

An operand that is longer than 40 characters, or that runs past its first line, is cut short in the
message with an ellipsis.

### What is not reported

- **A mix both tables group the same way.** `1 << 3 | 1 << 4`, `flags & 1 << bit`,
  `value >> 8 & 0xFF` and `seed &* prime | 1` mix operators, but there is nothing to misread.
- **Bitwise operators beside a comparison.** C reads `flags & mask == 0` as `flags & (mask == 0)`.
  In Swift that reading does not compile, so someone reading the Swift code cannot mistake one for the
  other. Code ported from C can still change its answer here.
- **A mix beside a custom operator.** In `2 ** n | m + 1`, the grouping depends on a precedence
  declared somewhere else, so the rule makes no claim about it.
- **A compound assignment.** The right side of `x <<= a + b` is the whole shift amount.

### Limits

The rule reads operators by their spelling, not their types. A library that overloads `<<` or `|` for
something other than integers, such as writing to a stream or combining parsers, is read the same
way. The precedence is the operator's, not the type's, so the grouping in the message is still right
unless a module redeclares the operator with another precedence group.

Go ranks these operators as Swift does, except that shifts sit on the same level as `*`. So the C
reading in the message is usually not how a Go programmer would read the expression. `a * 1 << n` is
an exception, which Go groups as C does.

An expression written as an integer generic argument, `InlineArray<(1 << 2 + 1), Int>`, is not
reported. Nor is one that does not parse.

### Measured

Run over 11,266 files from 108 local projects, 1,321 of which use a bitwise operator, the rule
reported **126** findings in 10 of them. All 126 were read, and the two languages do group each one
differently.

- **119 are a shift mixed with arithmetic.** Most are correct code that leans on the precedence
  table, such as the mask `1 << 15 - 1` or the hex decoder `val1 << 4 + val2`, which is why the rule
  is `Info`.
- **7 are `&`, `|` or `^` mixed with arithmetic,** and all 7 are in the Swift compiler's own tests.
  Swift code rarely writes this mix without parentheses. It is reported for the case that matters,
  an expression carried over from C.

One of the 119 is a bug. The MD5 code in the Swift repository's `benchmark/single-source/Hash.swift`
appends the high word of a message's length in bits:

```swift
// initial_len>>29 == initial_len*8>>32, but avoids overflow.
appendBytes(messageLength * 8, &data, dataLength)
appendBytes(messageLength>>29 * 8, &data, dataLength+4)
```

The comment asks for `messageLength >> 29`. The code computes `(messageLength >> 29) * 8`, which is
eight times too large once a message reaches 512 MB. The other grouping, `messageLength >> (29 * 8)`,
would be wrong too.

### Non-Violating Examples

```swift
let mask = (1 << width) - 1
let aligned = (size + 7) & ~7
let offset = base + (index << 3)
let halfway = (low + high) >> 1
let color = red << 16 | green << 8 | blue
```

### Violating Examples

```swift
let mask = 1 << width - 1             // (1 << width) - 1
let aligned = size + 7 & ~7           // size + (7 & ~7), not rounded up
let offset = base + index << 3        // base + (index << 3)
let halfway = low + high >> 1         // low + (high >> 1), not the midpoint
let merged = flags | base + 1         // (flags | base) + 1
let folded = a | b ^ c                // (a | b) ^ c
```

**Suggestion:** Write out the Swift grouping the message shows, which keeps today's result. If the
other one was meant, as in the alignment and the midpoint above, write that instead. That changes the
result, and it is the bug this rule exists to surface.
