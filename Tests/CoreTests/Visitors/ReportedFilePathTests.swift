import Core
import Foundation
import SwiftProjectLintModels
import SwiftProjectLintRegistry
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

/// Findings name the file they are in. Without it the report is no help, and a rule's own `excluded_paths`
/// match nothing.
@Suite("Reported file path")
struct ReportedFilePathTests {
    private static let path = "Sources/Views/ContentView.swift"

    @Test("the memory management rules name the file", arguments: [
        (RuleIdentifier.potentialRetainCycle, "@StateObject var model: Model = Model()"),
        (.largeObjectInState, "@State var rows: [Int] = [\(String(repeating: "0, ", count: 101))]"),
    ])
    func memoryManagement(_ rule: RuleIdentifier, _ property: String) {
        let source = "struct ContentView: View {\n    \(property)\n}"
        let issues = PatternRegistryFactory.createConfiguredSystem().detector
            .detectPatterns(in: source, filePath: Self.path, ruleIdentifiers: [rule])
        #expect(issues.map(\.filePath) == [Self.path])
        #expect(issues.map(\.lineNumber) == [2])
        #expect(issues.map(\.ruleName) == [rule])
    }

    /// Some visitors keep the path in a property of their own, beside the base class's. One that was never set is how
    /// the memory management rules came to report every finding in a file called "unknown".
    @Test("a visitor that keeps the path itself is given it")
    func ownPathProperties() throws {
        var checked = 0
        for pattern in PatternRegistryFactory.createConfiguredSystem().visitorRegistry.getAllPatterns() {
            let type = try #require(pattern.visitor as? BasePatternVisitor.Type)
            let visitor = type.init(pattern: pattern)
            visitor.setFilePath(Self.path)
            // The base class has a path property as well, which a visitor that overrides `setFilePath` may leave unset.
            var mirror: Mirror? = Mirror(reflecting: visitor)
            while let current = mirror, current.subjectType != BasePatternVisitor.self {
                for case let (label?, value) in current.children where label.lowercased().hasSuffix("filepath") {
                    checked += 1
                    #expect((value as? String) == Self.path, "\(pattern.name.rawValue): \(label)")
                }
                mirror = current.superclassMirror
            }
        }
        // The check must be looking at something.
        #expect(checked > 20)
    }
}
