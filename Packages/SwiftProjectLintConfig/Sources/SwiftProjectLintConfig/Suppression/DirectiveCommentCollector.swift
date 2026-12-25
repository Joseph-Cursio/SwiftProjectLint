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
    /// 1-based line on which the next code after the comment starts: that of the next token, or of
    /// the end of the file when only comments follow.
    var nextCodeLine: Int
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
    /// How many of `comments` have their `nextCodeLine`. The rest are waiting for the next token.
    private var settledCount = 0

    init(tree: SourceFileSyntax) {
        converter = SourceLocationConverter(fileName: "", tree: tree)
        super.init(viewMode: .sourceAccurate)
        walk(tree)
    }

    override func visit(_ token: TokenSyntax) -> SyntaxVisitorContinueKind {
        read(token.leadingTrivia, from: token.position)
        if token.text.isEmpty == false { lineHasContent = true }
        settleNextCodeLine(at: token.positionAfterSkippingLeadingTrivia)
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

    /// Gives the comments that are waiting for the next token the line of `position`, where it starts.
    ///
    /// The end of the file is a token too. A rule that reports a comment uses the line of the token
    /// below it, so this is the line that covers a last comment.
    private func settleNextCodeLine(at position: AbsolutePosition) {
        guard settledCount < comments.count else { return }
        let line = converter.location(for: position).line
        for index in settledCount..<comments.count {
            comments[index].nextCodeLine = line
        }
        settledCount = comments.count
    }

    private func record(_ text: String, at position: AbsolutePosition) {
        guard text.hasPrefix(InlineSuppressionParser.commentPrefix) else { return }
        let line = converter.location(for: position).line
        comments.append(DirectiveComment(
            text: text.trimmingCharacters(in: .whitespaces),
            line: line,
            followsCode: lineHasContent,
            nextCodeLine: line
        ))
    }
}
