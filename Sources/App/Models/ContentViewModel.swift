//
//  ContentViewModel.swift
//  SwiftProjectLint
//
//  Created by Joseph Cursio on 3/16/26.
//

import Foundation
import LintStudioCore
import Observation
import SwiftProjectLintConfig
import SwiftProjectLintEngine
import SwiftProjectLintModels
import SwiftProjectLintRegistry

/// View model that manages state and business logic for ContentView.
///
/// Extracted from ContentView to separate concerns: ContentView owns the view hierarchy,
/// while ContentViewModel owns state, persistence, and analysis orchestration.
@Observable
@MainActor
class ContentViewModel {
    var selectedDirectory: String = ""
    /// The security-scoped URL from the file picker — must be retained for access.
    var selectedDirectoryURL: URL?
    var isAnalyzing: Bool = false
    var lintIssues: [LintIssue] = []
    var showRuleSelector: Bool = false
    var enabledRuleNames: Set<RuleIdentifier>
    var showingDirectoryPicker: Bool = false
    var analysisTask: Task<Void, Never>?

    /// Per-rule exclusion flags (Exclude Tests, Exclude *View.swift).
    var ruleExclusions: [RuleIdentifier: RuleExclusions] = [:]

    /// Whether the current GUI state differs from the loaded YAML config.
    var configIsDirty: Bool = false

    /// Set when writing `.swiftprojectlint.yml` fails, so the view can surface
    /// the failure instead of silently reporting success. Cleared when the
    /// alert is dismissed.
    var configSaveError: String?

    /// Whether the config diff preview sheet is showing.
    var showingConfigDiffPreview: Bool = false

    /// The YAML string for the current on-disk config (before changes).
    var beforeYAML: String = ""

    /// The YAML string for the pending config (after changes).
    var afterYAML: String = ""

    /// The configuration as loaded from the YAML file (for dirty tracking).
    private var loadedConfig: LintConfiguration?

    /// The rules that were selected when the project's configuration file was loaded or saved, or `nil` when there is
    /// no such file.
    ///
    /// The selection is the app's own, not read from the file, so it may differ from the file's rule lists before
    /// anything is changed. Only a selection changed since then replaces those lists.
    private var rulesAtLoad: Set<RuleIdentifier>?

    /// Injected reference to the pattern registry from SystemComponents.
    var patternRegistry: SourcePatternRegistryProtocol?

    /// Injected detector with populated registry from SystemComponents.
    var detector: (any SourcePatternDetectorProtocol)?

    /// The project analyzer used for linting. Defaults to `ProjectLinter`.
    /// Inject a mock conforming to `ProjectAnalyzerProtocol` for testing.
    var analyzer: any ProjectAnalyzerProtocol = ProjectLinter()

    /// Configuration persistence (load/save YAML). Defaults to YAML file I/O.
    /// Inject a mock for testing without filesystem access.
    var configPersistence: any ConfigurationPersistenceProtocol = YAMLConfigurationPersistence()

    /// Directory tree for the selected project. Populated on folder selection.
    var directoryTree: DirectoryNode?

    /// The scan that fills in `directoryTree`.
    @ObservationIgnored private(set) var treeScan: Task<Void, Never>?

    /// Incremented on every tree toggle to force SwiftUI refresh.
    var treeVersion: Int = 0

    /// Where the enabled rules are saved, under `enabledRulesKey`: `.standard` in the app. A test gives a store of its
    /// own, as every test process on the machine shares `.standard`, and a parallel run's processes overwrite each
    /// other's rules.
    private let defaults: UserDefaults

    static let enabledRulesKey = "enabledLintRules"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        enabledRuleNames = Self.savedRules(in: defaults)
    }

    /// The rules saved in `defaults`, or every rule when none are.
    ///
    /// The set is read as names and each name is looked up on its own, so a name this build no
    /// longer has (a removed rule) is skipped. Decoding the whole set as `Set<RuleIdentifier>`
    /// failed on the first unknown name, which reset the user's selection to every rule, opt-in
    /// rules included.
    private static func savedRules(in defaults: UserDefaults) -> Set<RuleIdentifier> {
        if let data = defaults.data(forKey: enabledRulesKey),
           let names = try? JSONDecoder().decode([String].self, from: data) {
            let saved = Set(names.compactMap(RuleIdentifier.init(rawValue:)))
            if saved.isEmpty == false {
                return saved
            }
        }
        return Set(RuleIdentifier.allCases)
    }

    // MARK: - Computed Properties

    /// Pattern configuration that uses SwiftSyntax for all categories.
    var allPatternsByCategory: [PatternCategoryInfo] {
        PatternConfiguration.allPatternsByCategory(from: patternRegistry)
    }

    // MARK: - Actions

    /// Save enabled rules to UserDefaults.
    func saveEnabledRules() {
        if let data = try? JSONEncoder().encode(enabledRuleNames) {
            defaults.set(data, forKey: Self.enabledRulesKey)
        }
    }

    /// Opens the directory picker to select a project folder.
    func selectDirectory() {
        showingDirectoryPicker = true
    }

    /// Analyzes the selected project directory.
    func analyzeProject() {
        guard !selectedDirectory.isEmpty else { return }
        runLinter(at: selectedDirectory)
    }

    /// Cancels the current analysis task.
    func cancelAnalysis() {
        analysisTask?.cancel()
    }

    /// Determines which pattern categories have enabled rules.
    func getEnabledCategories() -> [PatternCategory] {
        PatternConfiguration.getEnabledCategories(
            patternRegistry: patternRegistry,
            enabledRuleNames: enabledRuleNames
        )
    }

    /// Filters lint issues to only include those from enabled rules using registry mapping.
    func filterIssuesByEnabledRules(_ issues: [LintIssue]) -> [LintIssue] {
        PatternConfiguration.filterIssuesByEnabledRules(issues, enabledRuleNames: enabledRuleNames)
    }

    // MARK: - Configuration

    /// The selected project's configuration file.
    private var configFileURL: URL {
        URL(fileURLWithPath: selectedDirectory).appendingPathComponent(configPersistence.defaultFileName)
    }

    /// Loads rule exclusions from a `.swiftprojectlint.yml` in the project directory.
    func loadConfigFromProject() {
        guard !selectedDirectory.isEmpty else { return }
        let config = configPersistence.load(projectRoot: selectedDirectory)
        loadedConfig = config
        rulesAtLoad = FileManager.default.fileExists(atPath: configFileURL.path) ? selectedRules : nil

        // Populate ruleExclusions from the loaded config's per-rule overrides
        ruleExclusions = config.ruleOverrides.mapValues { RuleExclusions.shown(by: $0.excludedPaths) }
        configIsDirty = false

        // Scan directory tree and apply loaded exclusions. Until that is done there is no tree, rather than the last
        // project's.
        directoryTree = nil
        scanDirectoryTree(excludedPaths: config.excludedPaths)
    }

    /// Scans the project directory structure and builds the check tree.
    func scanDirectoryTree(excludedPaths: [String] = []) {
        guard selectedDirectory.isEmpty == false else { return }
        treeScan?.cancel()
        treeScan = Task {
            let tree = await DirectoryScanner.scan(rootPath: selectedDirectory)
            // A later scan took its place.
            guard Task.isCancelled == false else { return }
            if excludedPaths.isEmpty == false {
                tree.applyExcludedPaths(excludedPaths)
            }
            directoryTree = tree
            treeVersion += 1
        }
    }

    /// Toggles a directory node's check state and recomputes ancestors.
    func toggleDirectoryNode(_ node: DirectoryNode) {
        let newState = node.checkState != .unchecked ? false : true
        node.setChecked(newState)
        node.recomputeAncestorStates()
        treeVersion += 1
        updateDirtyState()
    }

    /// Checks or unchecks every directory.
    func setAllDirectories(checked: Bool) {
        directoryTree?.setChecked(checked)
        treeVersion += 1
        updateDirtyState()
    }

    /// The top-level `excluded_paths`: the loaded ones, changed by what was checked and unchecked in the tree since.
    private func excludedPaths() -> [String] {
        let loaded = loadedConfig?.excludedPaths ?? []
        return directoryTree?.excludedPaths(keeping: loaded) ?? loaded
    }

    /// The per-rule overrides: the loaded ones, with each rule's checkboxes applied to its `excluded_paths`.
    private func ruleOverrides() -> [RuleIdentifier: LintConfiguration.RuleOverride] {
        var overrides = loadedConfig?.ruleOverrides ?? [:]
        for rule in Set(overrides.keys).union(ruleExclusions.keys) {
            let loaded = overrides[rule]
            overrides[rule] = LintConfiguration.RuleOverride(
                severity: loaded?.severity,
                excludedPaths: (ruleExclusions[rule] ?? RuleExclusions()).applied(to: loaded?.excludedPaths ?? [])
            )
        }
        return Self.withoutEmpty(overrides)
    }

    private static func withoutEmpty(
        _ overrides: [RuleIdentifier: LintConfiguration.RuleOverride]
    ) -> [RuleIdentifier: LintConfiguration.RuleOverride] {
        overrides.filter { $0.value.severity != nil || $0.value.excludedPaths.isEmpty == false }
    }

    /// Builds a `LintConfiguration` from the current GUI state, and from the loaded one for all that the GUI doesn't
    /// show. It is used for a run as well as for saving, so what is dropped here is ignored by the one and deleted by
    /// the other.
    private func buildConfiguration() -> LintConfiguration {
        let loaded = loadedConfig ?? .default
        let rules = ruleLists(replacing: loaded)
        return LintConfiguration(
            disabledRules: rules.disabled,
            enabledOnlyRules: rules.enabledOnly,
            excludedPaths: excludedPaths(),
            excludedFilenames: loaded.excludedFilenames,
            ruleOverrides: ruleOverrides(),
            architecturalLayers: loaded.architecturalLayers,
            enabledFrameworkAllowlists: loaded.enabledFrameworkAllowlists,
            includeNestedPackages: loaded.includeNestedPackages
        )
    }

    /// The file's rule lists, or the selected rules once the selection was changed, written the way the file already
    /// lists them. `enabled_only` also turns on the opt-in rules among them, so it isn't used for a selection of every
    /// rule, which is the default.
    private func ruleLists(
        replacing loaded: LintConfiguration
    ) -> (disabled: Set<RuleIdentifier>, enabledOnly: Set<RuleIdentifier>?) {
        if selectedRules == rulesAtLoad {
            return (loaded.disabledRules, loaded.enabledOnlyRules)
        }
        let disabled = RuleIdentifier.selectableRules.subtracting(selectedRules)
        guard loaded.enabledOnlyRules != nil, disabled.isEmpty == false else { return (disabled, nil) }
        return ([], selectedRules)
    }

    /// `enabledRuleNames` without the two names that aren't rules, which some selections hold and others don't.
    private var selectedRules: Set<RuleIdentifier> {
        RuleIdentifier.selectableRules.intersection(enabledRuleNames)
    }

    /// Prepares a diff preview of the config changes and shows the preview sheet.
    func showConfigDiffPreview() {
        let currentConfig = loadedConfig ?? LintConfiguration.default
        beforeYAML = LintConfigurationWriter.render(currentConfig)
        afterYAML = LintConfigurationWriter.render(buildConfiguration())
        showingConfigDiffPreview = true
    }

    /// Saves the current GUI state to `.swiftprojectlint.yml` in the project directory.
    ///
    /// Puts back the existing file's comments that stand above a key or a list item (`YAMLCommentPreserver` drops the
    /// others) and uses `SafeFileWriter` for atomic writes with timestamped backups. When the file is a symbolic link,
    /// the file it leads to is written and the link stays; the backup goes beside the link.
    func saveConfigToProject() {
        guard !selectedDirectory.isEmpty else { return }
        let config = buildConfiguration()
        let fileURL = configFileURL

        var content = LintConfigurationWriter.render(config)

        // Preserve comments from the existing file
        if let existingContent = try? String(contentsOf: fileURL, encoding: .utf8) {
            let preserver = YAMLCommentPreserver(yamlContent: existingContent)
            if !preserver.comments.isEmpty {
                content = preserver.reinsertComments(into: content)
            }
        }

        do {
            try SafeFileWriter.write(content, to: fileURL, createBackup: true)
        } catch {
            // Surface the failure and keep the dirty state so the user knows
            // their changes were NOT saved (previously this was swallowed and
            // the UI falsely reported success).
            configSaveError = "Couldn’t save \(configPersistence.defaultFileName): "
                + error.localizedDescription
            return
        }
        loadedConfig = config
        rulesAtLoad = selectedRules
        configIsDirty = false
    }

    /// Updates the dirty flag by comparing current state to the loaded config.
    func updateDirtyState() {
        let current = buildConfiguration()
        if let loaded = loadedConfig {
            configIsDirty = current.disabledRules != loaded.disabledRules
                || current.enabledOnlyRules != loaded.enabledOnlyRules
                || current.excludedPaths != loaded.excludedPaths
                || current.ruleOverrides != Self.withoutEmpty(loaded.ruleOverrides)
        } else {
            // No YAML file exists — dirty if any exclusions are set
            configIsDirty = !ruleExclusions.isEmpty
                && ruleExclusions.values.contains { $0.excludeTests || $0.excludeViews }
        }
    }

    // MARK: - Private

    /// Runs the project linter analysis at the given directory path.
    private func runLinter(at path: String) {
        guard !isAnalyzing else { return }

        analysisTask?.cancel()
        isAnalyzing = true

        let configuration = buildConfiguration()

        let enabledRules = Array(enabledRuleNames)
        let scopedURL = selectedDirectoryURL
        nonisolated(unsafe) let capturedDetector = detector
        let capturedAnalyzer = analyzer
        analysisTask = Task {
            let didAccess = scopedURL?.startAccessingSecurityScopedResource() ?? false
            defer {
                if didAccess { scopedURL?.stopAccessingSecurityScopedResource() }
            }

            let issues = await capturedAnalyzer.analyzeProject(
                at: path,
                categories: nil,
                ruleIdentifiers: enabledRules,
                detector: capturedDetector,
                configuration: configuration
            )

            guard !Task.isCancelled else {
                isAnalyzing = false
                return
            }

            lintIssues = issues
            isAnalyzing = false
        }
    }
}
