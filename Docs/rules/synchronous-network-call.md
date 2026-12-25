[← Back to Rules](RULES.md)

## Synchronous Network Call

**Identifier:** `Synchronous Network Call`
**Category:** Networking
**Severity:** Error

### Rationale
`Data(contentsOf: url)` performs a synchronous network request on the calling thread. When called on the main thread with a remote URL, this blocks the UI for the full duration of the network round trip — potentially several seconds — causing the app to become unresponsive and the system watchdog to terminate it.

However, `Data(contentsOf:)` is perfectly appropriate for reading local files. The rule distinguishes between the two.

### Scope
- Flags `Data(contentsOf:)` when the URL argument appears to be remote: a web address written in the call, `URL(string:)`, or a name that suggests the network (contains "remote", "endpoint", "api", "server", "network", "http", "web", "download", "request" or "host")
- Does **not** flag `URL(string:)` when the address needs no network (`file:` or `data:`), when it starts with a `Bundle`'s own URL or path, when it is relative to a local URL, or when it starts with a name that suggests a local file. "config" isn't such a word here, since `AppConfig.baseURL` names a server
- Does **not** flag a relative address such as `URL(string: "users", relativeTo: baseURL)` when neither part suggests the network
- Does **not** flag calls where the URL is constructed with `URL(fileURLWithPath:)` or `URL(filePath:)`
- Does **not** flag calls where the URL comes from `.appendingPathComponent()` or `.appending()` chains
- Does **not** flag calls where the URL comes from a `Bundle`
- Does **not** flag calls where a name suggests a local file (contains "file", "path", "cache", "temp", "directory", "folder", or "config"). The words "profile" and "template" don't count, though they contain "file" and "temp". Such a word inside a web address or joined to one, as in `"https://example.com/profile/" + path`, doesn't count
- Does **not** flag a name without either kind of hint, such as `url`
- Does **not** flag `Data()` or `Data([1, 2, 3])` — only the `contentsOf:` label triggers the check

### Known Limitation
The rule goes by the call's own text. When a web address is stored in a variable with a general name such as `url`, the rule can't tell, and doesn't flag the call. A name with both kinds of hint, such as `remoteFileURL`, counts as local. `URL(string:)` with a name that says nothing, such as `URL(string: address)`, counts as remote, even if the address turns out to be a file's.

### Related
[Blocking I/O On Main Actor](blocking-io-on-main-actor.md) leaves this rule's findings alone and reports the calls it skips when they run on the main actor. That covers `Data(contentsOf:)` with a local or ambiguous URL, `String(contentsOf:)`, and the other `contentsOf:` initializers.

### Non-Violating Examples
```swift
// Async with URLSession — correct approach for remote data
Task {
    let (data, _) = try await URLSession.shared.data(from: url)
}

// Local file reads — Data(contentsOf:) is fine here
let data = try Data(contentsOf: URL(fileURLWithPath: "/tmp/data.json"))
let data = try Data(contentsOf: cacheFilePath)
let data = try Data(contentsOf: dir.appendingPathComponent("rules.json"))
let data = try Data(contentsOf: Bundle.main.url(forResource: "data", withExtension: "json")!)
let data = try Data(contentsOf: tempURL)
let data = try Data(contentsOf: url)  // could be either

// Data() without contentsOf — fine
let emptyData = Data()
let fixedData = Data([1, 2, 3])
```

### Violating Examples
```swift
let data = try Data(contentsOf: URL(string: "https://example.com/profile")!)  // synchronous network call — blocks main thread
let data = try Data(contentsOf: remoteURL)
```

---
