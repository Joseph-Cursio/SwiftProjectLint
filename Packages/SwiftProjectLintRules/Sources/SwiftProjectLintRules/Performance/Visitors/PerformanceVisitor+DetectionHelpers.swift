import SwiftProjectLintVisitors
import SwiftSyntax

extension PerformanceVisitor {
    /// `items` for `ForEach(model.items)`: the property name to look up in
    /// `knownIdentifiableCollectionProperties` when the element type isn't visible here.
    func forEachCollectionPropertyName(_ node: FunctionCallExprSyntax) -> String? {
        let collection = node.arguments.first { $0.label?.text != "id" }
        return collection?.expression.as(MemberAccessExprSyntax.self)?.declName.baseName.text
    }
}
