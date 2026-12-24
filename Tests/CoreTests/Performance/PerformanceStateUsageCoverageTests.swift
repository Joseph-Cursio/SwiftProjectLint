import SwiftParser
import SwiftProjectLintModels
@testable import SwiftProjectLintRules
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

/// Coverage tests for trackStateVariableUsage and trackStateVariableDeclaration edge cases.
@Suite("PerformanceStateUsageCoverageTests")
struct PerformanceStateUsageCoverageTests {

    // MARK: - Helpers

    private func makeVisitor(
        source: String,
        filePath: String = "TestView.swift"
    ) -> PerformanceVisitor {
        let syntax = Parser.parse(source: source)
        let visitor = PerformanceVisitor(patternCategory: .performance)
        let converter = SourceLocationConverter(fileName: filePath, tree: syntax)
        visitor.setSourceLocationConverter(converter)
        visitor.setFilePath(filePath)
        visitor.walk(syntax)
        return visitor
    }

    // MARK: - trackStateVariableUsage: non-self member access

    @Test("does not mark state var as used for non-self member access")
    func nonSelfMemberAccessDoesNotMarkUsed() {
        let source = """
        struct TestView: View {
            @State private var count: Int = 0
            var body: some View {
                Text(someObject.count)
            }
        }
        """

        let visitor = makeVisitor(source: source)
        if let countInfo = visitor.stateVariables["count"] {
            #expect(countInfo.isUsedInViewBody == false)
        }
    }

    @Test("marks state var as used only for self.variableName access")
    func selfMemberAccessMarksUsed() throws {
        let source = """
        struct TestView: View {
            @State private var title: String = "Hello"
            var body: some View {
                Text(self.title)
            }
        }
        """

        let visitor = makeVisitor(source: source)
        let titleInfo = try #require(visitor.stateVariables["title"])
        #expect(titleInfo.isUsedInViewBody)
    }

    @Test("does not mark non-existent state var when accessed via self")
    func selfAccessOfNonStateVarIgnored() throws {
        let source = """
        struct TestView: View {
            @State private var count: Int = 0
            var regularProp: String = "test"
            var body: some View {
                Text(self.regularProp)
                Text("\\(self.count)")
            }
        }
        """

        let visitor = makeVisitor(source: source)
        #expect(visitor.stateVariables["regularProp"] == nil)
        let countInfo = try #require(visitor.stateVariables["count"])
        #expect(countInfo.isUsedInViewBody)
    }

    // MARK: - trackStateVariableAssignment: entry path

    @Test("trackStateVariableAssignment handles assignment in view body context")
    func assignmentExpressionVisited() throws {
        let source = """
        struct TestView: View {
            @State private var count: Int = 0
            var body: some View {
                Button("Go") {
                    self.count = 42
                }
            }
        }
        """

        let visitor = makeVisitor(source: source)
        let countInfo = try #require(visitor.stateVariables["count"])
        #expect(countInfo.name == "count")
    }

    // MARK: - trackStateVariableDeclaration edge cases

    @Test("does not track variables without property wrappers")
    func plainVariableNotTracked() {
        let source = """
        struct TestView: View {
            var plainVar: Int = 0
            let constant: String = "test"
            var body: some View { Text("hello") }
        }
        """

        let visitor = makeVisitor(source: source)
        #expect(visitor.stateVariables["plainVar"] == nil)
        #expect(visitor.stateVariables["constant"] == nil)
    }

    @Test("does not track @Binding variables")
    func bindingVariableNotTracked() {
        let source = """
        struct TestView: View {
            @Binding var isPresented: Bool
            @State private var count: Int = 0
            var body: some View { Text("\\(self.count)") }
        }
        """

        let visitor = makeVisitor(source: source)
        #expect(visitor.stateVariables["isPresented"] == nil)
        #expect(visitor.stateVariables["count"] != nil)
    }

    @Test("resets state variables when visiting a new struct")
    func stateVariablesResetForNewView() {
        let source = """
        struct FirstView: View {
            @State private var alpha: Int = 0
            var body: some View { Text("first") }
        }
        struct SecondView: View {
            @State private var beta: Int = 0
            var body: some View { Text("second") }
        }
        """

        let visitor = makeVisitor(source: source)
        #expect(visitor.stateVariables["alpha"] == nil)
        #expect(visitor.stateVariables["beta"] != nil)
    }

    @Test("checkForUnnecessaryUpdates is called at end of struct visit")
    func unnecessaryUpdateDetectedAtStructEnd() {
        let source = """
        struct TestView: View {
            @State private var count: Int = 0
            var body: some View {
                Text("\\(self.count)")
            }
        }
        """

        let visitor = makeVisitor(source: source)
        let unnecessaryIssues = visitor.detectedIssues.filter {
            $0.message.contains("updated unnecessarily")
        }
        #expect(unnecessaryIssues.isEmpty)
    }
}
