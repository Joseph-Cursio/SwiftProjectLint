import Foundation
import SwiftSyntax

/// A `// swiftprojectlint:` comment, and where it stands.
struct DirectiveComment {
    /// The comment from its slashes on, without trailing whitespace.
    let text: String
    /// 1-based line of the comment.
    let line: Int
    /// Whether anything but whitespace, a block comment included, comes before it on its line.
    let followsCode: Bool
}

/// Collects the `// swiftprojectlint:` comments of a file, in source order.
///
/// Comments are trivia, so the walk visits every token and reads the pieces on both sides of it. Text
/// in a string literal is a token, never trivia, which is what keeps a directive quoted in one out.
final class DirectiveCommentCollector: SyntaxVisitor {
    private(set) var comments: [DirectiveComment] = []

    private let converter: SourceLocationConverter
    /// Whether the line reached so far has something other than whitespace on it.
    private var lineHasContent = false

    init(tree: SourceFileSyntax) {
        converter = SourceLocationConverter(fileName: "", tree: tree)
        super.init(viewMode: .sourceAccurate)
        walk(tree)
    }

    override func visit(_ token: TokenSyntax) -> SyntaxVisitorContinueKind {
        read(token.leadingTrivia, from: token.position)
        if token.text.isEmpty == false { lineHasContent = true }
        read(token.trailingTrivia, from: token.endPositionBeforeTrailingTrivia)
        return .skipChildren
    }

    private func read(_ trivia: Trivia, from start: AbsolutePosition) {
        var position = start
        for piece in trivia {
            switch piece {
            case .newlines, .carriageReturns, .carriageReturnLineFeeds:
                lineHasContent = false

            case .lineComment(let text):
                record(text, at: position)
                lineHasContent = true

            case .blockComment, .docBlockComment, .docLineComment:
                lineHasContent = true

            default:
                break
            }
            position += piece.sourceLength
        }
    }

    private func record(_ text: String, at position: AbsolutePosition) {
        guard text.hasPrefix(InlineSuppressionParser.commentPrefix) else { return }
        comments.append(DirectiveComment(
            text: text.trimmingCharacters(in: .whitespaces),
            line: converter.location(for: position).line,
            followsCode: lineHasContent
        ))
    }
}
