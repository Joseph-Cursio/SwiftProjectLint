import SwiftSyntax

/// The names that a test function reaches within its file: the ones it uses, those used by the helpers, properties and
/// types of the file that it uses, at any depth, and those of the expressions that build the view it hosts.
///
/// It tells which view a test hosts, when a helper builds the view, without taking every other test's view for it.
/// Following is by name, so it can reach too much. Whenever the file doesn't show where the hosted view comes from, or
/// shows it in a form that isn't read here, every name in the file counts.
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

    /// More steps than this, and the file is taken not to show where the view comes from. Helpers that call each other
    /// many times over can lead anywhere.
    private static let maximumSteps = 2_000

    /// A call that was followed into a function, and where it was made.
    private final class Frame {
        let call: FunctionCallExprSyntax
        let function: Syntax?
        let caller: Frame?
        /// This call, and those that led to it.
        let path: [SyntaxIdentifier]

        /// Nil for a call that is already being followed: a function that calls itself.
        init?(call: FunctionCallExprSyntax, from origin: Origin) {
            let outer = origin.frame?.path ?? []
            guard outer.contains(call.id) == false else { return nil }
            self.call = call
            function = origin.function
            caller = origin.frame
            path = outer + [call.id]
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

        /// Whether it tells what `name` is: `nil` and `AnyView(name.padding())` don't.
        func tells(_ name: String) -> Bool {
            guard isPart == false, expression.is(NilLiteralExprSyntax.self) == false else { return false }
            return ViewExpressionSource.sources(of: expression).allSatisfy { source in
                switch source {
                case .type, .unknown: true
                case .name(let other, _), .member(let other, _): other != name
                }
            }
        }
    }

    private struct Visit: Hashable {
        let expression: SyntaxIdentifier
        let path: [SyntaxIdentifier]
        let isPart: Bool
    }

    /// The expressions that the hosted view is built from, or nil when the file doesn't show it.
    private func expressionsBuildingSubject(of test: FunctionDeclSyntax) -> [Syntax]? {
        var pending = locals(in: Syntax(test)).hosted.map { Origin(expression: $0, function: Syntax(test)) }
        var visited: Set<Visit> = []
        var result: [Syntax] = []
        while let origin = pending.popLast() {
            let visit = Visit(
                expression: origin.expression.id, path: origin.frame?.path ?? [], isPart: origin.isPart
            )
            guard visited.insert(visit).inserted else { continue }
            guard visited.count <= Self.maximumSteps else { return nil }
            result.append(Syntax(origin.expression))
            for source in ViewExpressionSource.sources(of: origin.expression) {
                let found: [Origin]?
                switch source {
                case .type:
                    continue

                case .unknown:
                    found = nil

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
        let own = (origin.function.flatMap { locals(in: $0).values[name] } ?? []).map {
            Origin(expression: $0.expression, function: origin.function, frame: origin.frame, isPart: $0.isPart)
        }
        if own.contains(where: { $0.tells(name) }) { return own }
        // `let view = view.padding()` starts from the `view` outside.
        let outer: [Origin]? = if let function = origin.function, let parameter = Self.parameter(name, of: function) {
            arguments(for: parameter, of: function, frame: origin.frame)
        } else {
            memberOrigins(of: name, calledBy: call, from: origin, judging: test)
        }
        return outer.map { own + $0 }
    }

    private func memberOrigins(
        of name: String,
        calledBy call: FunctionCallExprSyntax?,
        from origin: Origin,
        judging test: FunctionDeclSyntax
    ) -> [Origin]? {
        let assigned = assignments(to: name, seenFrom: origin.function, judging: Syntax(test))
        let frame = call.flatMap { Frame(call: $0, from: origin) }
        if call != nil, frame == nil { return [] }
        let declared = (declarations.named[name] ?? []).compactMap { origins(declaredBy: $0, frame: frame) }
        // `var sut: AnyView!` alone tells nothing.
        guard declared.isEmpty == false || assigned.contains(where: { $0.tells(name) }) else { return nil }
        return declared.flatMap(\.self) + assigned
    }

    /// What a function returns, or a property's value. Empty when its type alone tells which view it is, and nil when
    /// nothing does.
    private func origins(declaredBy node: Syntax, frame: Frame?) -> [Origin]? {
        let type: TypeSyntax?
        var results: [ExprSyntax] = []
        var initial: [Origin] = []
        if let function = node.as(FunctionDeclSyntax.self) {
            type = function.signature.returnClause?.type
            results = ViewExpressionSource.results(of: function.body?.statements)
        } else if let binding = node.as(PatternBindingSyntax.self) {
            type = binding.typeAnnotation?.type
            if let value = binding.initializer?.value, value.is(NilLiteralExprSyntax.self) == false {
                initial = [Origin(expression: value, function: node)]
            }
            results = Self.results(of: binding.accessorBlock)
        } else {
            return []
        }
        if ViewExpressionSource.isConcreteView(type) { return [] }
        let all = initial + results.map { Origin(expression: $0, function: node, frame: frame) }
        return all.isEmpty ? nil : all
    }

    private static func results(of accessors: AccessorBlockSyntax?) -> [ExprSyntax] {
        switch accessors?.accessors {
        case .getter(let statements): ViewExpressionSource.results(of: statements)
        case .accessors(let list): list.flatMap { ViewExpressionSource.results(of: $0.body?.statements) }
        case nil: []
        }
    }

    /// What is assigned to a variable declared outside `function`. A test that sets it hosts what it set, and what
    /// another test set is nothing to it. A helper that hosts the variable hosts what any test set.
    private func assignments(to name: String, seenFrom function: Syntax?, judging test: Syntax) -> [Origin] {
        let all = (declarations.assignments[name] ?? []).map {
            Origin(expression: $0.value.expression, function: $0.function, isPart: $0.value.isPart)
        }
        guard Self.isTest(test) else { return all }
        let own = all.filter { $0.function?.id == test.id || $0.function?.id == function?.id }
        if own.contains(where: { $0.tells(name) }) { return own }
        return own + all.filter { $0.function.map(Self.isTest) != true && $0.function?.id != function?.id }
    }

    /// What is passed for a parameter: by the call that led here, or else by every call in the file, or by `@Test`. Nil
    /// when there is none.
    private func arguments(
        for parameter: FunctionParameterSyntax,
        of function: Syntax,
        frame: Frame?
    ) -> [Origin]? {
        if let frame {
            let passed = Self.arguments(for: parameter, in: frame.call).map {
                Origin(expression: $0, function: frame.function, frame: frame.caller)
            }
            return passed.isEmpty ? nil : passed
        }
        guard let declaration = function.as(FunctionDeclSyntax.self) else { return nil }
        // `views.forEach(check)` passes something too.
        if declarations.namesPassedOn.contains(declaration.name.text) { return nil }
        let passed = if let values = Self.testArguments(of: declaration) {
            values.map { Origin(expression: $0, function: nil) }
        } else {
            (declarations.calls[declaration.name.text] ?? []).flatMap { call in
                Self.arguments(for: parameter, in: call.expression).map {
                    Origin(expression: $0, function: call.function)
                }
            }
        }
        return passed.isEmpty ? nil : passed
    }

    /// `views` for `@Test("name", arguments: views)`, or nil without a `@Test`.
    private static func testArguments(of function: FunctionDeclSyntax) -> [ExprSyntax]? {
        let attribute = function.attributes.lazy.compactMap { $0.as(AttributeSyntax.self) }
            .first { $0.attributeName.trimmedDescription == "Test" }
        guard let attribute else { return nil }
        guard case .argumentList(let list) = attribute.arguments else { return [] }
        return list.drop { $0.label?.text != "arguments" }.map(\.expression)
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
