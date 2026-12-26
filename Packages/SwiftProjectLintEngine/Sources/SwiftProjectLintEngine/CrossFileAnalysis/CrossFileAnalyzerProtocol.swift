import SwiftProjectLintModels
import SwiftSyntax

/// Protocol for engines that detect lint issues spanning multiple files.
///
/// Cross-file analysis finds issues that per-file visitors cannot — such as
/// duplicate state variables across views, types that could be private, or
/// protocol conformances only referenced in one file.
///
/// `ProjectLinter` depends on this protocol rather than the concrete
/// `CrossFileAnalysisEngine`, enabling mock implementations in tests.
public protocol CrossFileAnalyzerProtocol: AnyObject {
    /// Per-framework allowlist opt-in for the idempotency heuristic
    /// (round-14). Set by `ProjectLinter` from
    /// `LintConfiguration.enabledFrameworkAllowlists` before analysis.
    var enabledFrameworkAllowlists: Set<String>? { get set }

    /// Source-relative path prefixes of executable targets, set by `ProjectLinter`
    /// from `ExecutableTargetDetector` and forwarded to each cross-file visitor.
    /// Lets rules distinguish app-target declarations (no external consumers) from
    /// library API.
    var executableSourcePaths: [String] { get set }

    /// Root-relative paths compiled with default MainActor isolation, set by `ProjectLinter` from
    /// `DefaultIsolationDetector` and forwarded to each cross-file visitor.
    var defaultMainActorSourcePaths: [String] { get set }

    /// The `architectural_layers` policies, set by `ProjectLinter` from the configuration and
    /// forwarded to each cross-file visitor. Rules that relate files in different layers need
    /// every file at once, which only the cross-file pass has.
    var layerPolicies: [LayerPolicy] { get set }

    /// The run's generated files, by relative path, set by `ProjectLinter` and forwarded to each cross-file
    /// visitor. They aren't among the project files: see `CrossFileVisitorBase.generatedFiles`.
    var generatedFiles: [String: SourceFileSyntax] { get set }

    /// Detects cross-file patterns filtered by category.
    func detectCrossFilePatterns(
        projectFiles: [ProjectFile],
        categories: [PatternCategory]?,
        preBuiltCache: [String: SourceFileSyntax]?
    ) -> [LintIssue]

    /// Detects cross-file patterns filtered by specific rule identifiers.
    func detectCrossFilePatterns(
        projectFiles: [ProjectFile],
        ruleIdentifiers: [RuleIdentifier],
        preBuiltCache: [String: SourceFileSyntax]?
    ) -> [LintIssue]
}
