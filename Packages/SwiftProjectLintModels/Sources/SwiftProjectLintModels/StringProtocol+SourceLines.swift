public extension Character {
    /// Whether this character ends a line of Swift source: `\n`, `\r`, or the two together, which
    /// are one `Character` and equal to neither.
    ///
    /// `isNewline` is wider. It also accepts form feeds and Unicode separators, and Swift ends no
    /// line at those.
    var endsSourceLine: Bool {
        self == "\n" || self == "\r\n" || self == "\r"
    }
}

public extension StringProtocol {
    /// The lines of some Swift source, blank ones included, as SwiftSyntax numbers them.
    ///
    /// Use this to count or number lines. In a CRLF file `split(separator: "\n")` finds a single
    /// line, `components(separatedBy: .newlines)` finds an extra empty line after each one, and
    /// `components(separatedBy: "\n")` leaves a `\r` on the end of each.
    var sourceLines: [SubSequence] {
        split(omittingEmptySubsequences: false, whereSeparator: \.endsSourceLine)
    }
}
