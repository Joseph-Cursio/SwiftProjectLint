@testable import App
import Foundation
import SwiftProjectLintConfig
import SwiftProjectLintEngine
import SwiftProjectLintModels
import SwiftProjectLintRegistry
import Testing

private actor RunRecorder {
    private(set) var configuration: LintConfiguration?

    func record(_ configuration: LintConfiguration) {
        self.configuration = configuration
    }
}

/// Records the configuration it is run with.
private struct CapturingAnalyzer: ProjectAnalyzerProtocol {
    let recorder = RunRecorder()

    func analyzeProject(
        at _: String,
        categories _: [PatternCategory]?,
        ruleIdentifiers _: [RuleIdentifier]?,
        detector _: (any SourcePatternDetectorProtocol)?,
        configuration: LintConfiguration
    ) async -> [LintIssue] {
        await recorder.record(configuration)
        return []
    }
}

/// What the app does with the parts of a configuration file its window doesn't show: it runs with them, and a save
/// writes them back.
@Suite("ContentViewModel keeps what it does not show")
@MainActor
struct ContentViewModelKeptConfigTests {
    private let store = IsolatedDefaults()

    private static let yaml = """
    excluded_paths:
      - "**/*Mocks.swift"
      - "Sources/*View.swift"
      - "HomeView"
      - "Generated/"
    excluded_filenames:
      - "Constants.swift"
    include_nested_packages: true
    enabled_framework_allowlists:
      - "Foundation"
    architectural_layers:
      domain:
        paths: ["Domain/"]
        forbidden_imports: ["UIKit"]
    rules:
      Force Try:
        severity: warning
        excluded_paths:
          - "Scripts/"
          - "Tests/"
      Magic Number:
        excluded_paths:
          - "Tests/Fixtures/"
    """
    private static let loadedPaths = ["**/*Mocks.swift", "Sources/*View.swift", "HomeView", "Generated/"]

    /// Runs `body` with the view model of a project that has `yaml` and a few folders, once its tree is there.
    private func withProject(
        _ yaml: String = Self.yaml, _ body: (ContentViewModel, String) async throws -> Void
    ) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("KeptConfig_\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        for folder in ["Sources/Generated", "Sources/App", "Tests"] {
            try FileManager.default.createDirectory(
                at: root.appendingPathComponent(folder), withIntermediateDirectories: true
            )
        }
        try yaml.write(
            to: root.appendingPathComponent(".swiftprojectlint.yml"), atomically: true, encoding: .utf8
        )
        let viewModel = ContentViewModel(defaults: store.defaults)
        viewModel.selectedDirectory = root.path
        viewModel.loadConfigFromProject()
        await viewModel.treeScan?.value
        try await body(viewModel, root.path)
    }

    private func configurationOfRun(_ viewModel: ContentViewModel) async throws -> LintConfiguration {
        let analyzer = CapturingAnalyzer()
        viewModel.analyzer = analyzer
        viewModel.analyzeProject()
        await viewModel.analysisTask?.value
        return try #require(await analyzer.recorder.configuration)
    }

    private func toggle(_ folder: String, in viewModel: ContentViewModel) throws {
        viewModel.toggleDirectoryNode(try #require(viewModel.directoryTree?.allNodes().first { $0.id == folder }))
    }

    private func expectKept(_ config: LintConfiguration) {
        #expect(config.excludedPaths == Self.loadedPaths)
        #expect(config.excludedFilenames == ["Constants.swift"])
        #expect(config.includeNestedPackages)
        #expect(config.enabledFrameworkAllowlists == ["Foundation"])
        #expect(config.architecturalLayers.map(\.name) == ["domain"])
        #expect(config.architecturalLayers.first?.forbiddenImports == ["UIKit"])
        #expect(config.ruleOverrides == [
            .forceTry: .init(severity: .warning, excludedPaths: ["Scripts/", "Tests/"]),
            .magicNumber: .init(excludedPaths: ["Tests/Fixtures/"]),
        ])
    }

    @Test("a run uses them")
    func runUsesThem() async throws {
        try await withProject { viewModel, _ in
            expectKept(try await configurationOfRun(viewModel))
        }
    }

    @Test("a run uses them before the folders are scanned")
    func runBeforeTheScan() async throws {
        try await withProject { viewModel, _ in
            viewModel.directoryTree = nil
            expectKept(try await configurationOfRun(viewModel))
        }
    }

    @Test("a save keeps them")
    func saveKeepsThem() async throws {
        try await withProject { viewModel, path in
            viewModel.saveConfigToProject()
            #expect(viewModel.configSaveError == nil)
            expectKept(LintConfigurationLoader.load(projectRoot: path))
        }
    }

    @Test("ticking a folder changes only the patterns that leave it out")
    func togglingFolders() async throws {
        try await withProject { viewModel, path in
            #expect(viewModel.directoryTree?.allNodes().filter { $0.checkState == .unchecked }.map(\.id) == [
                "Sources/Generated"
            ])
            try toggle("Sources/Generated", in: viewModel)
            try toggle("Tests", in: viewModel)
            #expect(viewModel.configIsDirty)
            viewModel.saveConfigToProject()
            let saved = LintConfigurationLoader.load(projectRoot: path)
            #expect(saved.excludedPaths == Self.loadedPaths.dropLast() + ["Tests/*"])
        }
    }

    @Test("a rule's checkboxes change only their own patterns")
    func togglingCheckboxes() async throws {
        try await withProject { viewModel, path in
            #expect(viewModel.ruleExclusions[.forceTry] == RuleExclusions(excludeTests: true))
            #expect(viewModel.ruleExclusions[.magicNumber] == RuleExclusions())
            viewModel.ruleExclusions[.forceTry] = RuleExclusions(excludeViews: true)
            viewModel.ruleExclusions[.magicNumber] = nil
            viewModel.saveConfigToProject()
            #expect(LintConfigurationLoader.load(projectRoot: path).ruleOverrides == [
                .forceTry: .init(severity: .warning, excludedPaths: ["Scripts/", "**/*View.swift"]),
                .magicNumber: .init(excludedPaths: ["Tests/Fixtures/"]),
            ])
        }
    }

    @Test("Reset clears a rule's checkboxes and keeps its other paths")
    func resettingCheckboxes() async throws {
        try await withProject { viewModel, path in
            viewModel.ruleExclusions = [:]
            viewModel.saveConfigToProject()
            #expect(LintConfigurationLoader.load(projectRoot: path).ruleOverrides == [
                .forceTry: .init(severity: .warning, excludedPaths: ["Scripts/"]),
                .magicNumber: .init(excludedPaths: ["Tests/Fixtures/"]),
            ])
        }
    }

    nonisolated private static let listsOfRules = [
        "enabled_only: [\"Force Try\", \"Hardcoded Strings\"]", "disabled_rules: [\"Force Try\"]",
    ]

    @Test("a file's rule lists stay as they are until the selection is changed", arguments: listsOfRules)
    func ruleListsStay(yaml: String) async throws {
        try await withProject(yaml) { viewModel, path in
            let loaded = LintConfigurationLoader.load(projectRoot: path)
            viewModel.updateDirtyState()
            #expect(viewModel.configIsDirty == false)
            // The dialog's Select All leaves out the two names that aren't rules; Reset includes them.
            viewModel.enabledRuleNames = RuleIdentifier.selectableRules
            viewModel.updateDirtyState()
            #expect(viewModel.configIsDirty == false)
            try toggle("Tests", in: viewModel)
            #expect(viewModel.configIsDirty)
            try toggle("Tests", in: viewModel)
            #expect(viewModel.configIsDirty == false)
            try toggle("Tests", in: viewModel)
            viewModel.saveConfigToProject()
            let saved = LintConfigurationLoader.load(projectRoot: path)
            #expect(saved.enabledOnlyRules == loaded.enabledOnlyRules)
            #expect(saved.disabledRules == loaded.disabledRules)
            #expect(saved.excludedPaths == ["Tests/*"])
        }
    }

    @Test("a changed selection is written the way the file lists its rules", arguments: listsOfRules)
    func changedSelection(yaml: String) async throws {
        try await withProject(yaml) { viewModel, path in
            viewModel.enabledRuleNames = [.forceTry, .magicNumber]
            viewModel.updateDirtyState()
            #expect(viewModel.configIsDirty)
            viewModel.saveConfigToProject()
            let saved = LintConfigurationLoader.load(projectRoot: path)
            if yaml.hasPrefix("enabled_only") {
                #expect(saved.enabledOnlyRules == [.forceTry, .magicNumber])
                #expect(saved.disabledRules.isEmpty)
            } else {
                #expect(saved.enabledOnlyRules == nil)
                #expect(saved.disabledRules == RuleIdentifier.selectableRules.subtracting([.forceTry, .magicNumber]))
            }
            // Every rule is the default, and listing them all would turn on the opt-in ones.
            viewModel.enabledRuleNames = Set(RuleIdentifier.allCases)
            viewModel.saveConfigToProject()
            let reset = LintConfigurationLoader.load(projectRoot: path)
            #expect(reset.enabledOnlyRules == nil)
            #expect(reset.disabledRules.isEmpty)
        }
    }

    @Test("a project without a file is saved with the rules that are selected")
    func firstSave() async throws {
        try await withProject { viewModel, path in
            try FileManager.default.removeItem(atPath: path + "/.swiftprojectlint.yml")
            viewModel.enabledRuleNames = Set(RuleIdentifier.allCases).subtracting([.forceTry])
            viewModel.loadConfigFromProject()
            viewModel.saveConfigToProject()
            #expect(LintConfigurationLoader.load(projectRoot: path).disabledRules == [.forceTry])
        }
    }

    @Test("a rule's entry with nothing in it is no change")
    func emptyRuleEntry() async throws {
        try await withProject("rules:\n  Force Try:\n    severity: loud") { viewModel, _ in
            viewModel.updateDirtyState()
            #expect(viewModel.configIsDirty == false)
        }
    }

    @Test("the *View.swift checkbox also stands for the pattern without its **/")
    func shortViewsPattern() async throws {
        let ruleSection = "rules:\n  Force Try:\n    excluded_paths: [\"*View.swift\", \"A/\"]"
        try await withProject(ruleSection) { viewModel, path in
            #expect(viewModel.ruleExclusions[.forceTry] == RuleExclusions(excludeViews: true))
            viewModel.updateDirtyState()
            #expect(viewModel.configIsDirty == false)
            viewModel.ruleExclusions[.forceTry] = RuleExclusions()
            viewModel.saveConfigToProject()
            #expect(LintConfigurationLoader.load(projectRoot: path).ruleOverrides[.forceTry]?.excludedPaths == ["A/"])
        }
    }

    @Test("Uncheck All leaves everything out and can be saved")
    func uncheckingAll() async throws {
        try await withProject("disabled_rules: []") { viewModel, _ in
            let version = viewModel.treeVersion
            viewModel.setAllDirectories(checked: false)
            #expect(viewModel.treeVersion == version + 1)
            #expect(viewModel.configIsDirty)
            let configuration = try await configurationOfRun(viewModel)
            #expect(configuration.excludedPaths == ["*"])
        }
    }

    @Test("a scan that a later one replaced is not used")
    func replacedScan() async throws {
        try await withProject { viewModel, path in
            viewModel.scanDirectoryTree(excludedPaths: ["Tests/"])
            let replaced = viewModel.treeScan
            viewModel.selectedDirectory = path + "/Sources"
            viewModel.scanDirectoryTree()
            let version = viewModel.treeVersion
            await viewModel.treeScan?.value
            await replaced?.value
            #expect(viewModel.treeVersion == version + 1)
            #expect(viewModel.directoryTree?.children.map(\.name) == ["App", "Generated"])
        }
    }

    @Test("another project's folders are not used while the new one is scanned")
    func selectingAnotherProject() async throws {
        try await withProject { viewModel, _ in
            viewModel.selectedDirectory = "/nonexistent-\(UUID().uuidString)"
            viewModel.loadConfigFromProject()
            #expect(viewModel.directoryTree == nil)
            let configuration = try await configurationOfRun(viewModel)
            #expect(configuration.excludedPaths.isEmpty)
        }
    }
}
