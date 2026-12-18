import SwiftProjectLintModels
import SwiftProjectLintVisitors
import SwiftSyntax

/// A bitwise operator beside another integer operator, with no parentheses, where Swift and the C
/// family disagree about which comes first.
///
///     let mask = 1 << width - 1        // Swift: (1 << width) - 1    C: 1 << (width - 1)
///     let aligned = size + 7 & ~7      // Swift: size + (7 & ~7)     C: (size + 7) & ~7
///
/// Swift ranks shifts above `*`, files `&` with `*`, and files `|` and `^` with `+`. C, C++, Java,
/// JavaScript and Python rank all of them below arithmetic. By default Clang warns only about a
/// shift mixed with `+` or `-`; the Swift compiler says nothing about any of them. A reviewer has
/// to know which language's table applies; parentheses tell them.
///
/// ## What is read
///
/// The parser leaves `a + b << c` as one flat `SequenceExprSyntax` of alternating operands and
/// operators. The sequence is cut at every looser operator, such as a comparison, and each piece is
/// grouped by both tables. A piece they group differently is reported once. A parenthesized operand
/// is a sequence of its own.
///
/// A piece holding a custom operator is skipped. Its precedence is declared elsewhere, so in
/// `2 ** n | m + 1` nothing here says whether `n` belongs to the `**` or to the `|`.
///
/// Comparing the groupings, not just the operators present, is what keeps `1 << 3 | 1 << 4`,
/// `flags & 1 << bit` and `seed * prime ^ value` quiet: they mix operators, and both tables read
/// them the same way.
final class UnparenthesizedBitwiseOperatorVisitor: BasePatternVisitor {

    /// Operands and the operators between them, cut from a sequence.
    private struct Piece {
        var operands: [ExprSyntax] = []
        var operators: [BinaryOperatorExprSyntax] = []

        /// `… as! ` when the first operand is a cast's type, so it is not quoted as a value.
        var castPrefix = ""
    }

    /// An operand longer than this is cut short in the message, so a closure or a long call does
    /// not bury the operators the finding is about.
    private static let longestQuotedOperand = 40

    required init(pattern: SyntaxPattern, viewMode: SyntaxTreeViewMode = .sourceAccurate) {
        super.init(pattern: pattern, viewMode: viewMode)
    }

    override func visit(_ node: SequenceExprSyntax) -> SyntaxVisitorContinueKind {
        // Text that did not parse, such as a `#^NAME^#` completion marker, has no grouping to quote.
        guard node.hasError == false else { return .visitChildren }
        for piece in Self.pieces(of: node) {
            report(piece)
        }
        return .visitChildren
    }

    private func report(_ piece: Piece) {
        let chain = OperatorChain(operators: piece.operators.map(\.operator.text))
        let swiftGroups = chain.groups(readBy: .swift, unclearTo: .cFamily)
        guard let first = swiftGroups.first else { return }

        var operands = piece.operands.map(Self.quoted)
        operands[0] = piece.castPrefix + operands[0]
        let written = chain.spelled(with: operands)
        let inSwift = chain.spelled(with: operands, parenthesizing: swiftGroups)
        let inC = chain.spelled(
            with: operands,
            parenthesizing: chain.groups(readBy: .cFamily, unclearTo: .swift)
        )
        let culprit = Syntax(piece.operators[first.operatorIndex])
        addIssue(
            severity: .info,
            message: "`\(written)` relies on Swift's operator precedence: Swift reads it as "
                + "`\(inSwift)`, where C, Java and Python would read `\(inC)`",
            filePath: getFilePath(for: culprit),
            lineNumber: getLineNumber(for: culprit),
            suggestion: "Write the grouping out: `\(inSwift)` keeps today's result. If `\(inC)` was "
                + "meant, write that instead; the result can change.",
            ruleName: .unparenthesizedBitwiseOperator
        )
    }

    // MARK: - Reading a sequence

    /// The stretches of `sequence` between looser operators, less any that hold a custom one.
    ///
    /// Operands sit at even positions and operators at odd ones. `as`, `is`, `=` and `?:` take an
    /// operator's position without being a `BinaryOperatorExprSyntax`, and all bind looser.
    private static func pieces(of sequence: SequenceExprSyntax) -> [Piece] {
        var pieces = [Piece()]
        for (position, element) in sequence.elements.enumerated() {
            if position.isMultiple(of: 2) {
                pieces[pieces.count - 1].operands.append(element)
            } else if let binary = element.as(BinaryOperatorExprSyntax.self),
                      OperatorRanking.isLooser(binary.operator.text) == false {
                pieces[pieces.count - 1].operators.append(binary)
            } else {
                let isCast = element.is(UnresolvedAsExprSyntax.self) || element.is(UnresolvedIsExprSyntax.self)
                pieces.append(Piece(castPrefix: isCast ? "… \(element.trimmedDescription) " : ""))
            }
        }
        return pieces.filter { piece in
            piece.operators.allSatisfy { OperatorRanking.swift.ranks($0.operator.text) }
        }
    }

    /// An operand as written, without the `try` or `await` that covers the whole sequence but is
    /// parsed as part of its first operand. One that is long or runs past its first line is cut
    /// short, with its open brackets closed so the grouping around it still reads correctly.
    private static func quoted(_ element: ExprSyntax) -> String {
        var operand = element
        while let inner = operand.as(TryExprSyntax.self)?.expression
            ?? operand.as(AwaitExprSyntax.self)?.expression
            ?? operand.as(UnsafeExprSyntax.self)?.expression {
            operand = inner
        }
        let text = operand.trimmedDescription
        let firstLine = text.prefix { $0.isNewline == false }
        guard firstLine.endIndex < text.endIndex || text.count > longestQuotedOperand else { return text }
        var kept = firstLine.prefix(longestQuotedOperand - 1)
        while kept.last?.isWhitespace == true { kept.removeLast() }
        return kept + "…" + closers(for: kept)
    }

    /// The brackets that close whatever `text` leaves open.
    private static func closers(for text: Substring) -> String {
        let closerOf: [Character: Character] = ["(": ")", "[": "]", "{": "}"]
        var open: [Character] = []
        for character in text {
            if let closer = closerOf[character] {
                open.append(closer)
            } else if character == open.last {
                open.removeLast()
            }
        }
        return String(open.reversed())
    }
}
