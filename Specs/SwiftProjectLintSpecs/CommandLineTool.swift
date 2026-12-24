import Foundation
import Gherkin

/// The `CLI` executable the package builds, run as a user runs `swiftprojectlint`.
enum CommandLineTool {
    /// The name a feature calls the tool by, which is the one its help gives.
    static let name = "swiftprojectlint"

    private final class BundleMarker {
        // Only its bundle is used, to find the folder the tests were built in.
    }

    /// What one run gave back. What it printed on standard output isn't kept.
    struct Run {
        let exitCode: Int32
        /// What it wrote to standard error, where its warnings go.
        let standardError: String
    }

    /// Runs the tool in `folder`.
    static func run(arguments: [String], in folder: URL) async throws -> Run {
        // A file rather than a pipe, which would stall a tool that wrote more than the pipe holds.
        let errorFile = folder.appendingPathComponent("standard-error.txt")
        try Data().write(to: errorFile)
        let errorHandle = try FileHandle(forWritingTo: errorFile)
        defer { errorHandle.closeFile() }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = folder
        process.standardOutput = FileHandle.nullDevice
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
            standardError: try String(contentsOf: errorFile, encoding: .utf8)
        )
    }

    /// SwiftPM builds the tool beside the test bundle.
    private static var executable: URL {
        Bundle(for: BundleMarker.self).bundleURL.deletingLastPathComponent().appendingPathComponent("CLI")
    }
}
