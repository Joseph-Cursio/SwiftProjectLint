import SwiftParser
import SwiftProjectLintModels
@testable import SwiftProjectLintRules
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

/// `selection.insert(id)` on `@State` writes to it, as `isExpanded.toggle()` and `isExpanded = true` do, so an
/// extracted child would need a `Binding`.
@Suite("A property that changes state in place is not worth extracting")
struct ComputedPropertyViewMutationTests {

    /// The properties reported in a view with the given state, whose `row` runs `action`.
    private func reported(
        state: String,
        action: String,
        helper: String = "",
        mutatingMethods: Set<String> = [],
        classes: Set<String> = []
    ) -> Int {
        let visitor = ComputedPropertyViewVisitor(patternCategory: .architecture)
        visitor.knownMutatingMethods = mutatingMethods
        visitor.knownLocalTypeNames = classes.union(["Filters"])
        visitor.knownValueTypes = ["Filters"]
        visitor.knownProtocolTypes = ["ItemStoring"]
        let syntax = Parser.parse(source: """
        struct Picker: View {
            let title: String
            \(state)
            \(helper)
            private var row: some View {
                Button("Pick") { \(action) }
            }
            var body: some View { VStack { row; Text(title) } }
        }
        """)
        visitor.setSourceLocationConverter(SourceLocationConverter(fileName: "Picker.swift", tree: syntax))
        visitor.setFilePath("Picker.swift")
        visitor.walk(syntax)
        return visitor.detectedIssues.filter { $0.ruleName == .computedPropertyView }.count
    }

    @Test("a mutating method on a value in @State or @Binding", arguments: [
        ("@State private var selection: Set<Int> = []", "selection.insert(1)"),
        ("@State private var selection: Set<Int> = []", "self.selection.remove(1)"),
        ("@State private var selection = Set<Int>()", "withAnimation { _ = selection.remove(1) }"),
        ("@Binding var tags: [String]", "tags.append(title)"),
        ("@State private var groups: [String: [Int]] = [:]", "groups[title]?.append(1)"),
        ("@State private var path = NavigationPath()", "path.removeLast()"),
        ("@State private var filters = Filters()", "filters.tags.insert(title)"),
        ("@State private var count = 0", "count += 1"),
        ("@State private var selection: Set<Int> = []", "swap(&selection, &other)"),
        ("@State private var selection: Set<Int> = []", "Self.add(1, to: &self.selection)"),
        ("@State private var recipes = Recipe.samples", "recipes.append(Recipe())"),
        ("@State private var filters = Filters.loadAll()", "filters.append(Filters())"),
        ("@State private var filters = Filters.samples.sorted { $0.id < $1.id }", "filters.append(Filters())"),
        // The bound name is only in the `if`'s body, or after the `guard`.
        ("@State private var pick: String?", "if let pick { print(pick) } else { pick = \"a\" }"),
        ("@State private var ids: Set<Int>?", "if let ids { print(ids) } else { ids = [] }"),
        ("@State private var pick: String?", "guard let pick else { pick = \"a\"; return }; print(pick)"),
        ("@State private var pick: String?", "if x { pick = \"a\" }; guard let pick else { return }; print(pick)"),
        // The local is in another closure.
        ("@State private var items: [Int] = []", "run { var items = [1]; items.sort() }; items.sort()"),
        ("@State private var items: [Int] = []", "var items = [1]; self.items.sort(); items.sort()"),
    ])
    func mutationIsNotReported(state: String, action: String) {
        #expect(reported(state: state, action: action) == 0)
    }

    @Test("a mutating method of the project's own")
    func projectMethod() {
        let state = "@State private var filters = Filters()"
        #expect(reported(state: state, action: "filters.clear()", mutatingMethods: ["clear"]) == 0)
        #expect(reported(state: state, action: "filters.clear()") == 1)
    }

    // An object is changed through its reference, which the child can be handed as it is.
    @Test("the same method on an object is still reported", arguments: [
        "@State private var model = PickerModel()",
        "@State private var model: PickerModel?",
        "@State private var model: PickerModel!",
        "@State private var model = PickerModel.init()",
        "@State private var model = Features.PickerModel()",
        "@State private var model = PickerModel<Int>()",
        "@State private var model = PickerModel.shared",
        "@State private var model = PickerModel().loaded()",
        "@State private var model = PickerModel.live",
        "@State private var model = PickerModel.make()",
        "@State private var model = PickerModel.shared.scoped(to: 1)",
        "@State private var model: any ItemStoring",
        // A struct of the project's whose `remove` isn't `mutating`.
        "@State private var model = Filters()",
        "@ObservedObject var model: PickerModel",
        "@Bindable var model: PickerModel",
        "let model: PickerModel",
    ])
    func objectIsStillReported(state: String) {
        #expect(reported(state: state, action: "model.remove(1)", classes: ["PickerModel"]) == 1)
    }

    @Test("reading state is still reported", arguments: ["_ = count == 1", "_ = names.sorted()", "_ = count <= 1"])
    func readingIsStillReported(action: String) {
        let state = "@State private var count = 0; @State private var names: [String] = []"
        #expect(reported(state: state, action: action) == 1)
    }

    // Type-checked with `swiftc`: each changes a copy.
    @Test("changing a local named like the state is still reported", arguments: [
        "var items = self.items; items.sort()",
        "var items = self.items; items += [1]",
        "var items = self.items; items = []",
        "var items = self.items; swap(&items, &other)",
        "for var items in groups { items.sort() }",
        "if var items = groups.first { items.sort() }",
        "guard var items = groups.first else { return }; items.sort()",
        "update { items in items.sort() }",
        "update { (items: inout [Int]) in items.sort() }",
    ])
    func localCopyIsStillReported(action: String) {
        #expect(reported(state: "@State private var items: [Int] = []", action: action) == 1)
        let helper = "private var sorted: [Int] { \(action); return [] }"
        #expect(reported(state: "@State private var items: [Int] = []", action: "_ = sorted", helper: helper) == 1)
    }

    @Test("a method on a value that isn't the view's state is still reported")
    func anotherValueIsStillReported() {
        let state = "@State private var selection: Set<Int> = []"
        #expect(reported(state: state, action: "var copy = Set([1]); copy.insert(2)") == 1)
    }
}
