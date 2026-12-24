import SwiftSyntax

/// What a name in an expression refers to, as far as the enclosing scopes of the same file show it.
enum NamedDeclaration {

    /// A property, a local or a parameter, with the type and the initial value it's written with.
    case value(type: TypeSyntax?, initializer: ExprSyntax?)

    /// Something declared without a type to read: a closure's parameter, an `if let`, a pattern.
    case opaque

    /// Looks up `name` or `self.name`. `nil` for any other expression, and for a name that no
    /// enclosing scope declares.
    init?(of expression: ExprSyntax) {
        let found: Self?
        if let name = expression.as(DeclReferenceExprSyntax.self)?.baseName.text {
            found = Self.lookUp(name, from: Syntax(expression), membersOnly: false)
        } else if let member = expression.as(MemberAccessExprSyntax.self),
                  member.base?.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind == .keyword(.self) {
            found = Self.lookUp(member.declName.baseName.text, from: Syntax(expression), membersOnly: true)
        } else {
            found = nil
        }
        guard let found else { return nil }
        self = found
    }

    private init(_ binding: PatternBindingSyntax) {
        self = .value(type: binding.typeAnnotation?.type, initializer: binding.initializer?.value)
    }

    // MARK: - Scopes

    private static func lookUp(_ name: String, from use: Syntax, membersOnly: Bool) -> Self? {
        var node = use
        while let scope = node.parent {
            if let members = scope.as(MemberBlockItemListSyntax.self) {
                // The initial value of a property can't use the instance, so a name in it isn't a
                // property beside it. Looking there could go round in circles: `let a = a`.
                if node.as(MemberBlockItemSyntax.self).map({ isInInitializer(use, of: $0) }) == true { return nil }
                let bindings = members.compactMap { $0.decl.as(VariableDeclSyntax.self) }.flatMap(\.bindings)
                return bindings.first { binds($0, name) }.map { Self($0) }
            }
            if membersOnly == false, let found = declaration(of: name, in: scope, before: node) { return found }
            node = scope
        }
        return nil
    }

    private static func isInInitializer(_ use: Syntax, of member: MemberBlockItemSyntax) -> Bool {
        member.decl.as(VariableDeclSyntax.self)?.bindings.contains { binding in
            binding.initializer.map { $0.position <= use.position && use.endPosition <= $0.endPosition } == true
        } == true
    }

    private static func declaration(of name: String, in scope: Syntax, before use: Syntax) -> Self? {
        if let items = scope.as(CodeBlockItemListSyntax.self) {
            for item in items.reversed() where item.position < use.position {
                if let found = declaration(of: name, by: item) { return found }
            }
            return nil
        }
        if let function = scope.as(FunctionDeclSyntax.self) {
            return function.signature.parameterClause.parameters
                .first { ($0.secondName ?? $0.firstName).text == name }
                .map { .value(type: $0.type, initializer: nil) }
        }
        return introduces(name, scope) ? .opaque : nil
    }

    /// `let name = …` and `guard let name`, which hold for the statements after them.
    private static func declaration(of name: String, by item: CodeBlockItemSyntax) -> Self? {
        if let check = item.item.as(GuardStmtSyntax.self) {
            return names(in: patterns(of: check.conditions)).contains(name) ? .opaque : nil
        }
        guard let variable = item.item.as(VariableDeclSyntax.self) else { return nil }
        if let binding = variable.bindings.first(where: { binds($0, name) }) { return Self(binding) }
        return names(in: variable.bindings.map { Syntax($0.pattern) }).contains(name) ? .opaque : nil
    }

    /// Whether `scope` itself declares `name` for what is in it.
    private static func introduces(_ name: String, _ scope: Syntax) -> Bool {
        let declaring: [Syntax]
        if let check = scope.as(IfExprSyntax.self) {
            declaring = patterns(of: check.conditions)
        } else if let loop = scope.as(WhileStmtSyntax.self) {
            declaring = patterns(of: loop.conditions)
        } else if let loop = scope.as(ForStmtSyntax.self) {
            declaring = [Syntax(loop.pattern)]
        } else if let branch = scope.as(SwitchCaseSyntax.self) {
            declaring = [Syntax(branch.label)]
        } else if let signature = scope.as(ClosureExprSyntax.self)?.signature {
            declaring = [signature.capture.map { Syntax($0) }, signature.parameterClause.map { Syntax($0) }]
                .compactMap(\.self)
        } else {
            return false
        }
        return names(in: declaring).contains(name)
    }

    private static func patterns(of conditions: ConditionElementListSyntax) -> [Syntax] {
        conditions.compactMap { element in
            element.condition.as(OptionalBindingConditionSyntax.self).map { Syntax($0.pattern) }
                ?? element.condition.as(MatchingPatternConditionSyntax.self).map { Syntax($0.pattern) }
        }
    }

    private static func binds(_ binding: PatternBindingSyntax, _ name: String) -> Bool {
        binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text == name
    }

    private static func names(in declaring: [Syntax]) -> Set<String> {
        Set(declaring.flatMap { $0.tokens(viewMode: .sourceAccurate) }.compactMap { token in
            if case .identifier(let name) = token.tokenKind { return name }
            return nil
        })
    }
}
