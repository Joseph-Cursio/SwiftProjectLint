import Foundation
import Testing

/// The views Related Duplicate State Variable leaves alone.
extension RelatedDuplicateStateVisitorTests {
    @Test("a child that takes @Binding is the fix, not a finding")
    func bindingChildIsClean() {
        let child = Self.childSource.replacingOccurrences(
            of: "@State private var isLoggedIn = false", with: "@Binding var isLoggedIn: Bool"
        )
        #expect(issues(["P.swift": Self.parentSource, "C.swift": child]).isEmpty)
    }

    @Test("two views that never show one another are left alone")
    func unrelatedViewsAreClean() {
        let parent = Self.parentSource.replacingOccurrences(of: "ChildView()", with: "Text(\"no child\")")
        #expect(issues(["P.swift": parent, "C.swift": Self.childSource]).isEmpty)
    }

    @Test("a grandchild is not compared with its grandparent")
    func onlyDirectPairsCount() {
        let parent = Self.parentSource.replacingOccurrences(of: "ChildView()", with: "MiddleView()")
        let middle = """
        struct MiddleView: View {
            var body: some View { ChildView() }
        }
        """
        #expect(issues(["P.swift": parent, "M.swift": middle, "C.swift": Self.childSource]).isEmpty)
    }

    @Test("written types that differ keep two same-named properties apart")
    func differentWrittenTypesAreClean() {
        let parent = Self.parentSource.replacingOccurrences(
            of: "@State private var isLoggedIn = false", with: "@State private var isLoggedIn: Bool = false"
        )
        let child = Self.childSource.replacingOccurrences(
            of: "@State private var isLoggedIn = false", with: "@State private var isLoggedIn: String = \"\""
        )
        #expect(issues(["P.swift": parent, "C.swift": child]).isEmpty)
    }

    @Test("a view name declared twice is ambiguous and takes part in no pair")
    func ambiguousViewNamesAreSkipped() {
        let duplicateChild = Self.childSource.replacingOccurrences(
            of: "Text(isLoggedIn ? \"In\" : \"Out\")", with: "EmptyView()"
        )
        #expect(issues(["P.swift": Self.parentSource, "C.swift": Self.childSource, "D.swift": duplicateChild]).isEmpty)
    }

    @Test("a view that shows itself, and state that is not @State or @StateObject, are not pairs")
    func selfReferenceAndOtherWrappersAreClean() {
        let recursive = """
        struct TreeView: View {
            @State private var expanded = false
            var body: some View { TreeView() }
        }
        """
        #expect(issues(["T.swift": recursive]).isEmpty)

        let parent = """
        struct ParentView: View {
            @Environment(\\.dismiss) var dismiss
            @AppStorage("name") var name = ""
            var body: some View { ChildView() }
        }
        """
        let child = """
        struct ChildView: View {
            @Environment(\\.dismiss) var dismiss
            @AppStorage("name") var name = ""
            var body: some View { Text("") }
        }
        """
        #expect(issues(["P.swift": parent, "C.swift": child]).isEmpty)
    }

    @Test("a #Preview, a non-view type owning the same @State, or a non-view type nested in the parent adds no pair")
    func previewsAndNonViewTypesAddNoEdges() {
        let parent = Self.parentSource.replacingOccurrences(of: "ChildView()", with: "Text(\"\")")
        let preview = "#Preview { ParentView() ; ChildView() }"
        #expect(issues(["P.swift": parent, "C.swift": Self.childSource, "Preview.swift": preview]).isEmpty)

        // A struct that is not a view, yet owns the same @State and builds the child.
        let factory = """
        struct Factory {
            @State private var isLoggedIn = false
            func make() -> some View { ChildView() }
        }
        """
        #expect(issues(["P.swift": parent, "C.swift": Self.childSource, "F.swift": factory]).isEmpty)

        // The child built by a non-view type nested inside a parent that owns the same @State.
        let nesting = """
        struct ParentView: View {
            @State private var isLoggedIn = false
            var body: some View { Builder.make() }
            enum Builder { static func make() -> some View { ChildView() } }
        }
        """
        #expect(issues(["P.swift": nesting, "C.swift": Self.childSource]).isEmpty)
    }

    @Test("a nested view answers only calls inside its enclosing type, not a system view or model of its name")
    func nestedViewsDoNotCaptureOutsideCalls() {
        let screen = """
        struct SettingsScreen: View {
            var body: some View { Label() }
            private struct Label: View {
                @State private var isExpanded = false
                var body: some View { Text("") }
            }
        }
        """
        let profile = """
        struct ProfileView: View {
            @State private var isExpanded = false
            var body: some View { Label("Profile", systemImage: "person") }
        }
        """
        #expect(issues(["A.swift": screen, "B.swift": profile]).isEmpty)

        // The enclosing type itself does show its nested view.
        let owning = screen.replacingOccurrences(
            of: "struct SettingsScreen: View {",
            with: "struct SettingsScreen: View {\n    @State private var isExpanded = false"
        )
        #expect(issues(["A.swift": owning]).count == 1)

        let models = """
        struct Cell { var id = 0 }
        struct ListScreen: View {
            var body: some View { Text("") }
            struct Cell: View {
                @State private var isExpanded = false
                var body: some View { Text("") }
            }
        }
        struct DetailView: View {
            @State private var isExpanded = false
            let cells = [Cell(id: 1)]
            var body: some View { Text("") }
        }
        """
        #expect(issues(["M.swift": models]).isEmpty)
    }
}
