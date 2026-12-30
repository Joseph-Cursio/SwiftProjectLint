import Foundation
import Gherkin

/// The `CLI` executable the package builds, run as a user runs `swiftprojectlint`.
enum CommandLineTool {
    /// The name a feature calls the tool by, which is the one its help gives.
    static let name = "swiftprojectlint"

    private final class BundleMarker {
        // Only its bundle is used, to find the folder the tests were built in.
    }

    /// What one run gave back.
    struct Run {
        let exitCode: Int32
        /// The report.
        let standardOutput: String
        /// What it wrote to standard error, where its warnings go.
        let standardError: String
    }

    /// Runs the tool in `folder`.
    static func run(arguments: [String], in folder: URL) async throws -> Run {
        // Files rather than pipes, which would stall a tool that wrote more than a pipe holds.
        let outputFile = folder.appendingPathComponent("standard-output.txt")
        let errorFile = folder.appendingPathComponent("standard-error.txt")
        try Data().write(to: outputFile)
        try Data().write(to: errorFile)
        let outputHandle = try FileHandle(forWritingTo: outputFile)
        defer { outputHandle.closeFile() }
        let errorHandle = try FileHandle(forWritingTo: errorFile)
        defer { errorHandle.closeFile() }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = folder
        process.standardOutput = outputHandle
        process.standardError = errorHandle
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            process.terminationHandler = { _ in continuation.resume() }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
        // A crash has a signal number where the exit code would be, and could pass for one.
        try expect(process.terminationReason == .exit, "The tool crashed, with signal \(process.terminationStatus).")
        return Run(
            exitCode: process.terminationStatus,
            standardOutput: try String(contentsOf: outputFile, encoding: .utf8),
            standardError: try String(contentsOf: errorFile, encoding: .utf8)
        )
    }

    /// SwiftPM builds the tool beside the test bundle.
    private static var executable: URL {
        Bundle(for: BundleMarker.self).bundleURL.deletingLastPathComponent().appendingPathComponent("CLI")
    }
}
