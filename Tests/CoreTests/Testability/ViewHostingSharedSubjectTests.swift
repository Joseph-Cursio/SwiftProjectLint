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
