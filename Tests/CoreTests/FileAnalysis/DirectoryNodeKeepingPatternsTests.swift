import PropertyBased
@testable import SwiftProjectLintConfig
import Testing

/// `DirectoryNode.excludedPaths(keeping:)`: what the app runs with and saves for a tree loaded from a configuration.
@Suite
struct DirectoryNodeKeepingPatternsTests {

    /// Sources (App, Generated), Tests, UITests.
    private static func makeTree() -> DirectoryNode {
        let root = DirectoryNode(identifier: "", name: "Project", depth: 0)
        for path in ["Sources", "Sources/App", "Sources/Generated", "Tests", "UITests"] {
            let parentPath = path.split(separator: "/").dropLast().joined(separator: "/")
            let parent = root.allNodes().first { $0.id == parentPath } ?? root
            let name = path.split(separator: "/").last.map(String.init) ?? path
            let node = DirectoryNode(identifier: path, name: name, depth: parent.depth + 1)
            node.parent = parent
            parent.children.append(node)
        }
        return root
    }

    private static func loadedTree(_ patterns: [String]) -> DirectoryNode {
        let tree = makeTree()
        tree.applyExcludedPaths(patterns)
        return tree
    }

    private static func unchecked(_ tree: DirectoryNode) -> [String] {
        tree.allNodes().filter { $0.checkState == .unchecked }.map(\.id)
    }

    /// Checks or unchecks a folder as a click does.
    private static func set(_ path: String, checked: Bool, in tree: DirectoryNode) throws {
        let node = try #require(tree.allNodes().first { $0.id == path })
        node.setChecked(checked)
        node.recomputeAncestorStates()
    }

    private static let patterns = [
        "Tests/", "UITests/", "Sources/", "Sources/App/", "Sources/Generated/", "Generated/", "Sources/G", "HomeView",
        "Sources/*", "Sources/A*", "**/*Mocks.swift", "Sources/*View.swift", "*", "Vendor/", "build/",
    ]

    @Test
    func anUntouchedTreeGivesBackItsPatterns() async {
        let someOfThem = Gen<String?>.element(of: Self.patterns).map { $0 ?? "" }.array(of: 0...5)
        await propertyCheck(input: someOfThem) { loaded in
            #expect(Self.loadedTree(loaded).excludedPaths(keeping: loaded) == loaded)
        }
    }

    @Test("the tree shows a folder as unchecked when a pattern leaves out all of it", arguments: [
        ("Generated/", ["Sources/Generated"]),
        ("Tests/", ["Tests", "UITests"]),
        ("Sources/*", ["Sources", "Sources/App", "Sources/Generated"]),
        ("Sources/A*", ["Sources/App"]),
        ("Sources/*View.swift", []),
        ("**/Sources*", []),
        ("**/App*", []),
        ("Sources/*/", []),
        ("HomeView", []),
    ])
    func whatTheTreeShows(pattern: String, folders: [String]) {
        #expect(Self.unchecked(Self.loadedTree([pattern])) == folders)
    }

    @Test
    func unshownPatternsSurviveOtherChanges() throws {
        let loaded = ["**/*Mocks.swift", "HomeView", "Vendor/", "Sources/App/"]
        let tree = Self.loadedTree(loaded)
        try Self.set("UITests", checked: false, in: tree)
        #expect(tree.excludedPaths(keeping: loaded) == loaded + ["UITests/*"])
        try Self.set("Sources/App", checked: true, in: tree)
        #expect(tree.excludedPaths(keeping: loaded) == ["**/*Mocks.swift", "HomeView", "Vendor/", "UITests/*"])
    }

    @Test
    func checkingOneOfTheFoldersAPatternLeavesOutKeepsTheOthersOut() throws {
        let tree = Self.loadedTree(["Sources/*"])
        try Self.set("Sources/App", checked: true, in: tree)
        #expect(tree.excludedPaths(keeping: ["Sources/*"]) == ["Sources/Generated/*"])
    }

    /// The folders whose files `patterns` leave out, by the matching a run uses on files.
    private static func leftOut(by patterns: [String], in tree: DirectoryNode) -> Set<String> {
        let ids = tree.allNodes().map(\.id)
        return Set(ids.filter { id in
            let path = id.isEmpty ? "File.swift" : id + "/File.swift"
            return patterns.contains {
                LintConfiguration.pathMatches(relativePath: path, basename: "File.swift", pattern: $0)
            }
        })
    }

    /// The property the window rests on: whatever is clicked, a folder shown as unchecked is left out, and one that
    /// isn't is linted.
    @Test
    func aRunDoesWhatTheTreeShows() async {
        let somePatterns = Gen<String?>.element(of: Self.patterns).map { $0 ?? "" }.array(of: 0...3)
        let folders = Self.makeTree().allNodes().map(\.id)
        let someClicks = Gen<String?>.element(of: folders).map { $0 ?? "" }.array(of: 0...4)
        await propertyCheck(input: somePatterns, someClicks) { loaded, clicks in
            let tree = Self.loadedTree(loaded)
            for click in clicks {
                guard let node = tree.allNodes().first(where: { $0.id == click }) else { continue }
                node.setChecked(node.checkState == .unchecked)
                node.recomputeAncestorStates()
            }
            let saved = tree.excludedPaths(keeping: loaded)
            #expect(Self.leftOut(by: saved, in: tree) == Set(Self.unchecked(tree)))
            #expect(tree.excludedPaths(keeping: saved) == saved)
            #expect(Self.unchecked(Self.loadedTree(saved)) == Self.unchecked(tree))
        }
    }

    @Test
    func uncheckingOneFolderKeepsAnotherPatternThatEndsWithItsName() throws {
        let tree = Self.loadedTree(["UITests/"])
        try Self.set("Tests", checked: false, in: tree)
        #expect(tree.excludedPaths(keeping: ["UITests/"]) == ["UITests/", "Tests/*"])
    }

    @Test
    func aFolderNamedLikeAGlobIsLeftOutByItsOwnName() {
        let root = DirectoryNode(identifier: "", name: "Project", depth: 0)
        // Each beside a folder its name would match as a glob, or that it would be without its backslash. The last is
        // a `[` with an accent, one character to Swift.
        let unchecked = ["Old [1]", "a*b", "q?", #"b\c"#, "[\u{301}x"]
        for name in unchecked + ["Old 1", "axb", "qx", "bc", "Other"] {
            let node = DirectoryNode(identifier: name, name: name, depth: 1)
            node.parent = root
            root.children.append(node)
            node.setChecked(unchecked.contains(name) == false)
        }
        root.children[0].recomputeAncestorStates()
        #expect(Self.leftOut(by: root.excludedPaths(keeping: []), in: root) == Set(unchecked))
    }

    @Test
    func checkingAndUncheckingAFolderDoesNotLeaveOutTheOneAroundIt() throws {
        let loaded = ["Sources/App/", "Sources/Generated/"]
        let tree = Self.loadedTree(loaded)
        try Self.set("Sources/App", checked: true, in: tree)
        try Self.set("Sources/App", checked: false, in: tree)
        #expect(tree.excludedPaths(keeping: loaded) == loaded)
    }

    @Test
    func uncheckingTestsLeavesUITestsIn() throws {
        let tree = Self.makeTree()
        try Self.set("Tests", checked: false, in: tree)
        let saved = tree.excludedPaths(keeping: [])
        #expect(saved == ["Tests/*"])
        #expect(Self.unchecked(Self.loadedTree(saved)) == ["Tests"])
        // Out of a pattern that leaves out both.
        let both = Self.loadedTree(["Tests/"])
        try Self.set("UITests", checked: true, in: both)
        #expect(both.excludedPaths(keeping: ["Tests/"]) == ["Tests/*"])
    }

    @Test
    func uncheckingEverythingLeavesEverythingOut() {
        let tree = Self.makeTree()
        tree.setChecked(false)
        let saved = tree.excludedPaths(keeping: ["HomeView"])
        #expect(saved == ["HomeView", "*"])
        #expect(Self.loadedTree(saved).checkState == .unchecked)
        // As an earlier version saved it.
        #expect(Self.loadedTree([""]).excludedPaths(keeping: [""]) == ["*"])
    }

    @Test
    func aFolderHoldingOnlyExcludedOnesIsNotLeftOutItself() {
        let loaded = ["Sources/App/", "Sources/Generated/"]
        let tree = Self.loadedTree(loaded)
        #expect(tree.children.first?.checkState == .mixed)
        #expect(tree.excludedPaths(keeping: loaded) == loaded)
    }
}
