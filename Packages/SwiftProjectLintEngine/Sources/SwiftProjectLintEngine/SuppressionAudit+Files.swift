import Foundation
import SwiftProjectLintConfig

public extension SuppressionAudit {

    /// Every name in the suppression comments of `files` that matches no rule, in the order given.
    ///
    /// Paths are reported relative to `projectRoot`. A file outside it has no relative spelling, so
    /// it keeps its absolute path rather than get a shortened one that would be wrong. Unreadable
    /// files are skipped.
    ///
    /// Reading the comments parses each file that mentions a directive, as deep as it nests, so this
    /// runs on a large stack. It is no part of an analysis pass: it reads names, and creates no
    /// purity oracle.
    static func unrecognizedNames(
        inFiles files: [String],
        projectRoot: String
    ) async -> [UnrecognizedSuppressionName] {
        await LargeStackWorkers.run {
            let root = ProjectRoot(projectRoot)
            return files.flatMap { path -> [UnrecognizedSuppressionName] in
                guard let content = try? String(contentsOfFile: path, encoding: .utf8) else { return [] }
                return unrecognizedNames(
                    in: content,
                    filePath: root.relativePath(of: path)?.value ?? path
                )
            }
        }
    }
}
