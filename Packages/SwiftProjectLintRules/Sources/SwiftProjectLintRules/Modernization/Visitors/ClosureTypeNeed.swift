import SwiftSyntax

/// Whether a call to a collection's method needs the types on its closure's parameters: without them the code
/// doesn't compile, or a literal gets another type.
enum ClosureTypeNeed {
    /// The types that a literal has when nothing else decides, apart from `Double`, which `1` can also become.
    private static let literalTypes: Set<String> = ["Int", "String", "Bool"]

    static func needsTypes(_ clause: ClosureParameterClauseSyntax, in call: FunctionCallExprSyntax) -> Bool {
        guard let method = call.calledExpression.as(MemberAccessExprSyntax.self), let receiver = method.base else {
            return true
        }
        let types = clause.parameters.compactMap { $0.type.map(withoutSpecifiers) }
        if types.contains(where: hasLabels) { return true }

        let isReduce = method.declName.baseName.text == "reduce"
        if isReduce, let result = types.first, let initial = call.arguments.first?.expression,
           decidesType(of: initial, result), isDeclared(result, for: call) == false {
            return true
        }
        let elements = isReduce ? types.dropFirst() : types[...]
        return isLiteral(receiver) && elements.contains { literalTypes.contains(text(of: $0)) == false }
    }

    // MARK: - Types

    /// `[String: Int]` in `inout [String: Int]`.
    private static func withoutSpecifiers(_ type: TypeSyntax) -> TypeSyntax {
        type.as(AttributedTypeSyntax.self)?.baseType ?? type
    }

    private static func text(of node: some SyntaxProtocol) -> String {
        node.description.filter { $0.isWhitespace == false }
    }

    /// Whether the type is a tuple with names for its parts, which the closure's body can use.
    private static func hasLabels(_ type: TypeSyntax) -> Bool {
        type.as(TupleTypeSyntax.self)?.elements.contains { $0.firstName != nil } == true
    }

    /// Whether the call is the value of a variable declared with this type: `let counts: [String: Int] = …`.
    private static func isDeclared(_ type: TypeSyntax, for call: FunctionCallExprSyntax) -> Bool {
        var parent = call.parent
        while let current = parent, current.is(TryExprSyntax.self) || current.is(AwaitExprSyntax.self) {
            parent = current.parent
        }
        let binding = parent?.as(InitializerClauseSyntax.self)?.parent?.as(PatternBindingSyntax.self)
        return binding?.typeAnnotation.map { text(of: $0.type) == text(of: type) } == true
    }

    // MARK: - Values

    /// Whether `type` says more about `value`, the first value of a `reduce`, than the value does itself.
    private static func decidesType(of value: ExprSyntax, _ type: TypeSyntax) -> Bool {
        let typeText = text(of: type)
        switch value.as(ExprSyntaxEnum.self) {
        case .integerLiteralExpr:
            return typeText != "Int"

        case .floatLiteralExpr:
            return typeText != "Double"

        case .stringLiteralExpr:
            return typeText != "String"

        case .booleanLiteralExpr:
            return typeText != "Bool"

        case .arrayExpr, .dictionaryExpr, .nilLiteralExpr, .tupleExpr, .prefixOperatorExpr:
            return true

        case .memberAccessExpr(let member):
            return member.base == nil

        case .functionCallExpr(let call):
            return decidesType(ofResultOf: call, typeText)

        default:
            return false
        }
    }

    /// `Set()` and `.init()` don't say their whole type; `Set<String>()` and `makeSet()` do.
    private static func decidesType(ofResultOf call: FunctionCallExprSyntax, _ typeText: String) -> Bool {
        let callee = call.calledExpression
        if let member = callee.as(MemberAccessExprSyntax.self) { return member.base == nil }
        let isFunction = callee.as(DeclReferenceExprSyntax.self)?.baseName.text.first?.isLowercase == true
        return isFunction == false && text(of: callee) != typeText
    }

    /// Whether what the method is called on starts with a literal, a range or a stride, as `[1, 2].enumerated()`
    /// does.
    private static func isLiteral(_ receiver: ExprSyntax) -> Bool {
        var current = receiver
        while true {
            if let member = current.as(MemberAccessExprSyntax.self), let base = member.base {
                current = base
            } else if let call = current.as(FunctionCallExprSyntax.self) {
                current = call.calledExpression
            } else if let tuple = current.as(TupleExprSyntax.self), tuple.elements.count == 1,
                      let only = tuple.elements.first {
                current = only.expression
            } else {
                break
            }
        }
        if let sequence = current.as(SequenceExprSyntax.self) {
            return sequence.elements.contains {
                ["...", "..<"].contains($0.as(BinaryOperatorExprSyntax.self)?.operator.text)
            }
        }
        return current.is(ArrayExprSyntax.self) || current.is(DictionaryExprSyntax.self)
            || current.as(DeclReferenceExprSyntax.self)?.baseName.text == "stride"
    }
}
