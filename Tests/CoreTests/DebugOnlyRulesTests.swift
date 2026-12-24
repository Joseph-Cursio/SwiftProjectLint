import SwiftParser
import SwiftProjectLintModels
@testable import SwiftProjectLintRules
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

/// The five rules that leave out debug-only code, each on the same `#if`s (#359).
///
/// What counts as debug-only is tested in `DebugOnlyCodeTests`. These check that every rule asks.
@Suite
struct DebugOnlyRulesTests {

    struct Rule: Sendable, CustomTestStringConvertible {
        let name: RuleIdentifier
        let category: PatternCategory
        /// One line that the rule reports in ordinary code.
        let code: String
        let makeVisitor: @Sendable (PatternCategory) -> BasePatternVisitor
        var testDescription: String { name.rawValue }

        /// The lines of `source` that the rule reports.
        func lines(in source: String) -> [Int] {
            let visitor = makeVisitor(category)
            let tree = Parser.parse(source: source)
            visitor.setSourceLocationConverter(SourceLocationConverter(fileName: "Screen.swift", tree: tree))
            visitor.setFilePath("Screen.swift")
            visitor.walk(tree)
            return visitor.detectedIssues.filter { $0.ruleName == name }.map(\.lineNumber)
        }
    }

    static let rules = [
        Rule(name: .printStatement, category: .codeQuality, code: "print(1)") {
            PrintStatementVisitor(patternCategory: $0)
        },
        Rule(name: .hardcodedSecret, category: .security, code: "let password = \"hunter2\"") {
            SecurityVisitor(patternCategory: $0)
        },
        Rule(name: .loggingSensitiveData, category: .security, code: "print(authToken)") {
            LoggingSensitiveDataVisitor(patternCategory: $0)
        },
        Rule(name: .insecureTransport, category: .security, code: "let address = \"http://api.acme.com\"") { category in
            InsecureTransportVisitor(pattern: SyntaxPattern(
                name: .insecureTransport,
                visitor: InsecureTransportVisitor.self,
                severity: .warning,
                category: category,
                messageTemplate: "{url}",
                suggestion: "",
                description: ""
            ))
        },
        Rule(name: .directInstantiation, category: .architecture, code: "let service = NetworkService()") {
            DirectInstantiationVisitor(patternCategory: $0)
        },
    ]

    @Test("the #else of #if DEBUG ships, so it is reported", arguments: rules)
    func releaseBranch(_ rule: Rule) {
        let source = "#if DEBUG\n\(rule.code)\n#else\n\(rule.code)\n#endif\n\(rule.code)"
        #expect(rule.lines(in: source) == [4, 6])
    }

    @Test("a nested #if doesn't end the debug branch", arguments: rules)
    func nested(_ rule: Rule) {
        let source = "#if DEBUG\n#if os(iOS)\n\(rule.code)\n#endif\n\(rule.code)\n#endif\n\(rule.code)"
        #expect(rule.lines(in: source) == [7])
    }

    @Test("under #if !DEBUG, the branches are the other way round", arguments: rules)
    func negated(_ rule: Rule) {
        let source = "#if !DEBUG\n\(rule.code)\n#else\n\(rule.code)\n#endif"
        #expect(rule.lines(in: source) == [2])
    }

    @Test("a condition that a release build can meet hides nothing", arguments: rules)
    func shared(_ rule: Rule) {
        #expect(rule.lines(in: "#if DEBUG || BETA\n\(rule.code)\n#endif") == [2])
        #expect(rule.lines(in: "#if DEBUG_MENU\n\(rule.code)\n#endif") == [2])
    }

    @Test("a logging call isn't reported for a name that only a debug build has in it")
    func debugOnlyArgument() throws {
        let logging = try #require(Self.rules.first { $0.name == .loggingSensitiveData })
        let source = """
        print(describe {
            #if DEBUG
            return authToken
            #else
            return "hidden"
            #endif
        })
        print(describe {
            #if DEBUG
            return "shown"
            #else
            return authToken
            #endif
        })
        """
        #expect(logging.lines(in: source) == [8])
    }
}
