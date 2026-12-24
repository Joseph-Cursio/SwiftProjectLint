/// A scenario tagged `@wip` or `@undecided`: one that states a known bug or an open question, not settled behaviour.
enum OpenScenario {
    private static let openTags: Set<String> = ["@wip", "@undecided"]
    private static let issuePrefix = "@issue:"

    static func isOpen(tags: [String]) -> Bool {
        tags.contains(where: openTags.contains)
    }

    /// The number in the scenario's `@issue:` tag, or nil if it has none or it isn't a number.
    static func issueNumber(in tags: [String]) -> Int? {
        tags.first { $0.hasPrefix(issuePrefix) }
            .flatMap { Int($0.dropFirst(issuePrefix.count)) }
            .flatMap { $0 > 0 ? $0 : nil }
    }
}
