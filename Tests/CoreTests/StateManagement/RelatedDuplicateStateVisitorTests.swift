import Foundation
import SwiftParser
import SwiftProjectLintModels
@testable import SwiftProjectLintRules
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

/// Related Duplicate State Variable at the visitor: which parent/child pairs it relates, and where it
/// reports. The pairs it leaves alone are in RelatedDuplicateStateVisitorTests+NotReported.swift, and the
/// end-to-end runs through `ProjectLinter` in `RelatedDuplicateStateProjectTests`.
@Suite
struct RelatedDuplicateStateVisitorTests {

    func issues(_ files: [String: String]) -> [LintIssue] {
        CrossFileVisitorTestSupport.issues(
            of: RelatedDuplicateStateVisitor.self,
            pattern: RelatedDuplicateStateVariable().pattern,
            files: files
        )
    }

    static let parentSource = """
    import SwiftUI
    struct ParentView: View {
        @State private var isLoggedIn = false
        var body: some View {
            ChildView()
        }
    }
    """

    static let childSource = """
    import SwiftUI
    struct ChildView: View {
        @State private var isLoggedIn = false
        var body: some View {
            Text(isLoggedIn ? "In" : "Out")
        }
    }
    """

    // MARK: - Reported

    @Test("a parent and the child it shows, in one file, report at the child's declaration")
    func reportsParentAndChildInOneFile() throws {
        let found = issues(["Views.swift": Self.parentSource + "\n" + Self.childSource])
        let issue = try #require(found.first)
        #expect(found.count == 1)
        #expect(issue.filePath == "Views.swift")
        #expect(issue.lineNumber == 10)
        #expect(issue.message.contains("'isLoggedIn' is @State in ChildView and in its parent ParentView"))
        #expect(issue.suggestion?.contains("@Binding var isLoggedIn") == true)
    }

    @Test("split across two files, the report lands in the child's file, whatever the walk order")
    func reportsAcrossFilesAtTheChild() throws {
        let files = ["ParentView.swift": Self.parentSource, "ChildView.swift": Self.childSource]
        let found = issues(files)
        let issue = try #require(found.first)
        #expect(found.count == 1)
        #expect(issue.filePath == "ChildView.swift")
        #expect(issue.lineNumber == 3)
    }

    @Test("a child shown from a sheet, a NavigationLink, a helper property or an extension counts")
    func reportsEveryWayAParentShowsAChild() {
        // Each shape is the whole of ParentView's members after its state, and only one of them
        // constructs the child.
        let shapes: [String: String] = [
            "sheet": "var body: some View { Text(\"x\").sheet(isPresented: .constant(true)) { ChildView() } }",
            "navigationLink": "var body: some View { NavigationLink(destination: ChildView()) { Text(\"Go\") } }",
            "helper": "var body: some View { header }\n    var header: some View { ChildView() }",
        ]
        for (label, members) in shapes {
            let parent = """
            import SwiftUI
            struct ParentView: View {
                @State private var isLoggedIn = false
                \(members)
            }
            """
            #expect(issues(["P.swift": parent, "C.swift": Self.childSource]).count == 1, "shape: \(label)")
        }

        let viaExtension = """
        import SwiftUI
        struct ParentView: View {
            @State private var isLoggedIn = false
            var body: some View { footer }
        }
        extension ParentView {
            var footer: some View { ChildView() }
        }
        """
        #expect(issues(["P.swift": viaExtension, "C.swift": Self.childSource]).count == 1)
    }

    @Test("an attribute on its own line puts the report on the attribute's line, where disable:next aims")
    func reportsOnTheDeclarationsFirstLine() throws {
        let child = Self.childSource.replacingOccurrences(
            of: "    @State private var isLoggedIn = false", with: "    @State\n    private var isLoggedIn = false"
        )
        let found = issues(["P.swift": Self.parentSource, "C.swift": child])
        #expect(try #require(found.first).lineNumber == 3)
    }

    @Test("a child that is a view by extension, by `SwiftUI.View`, or built as `Row<Int>(…)` counts")
    func reportsEveryWayAStructBecomesAChild() {
        let parent = """
        struct ParentView: View {
            @State private var isOn = false
            @State private var count = 0
            @State private var selection = 0
            var body: some View { ChildA(); ChildB(); Row<Int>(value: 1) }
        }
        """
        let children = """
        struct ChildA { @State private var isOn = false }
        extension ChildA: View { var body: some View { Text("") } }
        struct ChildB: SwiftUI.View {
            @State private var count = 0
            var body: some View { Text("") }
        }
        struct Row<T>: View {
            let value: T
            @State private var selection = 0
            var body: some View { Text("") }
        }
        """
        let found = issues(["P.swift": parent, "C.swift": children])
        #expect(found.map { $0.message.components(separatedBy: "'")[1] }.sorted() == ["count", "isOn", "selection"])
    }

    @Test("an App struct is a parent of the view its scene builds")
    func appIsAParent() {
        let app = """
        @main struct DemoApp: App {
            @State private var isLoggedIn = false
            var body: some Scene { WindowGroup { ChildView() } }
        }
        """
        let found = issues(["App.swift": app, "C.swift": Self.childSource])
        #expect(found.count == 1)
        #expect(found.first?.message.contains("its parent DemoApp") == true)
    }

    @Test("a parent owning the name with another wrapper is named with that wrapper")
    func differentWrappersAreNamed() throws {
        let parent = """
        struct ParentView: View {
            @StateObject private var model = Model()
            var body: some View { ChildView() }
        }
        """
        let child = """
        struct ChildView: View {
            @State private var model = Model()
            var body: some View { Text("") }
        }
        """
        let issue = try #require(issues(["P.swift": parent, "C.swift": child]).first)
        #expect(issue.message.contains("'model' is @State in ChildView and in its parent ParentView (as @StateObject)"))
    }

    @Test("@StateObject pairs count, and a qualified @SwiftUI.State is still @State")
    func reportsStateObjectAndQualifiedState() {
        let parent = """
        struct ParentView: View {
            @StateObject var model = Model()
            @SwiftUI.State var count = 0
            var body: some View { ChildView() }
        }
        """
        let child = """
        struct ChildView: View {
            @StateObject var model = Model()
            @State var count = 0
            var body: some View { Text("") }
        }
        """
        let found = issues(["P.swift": parent, "C.swift": child])
        #expect(found.count == 2)
        #expect(found.contains { $0.message.contains("'model' is @StateObject") })
        #expect(found.contains { $0.message.contains("'count' is @State") })
    }

    @Test("a child shown by two parents is reported once, naming both")
    func oneReportPerChildDeclaration() throws {
        let second = Self.parentSource.replacingOccurrences(of: "ParentView", with: "OtherParent")
        let found = issues(["A.swift": Self.parentSource, "B.swift": second, "C.swift": Self.childSource])
        let issue = try #require(found.first)
        #expect(found.count == 1)
        #expect(issue.message.contains("its parents OtherParent, ParentView"))
    }

    // MARK: - Determinism

    @Test("the same issues come out whatever order the files are walked in")
    func resultDoesNotDependOnWalkOrder() {
        let second = Self.parentSource.replacingOccurrences(of: "ParentView", with: "OtherParent")
        let files = ["A.swift": Self.parentSource, "B.swift": second, "C.swift": Self.childSource]
        var signatures: Set<[String]> = []
        for order in WalkOrders.of(Array(files.keys)) {
            var cache: [String: SourceFileSyntax] = [:]
            for (name, source) in files { cache[name] = Parser.parse(source: source) }
            let visitor = RelatedDuplicateStateVisitor(fileCache: cache)
            visitor.setPattern(RelatedDuplicateStateVariable().pattern)
            for name in order {
                guard let tree = cache[name] else { continue }
                visitor.setFilePath(name)
                visitor.setSourceLocationConverter(SourceLocationConverter(fileName: name, tree: tree))
                visitor.walk(tree)
            }
            visitor.finalizeAnalysis()
            signatures.insert(WalkOrders.signature(of: visitor.detectedIssues))
        }
        #expect(signatures.count == 1)
        #expect(signatures.first?.count == 1)
    }
}
