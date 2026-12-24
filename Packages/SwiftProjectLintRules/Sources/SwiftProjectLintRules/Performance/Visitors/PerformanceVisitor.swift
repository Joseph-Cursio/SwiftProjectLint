import Foundation
import SwiftProjectLintModels
import SwiftProjectLintVisitors
import SwiftSyntax

// Helpers are now in: PerformanceDetectionHelpers.swift, PerformanceStateVariableTracking.swift, SwiftUIViewUtils.swift

// MARK: - Performance Visitor

/// A SwiftSyntax visitor that detects performance anti-patterns in SwiftUI code.
///
/// - Expensive operations in view body
/// - ForEach without proper ID
/// - Large view bodies
/// - Unnecessary view updates
class PerformanceVisitor: BasePatternVisitor {
    private var currentViewName: String = ""
    var currentFilePath: String = ""

    /// A `body` that is being walked, and the statements counted in it so far.
    private struct OpenBody {
        let declaration: SyntaxIdentifier
        /// The view's name, for the message.
        let typeName: String
        var statementCount = 0

        init(_ declaration: Syntax) {
            self.declaration = declaration.id
            typeName = InspectionChainEvaluator.enclosingTypeNames(of: declaration).first ?? ""
        }
    }

    /// The body being walked. It stays open until its own declaration ends: a `let` or a function
    /// inside a body ends neither the body nor its count.
    private var openBody: OpenBody?
    private var isInViewBody: Bool { openBody != nil }

    /// What is set aside while a type that a body declares is walked: the type's members aren't in that body.
    private struct SetAside {
        let type: SyntaxIdentifier
        let body: OpenBody
        let isInViewStruct: Bool
        let viewName: String
    }

    private var setAside: [SetAside] = []

    /// Statement count above which a `body` is reported as large.
    ///
    /// 25 rather than 20: the number is a judgement about where a body stops being
    /// readable and starts costing type-checker time, and 20 fired on bodies that are
    /// ordinary SwiftUI composition.
    private static let largeViewBodyStatementThreshold = 25
    private var isInViewStruct: Bool = false

    // For tracking unnecessary view updates
    var stateVariables: [String: PerformanceStateVariableInfo] = [:]

    required init(pattern: SyntaxPattern, viewMode: SyntaxTreeViewMode = .sourceAccurate) {
        super.init(pattern: pattern, viewMode: viewMode)
    }

    /// Sets the current file path for issue reporting.
    override func setFilePath(_ filePath: String) {
        self.currentFilePath = filePath
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType(Syntax(node))
        // Check if this is a SwiftUI view
        if isSwiftUIView(node) {
            currentViewName = node.name.text
            isInViewStruct = true
            stateVariables.removeAll() // Reset for new view
        }
        return .visitChildren
    }

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        // Track state variable declarations
        trackStateVariableDeclaration(node)

        for binding in node.bindings {
            if let pattern = binding.pattern.as(IdentifierPatternSyntax.self) {
                let propertyName = pattern.identifier.text

                if propertyName == "body", canOpenBody(node) {
                    openBody = OpenBody(Syntax(node))
                } else if isInViewStruct, !isInViewBody {
                    // Check helper computed property size
                    checkHelperSize(node: Syntax(node), name: propertyName)
                }
            }
        }
        return .visitChildren
    }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        if node.name.text == "body", canOpenBody(node) {
            openBody = OpenBody(Syntax(node))
        } else if isInViewStruct, !isInViewBody {
            // Check helper method size
            checkHelperSize(node: Syntax(node), name: node.name.text)
        }
        return .visitChildren
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        // Check for expensive operations in view body
        if isInViewBody {
            if let calledExpr = node.calledExpression.as(DeclReferenceExprSyntax.self) {
                let functionName = calledExpr.baseName.text
                let expensiveOperations = ["sorted", "filter", "map", "reduce", "flatMap", "compactMap"]

                if expensiveOperations.contains(functionName) {
                    addIssue(
                        severity: .warning,
                        message: "Expensive operation '\(functionName)' in view body may cause performance issues",
                        filePath: currentFilePath,
                        lineNumber: getLineNumber(for: Syntax(node)),
                        suggestion: "Move expensive operations outside of view body or use lazy evaluation",
                        ruleName: .expensiveOperationInViewBody
                    )
                }
            }
        }

        // Check for ForEach without ID or with .self as ID
        if let calledExpr = node.calledExpression.as(DeclReferenceExprSyntax.self),
           calledExpr.baseName.text == SwiftUIViewType.forEach.rawValue {
            // First check for \.self usage in id parameter
            detectForEachSelfID(node)

            var hasExplicitID = false

            for argument in node.arguments where argument.label?.text == "id" {
                hasExplicitID = true
                break
            }

            if !hasExplicitID {
                // Suppress when the element type is known to be Identifiable — from a type
                // annotation this file can see, or, for `ForEach(model.items)`, from the
                // project-wide catalog of array properties of an Identifiable type. The catalog
                // is asked even when an element type was inferred: for `PreviewData.insights`
                // the inference guesses `PreviewData`, a base that is not the element type.
                let isIdentifiable = inferForEachElementType(node).map(knownIdentifiableTypes.contains) == true
                    || forEachCollectionPropertyName(node).map(knownIdentifiableCollectionProperties.contains) == true

                if !isIdentifiable {
                    addIssue(
                        severity: .warning,
                        message: "ForEach missing explicit id parameter can cause performance issues",
                        filePath: currentFilePath,
                        lineNumber: getLineNumber(for: Syntax(node)),
                        suggestion: "Add an explicit id: parameter to ForEach for better diffing performance",
                        ruleName: .forEachWithoutID
                    )
                }
            }
        }

        return .visitChildren
    }

    override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
        if isInViewBody {
            // Track state variable usage in view body
            trackStateVariableUsage(node)
        }
        return .visitChildren
    }

    /// Counts the statements in the view body. Every closure, `case` and `{ … }` block has one such list,
    /// so counting the block as well would count its statements twice.
    override func visit(_ node: CodeBlockItemListSyntax) -> SyntaxVisitorContinueKind {
        openBody?.statementCount += node.count
        return .visitChildren
    }

    override func visit(_ node: AssignmentExprSyntax) -> SyntaxVisitorContinueKind {
        // Track state variable assignments
        trackStateVariableAssignment(node)
        return .visitChildren
    }

    override func visitPost(_ node: VariableDeclSyntax) {
        closeBody(Syntax(node))
    }

    override func visitPost(_ node: FunctionDeclSyntax) {
        closeBody(Syntax(node))
    }

    /// Whether a declaration called `body` can be a view's: it belongs to a type, not to the code of a function
    /// or a property, and no body is open. A type's members never meet an open one, but a protocol's can.
    private func canOpenBody(_ node: some DeclSyntaxProtocol) -> Bool {
        openBody == nil && node.parent?.is(MemberBlockItemSyntax.self) == true
    }

    /// Reports the body that `declaration` opened, if it is large. Any other declaration closes nothing.
    private func closeBody(_ declaration: Syntax) {
        guard let body = openBody, body.declaration == declaration.id else { return }
        openBody = nil
        guard body.statementCount > Self.largeViewBodyStatementThreshold else { return }
        addIssue(
            severity: .warning,
            message: "Large view body in '\(body.typeName)' with \(body.statementCount) statements",
            filePath: currentFilePath,
            lineNumber: getLineNumber(for: declaration),
            suggestion: "Consider breaking down this view into smaller subviews",
            ruleName: .largeViewBody
        )
    }

    override func visit(_ _: AccessorBlockSyntax) -> SyntaxVisitorContinueKind {
        .visitChildren
    }

    override func visitPost(_ node: StructDeclSyntax) {
        // After visiting the entire struct, check for unnecessary updates
        checkForUnnecessaryUpdates()

        if isSwiftUIView(node) {
            isInViewStruct = false
        }
        leaveType(Syntax(node))
    }

    // MARK: - Types declared in a body

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType(Syntax(node))
        return .visitChildren
    }

    override func visitPost(_ node: ClassDeclSyntax) {
        leaveType(Syntax(node))
    }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType(Syntax(node))
        return .visitChildren
    }

    override func visitPost(_ node: EnumDeclSyntax) {
        leaveType(Syntax(node))
    }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType(Syntax(node))
        return .visitChildren
    }

    override func visitPost(_ node: ActorDeclSyntax) {
        leaveType(Syntax(node))
    }

    private func enterType(_ type: Syntax) {
        guard let body = openBody else { return }
        setAside.append(SetAside(
            type: type.id, body: body, isInViewStruct: isInViewStruct, viewName: currentViewName
        ))
        openBody = nil
        isInViewStruct = false
    }

    private func leaveType(_ type: Syntax) {
        guard let outer = setAside.last, outer.type == type.id else { return }
        setAside.removeLast()
        openBody = outer.body
        isInViewStruct = outer.isInViewStruct
        currentViewName = outer.viewName
    }

    /// Reports a warning when a helper computed property or method in a View struct
    /// exceeds 50 lines. Helpers this large should be extracted into child views.
    private func checkHelperSize(node: Syntax, name: String) {
        let helperText = node.description
        let lineCount = helperText.sourceLines.count
        if lineCount > 50 {
            addIssue(
                severity: .warning,
                message: "Helper '\(name)' in '\(currentViewName)' has \(lineCount) lines",
                filePath: currentFilePath,
                lineNumber: getLineNumber(for: node),
                suggestion: "Consider extracting this helper into a dedicated child view",
                ruleName: .largeViewHelper
            )
        }
    }
}
