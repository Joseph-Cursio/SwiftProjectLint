import SwiftProjectLintVisitors
import SwiftSyntax

/// Detects sorting, filtering and the like in a SwiftUI view's `body`, which goes through the whole
/// collection again on each redraw.
///
/// Reported are the operations in `SequenceOperation`, as a method (`items.sorted()`) or a
/// function (`sorted(items)`). A chain is one piece of work with one fix, so
/// `items.filter { … }.sorted()` is reported once, for its last operation.
///
/// Left out is what doesn't do that work on a redraw:
/// - a closure that runs later, such as a `Button`'s action or `onAppear`'s
/// - a lazy chain, `items.lazy.filter { … }`
/// - a collection of a size fixed in the source, `Theme.allCases` or `["a", "b"]`; see `FixedSize`
/// - `map` and `flatMap` on what may be an optional; see `SequenceOperation.isOnCollection`
///
/// A `ViewModifier`'s `body(content:)` is for `CustomModifierPerformanceVisitor`.
final class ExpensiveOperationInViewBodyVisitor: BasePatternVisitor {

    required init(pattern: SyntaxPattern, viewMode: SyntaxTreeViewMode = .sourceAccurate) {
        super.init(pattern: pattern, viewMode: viewMode)
    }

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        for binding in node.bindings where isViewBody(binding, of: node) {
            guard let accessors = binding.accessorBlock else { continue }
            let finder = OperationFinder()
            finder.walk(accessors)
            for (operation, call) in finder.findings {
                addIssue(node: Syntax(call), variables: ["operation": operation])
            }
        }
        return .visitChildren
    }

    /// SwiftUI's protocols with a `body` that builds views.
    private static let viewProtocols: Set<String> = [
        "View", "App", "Scene", "ToolbarContent", "CustomizableToolbarContent", "Commands",
    ]

    /// A `body` typed `some View` and the like, or a member of a type or an extension that says it
    /// is a view.
    private func isViewBody(_ binding: PatternBindingSyntax, of declaration: VariableDeclSyntax) -> Bool {
        guard binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text == "body",
              let member = declaration.parent?.as(MemberBlockItemSyntax.self) else { return false }
        if let opaque = binding.typeAnnotation?.type.as(SomeOrAnyTypeSyntax.self), isViewProtocol(opaque.constraint) {
            return true
        }
        let type = member.parent?.parent?.parent?.asProtocol((any DeclGroupSyntax).self)
        return type?.inheritanceClause?.inheritedTypes.contains { isViewProtocol($0.type) } == true
    }

    private func isViewProtocol(_ type: TypeSyntax) -> Bool {
        let name = type.trimmedDescription
        return Self.viewProtocols.contains(name.hasPrefix("SwiftUI.") ? String(name.dropFirst("SwiftUI.".count)) : name)
    }

    /// Collects the operations that run when the syntax walked does.
    private final class OperationFinder: SyntaxVisitor {
        private(set) var findings: [(operation: String, call: FunctionCallExprSyntax)] = []

        /// Operations earlier in a chain that is reported already.
        private var covered: Set<SyntaxIdentifier> = []

        init() {
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
            runsLater(node) ? .skipChildren : .visitChildren
        }

        override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
            let callee = node.calledExpression.as(MemberAccessExprSyntax.self)
            if callee?.declName.baseName.text == "onReceive" {
                // Its argument is a publisher, whose `filter` and `map` run as values arrive.
                walk(node.calledExpression)
                return .skipChildren
            }
            if covered.contains(node.id) == false, let operation = SequenceOperation(node), operation.isExpensive {
                findings.append((operation: operation.name, call: node))
                covered.formUnion(operation.earlierCalls.map(\.id))
            }
            return .visitChildren
        }

        override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
            node.body.map { assigns($0.statements) } == true ? .skipChildren : .visitChildren
        }

        /// Modifiers whose closure is an action, though their name doesn't start with `on`.
        private static let actionModifiers: Set<String> = [
            "accessibilityAction", "accessibilityAdjustableAction", "accessibilityScrollAction",
            "dropDestination", "fileImporter", "fileExporter", "fileMover", "updating",
        ]

        private func runsLater(_ closure: ClosureExprSyntax) -> Bool {
            if BuiltViews.isAction(closure) { return true }
            // `Row(onDelete: { … })`, `Row { … } onDelete: { … }`, `Binding(get: { … }, set: { … })`
            let label = closure.parent?.as(LabeledExprSyntax.self)?.label?.text
                ?? closure.parent?.as(MultipleTrailingClosureElementSyntax.self)?.label.text
            if let label, label == "set" || label == "action" || BuiltViews.isActionModifier(label) {
                return true
            }
            let call = InspectionRelay.enclosingCall(of: closure)
            if let modifier = call?.calledExpression.as(MemberAccessExprSyntax.self)?.declName.baseName.text,
               Self.actionModifiers.contains(modifier) {
                return true
            }
            if label == nil, call?.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text == "Task" {
                return true
            }
            // Code that sets something, and isn't what an operation does with each element, is an
            // action whatever it's given to: `PrimaryButton("Clear") { items = [] }`.
            return call.flatMap { SequenceOperation($0) } == nil && assigns(closure.statements)
        }

        /// Whether one of `statements`, or of an `if` or the like among them, assigns to something.
        private func assigns(_ statements: CodeBlockItemListSyntax) -> Bool {
            let finder = AssignmentFinder(viewMode: .sourceAccurate)
            finder.walk(statements)
            return finder.found
        }
    }
}
