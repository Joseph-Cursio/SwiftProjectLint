import Foundation
import Testing

/// Keeps Specs/OUTCOMES.md in step with the features. A new feature goes under the outcome it serves.
@Suite
struct OutcomesPageTests {
    @Test
    func outcomesPageListsEveryFeature() throws {
        let specs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let page = try String(contentsOf: specs.appendingPathComponent("OUTCOMES.md"), encoding: .utf8)
        let targets = page.components(separatedBy: "](").dropFirst().map { target in
            String(target.prefix { ")#".contains($0) == false })
        }
        let links = Set(targets.filter { $0.hasPrefix("Features/") })
        let files = try FileManager.default.subpathsOfDirectory(atPath: specs.path)
            .filter { $0.hasPrefix("Features/") && $0.hasSuffix(".feature") }
        #expect(files.isEmpty == false, "No features found in \(specs.path)")

        for file in files {
            let isListed = links.contains { file == $0 || file.hasPrefix($0 + "/") }
            #expect(isListed, "Specs/OUTCOMES.md doesn't list \(file)")
        }
        for link in links {
            let isThere = files.contains { $0 == link || $0.hasPrefix(link + "/") }
            #expect(isThere, "Specs/OUTCOMES.md links to \(link), which isn't there")
        }
    }
}
