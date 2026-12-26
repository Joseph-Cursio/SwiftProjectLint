import Foundation
@testable import SwiftProjectLintConfig
import SwiftProjectLintModels
import Testing

/// Which file a finding is in, when `LintConfiguration.applyOverrides` asks a rule's `excluded_paths` about it.
@Suite
struct RuleExclusionPathTests {

    /// The paths still reported for a finding at each of `reported`, in a project holding `files`, when the rule
    /// leaves out `pattern`.
    private func pathsLeft(of reported: [String], in files: [String], excluding pattern: String) throws -> [String] {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("Overrides_\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        for file in files {
            let url = root.appendingPathComponent(file)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try "let value = 1\n".write(to: url, atomically: true, encoding: .utf8)
        }
        let issues = reported.map { path in
            LintIssue(
                severity: .error, message: "Force try", filePath: path, lineNumber: 1, suggestion: nil,
                ruleName: .forceTry
            )
        }
        let config = LintConfiguration(ruleOverrides: [.forceTry: .init(excludedPaths: [pattern])])
        return config.applyOverrides(to: issues, projectRoot: root.path).map(\.filePath)
    }

    @Test("a file at the root is not taken for one of the same name in a folder")
    func rootFileKeepsItsOwnPath() throws {
        // Several pairs: which of two files was taken for the other depended on the order of the walk.
        let atRoot = ["Alpha.swift", "Beta.swift", "Gamma.swift", "Delta.swift"]
        let inFolder = atRoot.map { "Sources/" + $0 }
        let left = try pathsLeft(of: atRoot + inFolder, in: atRoot + inFolder, excluding: "Sources/")
        #expect(left == atRoot)
    }

    @Test("a bare name that several files share is left out only when every one of them matches")
    func ambiguousBareNameIsKept() throws {
        let files = ["Sources/Alpha.swift", "Tests/Alpha.swift", "Sources/One/Beta.swift", "Sources/Two/Beta.swift"]
        let left = try pathsLeft(of: ["Alpha.swift", "Beta.swift"], in: files, excluding: "Sources/")
        #expect(left == ["Alpha.swift"])
    }

    @Test(
        "an accented name matches however its accent is stored",
        arguments: ["Sources/Café/", "Sources/Café/*", "**/Café*"]
    )
    func accentsMatchInEitherForm(pattern: String) throws {
        let path = "Sources/Café/Café.swift"
        let forms = [path.precomposedStringWithCanonicalMapping, path.decomposedStringWithCanonicalMapping]
        for form in [pattern.precomposedStringWithCanonicalMapping, pattern.decomposedStringWithCanonicalMapping] {
            #expect(try pathsLeft(of: forms, in: [path], excluding: form).isEmpty)
        }
    }
}
