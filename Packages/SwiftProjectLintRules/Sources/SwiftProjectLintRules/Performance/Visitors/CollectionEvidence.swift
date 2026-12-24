import SwiftSyntax

/// What the syntax shows about whether a value is a collection. It never guesses: `false` means
/// that nothing shows it.
enum CollectionEvidence {

    /// Properties whose value is a collection.
    private static let collectionProperties: Set<String> = ["keys", "values", "indices", "allCases", "lazy"]

    /// Methods whose result is one, `String`'s `components(separatedBy:)` among them.
    private static let collectionMethods: Set<String> = [
        "sorted", "filter", "compactMap", "reversed", "enumerated", "shuffled", "prefix", "suffix",
        "dropFirst", "dropLast", "drop", "split", "components",
    ]

    /// Members of a collection whose value isn't one.
    private static let elementMembers: Set<String> = [
        "reduce", "joined", "count", "isEmpty", "first", "last", "contains", "min", "max", "allSatisfy",
        "forEach", "randomElement", "firstIndex", "lastIndex", "starts", "elementsEqual",
    ]

    /// Members of a collection whose value is an optional.
    private static let optionalMembers: Set<String> = [
        "first", "last", "min", "max", "randomElement", "firstIndex", "lastIndex", "popLast",
    ]

    /// Types and functions that take a collection first and make another of it.
    static let wrappers: Set<String> = ["Array", "Set", "zip", "AnyCollection", "AnySequence"]
    private static let makers = wrappers.union(["Dictionary", "stride"])
    private static let takers = wrappers.union(["ForEach", "List"])

    /// Whether a value with this member is a collection. `Optional` has none of them.
    static func isCollectionMember(_ name: String) -> Bool {
        collectionProperties.contains(name) || collectionMethods.contains(name) || elementMembers.contains(name)
    }

    static func takesCollection(_ call: FunctionCallExprSyntax) -> Bool {
        calledName(of: call).map(takers.contains) ?? false
    }

    static func calledName(of call: FunctionCallExprSyntax) -> String? {
        let callee = call.calledExpression.as(GenericSpecializationExprSyntax.self)?.expression ?? call.calledExpression
        return callee.as(DeclReferenceExprSyntax.self)?.baseName.text
    }

    static func isCollection(_ expression: ExprSyntax) -> Bool {
        if expression.is(ArrayExprSyntax.self) || expression.is(DictionaryExprSyntax.self) { return true }
        // `tags?.map { … }`: what is unwrapped has the `map`.
        if expression.is(OptionalChainingExprSyntax.self) { return true }
        if let tuple = expression.as(TupleExprSyntax.self), let only = tuple.elements.first, tuple.elements.count == 1 {
            return isCollection(only.expression)
        }
        // `tags ?? []`, `0..<count`, `items + others`
        if let elements = expression.as(SequenceExprSyntax.self)?.elements {
            return isRange(elements) || elements.last.map(isCollection) == true
        }
        if let call = expression.as(FunctionCallExprSyntax.self) {
            if let member = call.calledExpression.as(MemberAccessExprSyntax.self) {
                return collectionMethods.contains(member.declName.baseName.text)
            }
            // `[Item]()`
            return call.calledExpression.is(ArrayExprSyntax.self) || calledName(of: call).map(makers.contains) == true
        }
        if let declaration = NamedDeclaration(of: expression) { return isCollection(declaration) }
        guard let member = expression.as(MemberAccessExprSyntax.self) else { return false }
        return collectionProperties.contains(member.declName.baseName.text)
    }

    /// Whether `expression` is shown to be an optional: declared as one, or a collection's `first`.
    static func isOptional(_ expression: ExprSyntax) -> Bool {
        let called = expression.as(FunctionCallExprSyntax.self)?.calledExpression ?? expression
        switch NamedDeclaration(of: expression) {
        case let .value(type?, _):
            return type.is(OptionalTypeSyntax.self) || type.is(ImplicitlyUnwrappedOptionalTypeSyntax.self)

        case let .value(nil, initializer?):
            return isOptional(initializer)

        case .value, .opaque:
            return false

        case nil:
            return called.as(MemberAccessExprSyntax.self).map { optionalMembers.contains($0.declName.baseName.text) }
                ?? false
        }
    }

    static func isRange(_ elements: ExprListSyntax) -> Bool {
        elements.contains { ["..<", "..."].contains($0.as(BinaryOperatorExprSyntax.self)?.operator.text) }
    }

    private static func isCollection(_ declaration: NamedDeclaration) -> Bool {
        guard case let .value(type, initializer) = declaration else { return false }
        if let type {
            return type.is(ArrayTypeSyntax.self) || type.is(DictionaryTypeSyntax.self)
                || type.as(IdentifierTypeSyntax.self).map { makers.contains($0.name.text) } == true
        }
        return initializer.map(isCollection) ?? false
    }
}
