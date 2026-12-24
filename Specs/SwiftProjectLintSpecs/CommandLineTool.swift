import Foundation
import Gherkin

/// The `CLI` executable the package builds, run as a user runs `swiftprojectlint`.
enum CommandLineTool {
    /// The name a feature calls the tool by, which is the one its help gives.
    static let name = "swiftprojectlint"

    private final class BundleMarker {
        // Only its bundle is used, to find the folder the tests were built in.
    }

    /// Runs the tool in `folder` and returns its exit code. Its output isn't kept.
    static func exitCode(arguments: [String], in folder: URL) async throws -> Int32 {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = folder
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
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
        return process.terminationStatus
    }

    /// SwiftPM builds the tool beside the test bundle.
    private static var executable: URL {
        Bundle(for: BundleMarker.self).bundleURL.deletingLastPathComponent().appendingPathComponent("CLI")
    }
}
