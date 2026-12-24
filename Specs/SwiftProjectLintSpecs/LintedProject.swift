import Foundation
import Gherkin
import SwiftProjectLintConfig
import SwiftProjectLintEngine
import SwiftProjectLintModels

/// A project a scenario describes. It is written to a new temporary folder each time it is used, and removed after.
struct LintedProject {
    /// The folder the project is written to, which a command line names.
    static let name = "MyApp"

    /// Each file's text, by its path from the project's root.
    var files: [String: String] = [:]
    /// The text of `.swiftprojectlint.yml`, or nil for a project without one.
    var configuration: String?

    /// The configuration as a run loads it from the project's root.
    func loadedConfiguration() throws -> LintConfiguration {
        try withFolder { root in
            LintConfigurationLoader.load(projectRoot: root.path)
        }
    }

    /// The issues a run reports, analysed as the command line tool does with no options.
    func lint() async throws -> [LintIssue] {
        try await withFolder { root in
            await ProjectLinter().analyzeProject(
                at: root.path,
                detector: PatternRegistryFactory.createConfiguredSystem().detector,
                configuration: LintConfigurationLoader.load(projectRoot: root.path)
            )
        }
    }

    /// The exit code of the command line tool, run with `arguments` in the folder that holds the project's.
    func exitCode(ofRunWith arguments: [String]) async throws -> Int32 {
        try await withFolder { root in
            try await CommandLineTool.exitCode(arguments: arguments, in: root.deletingLastPathComponent())
        }
    }

    private func withFolder<Result>(_ body: (URL) throws -> Result) throws -> Result {
        let root = try write()
        defer { Self.remove(root) }
        return try body(root)
    }

    private func withFolder<Result>(_ body: (URL) async throws -> Result) async throws -> Result {
        let root = try write()
        defer { Self.remove(root) }
        return try await body(root)
    }

    /// Writes the project into a new temporary folder, and returns its root.
    private func write() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftProjectLintSpecs-\(UUID().uuidString)")
            .appendingPathComponent(Self.name)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for (path, text) in files {
            let file = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try text.write(to: file, atomically: true, encoding: .utf8)
        }
        try configuration?.write(
            to: root.appendingPathComponent(LintConfigurationLoader.defaultFileName),
            atomically: true,
            encoding: .utf8
        )
        return root
    }

    private static func remove(_ root: URL) {
        try? FileManager.default.removeItem(at: root.deletingLastPathComponent())
    }
}
