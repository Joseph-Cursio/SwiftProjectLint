import SwiftSyntax

/// Fills a `PlaceholderTypeCatalog`, over any number of files.
private final class PlaceholderTypeCollector: SyntaxVisitor {
    private(set) var scopes: [String: PlaceholderTypeCatalog.Scope] = [:]
    /// The qualified name of each enclosing type, innermost last.
    private var enclosing: [[String]] = []

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(node, parameters: node.genericParameterClause)
    }

    override func visitPost(_ _: StructDeclSyntax) { enclosing.removeLast() }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(node, parameters: node.genericParameterClause)
    }

    override func visitPost(_ _: ClassDeclSyntax) { enclosing.removeLast() }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(node, parameters: node.genericParameterClause)
    }

    override func visitPost(_ _: EnumDeclSyntax) { enclosing.removeLast() }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(node, parameters: node.genericParameterClause)
    }

    override func visitPost(_ _: ActorDeclSyntax) { enclosing.removeLast() }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        _ = enter(node, parameters: nil)
        let inherited = node.inheritanceClause?.inheritedTypes.flatMap {
            PlaceholderTypeCatalog.protocolNames(in: $0.type)
        }
        let refined = (inherited ?? []) + PlaceholderTypeCatalog.protocolNames(ofSelfIn: node.genericWhereClause)
        update { scope in
            scope.placeholders.formUnion(PlaceholderTypeCatalog.associatedTypes(in: node.memberBlock.members))
            scope.refinedProtocols.formUnion(refined)
        }
        return .visitChildren
    }

    override func visitPost(_ _: ProtocolDeclSyntax) { enclosing.removeLast() }

    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        enclosing.append(PlaceholderTypeCatalog.nameComponents(of: node.extendedType))
        return .visitChildren
    }

    override func visitPost(_ _: ExtensionDeclSyntax) { enclosing.removeLast() }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        recordNestedType(node)
        // An extension of `typealias Both = Tester & Sendable` sees what each of them introduces.
        let path = (enclosing.last ?? []) + [node.name.text]
        let aliased = PlaceholderTypeCatalog.protocolNames(in: node.initializer.value)
        scopes[path.joined(separator: "."), default: PlaceholderTypeCatalog.Scope()].aliasedTypes.formUnion(aliased)
        return .visitChildren
    }

    // A type in a function's body can't be extended, and a generic function can't have one.
    override func visit(_ _: CodeBlockSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

    private func enter(
        _ node: some NamedDeclSyntax, parameters: GenericParameterClauseSyntax?
    ) -> SyntaxVisitorContinueKind {
        recordNestedType(node)
        enclosing.append((enclosing.last ?? []) + [node.name.text])
        update { $0.placeholders.formUnion(parameters?.parameters.map(\.name.text) ?? []) }
        return .visitChildren
    }

    /// A type behind `#if` isn't recorded: where its branch isn't compiled, the name is still the placeholder.
    private func recordNestedType(_ node: some NamedDeclSyntax) {
        guard node.parent?.parent?.parent?.is(MemberBlockSyntax.self) == true else { return }
        update { $0.nestedTypes.insert(node.name.text) }
    }

    private func update(_ change: (inout PlaceholderTypeCatalog.Scope) -> Void) {
        guard let path = enclosing.last, path.isEmpty == false else { return }
        change(&scopes[path.joined(separator: "."), default: PlaceholderTypeCatalog.Scope()])
    }
}

/// The names each type introduces that stand for some other type: the generic parameters of a type and the
/// associated types of a protocol.
///
/// An extension sees those names and declares none of them. In `extension FileMiddleware { func serve(from provider:
/// Provider) }`, `Provider` is the generic parameter that `struct FileMiddleware<Provider: FileProvider>` declares,
/// usually in another file.
///
/// Types are known by qualified name, `Outer.Inner`. Two types with one name share an entry.
public struct PlaceholderTypeCatalog: Sendable, Equatable {

    /// What a name used in an extension stands for.
    public enum Meaning: Equatable, Sendable {
        /// A generic parameter or an associated type.
        case placeholder
        /// A type or `typealias` nested in the extended type, or in one around it.
        case nestedType
    }

    struct Scope: Sendable, Equatable {
        var placeholders: Set<String> = []
        var nestedTypes: Set<String> = []
        /// The protocols that a protocol refines, by simple name.
        var refinedProtocols: Set<String> = []
        /// What a `typealias` stands for, by simple name.
        var aliasedTypes: Set<String> = []
    }

    private let scopes: [String: Scope]

    /// The catalog of a visitor that no pre-scan ran for.
    public static let empty = Self(scopes: [:])

    public var isEmpty: Bool { scopes.isEmpty }

    init(scopes: [String: Scope]) {
        self.scopes = scopes
    }

    public static func build(from sources: [SourceFileSyntax]) -> Self {
        let collector = PlaceholderTypeCollector(viewMode: .sourceAccurate)
        for source in sources {
            collector.walk(source)
        }
        return Self(scopes: collector.scopes)
    }

    /// What `name` stands for in an extension of the type with these name components, or nil when neither that
    /// type nor one around it introduces the name.
    ///
    /// The innermost type that has the name decides. Its own generic parameter comes before its nested type, as it
    /// does for the compiler.
    public func meaning(of name: String, inExtensionOf components: [String]) -> Meaning? {
        var path = components
        // `extension Hummingbird.FileMiddleware` may start with a module's name.
        if path.count > 1, let first = path.first, scopes[first] == nil {
            path.removeFirst()
        }
        while path.isEmpty == false {
            let typeName = path.joined(separator: ".")
            if let scope = scopes[typeName] {
                if scope.placeholders.contains(name) || associatedTypes(of: typeName).contains(name) {
                    return .placeholder
                }
                if scope.nestedTypes.contains(name) {
                    return .nestedType
                }
            }
            path.removeLast()
        }
        return nil
    }

    /// The associated types that a protocol declares, and those of every protocol it refines.
    public func associatedTypes(of protocolName: String) -> Set<String> {
        var result: Set<String> = []
        var visited: Set<String> = []
        var pending = [protocolName]
        while let next = pending.popLast() {
            guard visited.insert(next).inserted, let scope = scopes[next] else { continue }
            // Only a protocol has `refinedProtocols`, and a class's generic parameters aren't inherited.
            result.formUnion(scope.placeholders)
            pending.append(contentsOf: scope.refinedProtocols.union(scope.aliasedTypes))
        }
        return result
    }

    /// The associated types declared in a protocol's body, those behind `#if` included.
    public static func associatedTypes(in members: MemberBlockItemListSyntax) -> Set<String> {
        members.reduce(into: []) { names, member in
            if let associatedType = member.decl.as(AssociatedTypeDeclSyntax.self) {
                names.insert(associatedType.name.text)
            }
            for clause in member.decl.as(IfConfigDeclSyntax.self)?.clauses ?? [] {
                if case .decls(let nested) = clause.elements {
                    names.formUnion(associatedTypes(in: nested))
                }
            }
        }
    }

    /// The simple names of the protocols in `P`, `Module.P`, or `P & Q`.
    public static func protocolNames(in type: TypeSyntax) -> [String] {
        if let composition = type.as(CompositionTypeSyntax.self) {
            return composition.elements.flatMap { protocolNames(in: $0.type) }
        }
        return [nameComponents(of: type).last].compactMap(\.self)
    }

    /// The protocols that a `where Self: P` clause names.
    public static func protocolNames(ofSelfIn clause: GenericWhereClauseSyntax?) -> [String] {
        (clause?.requirements ?? []).flatMap { element -> [String] in
            guard let conformance = element.requirement.as(ConformanceRequirementSyntax.self),
                  nameComponents(of: conformance.leftType) == ["Self"] else {
                return []
            }
            return protocolNames(in: conformance.rightType)
        }
    }

    /// `Parser.Iterator` as `["Parser", "Iterator"]`; empty for a type that isn't a plain name.
    public static func nameComponents(of type: TypeSyntax) -> [String] {
        if let identifier = type.as(IdentifierTypeSyntax.self) { return [identifier.name.text] }
        if let member = type.as(MemberTypeSyntax.self) {
            return nameComponents(of: member.baseType) + [member.name.text]
        }
        return []
    }
}
