import Core
import Foundation
import SwiftParser
import SwiftProjectLintModels
import SwiftProjectLintRegistry
@testable import SwiftProjectLintRules
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

/// The Large View Body rule counts the whole body, whatever is declared inside it.
@Suite("Large View Body")
struct LargeViewBodyTests {
    /// The line and message of each finding, in the order of the file.
    private func reported(_ source: String, rule: RuleIdentifier = .largeViewBody) -> [String] {
        PatternRegistryFactory.createConfiguredSystem().detector
            .detectPatterns(in: source, filePath: "V.swift", ruleIdentifiers: [rule])
            .sorted { $0.lineNumber < $1.lineNumber }
            .map { "\($0.lineNumber) \($0.message)" }
    }

    private func texts(_ count: Int) -> String {
        "VStack {\n" + (0..<count).map { "Text(\"\($0)\")" }.joined(separator: "\n") + "\n}"
    }

    @Test("a declaration between two halves doesn't restart the count", arguments: [
        "let title = \"A\"",
        "var title = \"A\"",
        "let body = 1",
        "let rows = { () -> Int in let first = 1; return first }()",
        "func title() -> String { \"A\" }",
        "func body() -> String { \"A\" }",
    ])
    func declarationInside(_ declaration: String) throws {
        let found = reported("""
        struct Big: View {
            var body: some View {
        \(texts(20))
        \(declaration)
        \(texts(20))
            }
        }
        """)
        #expect(found.count == 1)
        #expect(try #require(found.first).hasPrefix("2 Large view body in 'Big'"))
    }

    /// It used to be reported on the line of the `let`.
    @Test("a large body is reported once, where the body starts")
    func reportedOnce() {
        let found = reported("""
        struct Big: View {
            var body: some View {
        \(texts(30))
        let first = 1
        let second = 2
            }
        }
        """)
        #expect(found == ["2 Large view body in 'Big' with 33 statements"])
    }

    @Test("a declaration doesn't make a small body large")
    func smallBody() {
        #expect(reported("""
        struct Small: View {
            var body: some View {
        \(texts(10))
        let title = "A"
        \(texts(10))
            }
        }
        """).isEmpty)
    }

    @Test("each body has a count of its own")
    func separateCounts() {
        #expect(reported("""
        struct First: View {
            var body: some View {
                let title = "A"
        \(texts(15))
            }
            func row() -> some View {
        \(texts(15))
            }
        }
        struct Second: View {
            var body: some View {
                let title = "A"
        \(texts(15))
            }
        }
        """).isEmpty)
    }

    @Test("the limit is 25 statements", arguments: [(24, 0), (25, 1)])
    func limit(_ texts: Int, _ findings: Int) {
        let lines = (0..<texts).map { "Text(\"\($0)\")" }.joined(separator: "\n")
        // The `let` is a statement as well.
        #expect(reported("struct V: View { var body: some View {\nlet title = 1\n\(lines)\n} }").count == findings)
    }

    /// Statements in the braces of an `if` or a function used to count twice.
    @Test("each statement counts once, wherever it is", arguments: [
        ("var body: some View {", "}", 30),
        ("var body: some View { get {", "} }", 30),
        ("func body(content: Content) -> some View {", "}", 30),
        // What the statements are in is a statement too.
        ("var body: some View { VStack {", "} }", 31),
        ("var body: some View { if isOn {", "} }", 31),
        ("var body: some View { if isOn { } else {", "} }", 31),
        ("var body: some View { guard isOn else {", "} }", 31),
        ("var body: some View { for row in rows {", "} }", 31),
        ("var body: some View { switch state { case .on:", "} }", 31),
        ("var body: some View { func row() {", "} }", 31),
        ("var body: some View { VStack { if isOn {", "} } }", 32),
    ])
    func countedOnce(_ opening: String, _ closing: String, _ count: Int) {
        let lines = (0..<30).map { "Text(\"\($0)\")" }.joined(separator: "\n")
        #expect(reported("struct Big: View { \(opening)\n\(lines)\n\(closing) }") == [
            "1 Large view body in 'Big' with \(count) statements",
        ])
    }

    @Test("a body of 13 statements in a branch isn't large")
    func smallBranch() {
        let lines = (0..<13).map { "Text(\"\($0)\")" }.joined(separator: "\n")
        #expect(reported("struct V: View { var body: some View { if isOn {\n\(lines)\n} } }").isEmpty)
    }

    @Test("other ways to declare a body", arguments: [
        "struct Big: ViewModifier { func body(content: Content) -> some View {",
        "extension Big: View { var body: some View {",
        "struct Big: View { @ViewBuilder var body: some View {",
    ])
    func declarations(_ opening: String) throws {
        let found = reported("\(opening)\n\(texts(20))\nlet title = 1\n\(texts(20))\n} }")
        #expect(found.count == 1)
        #expect(try #require(found.first).hasPrefix("1 Large view body in 'Big'"))
    }

    @Test("a local called body isn't a view's body")
    func localBody() {
        #expect(reported("""
        struct Small: View {
            var body: some View { row() }
            func row() -> some View {
                let body = \(texts(30))
                return body
            }
        }
        """).isEmpty)
    }

    // MARK: - Types inside

    @Test("a large body is reported by its own view's name, whatever type is beside or in it", arguments: [
        ("struct Row: View { var body: some View { Text(\"\") } }", ""),
        ("", "struct Row: View { var body: some View { Text(\"\") } }"),
        ("", "final class Model { let body = 1 }"),
        ("", "protocol Part { var body: Int { get } }"),
    ])
    func nameOfTheView(_ member: String, _ local: String) throws {
        let found = reported("""
        struct Big: View {
            \(member)
            var body: some View {
                \(local)
                return \(texts(30))
            }
        }
        """)
        #expect(found.count == 1)
        #expect(try #require(found.first).hasPrefix("3 Large view body in 'Big'"))
    }

    @Test("the methods of a type in a body aren't in that body", arguments: ["struct", "class", "enum", "actor"])
    func membersOfLocalType(_ keyword: String) {
        #expect(reported("""
        struct Small: View {
            var body: some View {
                \(keyword) Rows {
                    func first() -> some View { \(texts(15)) }
                    func second() -> some View { \(texts(15)) }
                }
                return Text("")
            }
        }
        """).isEmpty)
    }

    @Test("a long method is a helper of the view in a body that declares it")
    func helperOfLocalView() throws {
        let found = reported("""
        struct Outer: View {
            var body: some View {
                struct Inner: View {
                    var body: some View { row() }
                    func row() -> some View {
        \(texts(60))
                    }
                }
                return Inner()
            }
        }
        """, rule: .largeViewHelper)
        #expect(found.count == 1)
        #expect(try #require(found.first).hasPrefix("5 Helper 'row' in 'Inner'"))
    }

    /// After the first `let` the code counted as outside the body, and so as a helper of the view.
    @Test("a long local in a body isn't a helper of the view")
    func localIsNoHelper() {
        let long = (0..<60).map { "print(\($0))" }.joined(separator: "\n")
        #expect(reported("""
        struct Big: View {
            var body: some View {
                let title = "A"
                let action = {
        \(long)
                }
                Button(title, action: action)
            }
        }
        """, rule: .largeViewHelper).isEmpty)
    }

    @Test("state read after a declaration is read in the body")
    func stateReadAfterDeclaration() {
        let visitor = PerformanceVisitor(patternCategory: .performance)
        visitor.walk(Parser.parse(source: """
        struct Counter: View {
            @State private var count = 0
            var body: some View {
                let title = "A"
                Text(title + "\\(self.count)")
            }
        }
        """))
        #expect(visitor.stateVariables["count"]?.isUsedInViewBody == true)
    }
}
