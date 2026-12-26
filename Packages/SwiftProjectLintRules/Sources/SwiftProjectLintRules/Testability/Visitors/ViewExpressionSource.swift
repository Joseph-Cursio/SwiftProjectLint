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

    /// Views that show the ones they are given, so what they are given counts too.
    private static let containers: Set<String> = [
        "AnyView", "Form", "Group", "HStack", "LazyHStack", "LazyVStack", "List", "NavigationSplitView",
        "NavigationStack", "NavigationView", "ScrollView", "Section", "TabView", "VStack", "ZStack",
    ]

    static func sources(of expression: ExprSyntax) -> [Self] {
        if let sequence = expression.as(SequenceExprSyntax.self) {
            // The condition of `isWide ? wide : narrow` isn't a view.
            let elements = Array(sequence.elements)
            let start = elements.firstIndex { $0.is(UnresolvedTernaryExprSyntax.self) } ?? 0
            return elements[start...].flatMap { sources(of: $0) }
        }
        if let ternary = expression.as(UnresolvedTernaryExprSyntax.self) { return sources(of: ternary.thenExpression) }
        if let tuple = expression.as(TupleExprSyntax.self) {
            return tuple.elements.flatMap { sources(of: $0.expression) }
        }
        if expression.is(IfExprSyntax.self) || expression.is(SwitchExprSyntax.self) {
            return results(in: Syntax(expression)).flatMap(sources)
        }
        if let inner = transparentInner(of: expression) { return sources(of: inner) }
        if let call = expression.as(FunctionCallExprSyntax.self) { return sources(of: call) }
        if let access = expression.as(MemberAccessExprSyntax.self) { return sources(of: access) }
        guard let reference = expression.as(DeclReferenceExprSyntax.self),
              case .identifier(let name) = reference.baseName.tokenKind, isTypeName(name) == false else {
            return [.type]
        }
        return [.name(name, call: nil)]
    }

    private static func sources(of call: FunctionCallExprSyntax) -> [Self] {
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
        let content = [call.trailingClosure].compactMap(\.self) + call.additionalTrailingClosures.map(\.closure)
        return call.arguments.flatMap { sources(of: $0.expression) }
            + content.flatMap { results(of: $0.statements) }.flatMap(sources)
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
        // `fixtures.makeSubject()` against `view.padding()`: only the name tells a helper from a modifier.
        return isHelperName(name) ? [.member(name, call: nil)] : sources(of: base)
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

    // MARK: - A body's results

    /// What a function, a getter or a view builder gives back: what it returns, and every expression that is a
    /// statement of its own.
    static func results(of statements: CodeBlockItemListSyntax?) -> [ExprSyntax] {
        (statements ?? []).flatMap { results(in: Syntax($0)) }
    }

    private static func results(in node: Syntax) -> [ExprSyntax] {
        if let statement = node.as(ReturnStmtSyntax.self) { return [statement.expression].compactMap(\.self) }
        if node.is(IfExprSyntax.self) || node.is(SwitchExprSyntax.self) || node.isProtocol(StmtSyntaxProtocol.self) {
            if let expression = node.as(ExpressionStmtSyntax.self)?.expression {
                return results(in: Syntax(expression))
            }
            return blocks(in: node).flatMap { results(of: $0) }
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
