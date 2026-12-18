/// Groups an expression of one-letter operands by precedence climbing, sharing nothing with
/// the Unparenthesized Bitwise Operator rule it checks. `tree(of:)` returns it fully parenthesized.
struct PrecedenceParser {

    static let swift = Self(levels: [["|", "^", "+", "-"], ["&", "*", "/", "%"], ["<<", ">>"]])
    static let cFamily = Self(levels: [["|"], ["^"], ["&"], ["<<", ">>"], ["+", "-"], ["*", "/", "%"]])

    /// Loosest first, without the overflow forms, which bind as the plain ones do.
    let levels: [[String]]

    func tree(of expression: String) -> String {
        let spaced = expression
            .replacing("(", with: "( ")
            .replacing(")", with: " )")
        var tokens = spaced.split(separator: " ").map(String.init)[...]
        return parse(&tokens, atLeast: 0)
    }

    private func parse(_ tokens: inout ArraySlice<String>, atLeast minimum: Int) -> String {
        var left = tokens.removeFirst()
        if left == "(" {
            left = parse(&tokens, atLeast: 0)
            tokens.removeFirst()
        }
        while let symbol = tokens.first, let level = level(of: symbol), level >= minimum {
            tokens.removeFirst()
            left = "(\(left) \(symbol) \(parse(&tokens, atLeast: level + 1)))"
        }
        return left
    }

    private func level(of symbol: String) -> Int? {
        let plain = symbol.count > 1 && symbol.hasPrefix("&") ? String(symbol.dropFirst()) : symbol
        return levels.firstIndex { $0.contains(plain) }
    }
}
