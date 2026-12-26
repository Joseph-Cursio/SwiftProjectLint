/// Per-rule path exclusion flags for the GUI.
///
/// Each flag stands for one pattern in the rule's `excluded_paths`. The rule's other patterns have no checkbox, so
/// `applied(to:)` leaves them alone.
struct RuleExclusions: Codable, Equatable, Sendable {
    var excludeTests: Bool = false
    var excludeViews: Bool = false

    private static let testsPattern = "Tests/"
    private static let viewsPattern = "**/*View.swift"
    /// `viewsPattern` written without its `**/`, which matches the same files.
    private static let shortViewsPattern = "*View.swift"

    /// The rule's `excluded_paths` with these flags' patterns added or taken out.
    func applied(to excludedPaths: [String]) -> [String] {
        let current = Self.shown(by: excludedPaths)
        var paths = excludedPaths
        if excludeTests == false {
            paths.removeAll { $0 == Self.testsPattern }
        } else if current.excludeTests == false {
            paths.append(Self.testsPattern)
        }
        if excludeViews == false {
            paths.removeAll { $0 == Self.viewsPattern || $0 == Self.shortViewsPattern }
        } else if current.excludeViews == false {
            paths.append(Self.viewsPattern)
        }
        return paths
    }

    /// The flags whose patterns are in a rule's `excluded_paths`.
    static func shown(by excludedPaths: [String]) -> Self {
        Self(
            excludeTests: excludedPaths.contains(testsPattern),
            excludeViews: excludedPaths.contains(viewsPattern) || excludedPaths.contains(shortViewsPattern)
        )
    }
}
