import Foundation
import SwiftProjectLintConfig
@testable import SwiftProjectLintEngine
import SwiftProjectLintModels
import Testing

/// A symlinked source file is classified **where the link is** — the shared spec's amendment A —
/// and one file on disk is one universe entry.
///
/// SwiftPM compiles `Sources/Lib/Item.swift` into `Lib` whether it is a file or a link to one, so
/// its types belong in the table wherever the target lives. Classifying by the target instead
/// dropped a production type whenever the target sat under a `Tests/` or `*Tests/` folder or a
/// hidden directory, and `countOf` stayed a candidate though the `Item` it builds mints a `UUID`.
/// SwiftInferProperties classifies the walked path, so the two consumers also built different
/// tables. Each test goes through `ProjectLinter` with the `sentinelAdd` sentinel, so an absence
/// proves the facts were live.
@Suite("The package purity classifies a symlink where the link is")
struct PackagePuritySymlinkTests {

    @Test("a link in Sources to a file under the root's Tests/ is compiled where the link is")
    func linkIntoInRootTestsRefutes() async throws {
        let refuting = try await Self.candidates(
            item: PackagePurityFixtures.refutingItem, at: "Tests/Shared/Item.swift",
            linkedAs: "../../Tests/Shared/Item.swift"
        )
        let control = try await Self.candidates(
            item: PackagePurityFixtures.plainItem, at: "Tests/Shared/Item.swift",
            linkedAs: "../../Tests/Shared/Item.swift"
        )
        #expect(control.contains("countOf"), "control lost the subject — the fixture is wrong")
        #expect(refuting.contains("sentinelAdd"), "the rule produced nothing, so the absence proves nothing")
        #expect(refuting.contains("countOf") == false, "the link was classified at its Tests/ target")
    }

    @Test("a link in Sources to a file in a hidden directory is compiled where the link is")
    func linkIntoHiddenDirectoryRefutes() async throws {
        let refuting = try await Self.candidates(
            item: PackagePurityFixtures.refutingItem, at: ".shared/Item.swift",
            linkedAs: "../../.shared/Item.swift"
        )
        #expect(refuting.contains("sentinelAdd"), "the rule produced nothing, so the absence proves nothing")
        #expect(refuting.contains("countOf") == false, "the link was classified at its hidden target")
    }

    @Test("a link to a file outside the root, under a directory named like a test target, refutes")
    func linkOutsideRootIntoTestsNamedDirectoryRefutes() async throws {
        // Outside the root the target's path is absolute, and an absolute path classified by its
        // components would read `SharedTests/` as a test folder — the link's location is the answer.
        let outside = FileManager.default.temporaryDirectory
            .appendingPathComponent("PackagePurityOutside-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: outside) }
        let target = outside.appendingPathComponent("SharedTests/Item.swift").path

        let refuting = try await Self.candidates(
            item: PackagePurityFixtures.refutingItem, at: target, linkedAs: target
        )
        #expect(refuting.contains("sentinelAdd"), "the rule produced nothing, so the absence proves nothing")
        #expect(refuting.contains("countOf") == false, "the link was classified at its outside target")
    }

    @Test("a test folder's link to a production file adds no entry, wherever the folder sorts", arguments: [
        (link: "Tests/LibTests/Item.swift", destination: "../../Sources/Lib/Item.swift"),
        (link: "AppTests/Item.swift", destination: "../Sources/Lib/Item.swift"),
        (link: "ATests/Shared/Item.swift", destination: "../../Sources/Lib/Item.swift"),
    ])
    func testTargetLinkToProductionIsOneEntry(link: String, destination: String) async throws {
        let root = try PackagePurityFixtures.makeProject([
            "Sources/Lib/Item.swift": PackagePurityFixtures.refutingItem,
            "Sources/Lib/Callers.swift": PackagePurityFixtures.callers,
        ])
        defer { try? FileManager.default.removeItem(atPath: root) }
        try PackagePurityFixtures.symlink(link, to: destination, in: root)

        // Classified at its target, the link came in as a second `Sources/Lib/Item.swift`. And
        // classify, *then* collapse: collapsed first, `AppTests/Item.swift` — the smaller path —
        // would stand for the file, and then be dropped as a test file, taking `Item` with it.
        let universe = await PackagePurityFixtures.universe(at: root)
        #expect(universe == ["Sources/Lib/Callers.swift", "Sources/Lib/Item.swift"], "link at \(link)")
        let found = await PackagePurityFixtures.candidateSymbols(at: root)
        #expect(found.contains("sentinelAdd"))
        #expect(found.contains("countOf") == false, "link at \(link)")
    }

    @Test("two production paths to one file keep the smaller path, whichever one is the link")
    func duplicateKeepsTheSmallestPath() async throws {
        // Smallest under `String <`, not first-seen: the entry must not depend on walk order, and
        // SwiftInferProperties keeps the same one. The `Lib` pairs are there because APFS lists
        // `Lib` before `B`, so first-seen and smallest disagree on the disk itself.
        let layouts = [
            (file: "Sources/A/Item.swift", link: "Sources/B/Item.swift"),
            (file: "Sources/B/Item.swift", link: "Sources/A/Item.swift"),
            (file: "Sources/B/Item.swift", link: "Sources/Lib/Item.swift"),
            (file: "Sources/Lib/Item.swift", link: "Sources/B/Item.swift"),
        ]
        for (file, link) in layouts {
            let root = try PackagePurityFixtures.makeProject([
                file: PackagePurityFixtures.refutingItem,
                "Sources/Lib/Callers.swift": PackagePurityFixtures.callers,
            ])
            defer { try? FileManager.default.removeItem(atPath: root) }
            let target = PathString.lastComponent(of: file)
            let directory = PathString.lastComponent(of: PathString.deletingLastComponent(of: file))
            try PackagePurityFixtures.symlink(link, to: "../\(directory)/\(target)", in: root)

            let universe = await PackagePurityFixtures.universe(at: root)
            #expect(universe == [min(file, link), "Sources/Lib/Callers.swift"], "real file at \(file), link at \(link)")
        }
    }

    @Test("the smaller path wins in either discovery order")
    func duplicateKeepsTheSmallestPathInEitherOrder() async throws {
        // The same rule with the order in hand rather than the file system's: a first-seen dedup
        // keeps `Sources/B/Item.swift` from the second order.
        let root = try PackagePurityFixtures.makeProject([
            "Sources/A/Item.swift": PackagePurityFixtures.refutingItem,
            "Sources/Lib/Callers.swift": PackagePurityFixtures.callers,
        ])
        defer { try? FileManager.default.removeItem(atPath: root) }
        try PackagePurityFixtures.symlink("Sources/B/Item.swift", to: "../A/Item.swift", in: root)
        let canonical = ProjectRoot(root).path
        let real = canonical + "/Sources/A/Item.swift"
        let link = canonical + "/Sources/B/Item.swift"
        let callers = canonical + "/Sources/Lib/Callers.swift"

        let shared = await ProjectLinter.parseOnce(
            .init(reportable: [], evidenceOnly: [], generated: [], constructionUniverse: [real, link, callers]),
            projectRoot: root
        )
        for order in [[real, link, callers], [link, real, callers]] {
            let kept = ProjectLinter.constructionSources(order, in: shared).map(\.relativePath)
            #expect(kept.sorted() == ["Sources/A/Item.swift", "Sources/Lib/Callers.swift"], "order \(order)")
        }
    }

    @Test("a link into an uncompiled nested package belongs to the package its link sits in")
    func linkIntoUncompiledPackageCountsWhereTheLinkIs() async throws {
        // `Demo/` is a nested package the root does not depend on, so its own files are out; the
        // link `Sources/Lib/Item.swift` is compiled into `Lib`, so it is in. Placed by where it
        // resolves, the link went out with `Demo/`.
        func project(linked: Bool) throws -> String {
            let root = try PackagePurityFixtures.makeProject([
                "Package.swift": PackagePurityManifestTests.rootManifest(dependencies: ""),
                "Demo/Package.swift": "// swift-tools-version:6.0\n",
                "Demo/Sources/Demo/Item.swift": PackagePurityFixtures.refutingItem,
                "Sources/Lib/Callers.swift": PackagePurityFixtures.callers,
            ])
            if linked {
                try PackagePurityFixtures.symlink(
                    "Sources/Lib/Item.swift", to: "../../Demo/Sources/Demo/Item.swift", in: root
                )
            }
            return root
        }
        let control = try project(linked: false)
        defer { try? FileManager.default.removeItem(atPath: control) }
        let uncompiled = await PackagePurityFixtures.candidateSymbols(at: control)
        #expect(uncompiled.contains("countOf"), "control: Demo is not compiled")

        let root = try project(linked: true)
        defer { try? FileManager.default.removeItem(atPath: root) }
        let universe = await PackagePurityFixtures.universe(at: root)
        #expect(universe == ["Sources/Lib/Callers.swift", "Sources/Lib/Item.swift"])
        let found = await PackagePurityFixtures.candidateSymbols(at: root)
        #expect(found.contains("sentinelAdd"))
        #expect(found.contains("countOf") == false, "the link was placed in Demo, where its target is")
    }

    @Test("a production link to a test suite's file keeps the file judged by the rules that read the purity")
    func productionLinkToASuiteFileIsJudged() async throws {
        // Alone, the file is out of the universe, and the readers say nothing about it. Linked from
        // `Sources/App/`, it is compiled where the link is, so its types are in the facts — and its
        // findings still name it by its target, which on its own spelling the universe leaves out.
        let root = try PackagePurityFixtures.makeProject([
            "tests/Support/Factory.swift": PackagePurityFixtures.probeFactory
        ])
        defer { try? FileManager.default.removeItem(atPath: root) }
        #expect(await PackagePurityFixtures.candidateSymbols(at: root).isEmpty, "the suite's file was judged")

        try PackagePurityFixtures.symlink(
            "Sources/App/Factory.swift", to: "../../tests/Support/Factory.swift", in: root
        )
        let found = await PackagePurityFixtures.candidateSymbols(at: root)
        #expect(found.contains("sentinelAdd"), "the linked file was taken for one the universe leaves out")
        #expect(found.contains("probeValue") == false, "Probe, compiled at the link, did not refute")
    }

    /// A link the run reaches but does not report on, between a file under `tests/` and production.
    struct UnreportedLink: Sendable, CustomTestStringConvertible {
        let testDescription: String
        /// Where `probeFactory` is written; findings on it name this path, whichever path reached it.
        let file: String
        let link: String
        let destination: String
        var excludedPaths: [String] = []
        var files: [String: String] = [:]
    }

    static let unreportedLinks = [
        UnreportedLink(
            testDescription: "a production link under excluded_paths",
            file: "tests/Support/Factory.swift",
            link: "Sources/Linked/Factory.swift", destination: "../../tests/Support/Factory.swift",
            excludedPaths: ["Sources/Linked/"]
        ),
        UnreportedLink(
            testDescription: "a link under tests/ to an excluded production file",
            file: "Sources/Core/Factory.swift",
            link: "tests/Support/Factory.swift", destination: "../../Sources/Core/Factory.swift",
            excludedPaths: ["Sources/Core/"]
        ),
        UnreportedLink(
            testDescription: "a production link in a nested package the root compiles but the run does not report",
            file: "tests/Support/Factory.swift",
            link: "Sub/Sources/Sub/Factory.swift", destination: "../../../tests/Support/Factory.swift",
            files: [
                "Package.swift": """
                // swift-tools-version:5.9
                import PackageDescription
                let package = Package(
                    name: "App", dependencies: [.package(path: "Sub")], targets: [.target(name: "App")]
                )
                """,
                "Sub/Package.swift": "// swift-tools-version:5.9\n",
            ]
        ),
    ]

    @Test("a production link the run does not report on still keeps its file judged", arguments: unreportedLinks)
    func unreportedProductionLinkKeepsTheFileJudged(link: UnreportedLink) async throws {
        // The universe ignores every reporting filter, so the link puts the file's types in the
        // facts though no reported path to the file is production. What the facts hold decides.
        var files = link.files
        files[link.file] = PackagePurityFixtures.probeFactory
        files["Sources/App/Lib.swift"] = "func appSum(_ first: Int, _ second: Int) -> Int { first + second }\n"
        let root = try PackagePurityFixtures.makeProject(files)
        defer { try? FileManager.default.removeItem(atPath: root) }
        try PackagePurityFixtures.symlink(link.link, to: link.destination, in: root)

        let issues = await ProjectLinter().analyzeProject(
            at: root,
            ruleIdentifiers: [.pureFunctionCandidate],
            detector: PatternRegistryFactory.createConfiguredSystem().detector,
            configuration: LintConfiguration(excludedPaths: link.excludedPaths)
        )
        let found = PackagePurityFixtures.symbols(issues.filter { $0.filePath == link.file })
        #expect(PackagePurityFixtures.symbols(issues).contains("appSum"), "the rule did not run")
        #expect(found.contains("sentinelAdd"), "a file whose types are in the facts was taken for unjudged")
        #expect(found.contains("probeValue") == false, "Probe, compiled at the link, did not refute")
    }

    // MARK: - Helpers

    /// The candidates of a project whose `Sources/Lib/Item.swift` is a link to `item`, written at
    /// `target` — a path under the root, or an absolute path outside it. `destination` is the
    /// link's text, resolved from `Sources/Lib/` when relative.
    private static func candidates(
        item: String, at target: String, linkedAs destination: String
    ) async throws -> Set<String> {
        let root = try PackagePurityFixtures.makeProject(["Sources/Lib/Callers.swift": PackagePurityFixtures.callers])
        defer { try? FileManager.default.removeItem(atPath: root) }
        let targetURL = target.hasPrefix("/")
            ? URL(fileURLWithPath: target)
            : URL(fileURLWithPath: root).appendingPathComponent(target)
        try FileManager.default.createDirectory(
            at: targetURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try item.write(to: targetURL, atomically: true, encoding: .utf8)
        try PackagePurityFixtures.symlink("Sources/Lib/Item.swift", to: destination, in: root)
        return await PackagePurityFixtures.candidateSymbols(at: root)
    }
}
