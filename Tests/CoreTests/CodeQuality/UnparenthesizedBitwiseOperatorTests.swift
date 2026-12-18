import SwiftParser
import SwiftProjectLintModels
@testable import SwiftProjectLintRules
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

@Suite
struct UnparenthesizedBitwiseOperatorTests {

    func issues(_ source: String) -> [LintIssue] {
        let tree = Parser.parse(source: source)
        let visitor = UnparenthesizedBitwiseOperatorVisitor(pattern: UnparenthesizedBitwiseOperator().pattern)
        visitor.setFilePath("Test.swift")
        visitor.setSourceLocationConverter(SourceLocationConverter(fileName: "Test.swift", tree: tree))
        visitor.walk(tree)
        return visitor.detectedIssues.filter { $0.ruleName == .unparenthesizedBitwiseOperator }
    }

    /// Checks one finding on `expression`, quoting it and both readings.
    private func expectReadings(
        _ expression: String,
        swift: String,
        cFamily: String,
        quoted: String? = nil
    ) throws {
        let found = issues("let x = \(expression)")
        let issue = try #require(found.first, "\(expression)")
        #expect(found.count == 1, "\(expression)")
        #expect(issue.severity == .info)
        #expect(issue.message.hasPrefix("`\(quoted ?? expression)` "), "\(issue.message)")
        #expect(issue.message.contains("Swift reads it as `\(swift)`"), "\(issue.message)")
        #expect(issue.message.hasSuffix("would read `\(cFamily)`"), "\(issue.message)")
        #expect(issue.suggestion?.contains("`\(swift)` keeps today's result") == true)
        #expect(issue.suggestion?.contains("If `\(cFamily)` was meant") == true)
    }

    // MARK: - Reported, with both readings

    @Test("a shift sharing an operand with arithmetic is reported", arguments: [
        ("a * 1 << n", "a * (1 << n)", "(a * 1) << n"),
        ("1 << width - 1", "(1 << width) - 1", "1 << (width - 1)"),
        ("a + b >> 1", "a + (b >> 1)", "(a + b) >> 1"),
        ("a / b >> c", "a / (b >> c)", "(a / b) >> c"),
        ("a % b << c", "a % (b << c)", "(a % b) << c"),
        ("a &+ b &<< c", "a &+ (b &<< c)", "(a &+ b) &<< c"),
        ("a &- b &>> c", "a &- (b &>> c)", "(a &- b) &>> c"),
        ("a &* b << c", "a &* (b << c)", "(a &* b) << c"),
        ("a + b << c * d", "a + (b << c) * d", "(a + b) << (c * d)"),
        ("-a << b + c", "(-a << b) + c", "-a << (b + c)"),
        ("load(a, b) << 2 + 1", "(load(a, b) << 2) + 1", "load(a, b) << (2 + 1)"),
        (#""a   b".count << 2 + 1"#, #"("a   b".count << 2) + 1"#, #""a   b".count << (2 + 1)"#),
    ])
    func shifts(expression: String, swift: String, cFamily: String) throws {
        try expectReadings(expression, swift: swift, cFamily: cFamily)
    }

    @Test("two shifts cannot be chained in Swift, so C's reading parenthesizes the first")
    func shiftsAroundArithmetic() throws {
        try expectReadings(
            "1 << a + 1 << b",
            swift: "(1 << a) + (1 << b)",
            cFamily: "(1 << (a + 1)) << b"
        )
    }

    @Test("&, | or ^ with arithmetic is reported when the two tables disagree", arguments: [
        ("x + 7 & ~7", "x + (7 & ~7)", "(x + 7) & ~7"),
        ("a & b * c", "(a & b) * c", "a & (b * c)"),
        ("a & b - c", "(a & b) - c", "a & (b - c)"),
        ("a | b + c", "(a | b) + c", "a | (b + c)"),
        ("a ^ b &+ c", "(a ^ b) &+ c", "a ^ (b &+ c)"),
        ("seed ^ hash << 6 + x", "(seed ^ hash << 6) + x", "seed ^ hash << (6 + x)"),
    ])
    func bitwiseWithArithmetic(expression: String, swift: String, cFamily: String) throws {
        try expectReadings(expression, swift: swift, cFamily: cFamily)
    }

    @Test("Swift ranks | and ^ together, where C ranks ^ first")
    func orThenExclusiveOr() throws {
        try expectReadings("a | b ^ c", swift: "(a | b) ^ c", cFamily: "a | (b ^ c)")
    }

    @Test("spacing does not change precedence, so it does not excuse the mix", arguments: [
        "1<<n - 1", "x+7&m", "a|b+c",
    ])
    func tightSpacing(expression: String) {
        #expect(issues("let x = \(expression)").count == 1, "\(expression)")
    }

    @Test("only the stretch that is grouped differently is quoted", arguments: [
        ("limit < 1 << n - 1", "`1 << n - 1`"),
        ("a + b == c + d << 2", "`c + d << 2`"),
        ("ready ? 0 : 1 << n - 1", "`1 << n - 1`"),
        ("1 << n - 1 as Int", "`1 << n - 1`"),
        ("fallback ?? size + 7 & mask", "`size + 7 & mask`"),
        ("lanes .== base + 1 << n", "`base + 1 << n`"),
        ("1 << n - 1 ~= value", "`1 << n - 1`"),
    ])
    func quotesOnlyThePiece(expression: String, quoted: String) throws {
        let found = issues("let x = \(expression)")
        let issue = try #require(found.first, "\(expression)")
        #expect(found.count == 1, "\(expression)")
        #expect(issue.message.hasPrefix(quoted), "\(issue.message)")
    }

    @Test("two separate mixes in one expression are two findings")
    func twoPieces() {
        #expect(issues("let x = 1 << a - 1 == 1 << b - 1").count == 2)
    }

    @Test("a mix is found wherever an expression can be", arguments: [
        "x = 1 << n - 1",
        "x += 1 << n - 1",
        "return 1 << n - 1",
        "let y = table[1 << n - 1]",
        "use(1 << n - 1)",
        "let y = (1 << n - 1) & mask",
        "let y = { 1 << n - 1 }",
        "let y = ready ? 1 << n - 1 : 0",
        "if x > 1 << n - 1 { }",
        "let y = \"\\(1 << n - 1)\"",
    ])
    func positions(statement: String) {
        #expect(issues("func f() {\n\(statement)\n}").count == 1, "\(statement)")
    }

    @Test("an effect keyword covers the whole expression, so it stays out of the grouping", arguments: [
        "try", "try?", "await", "try await", "unsafe",
    ])
    func effectKeyword(keyword: String) throws {
        let found = issues("func f() async throws { let x = \(keyword) load() << 2 + 1 }")
        let issue = try #require(found.first)
        #expect(issue.message.contains("Swift reads it as `(load() << 2) + 1`"))
    }

    @Test("a cast before the mix is quoted as a cast, not as a value named after its type")
    func castBeforeTheMix() throws {
        try expectReadings(
            "value as! Int >> 1 + 1",
            swift: "(… as! Int >> 1) + 1",
            cFamily: "… as! Int >> (1 + 1)",
            quoted: "… as! Int >> 1 + 1"
        )
        try expectReadings(
            "byte as UInt8 | one + one",
            swift: "(… as UInt8 | one) + one",
            cFamily: "… as UInt8 | (one + one)",
            quoted: "… as UInt8 | one + one"
        )
    }

    @Test("the finding is on the line of the first operator the Swift reading parenthesizes", arguments: [
        ("base\n    + offset\n    + index << 3", 3),
        ("base\n    + one << 2\n    + two\n    + three << 3", 2),
    ])
    func lineNumber(expression: String, line: Int) throws {
        let found = issues("let x = \(expression)")
        let issue = try #require(found.first)
        #expect(found.count == 1)
        #expect(issue.lineNumber == line)
    }

    @Test("a shortened operand keeps its brackets balanced, so the grouping around it reads right")
    func shortenedOperandIsBalanced() throws {
        let shortened = "(UInt64(truncatingIfNeeded: count) &<<…)"
        try expectReadings(
            "1 &<< (UInt64(truncatingIfNeeded: count) &<< 3) &- 1",
            swift: "(1 &<< \(shortened)) &- 1",
            cFamily: "1 &<< (\(shortened) &- 1)",
            quoted: "1 &<< \(shortened) &- 1"
        )
    }

    @Test("an operand is quoted up to the end of its first line")
    func operandWithLineBreak() throws {
        let found = issues("""
            let x = values.map { value in
                value.first.second.third.fourth
            }.count << 2 + 1
            """)
        let issue = try #require(found.first)
        #expect(issue.message.hasPrefix("`values.map { value in…} << 2 + 1`"), "\(issue.message)")
        #expect(issue.message.contains("fourth") == false)
        #expect(issue.message.contains("\n") == false)
    }

    // MARK: - Not reported

    @Test("parentheses settle it, whichever way they group", arguments: [
        "a * (1 << n)",
        "(a * 1) << n",
        "(1 << n) - 1",
        "1 << (n - 1)",
        "a + (b << c) * d",
        "(x + 7) & ~7",
        "x + (7 & ~7)",
        "a | (b ^ c)",
    ])
    func parenthesized(expression: String) {
        #expect(issues("let x = \(expression)").isEmpty, "\(expression)")
    }

    @Test("a mix both tables group the same way is not reported", arguments: [
        "1 << 3 | 1 << 4",
        "red << 16 | green << 8 | blue",
        "flags & 1 << bit",
        "value >> 8 & 0xFF",
        "seed ^ seed >> 30",
        "a & b | c & d",
        "a ^ b & c",
        "a ^ b | c",
        "seed &* 0x9E37 | 1",
        "a * b & c",
        "a + b | c",
        "a + b | c << d",
        "c * d ^ a * b",
        "a + b * c",
    ])
    func sameGrouping(expression: String) {
        #expect(issues("let x = \(expression)").isEmpty, "\(expression)")
    }

    @Test("a comparison, range or ?? between them separates the two", arguments: [
        "a + b < c << d",
        "1 << n == a * b",
        "flags & mask == 0",
        "a + b ..< c << d",
        "fallback ?? a << b",
        "use(a + b) << c",
        "table[i + 1] << 8",
    ])
    func separated(expression: String) {
        #expect(issues("let x = \(expression)").isEmpty, "\(expression)")
    }

    @Test("a compound assignment takes everything on its right", arguments: [
        "x <<= a + b", "x >>= a - 1", "x &= a + b", "x |= a * b",
    ])
    func compoundAssignment(statement: String) {
        #expect(issues("func f() { \(statement) }").isEmpty, "\(statement)")
    }

    @Test("types, inout arguments and operator references are not operators", arguments: [
        "let x: Array<Array<Int>> = a + b",
        "let x = values.reduce(0, +) << 2",
        "let x = apply(<<) + 1",
        "let x = (value as? Reader & Writer)?.size ?? a + b",
        "update(&total, a + b)",
    ])
    func notBinaryOperators(source: String) {
        #expect(issues(source).isEmpty, "\(source)")
    }

    @Test("beside a custom operator the grouping is unknown, so nothing is claimed", arguments: [
        "2 ** n | m + 1",
        "n | m + 1 ** 2",
        "a <> b | c + d",
        "big + bits << exponent ** 3",
    ])
    func customOperator(expression: String) {
        #expect(issues("let x = \(expression)").isEmpty, "\(expression)")
    }

    @Test("a custom operator silences only its own stretch")
    func customOperatorElsewhere() {
        #expect(issues("let x = 2 ** n == 1 << m - 1").count == 1)
    }

    @Test("a mix inside a closure is still found when the expression around it did not parse")
    func insideUnparsed() {
        #expect(issues("let x = values.map { 1 << $0 - 1 } + #^NAME^#").count == 1)
    }

    @Test("an expression that did not parse is not judged", arguments: [
        "let x = #^USER-ACCESS^#",
        "let x = a & + b",
    ])
    func unparsed(source: String) {
        #expect(issues(source).isEmpty, "\(source)")
    }
}
