/// How tightly a language binds the integer operators: a higher level binds tighter.
///
/// The `&`-prefixed overflow operators exist only in Swift. The C family's ranking gives each the
/// level of the operator it is spelled after, which is how a reader coming from there takes it.
struct OperatorRanking {

    private let levels: [String: Int]

    /// The level whose operators cannot be chained without parentheses, if there is one.
    private let unchainableLevel: Int?

    /// `BitwiseShiftPrecedence`, then `MultiplicationPrecedence`, then `AdditionPrecedence`. Swift
    /// files `&` under multiplication and `|` and `^` under addition, and gives shifts no
    /// associativity, so `a << b << c` does not compile.
    static let swift = Self(
        tightestFirst: [
            ["<<", ">>", "&<<", "&>>"],
            ["*", "/", "%", "&*", "&"],
            ["+", "-", "&+", "&-", "|", "^"],
        ],
        unchainable: "<<"
    )

    /// C, C++, Objective-C, Java, JavaScript, Python and Rust, which agree on these operators:
    /// arithmetic, then shifts, then each of `&`, `^` and `|` on a level of its own.
    static let cFamily = Self(
        tightestFirst: [
            ["*", "/", "%", "&*"],
            ["+", "-", "&+", "&-"],
            ["<<", ">>", "&<<", "&>>"],
            ["&"],
            ["^"],
            ["|"],
        ],
        unchainable: nil
    )

    /// The standard library's other infix operators that do not end in `=`. Each binds looser than
    /// anything ranked here.
    private static let looserOperators: Set<String> = [
        "<", ">", "..<", "...", "??", "&&", "||", ".<", ".>", ".&", ".|", ".^",
    ]

    /// Whether `name` is known to bind looser than every ranked operator. Comparisons and
    /// assignments all end in `=`. An operator that is neither this nor ranked is a custom one,
    /// whose precedence is declared somewhere else.
    static func isLooser(_ name: String) -> Bool {
        name.hasSuffix("=") || looserOperators.contains(name)
    }

    private init(tightestFirst groups: [[String]], unchainable: String?) {
        var ranked: [String: Int] = [:]
        for (depth, group) in groups.enumerated() {
            for name in group { ranked[name] = groups.count - depth }
        }
        self.levels = ranked
        self.unchainableLevel = unchainable.flatMap { ranked[$0] }
    }

    /// Whether `name` is one of the integer operators ranked here.
    func ranks(_ name: String) -> Bool { levels[name] != nil }

    func level(of name: String) -> Int { levels[name] ?? 0 }

    /// Whether `inner`, written without parentheses on the left of `outer`, is grouped first.
    func groups(_ inner: String, before outer: String) -> Bool {
        let innerLevel = level(of: inner)
        let outerLevel = level(of: outer)
        return innerLevel > outerLevel || (innerLevel == outerLevel && innerLevel != unchainableLevel)
    }

    /// Whether `inner`, written without parentheses on the right of `outer`, is grouped first.
    func groups(_ inner: String, after outer: String) -> Bool {
        level(of: inner) > level(of: outer)
    }
}
