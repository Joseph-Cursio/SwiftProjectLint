import SwiftProjectLintModels
@testable import SwiftProjectLintRules
import Testing

extension UnparenthesizedBitwiseOperatorTests {

    private static let symbols = [
        "<<", ">>", "&<<", "&>>", "*", "/", "%", "&*", "+", "-", "&+", "&-", "&", "|", "^",
    ]

    private static func isShift(_ symbol: String) -> Bool { symbol.hasSuffix("<<") || symbol.hasSuffix(">>") }

    /// For every chain of three operators Swift accepts, with the grouping worked out a second way:
    /// a finding appears exactly when the tables disagree, each quoted reading means the same in
    /// both languages, and writing either one out silences the rule.
    @Test("the findings agree with an independent parser on every three-operator chain", arguments: symbols)
    func everyChain(first: String) throws {
        for second in Self.symbols {
            for third in Self.symbols {
                let chained = (Self.isShift(first) && Self.isShift(second))
                    || (Self.isShift(second) && Self.isShift(third))
                guard chained == false else { continue }

                let written = "a \(first) b \(second) c \(third) d"
                let swift = PrecedenceParser.swift.tree(of: written)
                let cFamily = PrecedenceParser.cFamily.tree(of: written)
                let found = issues("let x = \(written)")
                #expect(found.count == (swift == cFamily ? 0 : 1), "\(written)")

                guard let message = found.first?.message else { continue }
                let quotes = message.split(separator: "`", omittingEmptySubsequences: false).map(String.init)
                try #require(quotes.count == 7, "\(message)")
                for (reading, meaning) in [(quotes[3], swift), (quotes[5], cFamily)] {
                    #expect(PrecedenceParser.swift.tree(of: reading) == meaning, "\(message)")
                    #expect(PrecedenceParser.cFamily.tree(of: reading) == meaning, "\(message)")
                    #expect(issues("let x = \(reading)").isEmpty, "\(reading)")
                }
            }
        }
    }
}
