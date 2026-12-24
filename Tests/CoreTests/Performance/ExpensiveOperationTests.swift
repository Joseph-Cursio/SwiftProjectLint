import Core
import Foundation
import SwiftProjectLintModels
import SwiftProjectLintRegistry
import Testing

/// Expensive Operation in View Body, run through the detector as a lint run does.
@Suite
struct ExpensiveOperationTests {

    /// The operations reported in `source`, by line and name.
    private func operations(_ source: String) -> [String] {
        PatternRegistryFactory.createConfiguredSystem().detector
            .detectPatterns(in: source, filePath: "ItemList.swift", ruleIdentifiers: [.expensiveOperationInViewBody])
            .map { "\($0.lineNumber) \($0.message.components(separatedBy: "'")[1])" }
    }

    /// The names of the operations reported in a view with `statement` in its body.
    private func reported(_ statement: String, members: String = "let items: [Item]") -> [String] {
        operations("""
        struct ItemList: View {
            \(members)
            var body: some View {
                \(statement)
            }
        }
        """).map { $0.components(separatedBy: " ")[1] }
    }

    // MARK: - Operations

    @Test("a method", arguments: [
        ("List(items.sorted { $0.name < $1.name }) { Text($0.name) }", "sorted"),
        ("ForEach(items.sorted(by: <)) { Text($0.name) }", "sorted"),
        ("ForEach(items.filter(\\.isOpen)) { Text($0.name) }", "filter"),
        ("ForEach(items.map { Row($0) }) { $0 }", "map"),
        ("Text(\"\\(items.reduce(0) { $0 + $1.price })\")", "reduce"),
        ("ForEach(items.flatMap(\\.tags)) { Text($0) }", "flatMap"),
        ("ForEach(items.compactMap(\\.note)) { Text($0) }", "compactMap"),
        ("ForEach(vm.items.sorted()) { Text($0.name) }", "sorted"),
    ])
    func method(_ statement: String, _ operation: String) {
        #expect(reported(statement) == [operation])
    }

    @Test("a function", arguments: ["sorted", "filter", "map", "reduce", "flatMap", "compactMap"])
    func function(_ operation: String) {
        #expect(reported("ForEach(\(operation)(items)) { Text($0.name) }") == [operation])
    }

    @Test("other calls", arguments: [
        "List(items) { Text($0.name) }", "Text(items.first?.name ?? \"\")", "Row(.filter(items))", "items.count",
    ])
    func otherCalls(_ statement: String) {
        #expect(reported(statement).isEmpty)
    }

    @Test("a report is a warning that names the operation")
    func report() throws {
        let issues = PatternRegistryFactory.createConfiguredSystem().detector.detectPatterns(
            in: "struct A: View { var body: some View { List(items.sorted()) } }", filePath: "A.swift",
            ruleIdentifiers: [.expensiveOperationInViewBody]
        )
        let issue = try #require(issues.first)
        #expect(issues.count == 1)
        #expect(issue.severity == .warning)
        #expect(issue.message == "Expensive operation 'sorted' in view body may cause performance issues")
    }

    // MARK: - Chains

    @Test("a chain is reported once, for its last operation", arguments: [
        ("ForEach(items.filter { $0.isOpen }.sorted()) { Text($0.name) }", ["sorted"]),
        ("ForEach(items.sorted().prefix(3).filter { $0.isOpen }) { Text($0.name) }", ["filter"]),
        ("ForEach(items.sorted().map { Row($0) }) { $0 }", ["map"]),
        // The last is an optional's, on `first`.
        ("Text(items.sorted().first.map { $0.name } ?? \"\")", ["sorted"]),
        ("Text(Array(Set(items.map(\\.tag))).sorted().joined())", ["sorted"]),
        // Two collections, two reports.
        ("ForEach(items.filter { $0.tags.sorted() == tags }) { Text($0.name) }", ["filter", "sorted"]),
    ])
    func chain(_ statement: String, _ expected: [String]) {
        #expect(reported(statement) == expected)
    }

    // MARK: - Where it runs

    @Test("everywhere in a body", arguments: [
        "let open = items.filter { $0.isOpen }\nlet all = items.sorted()\nList(all)",
        "if show { List(items.filter { $0.isOpen }) } else { List(items.sorted()) }",
        "VStack { let open = items.filter { $0.isOpen }; Text(\"\\(open.count)\"); List(items.sorted()) }",
    ])
    func everywhere(_ body: String) {
        #expect(reported(body) == ["filter", "sorted"])
    }

    @Test("what a modifier or a control is given runs on a redraw", arguments: [
        "Text(\"\").onChange(of: items.sorted()) { save() }",
        "Text(\"\").task(id: items.sorted()) { save() }",
        "Button { save() } label: { Text(names.sorted().joined()) }",
        "Button(action: save) { Text(names.sorted().joined()) }",
        "Text(\"\").background { List(items.sorted()) }",
        "Toggle(\"\", isOn: Binding(get: { items.sorted() == all }, set: { _ in }))",
    ])
    func onRedraw(_ statement: String) {
        #expect(reported(statement) == ["sorted"])
    }

    @Test("an action runs later", arguments: [
        "Button(\"Sort\") { items = items.sorted() }",
        "Button { items = items.sorted() } label: { Text(\"Sort\") }",
        "Button(action: { items = items.sorted() }) { Text(\"Sort\") }",
        "Text(\"\").onAppear { items = items.sorted() }",
        "Text(\"\").onChange(of: name) { items = items.sorted() }",
        "Text(\"\").task { items = items.sorted() }",
        "Text(\"\").refreshable { items = items.sorted() }",
        "Text(\"\").gesture(DragGesture().onEnded { _ in items = items.sorted() })",
        "Text(\"\").onReceive(updates.filter { $0.isNew }.map { $0.id }) { items = $0.sorted() }",
        "Row(onDelete: { items = items.sorted() })",
        "Row { Text(\"\") } onDelete: { items = items.sorted() }",
        "Toggle(\"\", isOn: Binding(get: { on }, set: { _ in items = items.sorted() }))",
        "Text(\"\").onAppear { Task { items = items.sorted() } }",
        "Text(\"\").accessibilityAction(named: \"Sort\") { sort(items.sorted()) }",
        "Text(\"\").dropDestination(for: Item.self) { new, _ in add(new.filter { $0.isOpen }) }",
        // Nothing says that these are actions but what they do.
        "PrimaryButton(\"Sort\") { items = items.sorted() }",
        "Row(delete: { if ok { total += items.filter { $0.isOpen }.count } })",
        "let sort = { items = items.sorted() }\nButton(\"Sort\", action: sort)",
        "func sort() { items = items.sorted() }\nreturn Button(\"Sort\", action: sort)",
    ])
    func later(_ statement: String) {
        #expect(reported(statement).isEmpty)
    }

    @Test("setting a local for each element isn't an action")
    func assignmentInAnOperation() {
        #expect(reported("Row(items.map { var row = $0; row.tags = $0.tags.sorted(); return row })")
            == ["map", "sorted"])
    }

    @Test("what an action modifier is applied to still runs on a redraw")
    func beforeAnAction() {
        #expect(reported("List(items.sorted()).onReceive(updates) { _ in save() }") == ["sorted"])
    }

    @Test("only a view's body")
    func onlyAViewsBody() {
        #expect(operations("""
        struct Request {
            var body: [Item] { items.sorted() }
        }
        struct ItemList: View {
            var sortedItems: [Item] { items.sorted() }
            func open() -> [Item] { items.filter { $0.isOpen } }
            var body: some View { List(items) }
        }
        class Model {
            func load() { items = items.sorted() }
        }
        """).isEmpty)
    }

    @Test("a body in an extension, or with a getter")
    func otherBodies() {
        #expect(operations("""
        extension ItemList: View {
            var body: some View { List(items.sorted()) }
        }
        struct Other: View {
            var body: some View { get { List(items.sorted()) } }
        }
        extension Plain: SwiftUI.View {
            var body: Text { Text(names.sorted().joined()) }
        }
        struct Tools: ToolbarContent {
            var body: some ToolbarContent { ToolbarItem { List(items.sorted()) } }
        }
        """) == ["2 sorted", "5 sorted", "8 sorted", "11 sorted"])
    }

    // MARK: - Lazy chains and fixed sizes

    @Test("a lazy chain isn't gone through", arguments: [
        "ForEach(items.lazy.filter { $0.isOpen }) { Text($0.name) }",
        "ForEach(items.lazy.filter { $0.isOpen }.map(\\.name)) { Text($0) }",
        "ForEach((items.lazy).dropFirst().filter { $0.isOpen }) { Text($0.name) }",
    ])
    func lazyChain(_ statement: String) {
        #expect(reported(statement).isEmpty)
    }

    @Test("sorting and reducing a lazy chain does go through it")
    func eagerEndOfLazyChain() {
        #expect(reported("List(items.lazy.filter { $0.isOpen }.sorted())") == ["sorted"])
        #expect(reported("List(items.lazy.sorted().filter { $0.isOpen })") == ["filter"])
    }

    @Test("a size fixed in the source", arguments: [
        "ForEach(Theme.allCases.filter { $0 != .plain }) { Text($0.name) }",
        "ForEach(Theme.allCases.sorted().map(\\.name)) { Text($0) }",
        "Text([first, last].compactMap { $0 }.joined())",
        "ForEach((1...5).map { $0 * 2 }, id: \\.self) { Text(\"\\($0)\") }",
        "ForEach(Array(-3..<3).map { $0 * 2 }, id: \\.self) { Text(\"\\($0)\") }",
        "ForEach(options.filter { $0 != selection }) { Text($0) }",
        "let sizes = [1, 2, 3]\nForEach(sizes.filter { $0 > least }) { Text(\"\\($0)\") }",
    ])
    func fixedSize(_ statement: String) {
        #expect(reported(statement, members: "let options = [\"A\", \"B\"]").isEmpty)
    }

    @Test("a fixed number of collections isn't a fixed size", arguments: [
        "List([mine, shared].flatMap { $0 }.sorted())",
        "List([mine, shared].joined().sorted())",
        "List([Item](mine).sorted())",
        "List(Section.allCases.flatMap { items(in: $0) }.sorted())",
        "List(Section.allCases.first!.items.sorted())",
        "List(added.sorted())",
    ])
    func growing(_ statement: String) {
        #expect(reported(statement, members: "@State private var added = [\"A\"]") == ["sorted"])
    }

    // MARK: - Optional's map and flatMap

    @Test("on an optional, or what may be one", arguments: [
        "subtitle.map { Text($0) }",
        "Text(path.map { $0.name } ?? \"None\")",
        "Text(path.map(describe) ?? \"None\")",
        "Row(rule: selected.flatMap { rule(for: $0) })",
        "Row(onOpen: onOpen.map { open in { open(file) } })",
        "Text(self.subtitle.map { $0.name } ?? \"\")",
        "if let tags { Text(tags.map { $0.name }) }",
        "Text(items.first.map { $0.name } ?? \"\")",
        "ForEach(items) { item in item.map { Text($0) } }",
        "Text(subtitle.map(\\.capitalized) ?? \"\")",
        "Row(subtitle.map(\\.capitalized))",
        "Row(items.first.map(\\.name))",
        "let best = items.max()\nRow(best.map(\\.name))",
        "Text(model.user.map(\\.name) ?? \"Anonymous\")",
        // Properties that have a method's name.
        "model.filter.map { Text($0.name) }",
        "model.prefix.map { Text($0) }",
        // Something else of the same name as a property.
        "switch state { case .one(let items): items.map { Text($0) } }",
        "let (items, _) = pair()\nRow(items.map { $0.name })",
        "func row(_ items: String?) -> Text? { items.map { Text($0) } }\nreturn row(nil)",
        "Row { [items = note] in items.map { Text($0) } }",
        "guard let items = note else { return }\nRow(items.map { $0.name })",
    ])
    func optional(_ statement: String) {
        let members = """
        let items: [Item]
            let subtitle: String?
            let tags: [Tag]?
        """
        #expect(reported(statement, members: members).isEmpty)
    }

    @Test("on what is shown to be a collection", arguments: [
        "Row(items.map { $0.name })",
        "Row(self.items.map { $0.name })",
        "Row(tagged.map { $0.key })",
        "Row(chosen.map { $0.name })",
        "Row(model.items.map(\\.name))",
        "Row(tags?.map { $0.name } ?? [])",
        "Row((tags ?? []).map { $0.name })",
        "Row((0..<count).map { row($0) })",
        "Text(model.items.map { $0.name }.joined())",
        "Row(Set(model.items.map { $0.name }))",
        "ForEach(model.items.map { Row($0) }) { $0 }",
        "Row(model.byName.values.map { $0.name })",
        "let all = Array(model.items)\nRow(all.map { $0.name })",
        "Text(model.items.map { $0.tags }.flatMap { $0 }.joined())",
    ])
    func collection(_ statement: String) {
        let members = """
        let items: [Item]
            var tagged: [String: Item]
            let chosen: Set<Item>
            let tags: [Tag]?
        """
        #expect(reported(statement, members: members).count == 1)
    }

    /// Looking up what a name is initialized with must end.
    @Test("a property initialized from its own name", arguments: [
        "let items = items\n    static let items = [\"a\"]",
        "var items = other\n    var other = items",
    ])
    func circularInitializer(_ members: String) {
        #expect(reported("Row(items.map { $0.name })\nList(all.sorted())", members: members) == ["sorted"])
    }
}
