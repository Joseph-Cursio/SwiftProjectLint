import SwiftParser
import SwiftProjectLintModels
import SwiftProjectLintVisitors
import SwiftSyntax

/// Runs registered pattern visitors against Swift source files and aggregates lint issues.
public final class SourcePatternDetector: SourcePatternDetectorProtocol, @unchecked Sendable {
    public let registry: PatternVisitorRegistry

    /// Type names known to conform to `Identifiable` across the project.
    /// Set by `ProjectLinter` after a pre-scan phase and passed through to visitors.
    public var knownIdentifiableTypes: Set<String> = []

    /// Property names that are arrays of `Identifiable` types across the project.
    /// Set by `ProjectLinter` after a pre-scan phase and passed through to visitors.
    public var knownIdentifiableCollectionProperties: Set<String> = []

    /// Type names known to be declared as enums across the project.
    /// Set by `ProjectLinter` after a pre-scan phase and passed through to visitors.
    public var knownEnumTypes: Set<String> = []

    /// The project's actors and the all-`async` project protocols each conforms to.
    /// Set by `ProjectLinter` after a pre-scan phase and passed through to visitors.
    public var knownActorTypes = ActorTypeCatalog.empty

    /// All type names (class, struct, enum, actor) declared anywhere in the project.
    /// Set by `ProjectLinter` after a pre-scan phase using `LocalTypeCollector`.
    public var knownLocalTypeNames: Set<String> = []

    /// Type names known to be `@Observable`/`ObservableObject` across the project.
    /// Set by `ProjectLinter` after a pre-scan phase and passed through to visitors.
    public var knownObservableTypes: Set<String> = []

    /// Type names known to be declared as protocols across the project.
    /// Set by `ProjectLinter` after a pre-scan phase and passed through to visitors.
    /// `View` names reading `@Environment(SomeType.self)`; `nil` when no pre-scan ran.
    public var knownObservableEnvironmentViews: Set<String>?
    public var knownInspectedTypeNames: Set<String>?

    /// `typealias` names whose underlying type is a function type.
    /// Member names declared under `@_spi(...)`.
    public var knownSPIMembers: Set<String> = []
    public var knownUnderscoredMembers: Set<String> = []
    public var knownExtensionMembers = ExtensionMemberCatalog.empty
    public var knownPlaceholderTypes = PlaceholderTypeCatalog.empty
    public var knownClosureWrapperTypes = ClosureWrapperTypeCatalog.empty
    public var knownEquatableRemedies = EquatableRemedyCatalog.empty

    public var knownFunctionTypeAliases: Set<String> = []

    public var knownProtocolTypes: Set<String> = []

    /// Type names known to be `Equatable` across the project. Set by
    /// `ProjectLinter` after a pre-scan phase and passed through to visitors.
    public var knownEquatableTypes: Set<String> = []

    /// Type names declared as `struct` or `enum` across the project. Set by
    /// `ProjectLinter` after a pre-scan phase and passed through to visitors.
    public var knownValueTypes: Set<String> = []

    /// Per type, sibling methods cleared as functions of their inputs. Set by `ProjectLinter`
    /// after a pre-scan and passed through to visitors.
    public var knownImpurePackageFunctions = ImpurePackageFunctions.empty

    public var knownCleanInstanceMethods = CleanInstanceMethodCatalog.empty

    /// Functions this project declares, by bare and labelled name. Set by `ProjectLinter` after a
    /// pre-scan and passed through to visitors.
    public var knownProjectFunctions: Set<String> = []

    /// Base names of every `mutating func` this project declares. Set by `ProjectLinter` after a
    /// pre-scan.
    public var knownMutatingMethods: Set<String> = []

    /// Types whose initialiser has defaulted parameters. Set by `ProjectLinter` after a pre-scan.
    public var knownDefaultedInitializerTypes: Set<String> = []

    /// Architectural layer policies, set from `LintConfiguration.architecturalLayers`.
    /// Passed through to visitors that need them (e.g. ArchitecturalBoundaryVisitor).
    public var layerPolicies: [LayerPolicy] = []

    /// Per-framework allowlist opt-in for the idempotency heuristic
    /// inferrer (round-14). Set from
    /// `LintConfiguration.enabledFrameworkAllowlists`. `nil` means
    /// "all known frameworks active" (subject to file-level import
    /// gating in `HeuristicEffectInferrer`); non-nil restricts to the
    /// listed framework names.
    public var enabledFrameworkAllowlists: Set<String>?

    /// Initializes a new SwiftSyntax pattern detector.
    ///
    /// - Parameter registry: The pattern visitor registry to use. Defaults to the shared registry.
    public init(registry: PatternVisitorRegistry = .shared) {
        self.registry = registry
    }

    /// Detects patterns in a single Swift source file using SwiftSyntax analysis.
    ///
    /// Runs single-file rules only. Cross-file rules need every file of the project and are
    /// run by `CrossFileAnalysisEngine`.
    ///
    /// Called on its own, with no package around the file, the purity oracle runs unconfigured —
    /// `PackagePurity.current` is bound only by `ProjectLinter.analyzeProject` — just as the
    /// `known*` catalogs are empty unless that pre-scan set them.
    ///
    /// - Parameters:
    ///   - sourceCode: The Swift source code to analyze.
    ///   - filePath: The file path for the source code (used for issue reporting).
    ///   - categories: Optional array of pattern categories to analyze. If nil, analyzes all categories.
    /// - Returns: An array of detected lint issues.
    public func detectPatterns(
        in sourceCode: String,
        filePath: String,
        categories: [PatternCategory]? = nil,
        parsedAST: SourceFileSyntax? = nil
    ) -> [LintIssue] {
        let patterns: [SyntaxPattern]
        if let categories {
            patterns = categories.flatMap { registry.getPatterns(for: $0) }
        } else {
            patterns = registry.getAllPatterns()
        }
        let requestedRules = Set(patterns.map(\.name))
        return runVisitors(
            for: patterns,
            requestedRules: requestedRules,
            sourceCode: sourceCode,
            filePath: filePath,
            parsedAST: parsedAST
        )
    }

    /// Detects specific patterns in the given source code.
    ///
    /// Runs single-file rules only; requested cross-file rules are skipped, since they need
    /// every file of the project and are run by `CrossFileAnalysisEngine`.
    ///
    /// - Parameters:
    ///   - sourceCode: The Swift source code to analyze.
    ///   - filePath: The file path for the source code (used for issue reporting).
    ///   - ruleIdentifiers: Array of specific rule identifiers to analyze.
    /// - Returns: An array of detected lint issues.
    public func detectPatterns(
        in sourceCode: String,
        filePath: String,
        ruleIdentifiers: [RuleIdentifier],
        parsedAST: SourceFileSyntax? = nil
    ) -> [LintIssue] {
        let requestedRules = Set(ruleIdentifiers)
        let allPatterns = registry.getAllPatterns()
        let patterns = allPatterns.filter { requestedRules.contains($0.name) }
        return runVisitors(
            for: patterns,
            requestedRules: requestedRules,
            sourceCode: sourceCode,
            filePath: filePath,
            parsedAST: parsedAST
        )
    }

    // MARK: - Private

    /// Rules that produce excessive false positives in test files.
    /// Tests legitimately use magic numbers in assertions, instantiate types directly,
    /// don't need public API documentation, use print() for diagnostic output,
    /// require public access for cross-module test visibility, and co-locate mock
    /// types alongside the tests that use them.
    private static let rulesSkippedInTests: Set<RuleIdentifier> = [
        .magicNumber,
        .missingDocumentation,
        .directInstantiation,
        .taskYieldOffload,
        .printStatement,
        .publicInAppTarget,
        .multipleTypesPerFile,
    ]

    /// Hands a visitor everything the pre-scan and the configuration know.
    private func provideKnowledge(to visitor: BasePatternVisitor) {
        visitor.knownObservableEnvironmentViews = knownObservableEnvironmentViews
        visitor.knownInspectedTypeNames = knownInspectedTypeNames
        visitor.knownSPIMembers = knownSPIMembers
        visitor.knownUnderscoredMembers = knownUnderscoredMembers
        visitor.knownExtensionMembers = knownExtensionMembers
        visitor.knownPlaceholderTypes = knownPlaceholderTypes
        visitor.knownClosureWrapperTypes = knownClosureWrapperTypes
        visitor.knownEquatableRemedies = knownEquatableRemedies
        visitor.knownFunctionTypeAliases = knownFunctionTypeAliases
        visitor.knownIdentifiableTypes = knownIdentifiableTypes
        visitor.knownIdentifiableCollectionProperties = knownIdentifiableCollectionProperties
        visitor.knownEnumTypes = knownEnumTypes
        visitor.knownActorTypes = knownActorTypes
        visitor.knownLocalTypeNames = knownLocalTypeNames
        visitor.knownObservableTypes = knownObservableTypes
        visitor.knownProtocolTypes = knownProtocolTypes
        visitor.knownEquatableTypes = knownEquatableTypes
        visitor.knownValueTypes = knownValueTypes
        visitor.knownImpurePackageFunctions = knownImpurePackageFunctions
        visitor.knownCleanInstanceMethods = knownCleanInstanceMethods
        visitor.knownProjectFunctions = knownProjectFunctions
        visitor.knownMutatingMethods = knownMutatingMethods
        visitor.knownDefaultedInitializerTypes = knownDefaultedInitializerTypes
        visitor.layerPolicies = layerPolicies
        visitor.enabledFrameworkAllowlists = enabledFrameworkAllowlists
    }

    /// Groups patterns by visitor type, runs each visitor once, and filters
    /// the results to only include issues matching the requested rules.
    ///
    /// Previously, each pattern created its own visitor instance — so a visitor
    /// registered for N patterns would walk the AST N times, producing N copies
    /// of every issue. This method deduplicates by visitor type.
    private func runVisitors(
        for patterns: [SyntaxPattern],
        requestedRules: Set<RuleIdentifier>,
        sourceCode: String,
        filePath: String,
        parsedAST: SourceFileSyntax?
    ) -> [LintIssue] {
        let sourceFile = parsedAST ?? Parser.parse(source: sourceCode)
        let converter = SourceLocationConverter(fileName: filePath, tree: sourceFile)
        // Classified by path component, not substring: `filePath.contains("Test")` used to
        // sweep in production files such as `Sources/Testing/…` or `TestableView.swift`.
        let isTestFile = BasePatternVisitor.isTestOrFixturePath(filePath)

        // Group patterns by visitor type so each visitor walks the AST only once.
        // Use ObjectIdentifier on the metatype as the grouping key.
        var visitorTypeToPatterns: [ObjectIdentifier: (type: BasePatternVisitor.Type, patterns: [SyntaxPattern])] = [:]
        for pattern in patterns {
            guard let visitorType = pattern.visitor as? BasePatternVisitor.Type else { continue }
            // Cross-file visitors report from `finalizeAnalysis()` once every file has been
            // walked, which only `CrossFileAnalysisEngine` does. Walking one here per file
            // would collect state that is then thrown away.
            if visitorType is CrossFilePatternVisitorProtocol.Type { continue }
            let key = ObjectIdentifier(visitorType)
            visitorTypeToPatterns[key, default: (type: visitorType, patterns: [])].patterns.append(pattern)
        }

        var allIssues: [LintIssue] = []

        // Iterate visitor groups in a deterministic order. `visitorTypeToPatterns`
        // is keyed by `ObjectIdentifier`, whose hash (and therefore the dictionary's
        // iteration order) varies between dictionary instances — so without this
        // sort, two analyses of the same source can emit issues from different
        // visitors in different relative order. Sort by the group's first rule name
        // for a stable, source-independent ordering.
        let orderedEntries = visitorTypeToPatterns.values.sorted {
            ($0.patterns.first?.name.rawValue ?? "") < ($1.patterns.first?.name.rawValue ?? "")
        }
        for entry in orderedEntries {
            // Initialize the visitor with the first pattern (for visitors that
            // use the pattern's template). The visitor will report issues with
            // specific ruleNames regardless of which pattern was used to init.
            let visitor = entry.type.init(pattern: entry.patterns[0])
            visitor.setSourceLocationConverter(converter)
            provideKnowledge(to: visitor)
            // `setFilePath` must run after every injected property is set: some
            // visitors (e.g. `ArchitecturalBoundaryVisitor`) snapshot per-file state
            // from `layerPolicies` at this point, so setting the file path earlier
            // would capture an empty policy set and silently disable the rule.
            visitor.setFilePath(filePath)
            visitor.walk(sourceFile)

            // Filter to only the rules that were actually requested.
            var issues = visitor.detectedIssues.filter { requestedRules.contains($0.ruleName) }

            // Suppress noisy rules in test files — these produce false positives
            // in test code (assertions use magic numbers, tests instantiate directly, etc.)
            if isTestFile {
                issues = issues.filter { !Self.rulesSkippedInTests.contains($0.ruleName) }
            }

            allIssues.append(contentsOf: issues)
        }

        return allIssues
    }
}
