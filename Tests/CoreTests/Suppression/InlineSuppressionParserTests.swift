import SwiftParser
import SwiftProjectLintConfig
import SwiftProjectLintModels
import Testing

@Suite
struct InlineSuppressionParserTests {

    // MARK: - disable

    @Test func testDisableSpecificRule() {
        let source = """
        let x = 42 // something
        // swiftprojectlint:disable force-try
        let y = 1
        """
        let directives = InlineSuppressionParser.parse(fileContent: source)
        #expect(directives.count == 1)
        let directive = directives[0]
        #expect(directive.kind == .disable)
        #expect(directive.rules == [.forceTry])
        #expect(directive.line == 2)
    }

    @Test func testDisableAllRules() {
        let source = "// swiftprojectlint:disable"
        let directives = InlineSuppressionParser.parse(fileContent: source)
        #expect(directives.count == 1)
        #expect(directives[0].kind == .disable)
        #expect(directives[0].rules.isEmpty)
    }

    @Test func testDisableMultipleRulesOnOneLine() {
        let source = "// swiftprojectlint:disable force-try force-unwrap magic-number"
        let directives = InlineSuppressionParser.parse(fileContent: source)
        #expect(directives.count == 1)
        #expect(directives[0].rules == [.forceTry, .forceUnwrap, .magicNumber])
    }

    // MARK: - Unrecognized names

    @Test func testUnrecognizedNameIsKeptAndDoesNotTargetAllRules() {
        // The bug this records: an empty `rules` used to mean "all rules", so a
        // directive naming only an unknown rule became a blanket disable.
        let source = "// swiftprojectlint:disable totally-fictional-rule"
        let directives = InlineSuppressionParser.parse(fileContent: source)
        #expect(directives.count == 1)
        #expect(directives[0].rules.isEmpty)
        #expect(directives[0].unrecognizedNames == ["totally-fictional-rule"])
        #expect(directives[0].targetsAllRules == false)
    }

    @Test func testNamingNothingStillTargetsAllRules() {
        let directives = InlineSuppressionParser.parse(fileContent: "// swiftprojectlint:disable")
        #expect(directives[0].unrecognizedNames.isEmpty)
        #expect(directives[0].targetsAllRules)
    }

    @Test func testUnknownNameAlongsideAKnownOneLeavesTheKnownOne() {
        // Forward compatibility: a file naming a rule a newer build has must keep
        // working on an older one, which is why unknown tokens are ignored *as
        // rules*. That behaviour is unchanged; only the all-unknown case moved.
        let source = "// swiftprojectlint:disable force-try rule-from-the-future"
        let directives = InlineSuppressionParser.parse(fileContent: source)
        #expect(directives[0].rules == [.forceTry])
        #expect(directives[0].unrecognizedNames == ["rule-from-the-future"])
        #expect(directives[0].targetsAllRules == false)
    }

    @Test func testUnrecognizedNamesKeepSourceOrderAndSpelling() {
        // The audit quotes these back to the user, so case and order are the
        // author's, not the parser's.
        let source = "// swiftprojectlint:disable Zebra-Rule alpha-rule"
        let directives = InlineSuppressionParser.parse(fileContent: source)
        #expect(directives[0].unrecognizedNames == ["Zebra-Rule", "alpha-rule"])
    }

    // MARK: - enable

    @Test func testEnableRule() {
        let source = "// swiftprojectlint:enable force-try"
        let directives = InlineSuppressionParser.parse(fileContent: source)
        #expect(directives.count == 1)
        #expect(directives[0].kind == .enable)
        #expect(directives[0].rules == [.forceTry])
    }

    // MARK: - disable:next

    @Test func testDisableNext() {
        let source = "// swiftprojectlint:disable:next force-try"
        let directives = InlineSuppressionParser.parse(fileContent: source)
        #expect(directives.count == 1)
        #expect(directives[0].kind == .disableNext)
        #expect(directives[0].rules == [.forceTry])
        #expect(directives[0].line == 1)
    }

    // MARK: - disable:this

    @Test func testDisableThis() {
        let source = "// swiftprojectlint:disable:this force-try"
        let directives = InlineSuppressionParser.parse(fileContent: source)
        #expect(directives.count == 1)
        #expect(directives[0].kind == .disableThis)
        #expect(directives[0].rules == [.forceTry])
    }

    // MARK: - Where the comment stands

    @Test("disable:this is read after code", arguments: [
        ("let limit = 42 // swiftprojectlint:disable:this magic-number", 1),
        ("let limit = 42// swiftprojectlint:disable:this magic-number  ", 1),
        ("let limit = 42\t// swiftprojectlint:disable:this magic-number\nlet other = 1", 1),
        ("let text = \"a // b\" // swiftprojectlint:disable:this magic-number", 1),
        ("func run() {\n    call(\n        42, // swiftprojectlint:disable:this magic-number\n        1\n    )\n}", 3),
        ("/* why */ // swiftprojectlint:disable:this magic-number", 1),
        ("let text = \"\"\"\n    one\n    \"\"\" // swiftprojectlint:disable:this magic-number", 3),
        ("func run() {\n} // swiftprojectlint:disable:this magic-number", 2),
        ("#if DEBUG // swiftprojectlint:disable:this magic-number\n#endif", 1),
        ("let = = 42 // swiftprojectlint:disable:this magic-number", 1),
    ])
    func disableThisAfterCode(source: String, line: Int) throws {
        for text in [source, source.replacing("\n", with: "\r\n"), source.replacing("\n", with: "\r")] {
            let directives = InlineSuppressionParser.parse(fileContent: text)
            let directive = try #require(directives.first)
            #expect(directives.count == 1)
            #expect(directive.kind == .disableThis)
            #expect(directive.rules == [.magicNumber])
            #expect(directive.unrecognizedNames.isEmpty)
            #expect(directive.line == line)
        }
    }

    @Test("the other directives are ignored after code", arguments: ["disable", "enable", "disable:next"])
    func otherDirectivesAfterCode(keyword: String) {
        for code in ["let limit = 42 ", "}", "/* why */ ", "let text = \"\"\"\n    one\n    \"\"\" "] {
            let source = code + "// swiftprojectlint:\(keyword) magic-number\nlet other = 42"
            #expect(InlineSuppressionParser.parse(fileContent: source).isEmpty, "\(source)")
        }
    }

    @Test("a line of its own can come after anything", arguments: [
        "let limit = 42", "// a comment", "/// a doc comment", "/* one\n   two */", "", "{", "@",
        "let text = \"\"\"\n    one\n    \"\"\"", "let limit = 42 // swiftprojectlint:bogus",
    ])
    func directiveOnItsOwnLine(before: String) {
        let source = before + "\n    // swiftprojectlint:disable magic-number\nlet other = 42"
        let directives = InlineSuppressionParser.parse(fileContent: source)
        #expect(directives.map(\.kind) == [.disable])
        #expect(directives.first?.line == before.sourceLines.count + 1)
    }

    @Test("text that isn't a comment of its own is no directive", arguments: [
        "let text = \"\"\"\n// swiftprojectlint:disable\n\"\"\"",
        "let text = #\"\"\"\n// swiftprojectlint:disable\n\"\"\"#",
        "let text = \"// swiftprojectlint:disable:this\"",
        "let text = \"\\(value) // swiftprojectlint:disable:this\"",
        "/*\n// swiftprojectlint:disable\n*/",
        "/**\n// swiftprojectlint:disable\n*/",
        "let limit = 42 // see // swiftprojectlint:disable:this",
        "let limit = 42 /// swiftprojectlint:disable:this",
        "let limit = 42 /* swiftprojectlint:disable:this */",
    ])
    func notADirective(source: String) {
        #expect(InlineSuppressionParser.parse(fileContent: source).isEmpty)
    }

    @Test("directives come back in source order, with the tree passed in or not")
    func sourceOrder() {
        let source = """
        // swiftprojectlint:disable force-try
        let limit = 42 // swiftprojectlint:disable:this magic-number
        // swiftprojectlint:enable force-try
        """
        for tree in [nil, Parser.parse(source: source)] {
            let directives = InlineSuppressionParser.parse(fileContent: source, tree: tree)
            #expect(directives.map(\.kind) == [.disable, .disableThis, .enable])
            #expect(directives.map(\.line) == [1, 2, 3])
        }
    }

    // MARK: - Edge cases

    @Test func testCaseInsensitiveRuleName() {
        let source = "// swiftprojectlint:disable Force-Try"
        let directives = InlineSuppressionParser.parse(fileContent: source)
        #expect(directives.count == 1)
        #expect(directives[0].rules == [.forceTry])
    }

    @Test func testUnknownRuleNameIsIgnored() {
        let source = "// swiftprojectlint:disable not-a-real-rule"
        let directives = InlineSuppressionParser.parse(fileContent: source)
        // Directive is still parsed, but its rules set is empty (unknown token dropped)
        #expect(directives.count == 1)
        #expect(directives[0].rules.isEmpty)
    }

    @Test func testMalformedKeywordIsIgnored() {
        let source = "// swiftprojectlint:bogus force-try"
        let directives = InlineSuppressionParser.parse(fileContent: source)
        #expect(directives.isEmpty)
    }

    @Test func testNoDirectivesReturnsEmpty() {
        let source = """
        struct Foo {
            let x = 42
        }
        """
        #expect(InlineSuppressionParser.parse(fileContent: source).isEmpty)
    }

    @Test func testIndentedCommentIsParsed() {
        let source = "    // swiftprojectlint:disable force-try"
        let directives = InlineSuppressionParser.parse(fileContent: source)
        #expect(directives.count == 1)
    }

    @Test func testLineNumberIsCorrect() {
        let source = """
        line one
        line two
        // swiftprojectlint:disable force-try
        line four
        """
        let directives = InlineSuppressionParser.parse(fileContent: source)
        #expect(directives[0].line == 3)
    }
}
