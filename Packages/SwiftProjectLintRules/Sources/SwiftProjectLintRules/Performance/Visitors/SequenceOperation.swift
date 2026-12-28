import SwiftSyntax

/// A call to an operation that goes through a whole collection: `items.sorted()`, `sorted(items)`.
struct SequenceOperation {

    let name: String
    private let call: FunctionCallExprSyntax
    /// `items` in `items.sorted()`, `nil` for a function.
    private let receiver: ExprSyntax?

    private static let names: Set<String> = ["sorted", "filter", "map", "reduce", "flatMap", "compactMap"]

    /// What `Optional` has too.
    private static let namesOptionalHas: Set<String> = ["map", "flatMap"]

    /// What a lazy collection puts off until its elements are read.
    private static let namesLazyHas: Set<String> = ["filter", "map", "flatMap", "compactMap"]

    /// Methods that a lazy collection is still lazy after.
    private static let keepsLazy = namesLazyHas.union([
        "prefix", "suffix", "drop", "dropFirst", "dropLast", "reversed", "enumerated", "joined",
    ])

    init?(_ call: FunctionCallExprSyntax) {
        if let method = call.calledExpression.as(MemberAccessExprSyntax.self) {
            // `.filter(…)` with no base is an enum case or a static member.
            guard let base = method.base else { return nil }
            name = method.declName.baseName.text
            receiver = base
        } else if let function = call.calledExpression.as(DeclReferenceExprSyntax.self) {
            name = function.baseName.text
            receiver = nil
        } else {
            return nil
        }
        guard Self.names.contains(name) else { return nil }
        self.call = call
    }

    /// Whether the call goes through a collection that can grow, at once.
    var isExpensive: Bool {
        guard let receiver else { return true }
        return isLazy == false && FixedSize.has(receiver) == false && isOnCollection
    }

    /// The calls whose result this one is applied to, however far down the chain:
    /// `Set(items.map(\.tag))` and `items.map(\.tag)` for the `sorted` of `Set(items.map(\.tag)).sorted()`.
    var earlierCalls: [FunctionCallExprSyntax] {
        guard let receiver else { return [] }
        return sequence(first: receiver, next: Self.step(before:)).compactMap { $0.as(FunctionCallExprSyntax.self) }
    }

    private static func step(before expression: ExprSyntax) -> ExprSyntax? {
        if let inner = expression.as(FunctionCallExprSyntax.self) {
            let isWrapper = CollectionEvidence.calledName(of: inner).map(CollectionEvidence.wrappers.contains) == true
            return isWrapper ? inner.arguments.first?.expression : inner.calledExpression
        }
        if let member = expression.as(MemberAccessExprSyntax.self) { return member.base }
        if let tuple = expression.as(TupleExprSyntax.self), tuple.elements.count == 1 {
            return tuple.elements.first?.expression
        }
        return expression.as(OptionalChainingExprSyntax.self)?.expression
            ?? expression.as(ForceUnwrapExprSyntax.self)?.expression
    }

    private var isLazy: Bool {
        guard Self.namesLazyHas.contains(name), var source = receiver else { return false }
        while true {
            if let member = source.as(MemberAccessExprSyntax.self) { return member.declName.baseName.text == "lazy" }
            if let method = source.as(FunctionCallExprSyntax.self)?.calledExpression.as(MemberAccessExprSyntax.self),
               let base = method.base, Self.keepsLazy.contains(method.declName.baseName.text) {
                source = base
            } else if let tuple = source.as(TupleExprSyntax.self), let only = tuple.elements.first {
                source = only.expression
            } else {
                return false
            }
        }
    }

    // MARK: - Optional or collection

    /// Whether the receiver is a collection, and not an optional.
    ///
    /// `Optional` has a `map` and a `flatMap`, and in a `body` they are the more common ones:
    /// `subtitle.map { Text($0) }`, `path.map(name) ?? "None"`. Without types only some calls can be
    /// told apart, so these two are reported when something shows that the receiver is a collection.
    private var isOnCollection: Bool {
        guard Self.namesOptionalHas.contains(name), let receiver else { return true }
        if CollectionEvidence.isCollection(receiver) { return true }
        if CollectionEvidence.isOptional(receiver) || hasDefault { return false }
        return isGivenKeyPath || resultIsUsedAsCollection
    }

    /// `items.map(\.name)`: on an optional that is usually written `item?.name`.
    private var isGivenKeyPath: Bool {
        call.arguments.first?.expression.is(KeyPathExprSyntax.self) == true
    }

    /// `user.map(\.name) ?? "Anonymous"`
    private var hasDefault: Bool {
        guard let elements = call.parent?.as(ExprListSyntax.self),
              let index = elements.firstIndex(of: ExprSyntax(call)) else { return false }
        let next = elements.index(after: index)
        return next < elements.endIndex && elements[next].as(BinaryOperatorExprSyntax.self)?.operator.text == "??"
    }

    /// `items.map { … }.joined()`, `ForEach(items.map { … })`: nothing an optional can be used for.
    private var resultIsUsedAsCollection: Bool {
        if let member = call.parent?.as(MemberAccessExprSyntax.self), member.base?.id == call.id {
            guard let outer = member.parent?.as(FunctionCallExprSyntax.self).flatMap({ Self($0) }),
                  Self.namesOptionalHas.contains(outer.name) else {
                return CollectionEvidence.isCollectionMember(member.declName.baseName.text)
            }
            return outer.isGivenKeyPath || outer.resultIsUsedAsCollection
        }
        if let argument = call.parent?.as(LabeledExprSyntax.self), argument.label == nil,
           let user = argument.parent?.parent?.as(FunctionCallExprSyntax.self),
           user.arguments.first?.id == argument.id {
            return CollectionEvidence.takesCollection(user)
        }
        return call.parent?.as(ForStmtSyntax.self)?.sequence.id == call.id
    }
}
