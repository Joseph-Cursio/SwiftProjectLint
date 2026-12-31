@testable import App
import Foundation
import SwiftProjectLintModels
import Testing

/// What a save does when the project's configuration file is a symbolic link, as when several projects share one file:
/// LintStudioUI's `SafeFileWriter` writes the file that the link leads to.
@Suite("ContentViewModel saves through a symbolic link")
@MainActor
struct ContentViewModelSavedLinkTests {
    private let store = IsolatedDefaults()

    @Test("a save changes the shared file, keeps the link and leaves the backup in the project")
    func saveFollowsLink() async throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent("SharedConfig_\(UUID().uuidString)")
        defer { try? files.removeItem(at: root) }
        let project = root.appendingPathComponent("Project")
        try files.createDirectory(at: project, withIntermediateDirectories: true)

        let original = """
        disabled_rules:
          - "Magic Number"

        """
        let shared = root.appendingPathComponent("shared.yml")
        try original.write(to: shared, atomically: true, encoding: .utf8)
        let link = project.appendingPathComponent(".swiftprojectlint.yml")
        try files.createSymbolicLink(atPath: link.path, withDestinationPath: "../shared.yml")

        let viewModel = ContentViewModel(defaults: store.defaults)
        viewModel.selectedDirectory = project.path
        viewModel.loadConfigFromProject()
        await viewModel.treeScan?.value
        viewModel.ruleExclusions[.forceTry] = RuleExclusions(excludeTests: true, excludeViews: false)
        viewModel.saveConfigToProject()

        #expect(viewModel.configSaveError == nil)
        #expect(try files.destinationOfSymbolicLink(atPath: link.path) == "../shared.yml")
        #expect(try String(contentsOf: shared, encoding: .utf8).contains("Force Try"))

        #expect(try files.contentsOfDirectory(atPath: root.path).sorted() == ["Project", "shared.yml"])
        let backups = try files.contentsOfDirectory(atPath: project.path).filter { $0.hasSuffix(".backup") }
        let backup = try #require(backups.first)
        #expect(backups.count == 1)
        #expect(try String(contentsOf: project.appendingPathComponent(backup), encoding: .utf8) == original)
    }
}
