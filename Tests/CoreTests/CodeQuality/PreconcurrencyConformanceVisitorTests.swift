import SwiftParser
import SwiftProjectLintModels
@testable import SwiftProjectLintRules
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

@Suite
struct PreconcurrencyConformanceVisitorTests {

    private func issues(
        _ source: String,
        localTypes: Set<String> = ["ViewModel", "Outer", "Inner"],
        actors: Set<String> = []
    ) -> [LintIssue] {
        let visitor = PreconcurrencyConformanceVisitor(pattern: PreconcurrencyConformance().pattern)
        visitor.knownLocalTypeNames = localTypes
        visitor.knownActorTypes = ActorTypeCatalog(actors: actors)
        let tree = Parser.parse(source: source)
        visitor.setSourceLocationConverter(SourceLocationConverter(fileName: "V.swift", tree: tree))
        visitor.walk(tree)
        return visitor.detectedIssues
    }

    // MARK: - Detection

    @Test
    func reportsAnExtension() throws {
        let found = issues("extension ViewModel: @preconcurrency Store {}")
        #expect(found.count == 1)
        let issue = try #require(found.first)
        #expect(issue.ruleName == .preconcurrencyConformance)
        #expect(issue.severity == .warning)
        #expect(issue.message.contains("'ViewModel' to 'Store'"))
        #expect(issue.suggestion?.contains(": @MainActor Store") == true)
    }

    @Test("a type's own declaration is the project's, whatever the pre-scan found", arguments: [
        "final class Cache: @preconcurrency Store {}",
        "struct Cache: @preconcurrency Store {}",
        "enum Cache: @preconcurrency Store {}",
        "actor Cache: @preconcurrency Store {}",
        "final class Cache: NSObject, @preconcurrency Store {}",
        "final class Cache: @unchecked @preconcurrency Store {}",
        "enum Space { struct Cache<T>: @preconcurrency Store {} }",
        "struct Space { enum Cache: @preconcurrency Store {} }",
        "final class Space { actor Cache: @preconcurrency Store {} }",
        "actor Space { struct Cache: @preconcurrency Store {} }",
        "extension Space { final class Cache: @preconcurrency Store {} }",
        "func space() { final class Cache: @preconcurrency Store {} }",
    ])
    func reportsADeclaration(_ source: String) {
        #expect(issues(source, localTypes: []).map(\.message) == [
            "@preconcurrency on conformance of 'Cache' to 'Store' suppresses isolation errors "
                + "that belong to your code",
        ])
    }

    @Test("an extension of one of the project's types", arguments: [
        ("ViewModel<Int>", "ViewModel"),
        ("Outer.Inner", "Outer.Inner"),
        ("Outer<Int>.Inner", "Outer.Inner"),
    ])
    func reportsQualifiedAndGenericNames(_ type: String, _ name: String) {
        let found = issues("extension \(type): @preconcurrency Store {}")
        #expect(found.count == 1)
        #expect(found.first?.message.contains("'\(name)' to") == true)
    }

    @Test
    func reportsEachConformanceOnItsLine() {
        let found = issues("""
        extension ViewModel:
            @preconcurrency Store,
            Equatable,
            @preconcurrency Loading & Saving {}
        """)
        #expect(found.map(\.lineNumber) == [2, 4])
        #expect(found.last?.message.contains("to 'Loading & Saving'") == true)
    }

    @Test("an actor's conformance can't be on the main actor, so that isn't suggested")
    func suggestionForAnActor() {
        let found = issues("""
        actor Cache: @preconcurrency Store {}
        extension Cache: @preconcurrency Loading {}
        """, localTypes: ["Cache"], actors: ["Cache"])
        #expect(found.map(\.suggestion) == Array(
            repeating: "Make the members nonisolated, or the protocol's requirements async, "
                + "instead of using @preconcurrency.",
            count: 2
        ))
    }

    // MARK: - No issues

    @Test("what isn't a conformance of the project's own type", arguments: [
        "@preconcurrency import SomeLegacySDK",
        "extension ThirdParty: @preconcurrency Store {}",
        // `Inner` is the project's, but not this one.
        "extension ThirdParty.Inner: @preconcurrency Store {}",
        "extension ViewModel: Store {}",
        "extension ViewModel: @MainActor Store {}",
        "extension ViewModel: @unchecked Sendable {}",
        // The compiler says that the attribute has no effect on these.
        "extension ViewModel: @preconcurrency Sendable {}",
        "extension ViewModel: @preconcurrency @MainActor Store {}",
        "extension ViewModel { @preconcurrency func load() {} }",
        "@preconcurrency @MainActor final class ViewModel: Store {}",
        "@preconcurrency protocol Store: Sendable {}",
    ])
    func silent(_ source: String) {
        #expect(issues(source).isEmpty)
    }
}
