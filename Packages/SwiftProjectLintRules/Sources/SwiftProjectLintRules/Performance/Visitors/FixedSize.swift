import SwiftSyntax

/// Collections whose size is written in the source: `Theme.allCases`, `["a", "b"]`, `1...5`.
enum FixedSize {

    /// Methods whose result is no longer than what they are called on, and is made of nothing else.
    private static let methods: Set<String> = [
        "sorted", "filter", "map", "compactMap", "reversed", "enumerated", "shuffled",
        "prefix", "suffix", "dropFirst", "dropLast",
    ]

    /// Whether `expression` is such a collection, a `let` of one, or what `methods` make of one.
    static func has(_ expression: ExprSyntax) -> Bool {
        if expression.is(ArrayExprSyntax.self) || expression.is(DictionaryExprSyntax.self) { return true }
        if let tuple = expression.as(TupleExprSyntax.self), let only = tuple.elements.first, tuple.elements.count == 1 {
            return has(only.expression)
        }
        if let elements = expression.as(SequenceExprSyntax.self)?.elements {
            return elements.count == 3 && CollectionEvidence.isRange(elements)
                && [elements.first, elements.last].allSatisfy { $0.map(isIntegerLiteral) == true }
        }
        if let call = expression.as(FunctionCallExprSyntax.self) {
            if let member = call.calledExpression.as(MemberAccessExprSyntax.self), let base = member.base {
                return methods.contains(member.declName.baseName.text) && has(base)
            }
            guard let wrapper = CollectionEvidence.calledName(of: call),
                  CollectionEvidence.wrappers.contains(wrapper) else { return false }
            return call.arguments.first.map { has($0.expression) } == true
        }
        if let member = expression.as(MemberAccessExprSyntax.self), member.declName.baseName.text == "allCases" {
            return true
        }
        return isLetOfOne(expression)
    }

    private static func isIntegerLiteral(_ expression: ExprSyntax) -> Bool {
        (expression.as(PrefixOperatorExprSyntax.self)?.expression ?? expression).is(IntegerLiteralExprSyntax.self)
    }

    private static func isLetOfOne(_ expression: ExprSyntax) -> Bool {
        guard case let .value(_, initializer?) = NamedDeclaration(of: expression),
              let variable = initializer.parent?.parent?.parent?.parent?.as(VariableDeclSyntax.self),
              variable.bindingSpecifier.tokenKind == .keyword(.let) else { return false }
        return has(initializer)
    }
}
