import SwiftProjectLintModels
import SwiftProjectLintVisitors
import SwiftSyntax

/// Detects a `ForEach` whose `id:` is the whole element (`\.self`) or a hash (`\.hashValue`).
///
/// ForEach Self ID and ForEach With Self ID both use this visitor. A run with both on walks it
/// once, for the one registered first, so each place is reported once, as ForEach Self ID.
class ForEachSelfIDVisitor: BasePatternVisitor {

    required init(pattern: SyntaxPattern, viewMode: SyntaxTreeViewMode = .sourceAccurate) {
        super.init(pattern: pattern, viewMode: viewMode)
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        guard let callee = node.calledExpression.as(DeclReferenceExprSyntax.self),
              callee.baseName.text == SwiftUIViewType.forEach.rawValue,
              let idArgument = node.arguments.first(where: { $0.label?.text == "id" }),
              let message = Self.message(forID: idArgument.expression),
              !isForEachCollectionSafeForSelfID(node) else {
            return .visitChildren
        }
        addIssue(
            severity: pattern.severity,
            message: message,
            filePath: getFilePath(for: Syntax(node)),
            lineNumber: getLineNumber(for: Syntax(node)),
            suggestion: pattern.suggestion,
            ruleName: pattern.name
        )
        return .visitChildren
    }

    /// What is wrong with `expression` as an `id:`, or `nil` if nothing is.
    ///
    /// Only a key path can be one. It is read component by component, since its text would take
    /// `\.selfie` for `\.self` and miss `\Item.self`.
    private static func message(forID expression: ExprSyntax) -> String? {
        // `(\.self)`
        if let tuple = expression.as(TupleExprSyntax.self), let only = tuple.elements.first, tuple.elements.count == 1 {
            return message(forID: only.expression)
        }
        guard let keyPath = expression.as(KeyPathExprSyntax.self) else { return nil }
        guard let last = keyPath.components.last(where: { !isOnTheSpot($0) }) else {
            return "Using \\.self as id in ForEach can cause performance issues"
        }
        guard propertyName(of: last) == "hashValue" else { return nil }
        return "ForEach using \\.hashValue as ID — hash values are not unique"
    }

    /// Whether `component` leads nowhere: `.self` stands for the value it is reached on, so
    /// `\.self.name` is `\.name`, and the `Item` of `\Outer.Item.self` is part of the root type.
    private static func isOnTheSpot(_ component: KeyPathComponentSyntax) -> Bool {
        guard let name = propertyName(of: component) else { return false }
        return name == "self" || name.first?.isUppercase == true
    }

    private static func propertyName(of component: KeyPathComponentSyntax) -> String? {
        component.component.as(KeyPathPropertyComponentSyntax.self)?.declName.baseName.text
    }
}
