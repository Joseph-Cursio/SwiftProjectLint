import Foundation
import SwiftParser
import SwiftProjectLintModels
@testable import SwiftProjectLintRules
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

@Suite
struct LegacyClosureSyntaxVisitorTests {

    // MARK: - Helper

    private func analyzeSource(
        _ source: String,
        filePath: String = "TestFile.swift"
    ) -> [LintIssue] {
        let visitor = LegacyClosureSyntaxVisitor(patternCategory: .modernization)
        let syntax = Parser.parse(source: source)
        let converter = SourceLocationConverter(fileName: filePath, tree: syntax)
        visitor.setSourceLocationConverter(converter)
        visitor.setFilePath(filePath)
        visitor.walk(syntax)
        return visitor.detectedIssues
    }

    private func filteredIssues(_ source: String) -> [LintIssue] {
        analyzeSource(source).filter { $0.ruleName == .legacyClosureSyntax }
    }

    // MARK: - Positive: flags redundant type annotations

    @Test func testFlagsExplicitTypesInMap() throws {
        let source = """
        let names = users.map { (user: User) -> String in
            return user.name
        }
        """
        let issues = filteredIssues(source)
        let issue = try #require(issues.first)
        #expect(issues.count == 1)
        #expect(issue.severity == .info)
        #expect(issue.message.contains("inferred"))
    }

    @Test func testFlagsExplicitTypesInFilter() {
        let source = """
        let adults = users.filter { (user: User) -> Bool in
            user.age >= 18
        }
        """
        let issues = filteredIssues(source)
        #expect(issues.count == 1)
    }

    @Test func testFlagsExplicitTypesInSorted() {
        let source = """
        let sorted = items.sorted { (lhs: Item, rhs: Item) -> Bool in
            lhs.date < rhs.date
        }
        """
        let issues = filteredIssues(source)
        #expect(issues.count == 1)
    }

    @Test func testFlagsExplicitTypesInForEach() {
        let source = """
        items.forEach { (item: Item) in
            process(item)
        }
        """
        let issues = filteredIssues(source)
        #expect(issues.count == 1)
    }

    // MARK: - Negative: should NOT flag

    @Test func testNoIssueForInferredTypes() {
        let source = """
        let names = users.map { user in user.name }
        """
        let issues = filteredIssues(source)
        #expect(issues.isEmpty)
    }

    @Test func testNoIssueForShorthandSyntax() {
        let source = """
        let names = users.map { $0.name }
        """
        let issues = filteredIssues(source)
        #expect(issues.isEmpty)
    }

    @Test func testNoIssueForNonInferrableContext() {
        let source = """
        let closure = { (value: Int) -> String in
            String(value)
        }
        """
        let issues = filteredIssues(source)
        #expect(issues.isEmpty)
    }

    @Test func testNoIssueForCustomFunction() {
        let source = """
        doWork { (result: Result) in
            handle(result)
        }
        """
        let issues = filteredIssues(source)
        #expect(issues.isEmpty)
    }

    @Test func testNoIssueForUnrelatedCode() {
        let source = """
        let count = items.count
        let first = items.first
        """
        let issues = filteredIssues(source)
        #expect(issues.isEmpty)
    }

    // MARK: - Types that the code needs

    @Test("types that can decide something aren't reported", arguments: [
        // The first value doesn't say its type
        "words.reduce(into: [:]) { (r: inout [String: Int], w: String) in r[w] = 1 }",
        "words.reduce([]) { (r: [String], w: String) in r + [w] }",
        "words.reduce(into: [:], { (r: inout [String: Int], w: String) in r[w] = 1 })",
        "words.reduce(nil) { (r: String?, w: String) in r ?? w }",
        "words.reduce(into: .init()) { (r: inout Set<String>, w: String) in r.insert(w) }",
        "words.reduce(into: Set()) { (r: inout Set<String>, w: String) in r.insert(w) }",
        "words.reduce(into: ([], [])) { (r: inout ([String], [String]), w: String) in r.0.append(w) }",
        "words.reduce(0) { (r: Double, w: String) in r + 1 }",
        "words.reduce(-1) { (r: Double, w: String) in r + 1 }",
        "let r: [String: Int]? = words.reduce(into: [:]) { (r: inout [String: Int], w: String) in r[w] = 1 }",
        // Neither does the receiver
        "[1, 2].map { (x: Double) in x / 2 }",
        "[1, 2].enumerated().map { (i: Int, x: Double) in x / 2 }",
        "(1...3).map { (x: Int8) in x / 2 }",
        "stride(from: 0, to: 10, by: 5).map { (x: CGFloat) in x / 2 }",
        "[Circle(), Square()].forEach { (shape: any Shape) in shape.draw() }",
        "let t: Transform = .map { (x: Int) in x }",
        "zip([1, 2], ns).map { (x: Double, n: Int) in x / 2 }",
        "Array(repeating: 1, count: 2).map { (x: Double) in x / 2 }",
        "Array(stride(from: 0, to: 10, by: 5)).map { (x: CGFloat) in x / 2 }",
        "([1, 2] + [3]).map { (x: Double) in x / 2 }",
        "(isOn ? [1, 2] : [3]).map { (x: Double) in x / 2 }",
        "[[1, 2], [3]][0].map { (x: Double) in x / 2 }",
        "[1, 2].first?.map { (x: Double) in x / 2 }",
        "(1...).prefix(3).map { (x: UInt8) in x / 2 }",
        "words.reduce(10 * 2) { (r: Double, w: String) in r + 1 }",
        // Substrings or slices of characters
        #"line.split(separator: ",").map { (part: Substring) in part.count }"#,
        // An earlier closure's result
        "ns.map { n in let a = Double(n); return a }.map { (x: Double) in x / 2 }",
        "ns.map { _ in 1 }.map { (x: Double) in x / 2 }",
        // The labels are the closure's own
        "pairs.map { (pair: (name: String, age: Int)) in pair.age }",
        "pairs.map { (pair: (name: String, age: Int)?) in pair?.age }",
        "pairs.map { (pair: (Int, (name: String, age: Int))) in pair.1.age }",
        "models.map { (model: consuming Model) in model.reset() }",
    ])
    func neededTypes(_ source: String) {
        #expect(filteredIssues(source).isEmpty)
    }

    @Test("types that the code already says are reported", arguments: [
        "words.reduce(into: [String: Int]()) { (r: inout [String: Int], w: String) in r[w] = 1 }",
        "words.reduce(into: Set<String>()) { (r: inout Set<String>, w: String) in r.insert(w) }",
        "words.reduce(into: Tally()) { (r: inout Tally, w: String) in r.add(w) }",
        "words.reduce(makeTally()) { (r: Tally, w: String) in r.adding(w) }",
        "words.reduce(start) { (r: Tally, w: String) in r.adding(w) }",
        "words.reduce(0) { (r: Int, w: String) in r + w.count }",
        "words.reduce(0.5) { (r: Double, w: String) in r + 1 }",
        #"words.reduce("") { (r: String, w: String) in r + w }"#,
        "words.reduce(false) { (r: Bool, w: String) in r || w.isEmpty }",
        "let r: [String: Int] = words.reduce(into: [:]) { (r: inout [String: Int], w: String) in r[w] = 1 }",
        "let r: [String: Int] = try words.reduce(into: [:]) { (r: inout [String:Int], w: String) in try add(w, &r) }",
        "words.reduce(-1) { (r: Int, w: String) in r + w.count }",
        "func f() -> [String: Int] { words.reduce(into: [:]) { (r: inout [String: Int], w: String) in r[w] = 1 } }",
        "func f() -> Double { print(1); return words.reduce(0) { (r: Double, w: String) in r + 1 } }",
        "var v: [String: Int] { words.reduce(into: [:]) { (r: inout [String: Int], w: String) in r[w] = 1 } }",
        "[1, 2].map { (x: Int) in x + 1 }",
        "(0..<count).map { (i: Int) in i * 2 }",
        "users.map { (user: User) -> String? in user.name }",
        "users.prefix(3).map { (user: User) in user.name }",
        "(users ?? []).map { (user: User) in user.name }",
        "users[0].tags.map { (tag: Tag) in tag.name }",
        "Array(users).map { (user: User) in user.name }",
        "Array(repeating: user, count: 3).map { (user: User) in user.name }",
        "users.map { $0.score }.map { (score: Double) in score / 2 }",
        "users.map { user -> Double in let s = user.score; return s }.map { (score: Double) in score / 2 }",
        "counts.sorted { (a: (key: String, value: Int), b: (key: String, value: Int)) in a.value < b.value }",
        "users.enumerated().map { (pair: (offset: Int, element: User)) in pair.offset }",
        #"line.split(separator: ",").map(String.init).map { (part: String) in part.count }"#,
        "users.map({ (user: User) in user.name })",
        "users.first(where: { (user: User) in user.isAdmin })",
        "pairs.map { (pair: (String, Int)) in pair.1 }",
    ])
    func redundantTypes(_ source: String) {
        #expect(filteredIssues(source).count == 1)
    }

    // MARK: - Length

    @Test("statements at every depth count towards the limit of ten", arguments: [(9, 1), (10, 0)])
    func countsNestedStatements(inLoop: Int, issues: Int) {
        let source = """
        items.forEach { (item: Item) in
            for part in item.parts {
        \(String(repeating: "        use(part)\n", count: inLoop))
            }
        }
        """
        #expect(filteredIssues(source).count == issues)
    }
}
