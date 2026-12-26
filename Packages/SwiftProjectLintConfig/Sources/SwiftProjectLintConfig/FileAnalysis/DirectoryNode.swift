/// A node in a directory tree with tri-state check behavior.
///
/// Used by the GUI to let users visually include/exclude directories
/// from analysis. The tree is a reference type so parent-child toggle
/// propagation and ancestor recomputation can mutate in place.
public final class DirectoryNode: Identifiable, @unchecked Sendable {
    /// Relative path from the project root (e.g. "Sources/App/Views").
    public let id: String

    /// Last path component (e.g. "Views").
    public let name: String

    /// Depth in the tree (root = 0).
    public let depth: Int

    /// Child directories, sorted alphabetically.
    public var children: [DirectoryNode]

    /// Whether this directory is included in analysis.
    public var checkState: CheckState

    /// Back-pointer for ancestor recomputation.
    public weak var parent: DirectoryNode?

    /// Tri-state checkbox value.
    public enum CheckState: Equatable, Sendable {
        case checked
        case unchecked
        case mixed
    }

    public init(
        identifier: String,
        name: String,
        depth: Int,
        children: [DirectoryNode] = [],
        checkState: CheckState = .checked
    ) {
        self.id = identifier
        self.name = name
        self.depth = depth
        self.children = children
        self.checkState = checkState
    }

    // MARK: - Toggle Logic

    /// Sets this node and all descendants to checked or unchecked.
    public func setChecked(_ checked: Bool) {
        checkState = checked ? .checked : .unchecked
        for child in children {
            child.setChecked(checked)
        }
    }

    /// Walks up the parent chain, recomputing each ancestor's state
    /// based on its children.
    public func recomputeAncestorStates() {
        var current = parent
        while let node = current {
            node.recomputeFromChildren()
            current = node.parent
        }
    }

    /// Sets this node's state from its children's.
    ///
    /// Children that are all unchecked don't uncheck it: the files directly in it are still linted, so it is `.mixed`
    /// until it is unchecked itself, by a click or by a pattern.
    private func recomputeFromChildren() {
        if children.allSatisfy({ $0.checkState == .checked }) {
            checkState = .checked
        } else if checkState != .unchecked || children.contains(where: { $0.checkState != .unchecked }) {
            checkState = .mixed
        }
    }

    // MARK: - Excluded Paths

    /// Returns the relative directory paths that are unchecked.
    ///
    /// Optimization: if a parent is unchecked, its children are not emitted
    /// (the parent path with trailing `/` is sufficient for substring matching
    /// in `FileAnalysisUtils`).
    public func computeExcludedPaths() -> [String] {
        var result: [String] = []
        collectExcluded(into: &result)
        return result.sorted()
    }

    private func collectExcluded(into result: inout [String]) {
        if checkState == .unchecked {
            // Emit this path; skip children (parent exclusion is sufficient)
            result.append(path)
            return
        }
        // If checked or mixed, recurse into children
        for child in children {
            child.collectExcluded(into: &result)
        }
    }

    /// The `excluded_paths` to use for this tree, given the patterns it was loaded with.
    ///
    /// A loaded pattern stays as it was written unless a folder it leaves out has been checked since. That includes a
    /// pattern no folder shows, such as `**/*Mocks.swift` or a file's name. The folders unchecked since are added after
    /// them, as `Tests/*` rather than `Tests/`, which would leave out `UITests` too.
    ///
    /// The tree doesn't hold every folder (see `DirectoryScanner`). When `Generated/` is given up because one folder
    /// of that name was checked, the others in the tree stay out by their own paths, but one the scan didn't reach
    /// is linted.
    public func excludedPaths(keeping loaded: [String]) -> [String] {
        let nodes = allNodes()
        // An empty pattern is how the unchecked root was once saved, and it leaves nothing out.
        let kept = loaded.filter { pattern in
            pattern.isEmpty == false && nodes.contains { node in
                node.checkState != .unchecked && LintConfiguration.leavesOut(folder: node.path, pattern: pattern)
            } == false
        }
        let added = computeExcludedPaths().filter { folder in
            kept.contains { LintConfiguration.leavesOut(folder: folder, pattern: $0) } == false
        }
        return kept + added.map { LintConfiguration.globEscaped($0) + "*" }
    }

    /// The path as patterns are compared with it: from the root, ending in `/`, and empty for the root itself.
    private var path: String {
        id.isEmpty ? "" : id + "/"
    }

    // MARK: - Apply Loaded Config

    /// Unchecks the nodes that the given exclusion patterns leave out entirely, as a run would.
    ///
    /// A node whose children are all left out, but which no pattern leaves out itself, is `.mixed`: the files directly
    /// in it are still linted.
    public func applyExcludedPaths(_ paths: [String]) {
        guard paths.isEmpty == false else { return }
        if paths.contains(where: { $0.isEmpty || LintConfiguration.leavesOut(folder: path, pattern: $0) }) {
            setChecked(false)
            return
        }
        for child in children {
            child.applyExcludedPaths(paths)
        }
        if children.isEmpty == false {
            recomputeFromChildren()
        }
    }

    // MARK: - Traversal

    /// Returns all nodes in the tree (including self) in depth-first order.
    public func allNodes() -> [DirectoryNode] {
        var result = [self]
        for child in children {
            result.append(contentsOf: child.allNodes())
        }
        return result
    }
}
