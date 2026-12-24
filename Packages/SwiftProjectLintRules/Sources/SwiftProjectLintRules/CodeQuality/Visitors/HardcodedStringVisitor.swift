import Foundation
import SwiftProjectLintModels
import SwiftProjectLintVisitors
import SwiftSyntax

/// A SwiftSyntax visitor that detects hardcoded strings that should be localized.
///
/// Only flags string literals that appear as direct arguments to user-facing SwiftUI
/// calls (Text, Button, Label, navigationTitle, alert, etc.). Text that passes through another
/// call first, such as `String(localized:)`, URLs, SF Symbol names and the arguments that aren't
/// text (systemImage, verbatim, comment) are skipped.
class HardcodedStringVisitor: BasePatternVisitor {
    private var currentFilePath: String = ""

    required init(pattern: SyntaxPattern, viewMode: SyntaxTreeViewMode = .sourceAccurate) {
        super.init(pattern: pattern, viewMode: viewMode)
    }

    convenience init(patternCategory: PatternCategory, viewMode: SyntaxTreeViewMode = .sourceAccurate) {
        let placeholder = SyntaxPattern(
            name: .unknown,
            visitor: HardcodedStringVisitor.self,
            severity: .warning,
            category: patternCategory,
            messageTemplate: "",
            suggestion: "",
            description: ""
        )
        self.init(pattern: placeholder, viewMode: viewMode)
    }

    override func setFilePath(_ filePath: String) {
        super.setFilePath(filePath)
        self.currentFilePath = filePath
    }

    // MARK: - Sets

    /// SwiftUI initializers and modifiers whose string arguments are shown to users.
    private static let userFacingCallNames: Set<String> = [
        "Text", "Label", "Button", "Toggle", "Picker", "Slider",
        "Section", "NavigationLink", "TabItem", "DisclosureGroup",
        "navigationTitle", "navigationBarTitle",
        "alert", "confirmationDialog",
        "headerProminence", "badge",
        "help", "toolbarItem",
        "TextField", "SecureField", "Stepper", "DatePicker", "ColorPicker",
        "Menu", "ControlGroup", "GroupBox", "Link", "ShareLink",
        "LabeledContent", "ProgressView", "ContentUnavailableView", "searchable",
        "accessibilityLabel", "accessibilityHint", "accessibilityValue",
    ]

    /// Argument labels that take SF Symbol names, or something else that isn't text to localize.
    private static let nonLocalizableArgLabels: Set<String> = [
        "systemImage", "systemName", "imageName", "symbolName", "image",
        "verbatim", "tableName", "comment", "item",
    ]

    // MARK: - Visit

    override func visit(_ node: StringLiteralExprSyntax) -> SyntaxVisitorContinueKind {
        let segments = node.segments
        guard segments.count == 1,
              let segment = segments.first?.as(StringSegmentSyntax.self) else {
            return .visitChildren
        }
        let cleanString = segment.content.text
        guard !cleanString.isEmpty,
              !cleanString.contains("\\"),
              cleanString.count > 2,
              !isTestFile(),
              isInUserFacingContext(node) else {
            return .visitChildren
        }

        let skipPatterns = ["http", "https", "file://", "data:", "base64"]
        let shouldSkip = skipPatterns.contains { cleanString.contains($0) }
            || looksLikeSFSymbolName(cleanString)
        if !shouldSkip {
            addIssue(
                severity: .info,
                message: "Consider localizing hardcoded text: \"\(cleanString)\"",
                filePath: currentFilePath,
                lineNumber: getLineNumber(for: Syntax(node)),
                suggestion: "Use NSLocalizedString or String(localized:) for user-facing text",
                ruleName: .hardcodedStrings
            )
        }
        return .visitChildren
    }

    // MARK: - Private helpers

    /// Whether the string is text that the innermost call around it shows to users. In `Text(localize("title"))`
    /// that call is `localize`, and what a closure does, such as a button's action, isn't an argument at all.
    private func isInUserFacingContext(_ node: StringLiteralExprSyntax) -> Bool {
        var current = Syntax(node)
        // Checked last: a long `"a" + "b" + …` is costly to look through, and most aren't in such a call.
        var operands: [(operand: Syntax, list: ExprListSyntax)] = []
        while let parent = current.parent {
            switch parent.as(SyntaxEnum.self) {
            case .functionCallExpr(let call):
                return Self.userFacingCallNames.contains(calledName(of: call) ?? "")
                    && operands.allSatisfy { isResult($0.operand, of: $0.list) }

            case .labeledExpr(let argument) where isText(argument) == false:
                return false

            case .exprList(let list):
                operands.append((current, list))
                current = parent

            case .memberAccessExpr, .subscriptCallExpr, .macroExpansionExpr, .codeBlockItem, .memberBlockItem:
                // `"title".localized`, `names["title"]`, `#localized("title")`, and code that isn't an argument
                return false

            default:
                current = parent
            }
        }
        return false
    }

    private func calledName(of call: FunctionCallExprSyntax) -> String? {
        call.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text
            ?? call.calledExpression.as(MemberAccessExprSyntax.self)?.declName.baseName.text
    }

    /// Whether an argument can be text, by its label. In an interpolation a labelled one is a format, such as
    /// `specifier:`, except for the text of `default:`.
    private func isText(_ argument: LabeledExprSyntax) -> Bool {
        guard let label = argument.label?.text else { return true }
        return Self.nonLocalizableArgLabels.contains(label) == false
            && (label == "default" || argument.parent?.parent?.is(ExpressionSegmentSyntax.self) != true)
    }

    /// Whether the value of `operand` can be the value of the whole expression, or a part of it: not when it is
    /// compared, and not in the condition of `… ? … : …`.
    private func isResult(_ operand: Syntax, of operands: ExprListSyntax) -> Bool {
        // The first branch of a `?:` is inside its operator, and the last one is everything after it.
        if operand.is(UnresolvedTernaryExprSyntax.self) { return true }
        let last = operands.reversed().prefix { $0.is(UnresolvedTernaryExprSyntax.self) == false }
        return last.contains { $0.id == operand.id } && last.allSatisfy { element in
            element.as(BinaryOperatorExprSyntax.self).map { ["+", "??"].contains($0.operator.text) } ?? true
        }
    }

    private func isTestFile() -> Bool {
        isTestOrFixtureFile()
    }

    func looksLikeSFSymbolName(_ string: String) -> Bool {
        guard string.contains("."),
              !string.contains(" "),
              !string.hasPrefix("."),
              !string.hasSuffix(".") else {
            return false
        }
        let parts = string.split(separator: ".")
        guard parts.count >= 2 else { return false }
        return parts.allSatisfy { part in
            !part.isEmpty && part.allSatisfy { $0.isLowercase || $0.isNumber }
        }
    }
}
