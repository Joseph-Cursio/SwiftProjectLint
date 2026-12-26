import SwiftProjectLintModels
import Testing

/// Blocking work in a completion handler that is called off the main actor.
@Suite
struct BlockingIOCompletionHandlerTests {

    private static let read = "_ = try? Data(contentsOf: url)"

    private func reported(_ body: String, others: String = "") -> Int {
        BlockingIOHarness.issues("""
        @MainActor final class Importer {
            func start(url: URL) {
                \(body)
            }
        }
        """, others).count
    }

    @Test("an SDK method documented to call back on a background queue", arguments: [
        "provider.loadDataRepresentation(for: .png) { _, _ in \(read) }",
        "provider.loadFileRepresentation(for: .png, completionHandler: { _, _, _ in \(read) })",
        "CNContactStore().requestAccess(for: .contacts) { _, _ in \(read) }",
        "process.terminationHandler = { _ in \(read) }",
        "pipe.fileHandleForReading.readabilityHandler = { _ in \(read) }",
    ])
    func sdkMethod(body: String) {
        #expect(reported(body) == 0)
    }

    @Test("a project function whose closure is @escaping @Sendable", arguments: [
        "func fetch(_ id: Int, completion: @escaping @Sendable (Int) -> Void) { }",
        "func fetch(_ id: Int, completion: (@Sendable (Int) -> Void)? = nil) { }",
        "typealias Completion = @Sendable (Int) -> Void\nfunc fetch(_ id: Int, completion: @escaping Completion) { }",
    ])
    func sendableParameter(declaration: String) {
        #expect(reported("api.fetch(1) { _ in \(Self.read) }", others: declaration) == 0)
        #expect(reported("api.fetch(1, completion: { _ in \(Self.read) })", others: declaration) == 0)
    }

    @Test("an initializer whose closure is @escaping @Sendable")
    func sendableInitializerParameter() {
        let worker = "final class Worker { init(work: @escaping @Sendable () -> Void) { } }"
        #expect(reported("_ = Worker { \(Self.read) }", others: worker) == 0)
        #expect(reported("_ = Worker.init(work: { \(Self.read) })", others: worker) == 0)
    }

    // MARK: - Negative controls

    @Test("a closure that may run on the main actor is still reported", arguments: [
        // Nothing says where it runs.
        "func fetch(_ id: Int, completion: @escaping (Int) -> Void) { }",
        // Runs before `fetch` returns, on the caller's thread.
        "func fetch(_ id: Int, completion: @Sendable (Int) -> Void) { }",
        "func fetch(_ id: Int, completion: @escaping @MainActor @Sendable (Int) -> Void) { }",
        // Two functions of one name that differ.
        """
        func fetch(_ id: Int, completion: @escaping @Sendable (Int) -> Void) { }
        func fetch(_ name: String, completion: @escaping (Int) -> Void) { }
        """,
    ])
    func otherParametersAreStillReported(declaration: String) {
        #expect(reported("api.fetch(1) { _ in \(Self.read) }", others: declaration) == 1)
    }

    @Test("each closure goes by its own label")
    func labelsAreMatched() {
        let load = "func load(progress: @escaping (Int) -> Void, completion: @escaping @Sendable (Int) -> Void) { }"
        #expect(reported("load(progress: { _ in \(Self.read) }, completion: { _ in })", others: load) == 1)
        #expect(reported("load(progress: { _ in }, completion: { _ in \(Self.read) })", others: load) == 0)
    }

    @Test("a project's own function of an SDK method's name goes by its declaration")
    func projectFunctionWins() {
        let own = "func loadItem(_ id: Int, completion: @escaping (Int) -> Void) { }"
        #expect(reported("loadItem(1) { _ in \(Self.read) }", others: own) == 1)
    }

    @Test("a function whose closure keeps the caller's actor is still reported")
    func inheritedActorContext() {
        let run = "func run(@_inheritActorContext _ work: @escaping @Sendable () async -> Void) { }"
        #expect(reported("run { \(Self.read) }", others: run) == 1)
    }

    private static let hopping = "completion: @escaping @Sendable (Int) -> Void"

    @Test("a function that shows it calls back on the main actor, or on its caller's, is still reported", arguments: [
        "func fetch(_ id: Int, \(hopping)) { DispatchQueue.main.async { completion(id) } }",
        "func fetch(_ id: Int, \(hopping)) { session.run { DispatchQueue.main.async { completion(id) } } }",
        "func fetch(_ id: Int, \(hopping)) { session.run { Task { @MainActor in completion(id) } } }",
        "func fetch(_ id: Int, \(hopping)) { DispatchQueue.main.async(execute: completion) }",
        "func fetch(_ id: Int, \(hopping)) { completion(id) }",
        "func fetch(_ id: Int, \(hopping)) { group.notify(queue: .main) { completion(id) } }",
        "func fetch(_ id: Int, \(hopping)) { center.addObserver(forName: n, queue: .main) { _ in completion(id) } }",
        "func fetch(_ id: Int, \(hopping)) { load(id).receive(on: DispatchQueue.main).sink { completion($0) } }",
        "func fetch(_ id: Int, queue: DispatchQueue = .main, \(hopping)) { queue.async { completion(id) } }",
        "func fetch(_ id: Int, \(hopping)) { [id].forEach { completion($0) } }",
        "func fetch(_ id: Int, \(hopping)) { lock.withLock { completion(id) } }",
        "func fetch(_ id: Int, \(hopping)) { let done = completion; done(id) }",
        "func fetch(_ id: Int, completion: (@Sendable (Int) -> Void)?) { "
            + "if let completion = completion { completion(id) } }",
        "func fetch(_ id: Int, completion: (@Sendable (Int) -> Void)?) { if completion != nil { completion?(id) } }",
        "func fetch(_ id: Int, completion: (@Sendable (Int) -> Void)?) { guard let done = completion else { return }; "
            + "DispatchQueue.main.async { done(id) } }",
        "@MainActor final class Api { func fetch(_ id: Int, \(hopping)) { self.done = completion } }",
        "struct Row: View { func fetch(_ id: Int, \(hopping)) -> some View { Button(\"Go\") { completion(id) } } }",
        "@MainActor func fetch(_ id: Int, \(hopping)) { panel.begin { _ in completion(id) } }",
        "struct Api { let queue: DispatchQueue = .main; "
            + "func fetch(_ id: Int, \(hopping)) { session.run { self.queue.async { completion(id) } } } }",
        "struct Api { let queue: DispatchQueue; init(queue: DispatchQueue = .main) { self.queue = queue }; "
            + "func fetch(_ id: Int, \(hopping)) { session.run { self.queue.async { completion(id) } } } }",
        "func fetch(_ id: Int, \(hopping)) { let main = DispatchQueue.main; main.async { completion(id) } }",
        "@MainActor func fetch(_ id: Int, \(hopping)) { Task { completion(await load(id)) } }",
        "@MainActor final class Api { func fetch(_ id: Int, \(hopping)) { Task { completion(await load(id)) } } }",
    ])
    func callsBackOnMainActor(declaration: String) {
        #expect(reported("api.fetch(1) { _ in \(Self.read) }", others: declaration) == 1)
    }

    @Test("one that calls back elsewhere isn't", arguments: [
        "func fetch(_ id: Int, \(hopping)) { session.run { completion(id) } }",
        "func fetch(_ id: Int, \(hopping)) { DispatchQueue.global().async { completion(id) } }",
        "func fetch(_ id: Int, \(hopping)) { handlers.append(completion) }",
        "func fetch(_ id: Int, \(hopping)) { Task { completion(await load(id)) } }",
        "actor Api { func fetch(_ id: Int, \(hopping)) { completion(id) } }",
        "@MainActor func fetch(_ id: Int, \(hopping)) { DispatchQueue.global().async { completion(id) } }",
        "struct Api { let queue = DispatchQueue(label: \"io\"); "
            + "func fetch(_ id: Int, \(hopping)) { queue.async { completion(id) } } }",
        "actor Api { }; extension Api { func fetch(_ id: Int, \(hopping)) { completion(id) } }",
        "@globalActor actor DB { }; @DB func fetch(_ id: Int, \(hopping)) { completion(id) }",
        "@globalActor actor DB { }; @DB final class Api { func fetch(_ id: Int, \(hopping)) { completion(id) } }",
        "func fetch(_ id: Int, completion: @escaping @Sendable (Int) async -> Void) { "
            + "Task { @MainActor in await completion(id) } }",
        "func fetch(_ id: Int, \(hopping)) { DispatchQueue.main.async { "
            + "DispatchQueue.global().async { completion(id) } } }",
        "protocol Api { func fetch(_ id: Int, \(hopping)) }",
    ])
    func callsBackElsewhere(declaration: String) {
        #expect(reported("api.fetch(1) { _ in \(Self.read) }", others: declaration) == 0)
    }

    @Test("a standard method is still reported when the project has one of its name", arguments: [
        ("map", "urls.map { _ in \(read) }"), ("forEach", "urls.forEach { _ in \(read) }"),
        ("onAppear", "view.onAppear { \(read) }"),
    ])
    func standardMethod(name: String, body: String) {
        let own = "extension Stream { func \(name)(_ body: @escaping @Sendable (Int) -> Void) { } }"
        #expect(reported(body, others: own) == 1)
    }

    @Test("two aliases of one name both have to be @Sendable, in either order")
    func namesakeAliases() {
        let cache = "final class Cache { typealias Completion = @Sendable (Int) -> Void }"
        let store = """
        struct Store {
            typealias Completion = (Int) -> Void
            func fetch(_ id: Int, completion: @escaping Completion) { }
        }
        """
        #expect(reported("store.fetch(1) { _ in \(Self.read) }", others: cache + "\n" + store) == 1)
        #expect(reported("store.fetch(1) { _ in \(Self.read) }", others: store + "\n" + cache) == 1)
    }

    @Test("unlabelled closures are told apart from other unlabelled parameters")
    func unlabeledParameters() {
        let first = "func loadItem(_ done: @escaping (Int) -> Void, _ id: Int) { }"
        #expect(reported("api.loadItem({ _ in \(Self.read) }, 3)", others: first) == 1)
        let two = "func run(_ first: @escaping () -> Void, _ second: @escaping @Sendable () -> Void) { }"
        #expect(reported("api.run({ \(Self.read) }, { })", others: two) == 1)
        let retry = "func retry(_ work: @escaping @Sendable () -> Void, _ count: Int) { }"
        #expect(reported("api.retry({ \(Self.read) }, 3)", others: retry) == 0)
    }

    @Test("AVFoundation can call back on the caller's thread, so its handlers are still reported")
    func avFoundation() {
        #expect(reported("asset.loadValuesAsynchronously(forKeys: keys) { \(Self.read) }") == 1)
    }

    @Test("an unknown handler, and a hop back to the main actor, are still reported")
    func othersAreStillReported() {
        #expect(reported("panel.begin { _ in \(Self.read) }") == 1)
        #expect(reported("button.onClick = { \(Self.read) }") == 1)
        #expect(reported("""
        provider.loadObject(ofClass: Report.self) { _, _ in
            DispatchQueue.main.async { \(Self.read) }
        }
        """) == 1)
    }
}
