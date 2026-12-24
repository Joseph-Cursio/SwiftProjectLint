import SwiftProjectLintModels
import SwiftProjectLintRegistry
import SwiftProjectLintVisitors

/// Registrar for the Preconcurrency Conformance rule.
///
/// Flags `@preconcurrency` applied to conformances of types that are defined in
/// the current project. On your own types, `@preconcurrency` silences isolation
/// errors that indicate a real design problem — the fix is isolating the
/// conformance or its members properly, not grandfathering them in.
///
/// `@preconcurrency import SomeLegacySDK` is a legitimate use for third-party
/// libraries and is never flagged by this rule.
struct PreconcurrencyConformance: PatternRegistrarProtocol {

    var pattern: SyntaxPattern {
        SyntaxPattern(
            name: .preconcurrencyConformance,
            visitor: PreconcurrencyConformanceVisitor.self,
            severity: .warning,
            category: .codeQuality,
            messageTemplate: "@preconcurrency on own-type conformance suppresses isolation errors",
            suggestion: "Isolate the conformance to the type's global actor (such as ': @MainActor Store') or "
                + "make the members nonisolated, instead of using @preconcurrency.",
            description: "Detects @preconcurrency on conformances of types defined in the current "
                + "project. This silences Swift 6 isolation errors that belong to you. "
                + "@preconcurrency import is legitimate for third-party APIs and is not flagged."
        )
    }
}
