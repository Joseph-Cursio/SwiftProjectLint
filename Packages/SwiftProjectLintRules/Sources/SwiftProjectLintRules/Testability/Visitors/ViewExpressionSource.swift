import SwiftSyntax

/// What the start of a view expression names. `SafeView(model: model).padding()` starts with a type, so the view is
/// known from the expression itself, whatever its arguments are. `makeSubject().padding()` starts with a name to look
/// up.
enum ViewExpressionSource {
    /// A type that the expression constructs.
    case type
    /// A variable, or a function with the call to it.
    case name(String, call: FunctionCallExprSyntax?)
    /// A member that must be of the file: `self.sut`, `Self.makeSafe()`, `Fixtures.makeSubject()`.
    case member(String, call: FunctionCallExprSyntax?)
    /// A form that isn't read here.
    case unknown

    /// Views that show the ones they are given, so those count too.
    private static let containers: Set<String> = [
        "AnyView", "ControlGroup", "DisclosureGroup", "ForEach", "Form", "GeometryReader", "Grid", "GridRow", "Group",
        "GroupBox", "HStack", "LazyHGrid", "LazyHStack", "LazyVGrid", "LazyVStack", "List", "NavigationSplitView",
        "NavigationStack", "NavigationView", "ScrollView", "ScrollViewReader", "Section", "TabView", "TimelineView",
        "VStack", "ViewThatFits", "ZStack",
    ]

    /// Members of a collection that give one of its elements.
    private static let elementMembers: Set<String> = ["first", "last"]

    static func sources(of expression: ExprSyntax) -> [Self] {
        if let parts = parts(of: expression) { return parts.flatMap(sources) }
        if let call = expression.as(FunctionCallExprSyntax.self) { return sources(of: call) }
        if let access = expression.as(MemberAccessExprSyntax.self) { return sources(of: access) }
        if let reference = expression.as(DeclReferenceExprSyntax.self), case .identifier(let name) = reference.baseName
            .tokenKind {
            return isTypeName(name) ? [.type] : [.name(name, call: nil)]
        }
        let isLiteral = expression.is(NilLiteralExprSyntax.self) || expression.is(StringLiteralExprSyntax.self)
            || expression.is(IntegerLiteralExprSyntax.self) || expression.is(BooleanLiteralExprSyntax.self)
        return isLiteral ? [.type] : [.unknown]
    }

    /// The expressions that one of several gives its value: the branches of a condition, the elements of a collection,
    /// a closure's results. Nil for an expression that isn't made of others.
    private static func parts(of expression: ExprSyntax) -> [ExprSyntax]? {
        if let sequence = expression.as(SequenceExprSyntax.self) {
            // The condition of `isWide ? wide : narrow` isn't a view.
            let elements = Array(sequence.elements)
            let start = elements.firstIndex { $0.is(UnresolvedTernaryExprSyntax.self) } ?? 0
            return elements[start...].filter { isOperator($0) == false }
        }
        if let ternary = expression.as(UnresolvedTernaryExprSyntax.self) { return [ternary.thenExpression] }
        if let tuple = expression.as(TupleExprSyntax.self) { return tuple.elements.map(\.expression) }
        if let array = expression.as(ArrayExprSyntax.self) { return array.elements.map(\.expression) }
        if case .elements(let pairs) = expression.as(DictionaryExprSyntax.self)?.content { return pairs.map(\.value) }
        if let closure = expression.as(ClosureExprSyntax.self) { return results(of: closure.statements) }
        if expression.is(IfExprSyntax.self) || expression.is(SwitchExprSyntax.self) {
            return results(in: Syntax(expression))
        }
        return transparentInner(of: expression).map { [$0] }
    }

    /// `??`, and the `as` and the type of `view as AnyView`.
    private static func isOperator(_ element: ExprSyntax) -> Bool {
        element.is(BinaryOperatorExprSyntax.self) || element.is(UnresolvedAsExprSyntax.self)
            || element.is(TypeExprSyntax.self)
    }

    private static func sources(of call: FunctionCallExprSyntax) -> [Self] {
        if let access = call.calledExpression.as(MemberAccessExprSyntax.self),
           access.base?.as(DeclReferenceExprSyntax.self)?.baseName.text == "MainActor"
           || ["map", "compactMap", "flatMap"].contains(access.declName.baseName.text) {
            let body = call.trailingClosure ?? call.arguments.last?.expression.as(ClosureExprSyntax.self)
            return body.map { sources(of: ExprSyntax($0)) } ?? [.unknown]
        }
        guard let type = constructedType(call.calledExpression) else {
            return sources(of: call.calledExpression).map { source in
                switch source {
                case .name(let name, nil) where call.calledExpression.is(DeclReferenceExprSyntax.self):
                    .name(name, call: call)

                case .member(let name, nil) where call.calledExpression.as(MemberAccessExprSyntax.self)?
                    .declName.baseName.text == name:
                    .member(name, call: call)

                default:
                    source
                }
            }
        }
        guard containers.contains(type) else { return [.type] }
        let trailing = [call.trailingClosure].compactMap(\.self) + call.additionalTrailingClosures.map(\.closure)
        // `spacing: gap` isn't a view.
        let content = call.arguments.filter {
            type == "AnyView" || $0.label?.text == "content" || $0.expression.is(ClosureExprSyntax.self)
        }
        return (content.map(\.expression) + trailing.map { ExprSyntax($0) }).flatMap(sources)
    }

    private static func sources(of access: MemberAccessExprSyntax) -> [Self] {
        let name = access.declName.baseName.text
        // `.init()` takes its type from the variable's.
        guard let base = access.base else { return [.type] }
        if base.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind == .keyword(.self) {
            return [.member(name, call: nil)]
        }
        if let type = constructedType(base) {
            return type == "Self" || isTypeName(name) == false ? [.member(name, call: nil)] : [.type]
        }
        if case .integerLiteral = access.declName.baseName.tokenKind { return sources(of: base) }
        // `fixtures.makeSubject()` against `view.padding()`: only the name tells a helper from a modifier. A property,
        // as in `fixture.screen`, isn't a modifier.
        let isCalled = access.parent?.as(FunctionCallExprSyntax.self)?.calledExpression.id == ExprSyntax(access).id
        let isProperty = isCalled == false && elementMembers.contains(name) == false
        return isHelperName(name) || isProperty ? [.member(name, call: nil)] : sources(of: base)
    }

    /// Whether a method called on a value is named as one that builds a view, not as one that modifies it.
    private static func isHelperName(_ name: String) -> Bool {
        let lowercased = name.lowercased()
        return ["make", "build", "create"].contains(where: lowercased.hasPrefix)
            || lowercased.hasSuffix("view") || ["sut", "subject"].contains(lowercased)
    }

    private static func transparentInner(of expression: ExprSyntax) -> ExprSyntax? {
        if let attempt = expression.as(TryExprSyntax.self) { return attempt.expression }
        if let wait = expression.as(AwaitExprSyntax.self) { return wait.expression }
        if let forced = expression.as(ForceUnwrapExprSyntax.self) { return forced.expression }
        if let optional = expression.as(OptionalChainingExprSyntax.self) { return optional.expression }
        if let macro = expression.as(MacroExpansionExprSyntax.self), macro.macroName.text == "require" {
            return macro.arguments.first?.expression
        }
        if let call = expression.as(FunctionCallExprSyntax.self),
           call.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text == "XCTUnwrap" {
            return call.arguments.first?.expression
        }
        return expression.as(SubscriptCallExprSyntax.self)?.calledExpression
    }

    /// `SafeView` for the callee of `SafeView()`, `Screens.SafeView()`, `Host<SafeView>()` and `SafeView.init()`.
    private static func constructedType(_ callee: ExprSyntax) -> String? {
        if let generic = callee.as(GenericSpecializationExprSyntax.self) { return constructedType(generic.expression) }
        if let access = callee.as(MemberAccessExprSyntax.self) {
            guard let type = access.base.flatMap(constructedType) else { return nil }
            let name = access.declName.baseName.text
            return name == "init" ? type : isTypeName(name) ? name : nil
        }
        guard let name = callee.as(DeclReferenceExprSyntax.self)?.baseName.text, isTypeName(name) else { return nil }
        return name
    }

    private static func isTypeName(_ name: String) -> Bool {
        name.first?.isUppercase == true
    }

    /// Whether a type tells which view a value is. `AnyView`, `some View`, a container and a generic type don't, nor
    /// does a view controller.
    static func isConcreteView(_ type: TypeSyntax?) -> Bool {
        if let optional = type?.as(OptionalTypeSyntax.self) { return isConcreteView(optional.wrappedType) }
        if let forced = type?.as(ImplicitlyUnwrappedOptionalTypeSyntax.self) {
            return isConcreteView(forced.wrappedType)
        }
        guard let named = type?.as(IdentifierTypeSyntax.self), named.genericArgumentClause == nil else { return false }
        let name = named.name.text
        return name.count > 1 && name != "Self" && isTypeName(name) && containers.contains(name) == false
            && name.hasPrefix("UI") == false && name.hasPrefix("NS") == false
    }

    // MARK: - A body's results

    /// What a function, a getter or a view builder gives back: what it returns, or else every expression that is a
    /// statement of its own.
    static func results(of statements: CodeBlockItemListSyntax?) -> [ExprSyntax] {
        let all = (statements ?? []).flatMap { results(in: Syntax($0)) }
        let returned = all.filter { $0.parent?.is(ReturnStmtSyntax.self) == true }
        return returned.isEmpty ? all : returned
    }

    private static func results(in node: Syntax) -> [ExprSyntax] {
        if let statement = node.as(ReturnStmtSyntax.self) { return [statement.expression].compactMap(\.self) }
        if node.is(IfExprSyntax.self) || node.is(SwitchExprSyntax.self) || node.isProtocol(StmtSyntaxProtocol.self) {
            if let expression = node.as(ExpressionStmtSyntax.self)?.expression {
                return results(in: Syntax(expression))
            }
            return blocks(in: node).flatMap { $0.flatMap { results(in: Syntax($0)) } }
        }
        if let item = node.as(CodeBlockItemSyntax.self) { return results(in: Syntax(item.item)) }
        // `view.model = model` gives nothing back.
        if node.as(SequenceExprSyntax.self)?.elements.contains(where: { $0.is(AssignmentExprSyntax.self) }) == true {
            return []
        }
        return [node.as(ExprSyntax.self)].compactMap(\.self)
    }

    /// The statement lists directly inside an `if`, a `switch`, a `guard` or a loop.
    private static func blocks(in node: Syntax) -> [CodeBlockItemListSyntax] {
        node.children(viewMode: .sourceAccurate).flatMap { child -> [CodeBlockItemListSyntax] in
            if let list = child.as(CodeBlockItemListSyntax.self) { return [list] }
            return child.isProtocol(ExprSyntaxProtocol.self) && child.is(IfExprSyntax.self) == false
                ? [] : blocks(in: child)
        }
    }
}
