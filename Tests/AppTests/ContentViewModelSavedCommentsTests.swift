@testable import App
import Foundation
import Testing

/// What a save does with the comments in a configuration file: `LintConfigurationWriter` writes the file anew, and
/// LintStudioUI's `YAMLCommentPreserver` puts them back.
@Suite("ContentViewModel keeps the comments in the file")
@MainActor
struct ContentViewModelSavedCommentsTests {
    private let store = IsolatedDefaults()

    @Test("a save keeps each comment above its own key or list item")
    func saveKeepsComments() async throws {
        let commented = """
        # Our rules
        # for this project

        # Left out everywhere
        excluded_paths:
          # Written by a tool
          # on every build
          - "Generated/"

        rules:
          # Fine in scripts
          "Force Try":
            severity: warning
            # Only these
            excluded_paths:
              # Run by hand
              - "Scripts/"

        """
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("Comments_\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent(".swiftprojectlint.yml")
        try commented.write(to: file, atomically: true, encoding: .utf8)

        let viewModel = ContentViewModel(defaults: store.defaults)
        viewModel.selectedDirectory = root.path
        viewModel.loadConfigFromProject()
        await viewModel.treeScan?.value

        for _ in 1...2 {
            viewModel.saveConfigToProject()
            #expect(viewModel.configSaveError == nil)
            let saved = try String(contentsOf: file, encoding: .utf8)
            #expect(saved == commented)
        }
    }
}
