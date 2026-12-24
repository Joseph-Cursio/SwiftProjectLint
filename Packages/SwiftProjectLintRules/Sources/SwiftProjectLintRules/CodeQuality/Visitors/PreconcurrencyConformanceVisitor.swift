import SwiftProjectLintModels
import SwiftProjectLintVisitors
import SwiftSyntax

/// A SwiftSyntax visitor that flags `@preconcurrency` on conformances of locally
/// defined types.
///
/// `@preconcurrency` on a conformance goes in the inheritance clause, before the protocol:
///
/// ```swift
/// final class ViewModel: @preconcurrency Store { … }
/// extension ViewModel: @preconcurrency Store { … }
/// ```
///
/// There it silences isolation errors at compile time. In the Swift 6 language mode a call from the
/// wrong actor traps at run time instead; in Swift 5 mode it just runs. On a type of the project's
/// own, those errors indicate a real design problem. The fix is to isolate the conformance or the
/// members properly, not to suppress the errors at the conformance site.
///
/// `@preconcurrency import SomeModule` softens concurrency errors from a third-party library that
/// predates Swift Concurrency. It is not flagged here.
///
/// **Detection:** A type's own declaration is always the project's. The type that an extension
/// extends is checked against `knownLocalTypeNames`, the pre-scanned set of all
/// class/struct/enum/actor declarations in the project.
/// False positives can occur if a local type name coincidentally matches a
/// third-party type name — treat those as false-positive suppression candidates.
final class PreconcurrencyConformanceVisitor: BasePatternVisitor {

    required init(pattern: SyntaxPattern, viewMode: SyntaxTreeViewMode = .sourceAccurate) {
        super.init(pattern: pattern, viewMode: viewMode)
    }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        report(node.inheritanceClause, of: node.name.text)
        return .visitChildren
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        report(node.inheritanceClause, of: node.name.text)
        return .visitChildren
    }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        report(node.inheritanceClause, of: node.name.text)
        return .visitChildren
    }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        report(node.inheritanceClause, of: node.name.text, isActor: true)
        return .visitChildren
    }

    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        // Only flag when the extended type is known to be defined in this project. Of `Outer.Inner`
        // both must be, as `Inner` alone may be the name of something else.
        let names = typeNames(in: node.extendedType)
        if names.isEmpty == false, names.allSatisfy(knownLocalTypeNames.contains) {
            let isActor = names.last.map(knownActorTypes.contains) ?? false
            report(node.inheritanceClause, of: names.joined(separator: "."), isActor: isActor)
        }
        return .visitChildren
    }

    // MARK: - Private

    /// Reports each conformance in the clause that has the attribute.
    private func report(_ clause: InheritanceClauseSyntax?, of typeName: String, isActor: Bool = false) {
        for inherited in clause?.inheritedTypes ?? [] {
            guard let attributed = inherited.type.as(AttributedTypeSyntax.self),
                  has("preconcurrency", in: attributed.attributes) else { continue }
            let protocolName = attributed.baseType.trimmedDescription
            // Here the attribute silences nothing, and the compiler says that it has no effect.
            guard protocolName != "Sendable", has("MainActor", in: attributed.attributes) == false else { continue }
            // An actor's conformance can't be isolated to a global actor.
            let fix = isActor
                ? "Make the members nonisolated, or the protocol's requirements async"
                : "Isolate the conformance to the type's global actor (such as ': @MainActor \(protocolName)') "
                    + "or make the members nonisolated"
            addIssue(
                severity: .warning,
                message: "@preconcurrency on conformance of '\(typeName)' to '\(protocolName)' suppresses "
                    + "isolation errors that belong to your code",
                filePath: getFilePath(for: Syntax(inherited)),
                lineNumber: getLineNumber(for: Syntax(inherited)),
                suggestion: fix + ", instead of using @preconcurrency.",
                ruleName: .preconcurrencyConformance
            )
        }
    }

    private func has(_ name: String, in attributes: AttributeListSyntax) -> Bool {
        attributes.contains { element in
            element.as(AttributeSyntax.self)?.attributeName.trimmedDescription == name
        }
    }

    /// The names in a type without their generic arguments: `Outer<Int>.Inner` → `["Outer", "Inner"]`.
    private func typeNames(in type: TypeSyntax) -> [String] {
        if let member = type.as(MemberTypeSyntax.self) {
            return typeNames(in: member.baseType) + [member.name.text]
        }
        return type.as(IdentifierTypeSyntax.self).map { [$0.name.text] } ?? []
    }
}
