import Foundation
import Testing

/// Tests that share a subject or a helper, and helpers that host a view themselves.
@Suite
struct ViewHostingSharedSubjectTests {

    @Test("a test goes by what it sets the shared subject to, not by what another test does")
    func subjectSetInEachTest() {
        #expect(ViewHostingReach.lines("""
        final class ViewTests: XCTestCase {
            var sut: AnyView!
            func testSafe() throws {
                sut = AnyView(SafeView())
                ViewHosting.host(view: sut)
                _ = try sut.inspect()
            }
            func testTrapping() throws {
                sut = AnyView(TrappingView())
                ViewHosting.host(view: sut)
                _ = try sut.inspect()
            }
        }
        """) == [11])
    }

    @Test("tests that share a wrapping helper are told apart")
    func sharedWrapper() {
        #expect(ViewHostingReach.lines("""
        @Test func safe() throws {
            let view = themed(SafeView())
            ViewHosting.host(view: view)
            _ = try view.inspect()
        }
        @Test func trapping() throws {
            let view = themed(TrappingView())
            ViewHosting.host(view: view)
            _ = try view.inspect()
        }
        \(ViewHostingReach.themed)
        """) == [9])
    }

    @Test("a name that is set from itself is followed outwards", arguments: [
        "let sut = sut.padding(); ViewHosting.host(view: sut); _ = try sut.inspect()",
        "guard let sut = sut else { return }; ViewHosting.host(view: sut); _ = try sut.inspect()",
        "ViewHosting.host(view: sut); _ = try sut.inspect().find(X.self).map { sut in sut.name }",
        "let view = try XCTUnwrap(sut); ViewHosting.host(view: view); _ = try view.inspect()",
        "let view = try #require(sut); ViewHosting.host(view: view); _ = try view.inspect()",
        "sut.title = \"a\"; ViewHosting.host(view: sut); _ = try sut.inspect()",
        "sut = AnyView(sut.padding()); ViewHosting.host(view: sut); _ = try sut.inspect()",
        "self.sut = AnyView(self.sut.padding()); ViewHosting.host(view: sut); _ = try sut.inspect()",
        "ViewHosting.host(view: sut); _ = try sut.inspect(); sut = nil",
    ])
    func subjectShadowsProperty(body: String) {
        #expect(ViewHostingReach.lines("""
        final class ViewTests: XCTestCase {
            var sut: AnyView?
            override func setUp() { sut = AnyView(TrappingView()) }
            func testIt() throws { \(body) }
        }
        """) == [4])
    }

    @Test("a subject set in a form that the rule doesn't read counts every view the file names", arguments: [
        "var sut: AnyView!; override func setUp() { (sut, model) = makeSUT() }",
        "static var sut: AnyView!; override class func setUp() { Self.sut = AnyView(TrappingView()) }",
        "var sut: AnyView!; override func setUp() { prepare(&sut) }",
        "var sut = AnyView(EmptyView()); override func setUp() { prepare(&sut) }",
        "var sut: AnyView?",
    ])
    func subjectSetInAnotherForm(declaration: String) {
        #expect(ViewHostingReach.lines("""
        final class ViewTests: XCTestCase {
            \(declaration)
            func testIt() throws { let view = Self.sut!; ViewHosting.host(view: view); _ = try view.inspect() }
            func makeSUT() -> (AnyView, Model) { (AnyView(TrappingView()), Model()) }
        }
        """) == [3])
    }

    @Test("a parameterized test with views from another file counts every view the file names")
    func parameterizedByAnotherFile() {
        #expect(ViewHostingReach.lines("""
        @Test(arguments: Fixtures.all) func each(view: AnyView) throws {
            ViewHosting.host(view: view)
            _ = try view.inspect()
        }
        let other = TrappingView.self
        """) == [3])
    }

    @Test("a view passed through nested wrappers is followed for every caller, in any order")
    func nestedWrappers() {
        let helpers = """
        func check(_ view: some View) throws {
            ViewHosting.host(view: view)
            _ = try view.inspect()
        }
        func framed(_ v: some View) -> some View { themed(v).frame(width: 10) }
        \(ViewHostingReach.themed)
        """
        let safe = "@Test func safe() throws { let v = SafeView(); try check(framed(v)) }"
        let trapping = "@Test func trapping() throws { let v = TrappingView(); try check(framed(v)) }"
        #expect(ViewHostingReach.lines([helpers, safe, trapping].joined(separator: "\n")) == [3])
        #expect(ViewHostingReach.lines([helpers, trapping, safe].joined(separator: "\n")) == [3])
    }

    @Test("helpers that call each other end, and count every view when they can lead anywhere")
    func recursiveHelpers() {
        let recursive = "func a(_ v: AnyView) -> AnyView { deep ? b(v) : v }; func b(_ v: AnyView) -> AnyView { a(v) }"
        let test = "\n@Test func one() throws { let view = a(AnyView(SafeView()))\nViewHosting.host(view: view)\n"
            + "_ = try view.inspect() }\nlet other = TrappingView.self"
        #expect(ViewHostingReach.lines(recursive + test).isEmpty)
        let names = (0..<12).map { "f\($0)" }
        let tangled = names.map { name in
            "func \(name)(_ v: AnyView) -> AnyView { Group { \(names.map { $0 + "(v)" }.joined(separator: "; ")) } }"
        }
        let tangledTest = test.replacingOccurrences(of: "= a(", with: "= f0(")
        #expect(ViewHostingReach.lines(tangled.joined(separator: "; ") + tangledTest) == [4])
    }

    @Test("a helper that hosts is judged by every view the tests give it", arguments: [
        """
        func check(_ view: some View) throws {
            let view = view.environment(Model()); ViewHosting.host(view: view); _ = try view.inspect()
        }
        @Test func one() throws { try check(TrappingView()) }
        """,
        """
        func check() throws {
            ViewHosting.host(view: sut); _ = try sut.inspect()
        }
        func testOne() throws { sut = AnyView(TrappingView()); try check() }
        var sut: AnyView!
        """,
        """
        func check(_ view: some View) throws {
            ViewHosting.host(view: view); _ = try view.inspect()
        }
        func testOne() throws { try [AnyView(TrappingView())].forEach(check); try check(SafeView()) }
        """,
        """
        func testRendering(of view: some View) throws {
            ViewHosting.host(view: view); _ = try view.inspect()
        }
        func testOne() throws { try testRendering(of: TrappingView()) }
        """,
    ])
    func hostingHelper(source: String) {
        #expect(ViewHostingReach.lines(source) == [2])
    }

    @Test("a view forwarded through two helpers is followed to the test")
    func forwardedParameter() {
        #expect(ViewHostingReach.lines("""
        func check(_ view: some View) throws {
            ViewHosting.host(view: view)
            _ = try view.inspect()
        }
        func checkTwice(_ view: some View) throws { try check(view); try check(view) }
        @Test func one() throws { try checkTwice(TrappingView()) }
        """) == [3])
    }
}
