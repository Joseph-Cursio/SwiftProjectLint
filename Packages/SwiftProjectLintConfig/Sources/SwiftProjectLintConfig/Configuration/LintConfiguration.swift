import Foundation
import SwiftProjectLintModels

/// Configuration for controlling which rules run and how they behave.
///
/// Loaded from a `.swiftprojectlint.yml` file in the target project, or constructed
/// programmatically. Supports disabling rules, restricting to specific rules,
/// excluding file paths, and per-rule severity/path overrides.
public struct LintConfiguration: Sendable {
    /// Rules to skip entirely.
    public let disabledRules: Set<RuleIdentifier>

    /// If non-nil, only these rules run (mutually exclusive with `disabledRules`).
    public let enabledOnlyRules: Set<RuleIdentifier>?

    /// File path patterns to exclude globally (matched against relative paths).
    public let excludedPaths: [String]

    /// Filenames to exclude globally, matched against the file's basename only and
    /// compared exactly — no substring or glob matching.
    ///
    /// `excludedPaths` already covers location ("everything under `Generated/`") and,
    /// through its `**/` form, name-shaped globs. This covers the case where the same
    /// filename recurs all over a tree and the violations in it are intended wherever it
    /// appears — `Deprecations.swift`, `Constants.swift` — so listing the directories
    /// would mean enumerating them and revisiting the list whenever one is added.
    public let excludedFilenames: [String]

    /// Per-rule overrides for severity and path exclusions.
    public let ruleOverrides: [RuleIdentifier: RuleOverride]

    /// Layer policies for the Architectural Boundary rule.
    ///
    /// Empty by default — the rule is a no-op unless at least one layer is configured.
    /// Only meaningful for single-target apps; modular projects rely on the compiler.
    public let architecturalLayers: [LayerPolicy]

    /// Optional per-framework opt-in/out for the idempotency heuristic
    /// allowlists (round-14). `nil` (default) means "all known frameworks
    /// enabled" — the import-gating in `HeuristicEffectInferrer` still
    /// applies so a framework's allowlist only fires when the file
    /// imports its module.
    ///
    /// Setting this to a non-nil set restricts allowlist activity to the
    /// listed frameworks (using `FrameworkAllowlist` constants like
    /// `Foundation`, `NIOCore`, `Logging`, `Metrics`, etc.). Adopters
    /// who want to disable a specific framework's classifications —
    /// for example, because their codebase has a user-defined
    /// `class Counter` that shouldn't classify as observational —
    /// can omit the framework name from the set.
    public let enabledFrameworkAllowlists: Set<String>?

    /// When `true`, nested first-party Swift packages (directories with their
    /// own `Package.swift`, outside build/dependency directories) are analyzed
    /// in the same run rather than skipped. This lets cross-file rules span the
    /// package boundary, at the cost of linting those packages under this
    /// configuration rather than their own. Defaults to `false`.
    public let includeNestedPackages: Bool

    /// Per-rule configuration override.
    public struct RuleOverride: Equatable, Sendable {
        public let severity: IssueSeverity?
        public let excludedPaths: [String]

        public init(severity: IssueSeverity? = nil, excludedPaths: [String] = []) {
            self.severity = severity
            self.excludedPaths = excludedPaths
        }
    }

    public init(
        disabledRules: Set<RuleIdentifier> = [],
        enabledOnlyRules: Set<RuleIdentifier>? = nil,
        excludedPaths: [String] = [],
        excludedFilenames: [String] = [],
        ruleOverrides: [RuleIdentifier: RuleOverride] = [:],
        architecturalLayers: [LayerPolicy] = [],
        enabledFrameworkAllowlists: Set<String>? = nil,
        includeNestedPackages: Bool = false
    ) {
        self.disabledRules = disabledRules
        self.enabledOnlyRules = enabledOnlyRules
        self.excludedPaths = excludedPaths
        self.excludedFilenames = excludedFilenames
        self.ruleOverrides = ruleOverrides
        self.architecturalLayers = architecturalLayers
        self.enabledFrameworkAllowlists = enabledFrameworkAllowlists
        self.includeNestedPackages = includeNestedPackages
    }

    /// Returns a copy with `includeNestedPackages` overridden — used to apply a
    /// CLI flag on top of a loaded configuration.
    public func withIncludeNestedPackages(_ value: Bool) -> Self {
        Self(
            disabledRules: disabledRules,
            enabledOnlyRules: enabledOnlyRules,
            excludedPaths: excludedPaths,
            excludedFilenames: excludedFilenames,
            ruleOverrides: ruleOverrides,
            architecturalLayers: architecturalLayers,
            enabledFrameworkAllowlists: enabledFrameworkAllowlists,
            includeNestedPackages: value
        )
    }

    /// Rules that are opt-in only — disabled unless explicitly enabled via `enabled_only`.
    public static let optInRules: Set<RuleIdentifier> = [
        .magicLayoutNumber,
        .nonActorAgentSuffix,
        .hardcodedStrings,
        .testMissingAssertion,
        .testMissingExpect,
        .testMissingRequire,
        .duplicateStructShape,
        .wideReachThrough,
        .sharedDomainEnumField,
        .primitiveBypassingItsDomainType,
        .primitiveNamedForItsDomainType,
        .scatteredEnumMapping,
        .duplicateEnumMapping,
        .parallelEnumShape,
        .couldAdoptProtocol,
        // Opt-in until its precision has been read on more than the author's projects — see
        // Docs/rules/unused-protocol-requirement.md.
        .unusedProtocolRequirement,
        .hoistableConformerMember,
        .hoistableSequenceOperation,
        .mutuallyExclusivePresentationState,
        .flagOptionalPairState,
        .redundantDerivedProperty,
        .animationWithoutReduceMotion,
        // Both of these were authored as opt-in — their rule docs say so, their
        // registrar descriptions say "Disabled by default", and the commits that
        // added them are titled "(opt-in)" — but neither was ever registered here,
        // so both ran by default. See Docs/rules/missing-dynamic-type-support.md
        // and Docs/rules/decorative-image-missing-trait.md for why each is
        // heuristic enough to warrant opting in.
        .missingDynamicTypeSupport,
        .decorativeImageMissingTrait,
        // Opt-in: `Slider(value:in:)` is the ordinary spelling, so this would fire
        // across most codebases on a default run.
        .unlabeledControl,
        // Opt-in: a team naming convention, not a design principle. Run by default, it
        // asked for `OrderStoreProtocol` — the naming `Mirror Protocol` treats as the
        // smell's signature — against Swift's own guidelines, which name a role-noun
        // protocol `OrderStore`. See Docs/rules/protocol-naming-suffix.md.
        .protocolNamingSuffix,
    ]

    /// Default configuration — all rules enabled, no exclusions.
    public static let `default` = Self()

    /// Computes the effective set of rule identifiers to run, given optional CLI overrides.
    public func resolveRules(
        cliCategories: [PatternCategory]? = nil,
        cliRuleIdentifiers: [RuleIdentifier]? = nil
    ) -> [RuleIdentifier]? {
        // CLI rule identifiers take full precedence
        if let cliRuleIdentifiers {
            return cliRuleIdentifiers
        }

        // `selectableRules` is `allCases` minus the sentinels, and it exists so that the
        // definition of "a rule" is written once — its own doc records the README disagreeing
        // with the code by a quarter when it was re-derived inline. This was one of the sites
        // re-deriving it.
        var rules = RuleIdentifier.selectableRules

        // enabled_only restricts to a specific set
        if let enabledOnly = enabledOnlyRules {
            rules = rules.intersection(enabledOnly)
        } else {
            // Remove opt-in rules unless explicitly kept (not in disabledRules means
            // the user hasn't mentioned them at all — they stay off by default)
            rules.subtract(Self.optInRules)
        }

        // Remove disabled rules
        rules.subtract(disabledRules)

        // CLI categories further restrict
        if let cliCategories {
            rules = rules.filter { cliCategories.contains($0.category) }
        }

        // `nil` means "no filtering" to the caller — `ProjectLinter` passes it straight through
        // as `ruleIdentifiers`, where a nil runs every registered rule. So it may only be
        // returned when the resolved set really is every selectable rule.
        //
        // It used to compare against `selectableRules.subtracting(Self.optInRules)` — a set that
        // has already had the opt-in rules removed — so the test was true **precisely when the
        // set had been restricted**, by removing them, and the caller then ran the 25 rules it
        // was meant to exclude. A Swift-package root was immune only by accident:
        // `ProjectLinter+FileAnalysis` rebuilds the configuration with `.publicInAppTarget`
        // disabled, and that one insertion was enough to make the comparison false. An
        // Xcode-project root got no such rebuild and ran every opt-in rule by default —
        // 62% of one subject's findings (#217).
        if rules == RuleIdentifier.selectableRules, cliCategories == nil {
            return nil
        }

        return Array(rules)
    }

    /// Filters and transforms issues based on per-rule overrides (path exclusions, severity).
    ///
    /// - Parameters:
    ///   - issues: The detected lint issues.
    ///   - projectRoot: The project root path, used to locate source files for path matching.
    public func applyOverrides(to issues: [LintIssue], projectRoot: String? = nil) -> [LintIssue] {
        guard !ruleOverrides.isEmpty else { return issues }

        // Read from disk only if a finding names its file by a bare name, which an engine run's do only for a file at
        // the root.
        lazy var pathsByName = projectRoot.map(Self.relativePathsByName(in:)) ?? [:]

        return issues.compactMap { issue in
            guard let override = ruleOverrides[issue.ruleName] else { return issue }

            // Check per-rule path exclusions against the relative path
            if !override.excludedPaths.isEmpty {
                let paths = issue.filePath.contains("/")
                    ? [issue.filePath]
                    : Self.paths(namedBy: issue.filePath, in: pathsByName)
                let excluded = paths.allSatisfy { path in
                    let basename = PathString.lastComponent(of: path)
                    return override.excludedPaths.contains { pattern in
                        Self.pathMatches(relativePath: path, basename: basename, pattern: pattern)
                    }
                }
                if excluded { return nil }
            }

            // Apply severity override.
            //
            // Every field must be carried across explicitly: `LintIssue`'s
            // initialiser defaults `symbol` to nil, so omitting it here does not
            // downgrade a seed — `PBTSeedsFormatter` drops symbol-less issues
            // outright, which silently empties the seed manifest for any rule a
            // user configures a severity on. This is exactly the shape the
            // `lossyStructRebuild` rule exists to flag; keep it exhaustive.
            //
            // **The comment was right and the code had drifted anyway.** It was
            // written when `symbol` was the only seed-bearing field, and stayed
            // accurate in spirit while `role` and `testReachability` were added
            // above it and silently dropped here — so configuring a severity on
            // `pureFunctionCandidate` cost the manifest its role classification
            // and its restriction remedy, leaving the seed present but stripped
            // of everything a consumer acts on. A warning to be exhaustive does
            // not stay true by itself; only the enumeration does.
            if let severity = override.severity {
                return LintIssue(
                    severity: severity,
                    message: issue.message,
                    locations: issue.locations,
                    suggestion: issue.suggestion,
                    ruleName: issue.ruleName,
                    symbol: issue.symbol,
                    role: issue.role,
                    effect: issue.effect,
                    testReachability: issue.testReachability,
                    requires: issue.requires,
                    mutates: issue.mutates
                )
            }

            return issue
        }
    }

    /// The project's Swift files as paths from its root, by file name.
    private static func relativePathsByName(in projectRoot: String) -> [String: [String]] {
        // Canonicalised so the prefix matches the paths `findSwiftFiles` returns: the enumerator
        // spells item paths with the resolved root even when handed an unresolved one
        // (`/var` → `/private/var` on macOS). See `ProjectRoot`.
        let root = ProjectRoot(projectRoot)
        // Not under the root: match against the absolute path, which is the widest thing a
        // pattern can be tried on. A third fallback, and now a stated one -- the other two
        // callers of this derivation answer differently, because an exclusion that matches
        // too little is safer here than one that matches the wrong relative path.
        let paths = FileAnalysisUtils.findSwiftFiles(in: projectRoot).map { root.relativePath(of: $0)?.value ?? $0 }
        return Dictionary(grouping: paths) { PathString.lastComponent(of: $0) }
    }

    /// The files that `name`, a path with no folder in it, may stand for: the one at the project's root when there is
    /// one, otherwise every file of that name. A finding is left out only when all of them are, so that a shared name
    /// never hides one in a file no pattern matches.
    private static func paths(namedBy name: String, in pathsByName: [String: [String]]) -> [String] {
        guard let paths = pathsByName[name], paths.contains(name) == false else { return [name] }
        return paths
    }

    /// Matches a file path against an exclusion pattern, from the top-level `excluded_paths` or a rule's own.
    ///
    /// Supports three styles:
    /// - `**/` prefix glob: `**/*View.swift` matches any file ending in `View.swift`
    /// - `*` glob without `**/`: matched via `fnmatch` against the relative path
    /// - Plain string: matched via `contains` against the relative path (e.g., `Tests/`)
    static func pathMatches(relativePath: String, basename: String, pattern: String) -> Bool {
        if pattern.hasPrefix("**/") {
            // Strip **/ and match the remainder against the basename using fnmatch
            let basenamePattern = String(pattern.dropFirst(3))
            return globMatches(basename, pattern: basenamePattern)
        }
        if pattern.contains("*") {
            // General glob — match against the full relative path
            return globMatches(relativePath, pattern: pattern)
        }
        // Simple substring match
        return relativePath.contains(pattern)
    }

    /// Whether `pattern` leaves out every file in `folder`, a path from the root ending in `/` (empty for the root).
    ///
    /// `Sources/*` does, as its `*` matches folders too. A `**/` pattern is asked of file names, so it says nothing
    /// about a folder.
    static func leavesOut(folder: String, pattern: String) -> Bool {
        guard pattern.contains("*") else { return folder.contains(pattern) }
        return pattern.hasSuffix("*") && pattern.hasPrefix("**/") == false && globMatches(folder, pattern: pattern)
    }

    /// `text` with what means something in a glob escaped, scalar by scalar as `fnmatch` reads it: a `*` with a
    /// combining mark after it is another character to Swift.
    static func globEscaped(_ text: String) -> String {
        text.unicodeScalars.map { "*?[\\".unicodeScalars.contains($0) ? "\\\($0)" : String($0) }.joined()
    }

    /// `fnmatch` compares bytes, and a path read from disk may spell `é` as two characters where the pattern has one,
    /// so both are put in the same form first.
    private static func globMatches(_ path: String, pattern: String) -> Bool {
        fnmatch(pattern.precomposedStringWithCanonicalMapping, path.precomposedStringWithCanonicalMapping, 0) == 0
    }
}
