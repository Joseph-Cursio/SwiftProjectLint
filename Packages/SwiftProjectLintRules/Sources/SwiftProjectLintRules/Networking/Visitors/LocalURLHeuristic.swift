import SwiftSyntax

/// Determines from its text whether a URL expression refers to a local file or to the network.
///
/// - `URL(string:)` goes by its address: see `AddressStart`. The other initializers of `URL` are local.
/// - `url.appendingPathComponent(...)` / `url.appending(...)` chains and a `Bundle`'s URLs are local.
/// - Anything else goes by the names and addresses in it, a sign of a local file first.
///
/// An expression with no sign of either counts as local, to avoid false positives: without data-flow analysis,
/// the scheme of a plain `url` or `manifestURL` can't be determined.
///
/// Shared by `Synchronous Network Call`, and by `Blocking I/O On Main Actor`, which leaves the former's
/// findings to it.
enum LocalURLHeuristic {
    static func isLikelyLocal(_ expression: ExprSyntax) -> Bool {
        place(of: expression, localHints: localHints) != .network
    }

    enum Place {
        case local, network, unknown
    }

    private static let localHints = ["file", "path", "cache", "temp", "directory", "folder", "config"]

    /// `config` isn't one for an address: `URL(string: AppConfig.baseURL)` names a server.
    private static let localHintsInAddress = localHints.filter { $0 != "config" }

    private static let networkHints = [
        "remote", "endpoint", "api", "server", "network",
        "http", "web", "download", "request", "host",
    ]

    /// Common words with a local hint in them that say nothing about a file.
    private static let wordsWithoutHint = ["profile", "template"]

    private static let appendingMembers: Set<String> = [
        "appendingPathComponent", "appendingPathExtension", "appending", "appendingPath",
    ]

    private static func place(of expression: ExprSyntax, localHints: [String]) -> Place {
        let url = unwrapped(expression)
        if let call = url.as(FunctionCallExprSyntax.self) {
            if let urlPlace = place(ofURL: call) { return urlPlace }
            if let member = call.calledExpression.as(MemberAccessExprSyntax.self),
               appendingMembers.contains(member.declName.baseName.text) {
                return .local
            }
        }

        // The names around an address say more than it does: `cacheFile(for: "https://example.com")`.
        let clues = URLClues(url)
        if isBundleURL(clues.names) || contains(localHints, in: clues.names.joined(separator: " ")) {
            return .local
        }
        return clues.place == .unknown ? place(ofText: url, localHints: localHints) : clues.place
    }

    private static func place(ofText expression: ExprSyntax, localHints: [String]) -> Place {
        let text = expression.trimmedDescription
        if contains(localHints, in: text) { return .local }
        return contains(networkHints, in: text) ? .network : .unknown
    }

    // MARK: - URL(…)

    /// Where one of Foundation's `URL` initializers points; nil for any other call, such as `URL(endpoint:)`,
    /// which a project can add.
    static func place(ofURL call: FunctionCallExprSyntax) -> Place? {
        guard isURLInitializer(call), let first = call.arguments.first, let label = first.label?.text else {
            return nil
        }
        if label == "string" {
            let base = call.arguments.first { $0.label?.text == "relativeTo" }
            return place(ofAddress: first.expression, relativeTo: base?.expression)
        }
        let isLocal = label.hasPrefix("file")
            || ["resolvingBookmarkData", "resolvingAliasFileAt", "dataRepresentation", "for"].contains(label)
        return isLocal ? .local : nil
    }

    /// `URL(…)` or `URL.init(…)`.
    private static func isURLInitializer(_ call: FunctionCallExprSyntax) -> Bool {
        var callee = call.calledExpression
        if let member = callee.as(MemberAccessExprSyntax.self), member.declName.baseName.text == "init",
           let type = member.base {
            callee = type
        }
        return callee.as(DeclReferenceExprSyntax.self)?.baseName.text == "URL"
    }

    /// `URL(string:)` is the way to make a web address, so a name that says nothing makes it a remote one.
    private static func place(ofAddress address: ExprSyntax, relativeTo base: ExprSyntax?) -> Place {
        let start = AddressStart(of: address)
        if start.place != .unknown { return start.place }
        if isBundleURL(start.names) { return .local }

        if let base, base.is(NilLiteralExprSyntax.self) == false {
            let basePlace = place(of: base, localHints: localHintsInAddress)
            return basePlace == .unknown ? place(ofText: address, localHints: localHintsInAddress) : basePlace
        }
        if start.names.isEmpty { return place(ofText: address, localHints: localHintsInAddress) }
        return contains(localHintsInAddress, in: start.names.joined(separator: " ")) ? .local : .network
    }

    // MARK: - Reading an expression

    /// Whether the names are of a bundle's own URL or path, and not of an address that its Info.plist holds.
    private static func isBundleURL(_ names: [String]) -> Bool {
        names.contains("Bundle")
            && names.contains { ["object", "infoDictionary", "localizedInfoDictionary"].contains($0) } == false
    }

    private static func contains(_ hints: [String], in text: String) -> Bool {
        var words = text.lowercased()
        for word in wordsWithoutHint { words = words.replacing(word, with: "") }
        return hints.contains { words.contains($0) }
    }

    /// The expression inside `…!`, `(…)`, `try …` and `await …`.
    static func unwrapped(_ expression: ExprSyntax) -> ExprSyntax {
        var current = expression
        while true {
            if let forced = current.as(ForceUnwrapExprSyntax.self) {
                current = forced.expression
            } else if let tuple = current.as(TupleExprSyntax.self), tuple.elements.count == 1,
                      let only = tuple.elements.first {
                current = only.expression
            } else if let attempt = current.as(TryExprSyntax.self) {
                current = attempt.expression
            } else if let wait = current.as(AwaitExprSyntax.self) {
                current = wait.expression
            } else {
                return current
            }
        }
    }

    /// Where the address that a string literal holds is, going by its scheme.
    static func place(of literal: StringLiteralExprSyntax) -> Place {
        let start = literal.segments.first?.as(StringSegmentSyntax.self)?.content.text.lowercased() ?? ""
        if ["http://", "https://", "ftp://"].contains(where: start.hasPrefix) { return .network }
        return ["file:", "data:"].contains(where: start.hasPrefix) ? .local : .unknown
    }
}
