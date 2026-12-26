import Testing

/// A requirement called through a variable whose type isn't written, and that comes from something the run doesn't
/// declare. The value may be the protocol's, so the requirement may be in use.
@Suite
struct UnusedRequirementUnknownValueTests {

    private static let store = """
    protocol Store {
        func save(_ id: Int)
        func load(id: Int)
        func purge()
    }
    final class Client {
        let store: any Store
        init(store: any Store) { self.store = store }
        func run() { store.load(id: 1) }
    }
    """

    private func reported(_ source: String) -> [String] {
        UnusedRequirementHarness.reported(["S.swift": Self.store, "U.swift": source])
    }

    @Test("a call through the variable", arguments: [
        "func run() { let s = registry.lookup(); s.save(1) }",
        "func run() { let s = try? registry.lookup(); s?.save(1) }",
        "func run() { if let s = registry.lookup() { s.save(1) } }",
        "func run() { guard let s = registry.lookup() else { return }; s.save(1) }",
        "func run() { let s = registry.current; let other = s; other.save(1) }",
        "func run() { let s = registry[0]; Task { [s] in s.save(1) } }",
        "func run() { let s = isLive ? registry.live : registry.lookup(); s.save(1) }",
        "final class Screen { let s = registry.lookup(); func run() { s.save(1); self.s.save(1) } }",
        "final class Screen { let s = registry.lookup() }; func run(_ screen: Screen) { screen.s.save(1) }",
        "func run(_ container: Container) { let s = container.resolve(); s.save(1) }",
        // `self.` reaches past a parameter of the same name.
        "final class Screen { let s = registry.lookup(); init(s: Order) { self.s.save(1) } }",
        // Another type's function or property of the same name says nothing about this one.
        "func run() { let s = registry.lookup(); s.save(1) }; struct Router { func lookup() -> Int { 1 } }",
        "func run() { let s = registry.current; s.save(1) }; struct Router { var current: Int }",
        "func run() { let s = Registry.lookup(); s.save(1) }; struct Router { func lookup() -> Int { 1 } }",
        "func run() { let (s, token) = registry.lookup(); s.save(1) }",
        "func run() { let s = cached ?? registry.live ?? registry.lookup(); s.save(1) }",
        "func run() { let a = registry.lookup(); let s = a ?? DiskStore(); s.save(1) }",
        "func run() { let s = if isLive { registry.lookup() } else { registry.live }; s.save(1) }",
        "func run() { let s = registry.all.first; s?.save(1) }",
        "func run() { let s = registry.stores.filter { $0.isOpen }.first; s?.save(1) }",
        "func run() { let s = registry.stores.values.first; s?.save(1) }",
        "func run() { let s = registry.stores.sorted()[0]; s.save(1) }",
        "func run() { let s = container.value(for: StoreKey.self); s.save(1) }",
        "final class Screen { lazy var s = { registry.lookup() }(); func run() { s.save(1) } }",
        "final class Screen { lazy var s = { return registry.lookup() }(); func run() { s.save(1) } }",
    ])
    func callThroughUnknownValue(source: String) {
        #expect(reported(source) == ["Store.purge()"])
    }

    // MARK: - Negative controls

    @Test("a value whose type can be told is not the protocol's", arguments: [
        "func run() { let s = DiskStore(); s.save(1) }",
        "func run() { let s = makeDisk(); s.save(1) }; func makeDisk() -> DiskStore { DiskStore() }",
        "func run(_ box: Box) { let s = box.disk; s.save(1) }; struct Box { let disk: DiskStore }",
        "func run() { let s: DiskStore = registry.lookup(); s.save(1) }",
        "func run() { let s = [1]; s.save(1) }",
        "func run() { let s = Mode.fast; s.save(1) }; enum Mode { case fast }",
        "func run() { let s = Screen.Mode.custom(1); s.save(1) }; struct Screen { enum Mode { case custom(Int) } }",
        "func run() { let s = Mode.allCases.first; s?.save(1) }; enum Mode: CaseIterable { case fast }",
        "struct Tabs { let s = Mode.fast; func run() { s.save(1) } }; enum Mode { case fast }",
        "func run() { var s = [Int](); s.save(1) }",
        "func run() { var s = [Int: String](); s.save(1) }",
        "func run() { let s = Box<Int>(); s.save(1) }; struct Box<T> { }",
        "func run(_ orders: [Order]) { let s = orders[0]; s.save(1) }; struct Order { }",
        "func run(_ orders: [Order]) { if let s = orders.first { s.save(1) } }; struct Order { }",
        "func run(_ orders: [Order]) { let s = orders.map { $0.id }; s.save(1) }; struct Order { let id: Int }",
        "func run(_ order: Order) { let s = order.title.lowercased(); s.save(1) }; struct Order { let title: String }",
        "func run(_ make: () -> Order) { let s = make(); s.save(1) }; struct Order { }",
        "func run() { let make = { Order() }; let s = make(); s.save(1) }; struct Order { }",
        "func run(_ boxes: [Box]) { for box in boxes { let s = box.disk; s.save(1) } }; struct Box { let disk: Disk }",
        "func run() { let s = try? decoder.decode(Order.self, from: data); s?.save(1) }; struct Order { }",
        "final class Screen { let s: Order; func run() { let s = registry.lookup(); self.s.save(1) } }",
        "func run(_ box: NSPersistentContainer) { let s = box.viewContext; s.save(1) }",
        "func run(_ order: Order) { let s = JSONEncoder().encode(order); s.save(1) }; struct Order { }",
        "func run(_ orders: [Order]) { var all = orders; let s = all.remove(at: 0); s.save(1) }; struct Order { }",
        "func run(_ orders: [Order]) { let s = orders.sorted().first; s?.save(1) }; struct Order { }",
        // The parameter hides the variable.
        "func run(s: DiskStore) { s.save(1) }; let s = registry.lookup()",
    ])
    func knownValue(source: String) {
        #expect(reported(source) == ["Store.purge()", "Store.save(_:)"])
    }

    @Test("a collection's property on an unknown value says nothing", arguments: ["isEmpty", "count"])
    func collectionProperty(name: String) {
        let queue = """
        protocol Queue {
            var \(name): Int { get }
            func push(_ id: Int)
        }
        func fill(_ queue: any Queue) { queue.push(1) }
        """
        let use = "func run() { let parts = line.split(); _ = parts.\(name) }"
        #expect(UnusedRequirementHarness.reported(["S.swift": queue, "U.swift": use]) == ["Queue.\(name)"])
    }

    @Test("the order of declarations changes nothing")
    func declarationOrder() {
        let declarations = [
            "struct Holder { let b = registry.lookup() }", "let holder = Holder()", "let a = holder.b", "let c = a",
            "func run() { c.save(1) }",
        ]
        #expect(reported(declarations.joined(separator: "\n")) == ["Store.purge()"])
        #expect(reported(declarations.reversed().joined(separator: "\n")) == ["Store.purge()"])
    }

    @Test("the labels have to match")
    func labels() {
        let source = "func run() { let s = registry.lookup(); s.save(to: 1) }"
        #expect(reported(source) == ["Store.purge()", "Store.save(_:)"])
    }
}
