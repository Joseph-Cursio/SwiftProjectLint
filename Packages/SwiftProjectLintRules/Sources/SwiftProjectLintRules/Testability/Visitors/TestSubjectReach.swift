import SwiftSyntax

/// The names that a test function reaches within its file: the ones it uses, those used by the helpers, properties and
/// types of the file that it uses, at any depth, and those of the expressions that build the view it hosts.
///
/// It tells which view a test hosts, when a helper builds the view, without taking every other test's view for it.
/// Following is by name, so it can reach too much. When the file doesn't show where the hosted view comes from, every
/// name in the file counts.
final class TestSubjectReach {

    private let file: Syntax
    private let declarations: FileDeclarations
    private var identifiersByNode: [SyntaxIdentifier: Set<String>] = [:]
    private var localsByNode: [SyntaxIdentifier: LocalValues] = [:]

    init(file: Syntax) {
        self.file = file
        declarations = FileDeclarations(file: file)
    }

    func names(from test: FunctionDeclSyntax) -> Set<String> {
        guard let subject = expressionsBuildingSubject(of: test) else { return identifiers(in: file) }
        // The type a test belongs to holds every other test.
        var followed = Self.enclosingTypeNames(of: test)
        var visited: Set<SyntaxIdentifier> = []
        var names: Set<String> = []
        var pending = [Syntax(test)] + subject
        while let node = pending.popLast() {
            guard visited.insert(node.id).inserted else { continue }
            let used = identifiers(in: node)
            names.formUnion(used)
            for name in used where followed.insert(name).inserted {
                pending += declarations.named[name] ?? []
            }
        }
        return names
    }

    // MARK: - Where the hosted view comes from

    /// A call that was followed into a function, and where it was made.
    private final class Frame {
        let call: FunctionCallExprSyntax
        let function: Syntax?
        let caller: Frame?

        init(call: FunctionCallExprSyntax, from origin: Origin) {
            self.call = call
            function = origin.function
            caller = origin.frame
        }
    }

    /// An expression, and the function whose locals and parameters it sees.
    private struct Origin {
        let expression: ExprSyntax
        let function: Syntax?
        /// The call that led into `function`. Nil in the function being judged.
        var frame: Frame?
        /// Whether it sets a part of the view, which says less about which view it is.
        var isPart = false
    }

    private struct Visit: Hashable {
        let expression: SyntaxIdentifier
        let call: SyntaxIdentifier?
        let isPart: Bool
    }

    /// The expressions that the hosted view is built from, or nil when one of them is in another file.
    private func expressionsBuildingSubject(of test: FunctionDeclSyntax) -> [Syntax]? {
        var pending = locals(in: Syntax(test)).hosted.map { Origin(expression: $0, function: Syntax(test)) }
        var visited: Set<Visit> = []
        var result: [Syntax] = []
        while let origin = pending.popLast() {
            let visit = Visit(expression: origin.expression.id, call: origin.frame?.call.id, isPart: origin.isPart)
            guard visited.insert(visit).inserted else { continue }
            result.append(Syntax(origin.expression))
            for source in ViewExpressionSource.sources(of: origin.expression) {
                let found: [Origin]?
                switch source {
                case .type:
                    continue

                case let .member(name, call):
                    found = memberOrigins(of: name, calledBy: call, from: origin, judging: test)

                case let .name(name, call):
                    found = origins(of: name, calledBy: call, from: origin, judging: test)
                }
                guard let found else {
                    if origin.isPart { continue }
                    return nil
                }
                pending += found.map { next in
                    var next = next
                    next.isPart = next.isPart || origin.isPart
                    return next
                }
            }
        }
        return result
    }

    /// What gives a bare name its value, or nil when the file doesn't show it.
    private func origins(
        of name: String,
        calledBy call: FunctionCallExprSyntax?,
        from origin: Origin,
        judging test: FunctionDeclSyntax
    ) -> [Origin]? {
        let local = origin.function.flatMap { locals(in: $0).values[name] }
        let own = (local ?? []).map {
            Origin(expression: $0.expression, function: origin.function, frame: origin.frame, isPart: $0.isPart)
        }
        // `let view = view.padding()` starts from the `view` outside.
        let namesItself = own.contains { value in
            ViewExpressionSource.sources(of: value.expression).contains {
                if case .name(name, _) = $0 { true } else { false }
            }
        }
        let isSet = own.contains { $0.isPart == false }
        if isSet, namesItself == false { return own }
        let outer: [Origin]? = if let function = origin.function, let parameter = Self.parameter(name, of: function) {
            arguments(for: parameter, of: function, frame: origin.frame)
        } else {
            memberOrigins(of: name, calledBy: call, from: origin, judging: test)
        }
        // A name that only a closure, a loop or a pattern binds has no value to follow.
        guard let outer else { return local == nil || namesItself ? nil : own }
        return own + outer
    }

    private func memberOrigins(
        of name: String,
        calledBy call: FunctionCallExprSyntax?,
        from origin: Origin,
        judging test: FunctionDeclSyntax
    ) -> [Origin]? {
        let assigned = assignments(to: name, seenFrom: origin.function, judging: Syntax(test))
        guard let declared = declarations.named[name] else { return assigned.isEmpty ? nil : assigned }
        let frame = call.map { Frame(call: $0, from: origin) }
        return declared.flatMap { origins(declaredBy: $0, frame: frame) } + assigned
    }

    /// What a function returns, or a property's value.
    private func origins(declaredBy node: Syntax, frame: Frame?) -> [Origin] {
        if let function = node.as(FunctionDeclSyntax.self) {
            return ViewExpressionSource.results(of: function.body?.statements)
                .map { Origin(expression: $0, function: node, frame: frame) }
        }
        guard let binding = node.as(PatternBindingSyntax.self) else { return [] }
        let initial = [binding.initializer?.value].compactMap(\.self).map { Origin(expression: $0, function: nil) }
        switch binding.accessorBlock?.accessors {
        case .getter(let statements):
            return initial + ViewExpressionSource.results(of: statements).map { Origin(expression: $0, function: node) }

        case .accessors(let list):
            return initial + list.flatMap { ViewExpressionSource.results(of: $0.body?.statements) }
                .map { Origin(expression: $0, function: node) }

        case nil:
            return initial
        }
    }

    /// What is assigned to a variable declared outside `function`. A test that sets it hosts what it set, and what
    /// another test set is nothing to it. A helper that hosts the variable hosts what any test set.
    private func assignments(to name: String, seenFrom function: Syntax?, judging test: Syntax) -> [Origin] {
        var relevant = declarations.assignments[name] ?? []
        if Self.isTest(test) {
            let own = relevant.filter { $0.function?.id == test.id || $0.function?.id == function?.id }
            let isSet = own.contains { $0.value.isPart == false }
            relevant = isSet ? own : own + relevant.filter { $0.function.map(Self.isTest) != true }
        }
        return relevant.map {
            Origin(expression: $0.value.expression, function: $0.function, isPart: $0.value.isPart)
        }
    }

    /// What is passed for a parameter: by the call that led here, or else by every call in the file. Nil when there is
    /// no call. A parameterized test's arguments are in its own `@Test`, which counts as part of the test.
    private func arguments(
        for parameter: FunctionParameterSyntax,
        of function: Syntax,
        frame: Frame?
    ) -> [Origin]? {
        if let frame {
            return Self.arguments(for: parameter, in: frame.call).map {
                Origin(expression: $0, function: frame.function, frame: frame.caller)
            }
        }
        guard let name = function.as(FunctionDeclSyntax.self)?.name.text else { return [] }
        if Self.isTest(function) { return [] }
        return declarations.calls[name]?.flatMap { call in
            Self.arguments(for: parameter, in: call.expression).map {
                Origin(expression: $0, function: call.function)
            }
        }
    }

    private static func arguments(
        for parameter: FunctionParameterSyntax,
        in call: FunctionCallExprSyntax
    ) -> [ExprSyntax] {
        let label = parameter.firstName.tokenKind == .wildcard ? nil : parameter.firstName.text
        let labeled = call.arguments.filter { $0.label?.text == label }.map(\.expression)
        if labeled.isEmpty == false {
            // `wrap({ SafeView() })`
            return labeled.flatMap { argument in
                argument.as(ClosureExprSyntax.self).map { ViewExpressionSource.results(of: $0.statements) }
                    ?? [argument]
            }
        }
        let trailing = [call.trailingClosure].compactMap(\.self) + call.additionalTrailingClosures.map(\.closure)
        let content = trailing.flatMap { ViewExpressionSource.results(of: $0.statements) }
        return content.isEmpty ? [parameter.defaultValue?.value].compactMap(\.self) : content
    }

    // MARK: - Reading a node

    private func locals(in function: Syntax) -> LocalValues {
        if let known = localsByNode[function.id] { return known }
        let values = LocalValues(in: function)
        localsByNode[function.id] = values
        return values
    }

    private func identifiers(in node: Syntax) -> Set<String> {
        if let known = identifiersByNode[node.id] { return known }
        let names: Set<String> = node.tokens(viewMode: .sourceAccurate).reduce(into: []) { names, token in
            if case .identifier(let text) = token.tokenKind { names.insert(text) }
        }
        identifiersByNode[node.id] = names
        return names
    }

    private static func parameter(_ name: String, of function: Syntax) -> FunctionParameterSyntax? {
        function.as(FunctionDeclSyntax.self)?.signature.parameterClause.parameters
            .first { ($0.secondName ?? $0.firstName).text == name }
    }

    private static func isTest(_ function: Syntax) -> Bool {
        guard let declaration = function.as(FunctionDeclSyntax.self) else { return false }
        let hasAttribute = declaration.attributes.contains { element in
            element.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "Test"
        }
        // XCTest doesn't run a `testRendering(of:)`.
        return hasAttribute || declaration.name.text.hasPrefix("test")
            && declaration.signature.parameterClause.parameters.isEmpty
    }

    private static func enclosingTypeNames(of node: some SyntaxProtocol) -> Set<String> {
        var names: Set<String> = []
        var ancestor = node.parent
        while let current = ancestor {
            if let named = current.asProtocol(NamedDeclSyntax.self) { names.insert(named.name.text) }
            if let extended = current.as(ExtensionDeclSyntax.self) {
                names.insert(extended.extendedType.trimmedDescription)
            }
            ancestor = current.parent
        }
        return names
    }
}
