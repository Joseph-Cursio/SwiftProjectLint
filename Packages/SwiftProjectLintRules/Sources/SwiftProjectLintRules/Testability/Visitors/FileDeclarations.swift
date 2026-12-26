import SwiftSyntax

/// What a variable, or a part of it, is set to.
struct AssignedValue {
    let expression: ExprSyntax
    /// `view.style = value` leaves the view what it was.
    let isPart: Bool
}

/// `name = value`, `self.name = value`, `Self.name = value` or `name.content = value`.
struct VariableAssignment {
    let name: String
    /// Whether it is written after `self`, `Self` or a type.
    let isMember: Bool
    /// More than one for an unfolded `isLive ? live : preview`.
    let values: [AssignedValue]

    /// More than one for `(sut, model) = makeSubject()`.
    static func all(in sequence: SequenceExprSyntax) -> [Self] {
        let elements = Array(sequence.elements)
        guard elements.count >= 3, elements[1].is(AssignmentExprSyntax.self) else { return [] }
        let targets = elements[0].as(TupleExprSyntax.self)?.elements.map(\.expression) ?? [elements[0]]
        return targets.compactMap { Self(target: $0, assigned: elements[2...]) }
    }

    /// `prepare(&view)` sets it to something that isn't read here.
    init?(_ argument: InOutExprSyntax) {
        self.init(target: argument.expression, assigned: [ExprSyntax(argument)])
    }

    private init?(target: ExprSyntax, assigned: ArraySlice<ExprSyntax>) {
        var current = target
        var isPart = false
        while let member = current.as(MemberAccessExprSyntax.self), let base = member.base {
            if Self.isSelfOrType(base) {
                name = member.declName.baseName.text
                isMember = true
                values = assigned.map { AssignedValue(expression: $0, isPart: isPart) }
                return
            }
            isPart = true
            current = base.as(OptionalChainingExprSyntax.self)?.expression
                ?? base.as(ForceUnwrapExprSyntax.self)?.expression ?? base
        }
        guard let reference = current.as(DeclReferenceExprSyntax.self) else { return nil }
        name = reference.baseName.text
        isMember = false
        values = assigned.map { AssignedValue(expression: $0, isPart: isPart) }
    }

    private static func isSelfOrType(_ expression: ExprSyntax) -> Bool {
        guard let token = expression.as(DeclReferenceExprSyntax.self)?.baseName else { return false }
        return token.tokenKind == .keyword(.self) || token.text.first?.isUppercase == true
    }
}

/// A function's locals, with what each is set to, and the views that the function hosts.
final class LocalValues: SyntaxVisitor {
    /// Empty for a name that a closure's parameter or a pattern binds.
    private(set) var values: [String: [AssignedValue]] = [:]
    private(set) var hosted: [ExprSyntax] = []
    private let function: Syntax

    init(in function: Syntax) {
        self.function = function
        super.init(viewMode: .sourceAccurate)
        walk(function)
    }

    override func visit(_ node: IdentifierPatternSyntax) -> SyntaxVisitorContinueKind {
        var parent = node.parent
        while let current = parent, current.is(TuplePatternElementSyntax.self)
            || current.is(TuplePatternElementListSyntax.self) || current.is(TuplePatternSyntax.self) {
            parent = current.parent
        }
        // An accessor's own property isn't one of its locals.
        guard parent?.id != function.id else { return .visitChildren }
        // `guard let sut` has the value of the `sut` outside.
        if let condition = parent?.as(OptionalBindingConditionSyntax.self), condition.initializer == nil {
            return .visitChildren
        }
        let initializer = parent?.as(PatternBindingSyntax.self)?.initializer
            ?? parent?.as(OptionalBindingConditionSyntax.self)?.initializer
        // A loop's variable is one of the elements.
        let value = initializer?.value ?? parent?.as(ForStmtSyntax.self)?.sequence
        values[node.identifier.text, default: []] += [value].compactMap(\.self).map {
            AssignedValue(expression: $0, isPart: false)
        }
        return .visitChildren
    }

    override func visit(_ node: ClosureShorthandParameterSyntax) -> SyntaxVisitorContinueKind {
        values[node.name.text, default: []] += []
        return .visitChildren
    }

    override func visit(_ node: ClosureParameterSyntax) -> SyntaxVisitorContinueKind {
        values[(node.secondName ?? node.firstName).text, default: []] += []
        return .visitChildren
    }

    override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        for parameter in node.signature.parameterClause.parameters {
            values[(parameter.secondName ?? parameter.firstName).text, default: []] += []
        }
        return .visitChildren
    }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        guard node.id != function.id else { return .visitChildren }
        values[node.name.text, default: []] += ViewExpressionSource.results(of: node.body?.statements).map {
            AssignedValue(expression: $0, isPart: false)
        }
        for parameter in node.signature.parameterClause.parameters {
            values[(parameter.secondName ?? parameter.firstName).text, default: []] += []
        }
        return .visitChildren
    }

    override func visitPost(_ node: SequenceExprSyntax) {
        for assignment in VariableAssignment.all(in: node) where assignment.isMember == false {
            values[assignment.name]? += assignment.values
        }
    }

    override func visitPost(_ node: InOutExprSyntax) {
        if let assignment = VariableAssignment(node), assignment.isMember == false {
            values[assignment.name]? += assignment.values
        }
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        if let member = node.calledExpression.as(MemberAccessExprSyntax.self), member.declName.baseName.text == "host",
           member.base?.as(DeclReferenceExprSyntax.self)?.baseName.text == "ViewHosting" {
            // The rest are its size and the like.
            if let view = node.arguments.first {
                hosted.append(view.expression)
            } else {
                hosted += ViewExpressionSource.results(of: node.trailingClosure?.statements)
            }
        }
        return .visitChildren
    }
}

/// What a file declares outside functions, what it assigns to variables declared there, and the calls it makes.
final class FileDeclarations: SyntaxVisitor {
    struct Assignment {
        let value: AssignedValue
        let function: Syntax?
    }

    struct Call {
        let expression: FunctionCallExprSyntax
        let function: Syntax?
    }

    /// By name: functions, properties and types.
    private(set) var named: [String: [Syntax]] = [:]
    /// By variable, such as `sut` in `setUp()`.
    private(set) var assignments: [String: [Assignment]] = [:]
    /// By the function's name.
    private(set) var calls: [String: [Call]] = [:]
    /// Names used without a call.
    private(set) var namesPassedOn: Set<String> = []
    /// The outermost function, initializer or computed property around the current node, and its locals.
    private var function: (node: Syntax, locals: Set<String>)?

    init(file: Syntax) {
        super.init(viewMode: .sourceAccurate)
        walk(file)
    }

    private func record(_ name: String, _ node: some SyntaxProtocol) -> SyntaxVisitorContinueKind {
        if function == nil {
            named[name, default: []].append(Syntax(node))
        }
        return .visitChildren
    }

    private func enter(_ node: some SyntaxProtocol) {
        guard function == nil else { return }
        function = (Syntax(node), Set(LocalValues(in: Syntax(node)).values.keys))
    }

    private func leave(_ node: some SyntaxProtocol) {
        if function?.node.id == node.id { function = nil }
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind { record(node.name.text, node) }
    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind { record(node.name.text, node) }
    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind { record(node.name.text, node) }
    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind { record(node.name.text, node) }
    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind { record(node.name.text, node) }
    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.extendedType.trimmedDescription, node)
    }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        _ = record(node.name.text, node)
        enter(node)
        return .visitChildren
    }

    override func visitPost(_ node: FunctionDeclSyntax) { leave(node) }

    override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(node)
        return .visitChildren
    }

    override func visitPost(_ node: InitializerDeclSyntax) { leave(node) }

    override func visit(_ node: PatternBindingSyntax) -> SyntaxVisitorContinueKind {
        if let name = node.pattern.as(IdentifierPatternSyntax.self)?.identifier.text {
            _ = record(name, node)
        }
        if node.accessorBlock != nil { enter(node) }
        return .visitChildren
    }

    override func visitPost(_ node: PatternBindingSyntax) { leave(node) }

    override func visit(_ node: SequenceExprSyntax) -> SyntaxVisitorContinueKind {
        VariableAssignment.all(in: node).forEach(record)
        return .visitChildren
    }

    override func visit(_ node: InOutExprSyntax) -> SyntaxVisitorContinueKind {
        if let assignment = VariableAssignment(node) { record(assignment) }
        return .visitChildren
    }

    private func record(_ assignment: VariableAssignment) {
        guard assignment.isMember || function?.locals.contains(assignment.name) != true else { return }
        assignments[assignment.name, default: []] += assignment.values.map {
            Assignment(value: $0, function: function?.node)
        }
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        let access = node.parent?.as(MemberAccessExprSyntax.self).flatMap { $0.declName.id == node.id ? $0 : nil }
        let expression = access.map { ExprSyntax($0) } ?? ExprSyntax(node)
        if expression.parent?.as(FunctionCallExprSyntax.self)?.calledExpression.id != expression.id {
            namesPassedOn.insert(node.baseName.text)
        }
        return .visitChildren
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        let callee = node.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName
            ?? node.calledExpression.as(MemberAccessExprSyntax.self)?.declName.baseName
        if let name = callee?.text {
            calls[name, default: []].append(Call(expression: node, function: function?.node))
        }
        return .visitChildren
    }
}
