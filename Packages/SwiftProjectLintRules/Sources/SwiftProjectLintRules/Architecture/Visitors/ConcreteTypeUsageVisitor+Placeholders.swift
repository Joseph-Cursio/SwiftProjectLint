import SwiftProjectLintVisitors
import SwiftSyntax

/// Telling a generic parameter or an associated type from a concrete type.
extension ConcreteTypeUsageVisitor {

    /// Whether `typeName` names a generic parameter or an associated type that an enclosing
    /// declaration introduces: the generic parameter clause of a type, function, initializer or
    /// subscript, or the body of the protocol that declares the associated type.
    ///
    /// Such a name is not a concrete type at all. In `struct FileMiddleware<Context:
    /// RequestContext, Provider: FileProvider>`, `Provider` is a placeholder the caller fills,
    /// constrained to the protocol `FileProvider`. So `let fileProvider: Provider` is already the
    /// abstraction the advice asks for, and a test substitutes its own conformer as the generic
    /// argument. The suffix list read the placeholder's name as if it were a class's: Hummingbird's
    /// `FileMiddleware.fileProvider` and `EditedResponse<Generator:
    /// ResponseGenerator>.responseGenerator` were both reported.
    ///
    /// Every enclosing declaration counts, not only the nearest. A type nested in a generic type
    /// sees its outer parameters, and a method's own clause adds to its type's. An extension sees the
    /// extended type's parameters, or the extended protocol's associated types, and declares none of
    /// them. The declaration that does is in whichever file has it, so the pre-scan's
    /// `PlaceholderTypeCatalog` answers there.
    ///
    /// The nearest declaration of the name decides, as it does for the compiler. A type or
    /// `typealias` nested in a type *between* the use and the clause shadows the parameter:
    /// in `struct Outer<Provider: FileProvider> { struct Inner { final class Provider { };
    /// let provider: Provider } }` the property holds `Inner.Provider`, a class. Within one
    /// declaration the order is the other way round: its own generic parameter shadows its own
    /// nested type of the same name, so each declaration's clause is read before its members.
    func isGenericParameterInScope(_ typeName: String, _ node: some SyntaxProtocol) -> Bool {
        var current = Syntax(node)
        while let parent = current.parent {
            if let extended = parent.as(ExtensionDeclSyntax.self) {
                // An extension is at file scope: nothing further out has a name to add.
                return isPlaceholder(typeName, in: extended)
            }
            if abstractTypeNames(introducedBy: parent).contains(typeName) { return true }
            if nestedTypeNames(declaredIn: parent).contains(typeName) { return false }
            current = parent
        }
        return false
    }

    private func isPlaceholder(_ typeName: String, in node: ExtensionDeclSyntax) -> Bool {
        let components = PlaceholderTypeCatalog.nameComponents(of: node.extendedType)
        if let meaning = placeholderTypes.meaning(of: typeName, inExtensionOf: components) {
            return meaning == .placeholder
        }
        // `extension Resetting where Self: Tester` sees `Tester`'s associated types too.
        return PlaceholderTypeCatalog.protocolNames(ofSelfIn: node.genericWhereClause)
            .contains { placeholderTypes.associatedTypes(of: $0).contains(typeName) }
    }

    /// The types and `typealias`es declared directly in `node`'s member block. Empty for any node
    /// without one. A code block needs no counterpart: Swift rejects a local type anywhere a
    /// generic parameter is in scope.
    private func nestedTypeNames(declaredIn node: Syntax) -> [String] {
        guard let members = node.asProtocol(DeclGroupSyntax.self)?.memberBlock.members else { return [] }
        return members.compactMap { member in
            let decl = member.decl
            if let nested = decl.as(StructDeclSyntax.self) { return nested.name.text }
            if let nested = decl.as(ClassDeclSyntax.self) { return nested.name.text }
            if let nested = decl.as(EnumDeclSyntax.self) { return nested.name.text }
            if let nested = decl.as(ActorDeclSyntax.self) { return nested.name.text }
            if let nested = decl.as(ProtocolDeclSyntax.self) { return nested.name.text }
            return decl.as(TypeAliasDeclSyntax.self)?.name.text
        }
    }

    /// The generic parameters `node` declares, or the associated types of a protocol and of those it
    /// refines. Empty for any other node.
    private func abstractTypeNames(introducedBy node: Syntax) -> Set<String> {
        if let decl = node.asProtocol(WithGenericParametersSyntax.self) {
            return Set(decl.genericParameterClause?.parameters.map(\.name.text) ?? [])
        }
        if let decl = node.as(ProtocolDeclSyntax.self) {
            return PlaceholderTypeCatalog.associatedTypes(in: decl.memberBlock.members)
                .union(placeholderTypes.associatedTypes(of: decl.name.text))
        }
        return []
    }
}
