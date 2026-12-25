import SwiftSyntax

/// Whether a call to a collection's method needs the types on its closure's parameters: without them the code
/// doesn't compile, or a value gets another type.
enum ClosureTypeNeed {
    static func needsTypes(_ clause: ClosureParameterClauseSyntax, in call: FunctionCallExprSyntax) -> Bool {
        guard let method = call.calledExpression.as(MemberAccessExprSyntax.self), let receiver = method.base else {
            return true
        }
        let types = clause.parameters.map(\.type)
        if types.contains(where: { $0.map(saysMoreThanItsType) == true }) { return true }

        let isReduce = method.declName.baseName.text == "reduce"
        if isReduce, let result = types.first?.map(withoutSpecifiers), let initial = call.arguments.first?.expression,
           decidesType(of: initial, result), text(of: result) != declaredType(for: call).map(text) {
            return true
        }
        let elements = types.dropFirst(isReduce ? 1 : 0).compactMap { $0.map { text(of: withoutSpecifiers($0)) } }
        return ClosureReceiver(receiver).leavesOpen(elements)
    }

    // MARK: - Types

    /// `[String: Int]` in `inout [String: Int]`.
    private static func withoutSpecifiers(_ type: TypeSyntax) -> TypeSyntax {
        type.as(AttributedTypeSyntax.self)?.baseType ?? type
    }

    private static func text(of node: some SyntaxProtocol) -> String {
        node.description.filter { $0.isWhitespace == false }
    }

    /// Whether the type also makes a parameter `consuming`, or names the parts of a tuple, which the closure's
    /// body can use.
    private static func saysMoreThanItsType(_ type: TypeSyntax) -> Bool {
        if let attributed = type.as(AttributedTypeSyntax.self) {
            return attributed.specifiers.trimmedDescription.contains("consuming")
                || saysMoreThanItsType(attributed.baseType)
        }
        if let optional = type.as(OptionalTypeSyntax.self) { return saysMoreThanItsType(optional.wrappedType) }
        if let array = type.as(ArrayTypeSyntax.self) { return saysMoreThanItsType(array.element) }
        guard let tuple = type.as(TupleTypeSyntax.self) else { return false }

        // A dictionary's elements and those of `enumerated()` have these labels themselves.
        let labels = tuple.elements.compactMap { $0.firstName?.text }
        let hasOwnLabels = [[], ["key", "value"], ["offset", "element"]].contains(labels) == false
        return hasOwnLabels || tuple.elements.contains { saysMoreThanItsType($0.type) }
    }

    /// The type of what the call's value goes into: `let counts: [String: Int] = …`, or the result of a function,
    /// a computed property or a closure.
    private static func declaredType(for call: FunctionCallExprSyntax) -> TypeSyntax? {
        var parent = call.parent
        while let current = parent, current.is(TryExprSyntax.self) || current.is(AwaitExprSyntax.self) {
            parent = current.parent
        }
        if let initializer = parent?.as(InitializerClauseSyntax.self) {
            return initializer.parent?.as(PatternBindingSyntax.self)?.typeAnnotation?.type
        }
        guard let parent, parent.is(ReturnStmtSyntax.self) || isWholeBody(parent) else { return nil }
        var scope = parent.parent
        while let current = scope {
            if let function = current.as(FunctionDeclSyntax.self) { return function.signature.returnClause?.type }
            if let closure = current.as(ClosureExprSyntax.self) { return closure.signature?.returnClause?.type }
            if let property = current.as(PatternBindingSyntax.self) { return property.typeAnnotation?.type }
            scope = current.parent
        }
        return nil
    }

    /// Whether a statement is the only one of a function, a getter or a closure, which returns its value.
    private static func isWholeBody(_ statement: Syntax) -> Bool {
        guard let list = statement.as(CodeBlockItemSyntax.self)?.parent?.as(CodeBlockItemListSyntax.self),
              list.count == 1, let body = list.parent else { return false }
        return body.is(ClosureExprSyntax.self) || body.is(AccessorBlockSyntax.self)
            || body.parent?.is(FunctionDeclSyntax.self) == true || body.parent?.is(AccessorDeclSyntax.self) == true
    }

    // MARK: - The first value of `reduce`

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

        case .prefixOperatorExpr(let negative):
            return decidesType(of: negative.expression, type)

        case .memberAccessExpr(let member):
            return member.base == nil

        case .functionCallExpr(let call):
            return decidesType(ofResultOf: call, typeText)

        default:
            return value.is(NilLiteralExprSyntax.self) || value.is(TupleExprSyntax.self) || isLiteral(value)
        }
    }

    /// `Set()` and `.init()` don't say their whole type; `Set<String>()` and `makeSet()` do.
    private static func decidesType(ofResultOf call: FunctionCallExprSyntax, _ typeText: String) -> Bool {
        let callee = call.calledExpression
        if let member = callee.as(MemberAccessExprSyntax.self) { return member.base == nil }
        let isFunction = callee.as(DeclReferenceExprSyntax.self)?.baseName.text.first?.isLowercase == true
        return isFunction == false && text(of: callee) != typeText
    }

    // MARK: - Literals

    /// Whether a value is made of literals only, so that its type depends on its use: `[1, 2] + [3]`, `1...`.
    static func isLiteral(_ value: ExprSyntax) -> Bool {
        if let sequence = value.as(SequenceExprSyntax.self) { return isLiteral(sequence) }
        if let range = value.as(PostfixOperatorExprSyntax.self) { return range.operator.text == "..." }
        return value.is(ArrayExprSyntax.self) || value.is(DictionaryExprSyntax.self)
            || value.is(IntegerLiteralExprSyntax.self) || value.is(FloatLiteralExprSyntax.self)
    }

    private static func isLiteral(_ sequence: SequenceExprSyntax) -> Bool {
        var values: [ExprSyntax] = []
        for element in sequence.elements {
            if let ternary = element.as(UnresolvedTernaryExprSyntax.self) {
                values = [ternary.thenExpression]
            } else if let infix = element.as(BinaryOperatorExprSyntax.self) {
                if ["...", "..<"].contains(infix.operator.text) { return true }
            } else {
                values.append(element)
            }
        }
        return values.allSatisfy(isLiteral)
    }
}
