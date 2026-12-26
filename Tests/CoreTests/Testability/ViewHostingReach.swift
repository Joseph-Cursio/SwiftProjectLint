import SwiftParser
import SwiftProjectLintModels
@testable import SwiftProjectLintRules
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

enum ViewHostingReach {
    /// A helper that wraps the view it is given.
    static let themed = "func themed(_ v: some View) -> some View { v.padding() }"

    /// The lines that the rule reports. `TrappingView` reads `@Environment(SomeType.self)`; `SafeView` doesn't.
    static func lines(_ source: String) -> [Int] {
        let visitor = ViewHostingBeforeInspectionVisitor(patternCategory: .testability)
        visitor.knownObservableEnvironmentViews = ["TrappingView"]
        let syntax = Parser.parse(source: source)
        visitor.setSourceLocationConverter(SourceLocationConverter(fileName: "ViewTests.swift", tree: syntax))
        visitor.setFilePath("ViewTests.swift")
        visitor.walk(syntax)
        return visitor.detectedIssues.map(\.lineNumber)
    }
}
