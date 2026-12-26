import Foundation
import SwiftProjectLintConfig
import SwiftProjectLintEngine
import SwiftProjectLintModels
import SwiftSyntax
import Testing

/// Exercises `ProjectLinter`'s dependency-injection seams with lightweight fakes.
///
/// These tests are the reason `FileDiscoveryProtocol` and `CrossFileAnalyzerProtocol`
/// earn their place: substituting fakes lets the linter's orchestration be verified
/// without touching the real filesystem or running the real cross-file engine. Until
/// these existed both protocols were single-conformer abstractions whose testing
/// rationale was unrealized.
@Suite
struct ProjectLinterInjectionTests {

    // MARK: - Fakes

    struct Call {
        let directory: String
        let excludedPaths: [String]
        let excludedFilenames: [String]
        let includeNestedPackages: Bool
    }

    /// Returns a fixed file list and records the arguments it was asked for.
    private final class FakeFileDiscovery: FileDiscoveryProtocol, @unchecked Sendable {
        let files: [String]
        private let lock = NSLock()
        private var calls: [Call] = []

        init(files: [String]) { self.files = files }

        var recordedCalls: [Call] {
            lock.withLock { calls }
        }

        func findSwiftFiles(
            in directory: String,
            excludedPaths: [String],
            excludedFilenames: [String],
            includeNestedPackages: Bool
        ) -> [String] {
            lock.withLock {
                calls.append(
                    Call(
                        directory: directory,
                        excludedPaths: excludedPaths,
                        excludedFilenames: excludedFilenames,
                        includeNestedPackages: includeNestedPackages
                    )
                )
            }
            return files
        }
    }

    /// Returns canned issues from cross-file analysis and records that it ran,
    /// without doing any real multi-file work.
    private final class FakeCrossFileAnalyzer: CrossFileAnalyzerProtocol, @unchecked Sendable {
        var enabledFrameworkAllowlists: Set<String>?
        var executableSourcePaths: [String] = []
        var defaultMainActorSourcePaths: [String] = []
        var layerPolicies: [LayerPolicy] = []
        var generatedFiles: [String: SourceFileSyntax] = [:]

        let issues: [LintIssue]
        private let lock = NSLock()
        private var invocations = 0

        init(issues: [LintIssue]) { self.issues = issues }

        var callCount: Int {
            lock.withLock { invocations }
        }

        func detectCrossFilePatterns(
            projectFiles _: [ProjectFile],
            categories _: [PatternCategory]?,
            preBuiltCache _: [String: SourceFileSyntax]?
        ) -> [LintIssue] {
            record()
            return issues
        }

        func detectCrossFilePatterns(
            projectFiles _: [ProjectFile],
            ruleIdentifiers _: [RuleIdentifier],
            preBuiltCache _: [String: SourceFileSyntax]?
        ) -> [LintIssue] {
            record()
            return issues
        }

        private func record() {
            lock.withLock { invocations += 1 }
        }
    }

    private func sentinelIssue() -> LintIssue {
        LintIssue(
            severity: .warning,
            message: "cross-file sentinel",
            filePath: "Sentinel.swift",
            lineNumber: 1,
            suggestion: "",
            ruleName: .singleImplementationProtocol
        )
    }

    // MARK: - Tests

    /// The cross-file analyzer's output is merged into the result, and file
    /// discovery is consulted — all without a real filesystem or engine.
    @Test
    func mergesCrossFileAnalyzerOutputAndConsultsDiscovery() async throws {
        let discovery = FakeFileDiscovery(files: [])
        let analyzer = FakeCrossFileAnalyzer(issues: [sentinelIssue()])
        let linter = ProjectLinter(fileDiscovery: discovery) { _ in analyzer }

        // An empty registry of its own, not `.shared`: which visitors `.shared` holds depends on
        // which tests ran first, and the purity gate reads the registry to decide the walks.
        let issues = await linter.analyzeProject(
            at: "/tmp/project-under-test", detector: PatternRegistryFactory.createTestSystem().detector
        )

        #expect(issues.contains { $0.message == "cross-file sentinel" })
        #expect(analyzer.callCount == 1)
        let call = try #require(discovery.recordedCalls.first)
        #expect(call.directory == "/tmp/project-under-test")

        // No registered visitor declares a package-purity input, so the construction universe is
        // not walked: the reporting walk is the only one.
        #expect(discovery.recordedCalls.count == 1)
    }

    /// A run whose visitors read package purity walks the construction universe — every Swift
    /// file, no reporting filter at all — once more, last, when nested packages are left out of
    /// reporting.
    @Test
    func aPurityConsumingRunWalksTheUniverseLast() async throws {
        let discovery = FakeFileDiscovery(files: [])
        let analyzer = FakeCrossFileAnalyzer(issues: [])
        let linter = ProjectLinter(fileDiscovery: discovery) { _ in analyzer }

        _ = await linter.analyzeProject(
            at: "/tmp/project-under-test",
            ruleIdentifiers: [.directInstantiation],
            detector: PatternRegistryFactory.createConfiguredSystem().detector
        )

        #expect(discovery.recordedCalls.count == 2)
        let universe = try #require(discovery.recordedCalls.last)
        #expect(universe.directory == "/tmp/project-under-test")
        #expect(universe.excludedPaths.isEmpty)
        #expect(universe.excludedFilenames.isEmpty)
        #expect(universe.includeNestedPackages)
    }

    /// Per-file analysis covers exactly the files discovery returns: a returned file
    /// with a violation produces issues, and an empty list produces none.
    @Test
    func analyzesOnlyTheFilesDiscoveryReturns() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PLInjection-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let badFile = directory.appendingPathComponent("Bad.swift")
        try """
        import Foundation
        func work() {
            let name: String? = nil
            print(name!)
        }
        """.write(to: badFile, atomically: true, encoding: .utf8)

        // A real configured detector so per-file rules actually fire; the seam under
        // test is file discovery, not the (separately injected) detector.
        let detector = PatternRegistryFactory.createConfiguredSystem().detector

        // Discovery returns the file → it is analyzed → at least one per-file issue.
        let withFile = ProjectLinter(
            fileDiscovery: FakeFileDiscovery(files: [badFile.path])
        ) { _ in FakeCrossFileAnalyzer(issues: []) }
        let foundIssues = await withFile.analyzeProject(at: directory.path, detector: detector)
        #expect(foundIssues.isEmpty == false)

        // Discovery returns nothing → nothing is analyzed → no issues (cross-file empty too).
        let withoutFile = ProjectLinter(
            fileDiscovery: FakeFileDiscovery(files: [])
        ) { _ in FakeCrossFileAnalyzer(issues: []) }
        let emptyIssues = await withoutFile.analyzeProject(at: directory.path, detector: detector)
        #expect(emptyIssues.isEmpty)
    }

    /// File discovery receives the exclusion paths and nested-package flag derived
    /// from the configuration, confirming the seam forwards effective config.
    @Test
    func forwardsConfigurationToFileDiscovery() async throws {
        let discovery = FakeFileDiscovery(files: [])
        let linter = ProjectLinter(fileDiscovery: discovery) { _ in FakeCrossFileAnalyzer(issues: []) }

        let configuration = LintConfiguration(
            excludedPaths: ["Generated"],
            includeNestedPackages: true
        )
        _ = await linter.analyzeProject(
            at: "/tmp/project-under-test",
            configuration: configuration
        )

        let call = try #require(discovery.recordedCalls.first)
        #expect(call.includeNestedPackages)
        #expect(call.excludedPaths.contains("Generated"))

        // With nested packages in scope, the exclusion-free evidence walk is also the
        // construction universe, so no third walk is taken.
        #expect(discovery.recordedCalls.count == 2)
    }
}
