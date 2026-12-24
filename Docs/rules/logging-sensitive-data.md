[<- Back to Rules](RULES.md)

## Logging Sensitive Data

**Identifier:** `Logging Sensitive Data`
**Category:** Security
**Severity:** Warning

### Rationale
Logging passwords, tokens, API keys, or other sensitive values — even with `os.Logger` — can expose them in device logs, crash reports, Console.app, and log aggregation services. Developers often add logging during debugging and forget to remove it or mask the values.

### Discussion
`LoggingSensitiveDataVisitor` detects logging calls (`print`, `debugPrint`, `NSLog`, and `os.Logger` methods) whose arguments reference variables with sensitive names. Sensitive name detection uses camelCase/underscore word-boundary analysis, matching words like `password`, `token`, `secret`, `auth`, `bearer`, `apiKey`, `creditCard`, etc.

The rule suppresses findings when:
- The value uses `os.Logger` with `privacy: .private` (redacted in production)
- Only a debug build compiles the code; see [debug-only code](#debug-only-code)

### Debug-only code
Code that only a debug build compiles is not reported: what is under `#if DEBUG`, and under the `#else` of `#if !DEBUG`. The `#else` of `#if DEBUG` is what a release build compiles, so it is reported. So is code under a condition that a release build can also meet, such as `#if DEBUG || BETA`. Each condition is judged on its own, so a branch that is debug-only through several of them together, such as `#elseif os(iOS)` after `#if !DEBUG && os(iOS)`, is reported too.

### Non-Violating Examples
```swift
// Privacy-masked with os.Logger
logger.debug("Token: \(token, privacy: .private)")

// Inside #if DEBUG
#if DEBUG
print("Debug token: \(token)")
#endif

// Non-sensitive variable
print("User name: \(userName)")
```

### Violating Examples
```swift
// Sensitive values in logging calls
print("User token: \(authToken)")
logger.debug("API key = \(apiKey)")
NSLog("Password: %@", password)
print("Bearer: \(bearerToken)")
```

---
