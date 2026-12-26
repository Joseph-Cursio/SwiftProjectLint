import Foundation
import SwiftProjectLintModels

/// Utility functions for file system operations and analysis in SwiftUI projects.
///
/// This struct provides helper methods for finding Swift files, extracting view names,
/// and other file-related operations used during architectural analysis.
public enum FileAnalysisUtils {

    /// Extracts the view name from a given Swift file path.
    ///
    /// This method takes a file path string (e.g., "/Users/project/MyView.swift") and returns the base file name
    /// without its extension, which is used as the view's name in internal analysis. For example, given the input
    /// "/path/to/ContentView.swift", the returned view name will be "ContentView".
    ///
    /// - Parameter filePath: The full file system path to a Swift source file.
    /// - Returns: The name of the view, derived from the file name by removing the ".swift" extension.
    public static func extractSwiftBasename(from filePath: String) -> String {
        // Normalize Windows paths to use forward slashes
        let normalizedPath = filePath.replacingOccurrences(of: "\\", with: "/")
        let fileName = PathString.lastComponent(of: normalizedPath)

        // Remove the *extension* — a trailing suffix — and nothing else. This
        // was `replacingOccurrences(of: ".swift", with: "")`, which stripped
        // every occurrence anywhere in the name, so `My.swiftUI.helper.swift`
        // came back as `MyUI.helper` with the interior text silently eaten.
        //
        // The stem must be non-empty to strip: a file named exactly `.swift` is
        // a hidden file whose whole name is the dotted part, not a Swift source
        // file with an empty base name, so it is returned as-is. (Written out
        // rather than delegated to `deletingPathExtension`, which applies its
        // own leading-dot rules and disagrees with this docstring on names like
        // `..swift`.)
        let suffix = ".swift"
        guard fileName.hasSuffix(suffix), fileName.count > suffix.count else { return fileName }
        return String(fileName.dropLast(suffix.count))
    }

    /// Recursively searches the specified directory for Swift source files.
    ///
    /// This method traverses the directory tree rooted at the given `path`, returning the full file paths of all files
    /// with the `.swift` extension. It uses the file system's enumerator to efficiently locate all Swift files,
    /// regardless of their depth within the directory hierarchy.
    ///
    /// - Parameter path: The root directory path in which to search for Swift files.
    /// - Returns: An array of full file paths to `.swift` files found within the directory and its subdirectories.
    ///
    /// - Note: Hidden files, non-Swift files, and files inside system or build directories are not explicitly excluded
    ///         unless they lack the `.swift` file extension.
    /// - Warning: Symbolic links and circular directory structures may cause redundant file paths or infinite loops,
    ///            depending on the file system's enumerator behavior.
    public static func findSwiftFiles(
        in path: String,
        excludedPaths: [String] = [],
        excludedFilenames: [String] = [],
        includeNestedPackages: Bool = false
    ) -> [String] {
        enumerateSwiftFiles(
            in: path,
            excludedPaths: excludedPaths,
            excludedFilenames: excludedFilenames,
            includeNestedPackages: includeNestedPackages
        )
    }

    /// Async overload that runs file enumeration off the caller's actor.
    ///
    /// `@concurrent` leaves the caller's executor so that blocking file-system
    /// traversal does not run on `@MainActor` or any other actor-isolated caller,
    /// while preserving task priority and task-local values (unlike `Task.detached`).
    ///
    /// - Parameters:
    ///   - path: The root directory path in which to search for Swift files.
    ///   - excludedPaths: Path patterns to exclude, read as a rule's own `excluded_paths` are
    ///     (`LintConfiguration.pathMatches`).
    ///   - excludedFilenames: Basenames to exclude (matched against the file name only).
    /// - Returns: An array of full file paths to `.swift` files found within the directory and its subdirectories.
    @concurrent
    public static func findSwiftFiles(
        in path: String,
        excludedPaths: [String] = [],
        excludedFilenames: [String] = [],
        includeNestedPackages: Bool = false
    ) async -> [String] {
        enumerateSwiftFiles(
            in: path,
            excludedPaths: excludedPaths,
            excludedFilenames: excludedFilenames,
            includeNestedPackages: includeNestedPackages
        )
    }

    /// Returns `true` when `path` contains a first-party nested Swift package — a
    /// subdirectory (outside build/dependency directories) with its own
    /// `Package.swift`. This mirrors the skip performed by `findSwiftFiles`, so it
    /// reports exactly the packages a default (non-`includeNestedPackages`) run would
    /// exclude. The root's own `Package.swift` does not count. Returns on the first
    /// match and prunes build/checkout directories, so it never treats a third-party
    /// dependency checkout (e.g. under `.build`) as a first-party package.
    /// The directory names of the first-party nested packages a default run excludes,
    /// sorted, or `[]` when there are none.
    ///
    /// Same walk and same skip list as ``containsNestedPackage(in:)``, which stays as
    /// the fast predicate: it returns on the first match, and every caller that only
    /// needs to know *whether* to warn should keep using it. This one pays the full
    /// enumeration to say WHICH packages, and is worth that only where the names are
    /// going into a message — a reader who is told "excludes 1 nested package" still
    /// has to go find out which, and on a repo with several the count alone does not
    /// say whether the one they care about was in scope.
    public static func nestedPackageNames(in path: String) -> [String] {
        let fileManager = FileManager.default
        let rootURL = URL(fileURLWithPath: path, isDirectory: true)
        guard let enumerator = fileManager.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        ) else {
            return []
        }

        var names: Set<String> = []
        for case let itemURL as URL in enumerator {
            let isDirectory = (try? itemURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isDirectory else { continue }

            if isSkippedName(itemURL.lastPathComponent) {
                enumerator.skipDescendants()
                continue
            }
            if fileManager.fileExists(atPath: itemURL.appendingPathComponent("Package.swift").path) {
                names.insert(itemURL.lastPathComponent)
                // A package's own subdirectories are inside it, not beside it; descending
                // would report its vendored or example packages as separate skips.
                enumerator.skipDescendants()
            }
        }
        return names.sorted()
    }

    /// Whether any directory under `path`, other than skipped build and dependency folders, holds
    /// its own `Package.swift`.
    public static func containsNestedPackage(in path: String) -> Bool {
        let fileManager = FileManager.default
        let rootURL = URL(fileURLWithPath: path, isDirectory: true)
        guard let enumerator = fileManager.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        ) else {
            return false
        }

        for case let itemURL as URL in enumerator {
            let isDirectory = (try? itemURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isDirectory else { continue }

            if isSkippedName(itemURL.lastPathComponent) {
                enumerator.skipDescendants()
                continue
            }
            if fileManager.fileExists(atPath: itemURL.appendingPathComponent("Package.swift").path) {
                return true
            }
        }
        return false
    }

    /// Directories to skip during file enumeration. These are build artifacts,
    /// dependency checkouts, and VCS directories that should never be linted.
    static let skippedDirectories: Set<String> = [
        ".build", ".git", ".swiftpm", "DerivedData", "Pods",
        ".hg", ".svn", "node_modules", "Carthage",
    ]

    /// Whether a file or directory named `name` is skipped with everything below it: one of
    /// ``skippedDirectories``, or a hidden name — one that starts with `.`.
    ///
    /// **Hidden means the name, not the flag.** The walks once enumerated with `.skipsHiddenFiles`,
    /// which also drops anything carrying macOS's `UF_HIDDEN` flag (`chflags hidden`, or a Finder
    /// "hide"). SwiftPM compiles a flagged source like any other, so the construction universe lost
    /// its types and under-refuted; SwiftInferProperties' walk never skipped them. Now a flagged file
    /// is walked, universe and reporting alike, and a dot-prefixed one is skipped as before (the
    /// shared spec's amendment 3, M).
    private static func isSkippedName(_ name: String) -> Bool {
        name.hasPrefix(".") || skippedDirectories.contains(name)
    }

    private static func enumerateSwiftFiles(
        in path: String,
        excludedPaths: [String] = [],
        excludedFilenames: [String] = [],
        includeNestedPackages: Bool = false
    ) -> [String] {
        let fileManager = FileManager.default
        var swiftFiles: [String] = []
        // Canonicalised once, and enumerated at the canonical URL rather than the given one: a root
        // that is itself a symlink to a directory makes `enumerator(at:)` yield zero items, so a
        // project linted through a symlinked path reported no files and exit 0. See `ProjectRoot`.
        let root = ProjectRoot(path)

        // No `.skipsHiddenFiles`: a dot-prefixed name is pruned below, but the `UF_HIDDEN` flag is
        // no reason to skip a file the compiler builds (`isSkippedName`).
        guard let enumerator = fileManager.enumerator(
            at: root.url,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        ) else {
            return swiftFiles
        }

        for case let itemURL as URL in enumerator {
            let isDirectory = (try? itemURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            // An item the enumerator produced is under the root, so `nil` means something changed
            // underfoot. Skipping it is the only safe answer: the previous unguarded `dropFirst`
            // carried on with a tail of the wrong length, and that tail drove both the skip check
            // below and the user's `excluded_paths` — an exclusion that silently stops excluding.
            guard let relative = root.relativePath(of: itemURL.path) else {
                if isDirectory { enumerator.skipDescendants() }
                continue
            }

            if isPruned(
                relative: relative,
                itemURL: itemURL,
                isDirectory: isDirectory,
                excludedPaths: excludedPaths,
                includeNestedPackages: includeNestedPackages
            ) {
                // Prune the entire subtree rather than filtering each file individually — this
                // avoids walking thousands of build artefacts. A pruned *file* has no descendants,
                // which is why the call is gated.
                if isDirectory { enumerator.skipDescendants() }
                continue
            }

            if !isDirectory, isCollectableSwiftFile(itemURL, excludedFilenames: excludedFilenames) {
                swiftFiles.append(itemURL.path)
            }
        }

        return swiftFiles
    }

    /// Whether the item at `relative` should be skipped along with anything below it.
    ///
    /// The three reasons a subtree is dropped, in one place: a skipped or hidden name anywhere in
    /// the path, a nested Swift package, and a user-configured exclusion. They were three branches in
    /// the walk, each repeating the `skipDescendants()` gate; collapsing them leaves the walk with
    /// one decision and puts the policy where it can be read on its own.
    private static func isPruned(
        relative: RelativePath,
        itemURL: URL,
        isDirectory: Bool,
        excludedPaths: [String],
        includeNestedPackages: Bool
    ) -> Bool {
        if relative.components.contains(where: isSkippedName) { return true }

        // A directory with its own Package.swift is a separate Swift package, normally linted only
        // when the tool is invoked with that directory as root. Opting in with
        // `includeNestedPackages` keeps them in scope so cross-file rules can span the boundary;
        // build artefacts and resolved dependencies (under .build / Pods / Carthage) are already
        // pruned above, so this reaches first-party local packages without pulling in third-party
        // code.
        if !includeNestedPackages, isDirectory,
           FileManager.default.fileExists(
               atPath: itemURL.appendingPathComponent("Package.swift").path
           ) {
            return true
        }

        return excludedPaths.contains { pattern in
            // A pattern with a * describes files. A folder that matches one by itself, as `Views` does
            // `**/V*`, says nothing about the files in it, so each of those is asked instead.
            if isDirectory, pattern.contains("*") { return false }
            return LintConfiguration.pathMatches(
                relativePath: relative.value,
                basename: itemURL.lastPathComponent,
                pattern: pattern
            )
        }
    }

    /// Whether `url` is a Swift file the caller asked to keep.
    ///
    /// Split out of `enumerateSwiftFiles` to keep that within the cyclomatic-complexity
    /// budget. The filename comparison is against the basename alone and is exact:
    /// `excludedPaths` already covers location and name-shaped globs, so this is for a
    /// filename that recurs across the tree.
    static func isCollectableSwiftFile(
        _ url: URL,
        excludedFilenames: [String]
    ) -> Bool {
        url.pathExtension == "swift" && !excludedFilenames.contains(url.lastPathComponent)
    }
}
