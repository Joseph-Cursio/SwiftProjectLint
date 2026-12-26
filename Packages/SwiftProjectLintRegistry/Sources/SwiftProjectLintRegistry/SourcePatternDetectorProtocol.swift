//
//  SourcePatternDetectorProtocol.swift
//  SwiftProjectLint
//
//  Created by joe cursio on 7/14/25.
//
import SwiftProjectLintModels
import SwiftProjectLintVisitors
import SwiftSyntax

/// Protocol for pattern detection operations.
///
/// Defines the full contract for detecting lint patterns in Swift source code,
/// including both category-based and rule-based filtering, plus cross-file type
/// metadata used to suppress false positives.
public protocol SourcePatternDetectorProtocol {
    /// The underlying registry used for pattern lookup.
    var registry: PatternVisitorRegistry { get }

    /// Type names known to conform to `Identifiable` across the project.
    var knownIdentifiableTypes: Set<String> { get set }

    /// Property names that are arrays of `Identifiable` types across the project.
    var knownIdentifiableCollectionProperties: Set<String> { get set }

    /// Type names known to be declared as enums across the project.
    var knownEnumTypes: Set<String> { get set }

    /// The project's actors and the all-`async` project protocols each conforms to.
    var knownActorTypes: ActorTypeCatalog { get set }

    /// All type names (class, struct, enum, actor) declared anywhere in the project.
    var knownLocalTypeNames: Set<String> { get set }

    /// Type names known to be `@Observable`/`ObservableObject` across the project.
    var knownObservableTypes: Set<String> { get set }

    /// `View` names reading `@Environment(SomeType.self)`; `nil` when no pre-scan ran.
    var knownObservableEnvironmentViews: Set<String>? { get set }
    /// Type names referenced from a file importing ViewInspector; `nil` when no pre-scan ran.
    var knownInspectedTypeNames: Set<String>? { get set }

    /// Member names declared under `@_spi(...)`: published deliberately, not leaked.
    var knownSPIMembers: Set<String> { get set }
    /// Underscore-prefixed members this project declares.
    var knownUnderscoredMembers: Set<String> { get set }
    /// Members declared in extensions, so a per-file visitor can tell a type has members it
    /// cannot see.
    var knownExtensionMembers: ExtensionMemberCatalog { get set }
    /// The generic parameters and associated types an extension sees and does not declare.
    var knownPlaceholderTypes: PlaceholderTypeCatalog { get set }
    /// Value types whose entire content is a single closure, which are already injection seams.
    var knownClosureWrapperTypes: ClosureWrapperTypeCatalog { get set }
    /// For each non-`Equatable` value type, whether a bare `: Equatable` would synthesize.
    var knownEquatableRemedies: EquatableRemedyCatalog { get set }

    /// `typealias` names whose underlying type is a function type.
    var knownFunctionTypeAliases: Set<String> { get set }

    /// Type names known to be declared as protocols across the project.
    var knownProtocolTypes: Set<String> { get set }

    /// Type names known to be `Equatable` across the project (Equatable /
    /// Hashable / Comparable, declared inline or via an extension).
    var knownEquatableTypes: Set<String> { get set }

    /// Type names declared as `struct` or `enum` (value types) across the project.
    var knownValueTypes: Set<String> { get set }

    /// Package function names the purity oracle refutes with an establishable witness —
    /// the one-hop callee join, resolved once in the pre-scan. See
    /// `PackagePurityJoin` and `BasePatternVisitor.knownImpurePackageFunctions`.
    var knownImpurePackageFunctions: ImpurePackageFunctions { get set }

    /// Per type, sibling methods cleared as functions of their inputs by the pre-scan.
    var knownCleanInstanceMethods: CleanInstanceMethodCatalog { get set }

    /// Functions this project declares (bare and labelled names). Lets the Pure Closure rule tell a
    /// closure that still hides logic from one merely forwarding to a function already extracted.
    var knownProjectFunctions: Set<String> { get set }

    /// Base names of every `mutating func` this project declares — lets the Actor Reentrancy rule
    /// recognise a project-defined gate update (`gate.recordAttempt(at:)`) as a write.
    var knownMutatingMethods: Set<String> { get set }

    /// Types whose initialiser has defaulted parameters — the gate for `lossyStructRebuild`.
    var knownDefaultedInitializerTypes: Set<String> { get set }

    /// Architectural layer policies for the Architectural Boundary rule.
    var layerPolicies: [LayerPolicy] { get set }

    /// Per-framework allowlist opt-in for the idempotency heuristic
    /// (round-14). `nil` = all frameworks active subject to import gating.
    var enabledFrameworkAllowlists: Set<String>? { get set }

    /// Detects patterns filtered by category. Single-file rules only; cross-file
    /// rules are run by `CrossFileAnalysisEngine`.
    func detectPatterns(
        in sourceCode: String,
        filePath: String,
        categories: [PatternCategory]?,
        parsedAST: SourceFileSyntax?
    ) -> [LintIssue]

    /// Detects patterns filtered by specific rule identifiers. Single-file rules
    /// only; cross-file rules are run by `CrossFileAnalysisEngine`.
    func detectPatterns(
        in sourceCode: String,
        filePath: String,
        ruleIdentifiers: [RuleIdentifier],
        parsedAST: SourceFileSyntax?
    ) -> [LintIssue]
}
