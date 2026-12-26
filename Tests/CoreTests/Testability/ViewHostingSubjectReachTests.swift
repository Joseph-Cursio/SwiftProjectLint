import Testing

/// Which view a test hosts, when the file's tests use several. `TrappingView` reads `@Environment(SomeType.self)`;
/// `SafeView` doesn't.
@Suite
struct ViewHostingSubjectReachTests {

    @Test("a safe test beside a trapping one is not reported")
    func safeTestBesideTrappingTest() {
        #expect(ViewHostingReach.lines("""
        struct ViewTests {
            @Test func safe() throws {
                let view = SafeView()
                ViewHosting.host(view: view)
                _ = try view.inspect()
            }
            @Test func trapping() throws {
                let view = TrappingView().environment(Model())
                ViewHosting.host(view: view)
                _ = try view.inspect()
            }
        }
        """) == [10])
    }

    @Test("each test goes by the helper it uses, at any depth")
    func helpers() {
        #expect(ViewHostingReach.lines("""
        struct ViewTests {
            func makeSafe() -> some View { SafeView() }
            func makeTrapping() -> some View { wrapped() }
            func wrapped() -> some View { VStack { TrappingView() } }
            @Test func safe() throws {
                let view = makeSafe()
                ViewHosting.host(view: view)
                _ = try view.inspect()
            }
            @Test func trapping() throws {
                let view = makeTrapping()
                ViewHosting.host(view: view)
                _ = try view.inspect()
            }
        }
        """) == [13])
    }

    @Test("a wrapper type declared in the file counts for what it holds")
    func wrapperType() {
        #expect(ViewHostingReach.lines("""
        struct Host: View { var body: some View { TrappingView() } }
        func test() throws {
            let view = Host()
            ViewHosting.host(view: view)
            _ = try view.inspect()
        }
        """) == [5])
    }

    @Test("a subject set in setUp() counts, from its type or from what it is set to", arguments: [
        ("var sut: TrappingView!", "sut = .init()"),
        ("var sut: AnyView!", "sut = AnyView(TrappingView())"),
        ("var sut: AnyView!", "self.sut = AnyView(TrappingView())"),
        ("var sut: AnyView!", "let view = TrappingView().environment(Model()); sut = AnyView(view)"),
    ])
    func setUp(property: String, assignment: String) {
        #expect(ViewHostingReach.lines("""
        final class ViewTests: XCTestCase {
            \(property)
            override func setUp() { \(assignment) }
            func testSubject() throws {
                ViewHosting.host(view: sut)
                _ = try sut.inspect()
            }
            func testOther() throws {
                let view = SafeView()
                ViewHosting.host(view: view)
                _ = try view.inspect()
            }
        }
        """) == [6])
    }

    @Test("a helper that hosts what it is given is reported for the views passed to it")
    func hostingHelper() {
        let helper = """
        func check(_ view: some View) throws {
            ViewHosting.host(view: view)
            _ = try view.inspect()
        }
        """
        #expect(ViewHostingReach.lines(helper + "\n@Test func one() throws { try check(TrappingView()) }") == [3])
        #expect(ViewHostingReach.lines(helper + """

        @Test func one() throws { try check(SafeView()) }
        @Test func two() throws { _ = TrappingView.self }
        """).isEmpty)
    }

    @Test("a parameterized test goes by its arguments")
    func parameterizedTest() {
        let body = """
        (view: AnyView) throws {
            ViewHosting.host(view: view)
            _ = try view.inspect()
        }
        let other = TrappingView()
        """
        #expect(ViewHostingReach.lines("@Test(arguments: [AnyView(TrappingView())]) func each" + body) == [3])
        #expect(ViewHostingReach.lines("@Test(arguments: [AnyView(SafeView())]) func each" + body).isEmpty)
    }

    @Test("a subject from outside the file counts every view the file names", arguments: [
        "let view = makeSubject()",
        "let view = Fixtures.makeSubject().padding()",
        "let view = AnyView(makeSubject())",
        "let view = try! await sut",
        "let view = self.sut",
        "let view = Fixtures().makeSubject()",
        "let view = fixtures.makeSubject()",
        "let view = subject()",
        "let view = prepared",
        "let view = try XCTUnwrap(Fixtures.makeSubject())",
        "let fixture = ScreenFixture(); let view = fixture.screen",
        "let view = { let made = Fixtures.makeSubject(); return made }()",
        "let render: () -> AnyView = { Fixtures.makeSubject() }; let view = render()",
        "let screens = [\"a\": Fixtures.makeSubject()]; let view = try XCTUnwrap(screens[\"a\"])",
        "let view = [1].map { _ in Fixtures.makeSubject() }[0]",
        "var view = AnyView(EmptyView()); prepare(&view)",
        "let view = GeometryReader { _ in Fixtures.makeSubject() }",
        "let view = lazily",
        "let view = try #require(Fixtures.makeSubject())",
    ])
    func subjectFromOutside(subject: String) {
        #expect(ViewHostingReach.lines("""
        func test() throws {
            \(subject)
            ViewHosting.host(view: view)
            _ = try view.inspect()
        }
        func testOther() { _ = TrappingView.self }
        let fixtures = Fixtures()
        func subject() -> some View { makeSubject() }
        var prepared: AnyView!
        lazy var lazily: AnyView = { Fixtures.makeSubject() }()
        func setUp() { prepared = AnyView(makeSubject()) }
        """) == [4])
    }

    /// A file whose first test hosts `subject`, and whose second one hosts a view that traps.
    private func linesOfSafeTest(_ subject: String, helpers: String = "") -> [Int] {
        ViewHostingReach.lines("""
        struct ViewTests {
            @Test func safe() throws {
                \(subject)
                ViewHosting.host(view: view)
                _ = try view.inspect()
            }
            @Test func trapping() throws {
                let view = TrappingView().environment(makeModel(name: "b"))
                _ = try title(in: view)
            }
            func makeModel(name: String) -> Model { Model(name: name) }
            func title(in view: some View) throws -> String { try view.inspect().find(ViewType.Text.self).string() }
            \(helpers)
        }
        """)
    }

    @Test("a helper that both tests use doesn't join them", arguments: [
        "let model = makeModel(name: \"a\"); let view = SafeView().id(model.id)",
        "let view = SafeView(model: makeModel(name: \"a\"))",
        "let view = SafeView(); _ = try title(in: view)",
    ])
    func sharedHelper(subject: String) {
        #expect(linesOfSafeTest(subject).isEmpty)
    }

    @Test("a safe view built within the file, however it is spelled", arguments: [
        ("let view = Self.makeSafe()", "static func makeSafe() -> some View { SafeView() }"),
        ("let (view, _) = makeSafe()", "func makeSafe() -> (SafeView, Int) { (SafeView(), 1) }"),
        ("func make() -> some View { SafeView() }; let view = make()", ""),
        ("let view = SafeView { item in Text(item) }", ""),
        ("let view = SafeView(model: modelFromAnotherFile)", ""),
        ("var view = SafeView(); view.style = styleFromAnotherFile", ""),
        ("let view = SafeView(); ViewHosting.host(view: view, size: sizeFromAnotherFile)", ""),
        ("let view = try XCTUnwrap(SafeView())", ""),
        ("var view = AnyView(SafeView()); if dark { view = AnyView(view.padding()) }", ""),
        ("let view = await MainActor.run { SafeView() }", ""),
        ("let view = makeSUT()", "func makeSUT() -> AnyView { let sut = SafeView(); track(sut); return AnyView(sut) }"),
        ("let view = typed()", "func typed() -> SafeView { makeElsewhere() }"),
        ("for view in [SafeView(), SafeView()] { }", ""),
        ("let view = configured", "let configured: AnyView = { let made = SafeView(); return AnyView(made) }()"),
        ("let view = VStack(spacing: gapFromAnotherFile) { SafeView() }", ""),
        ("let view = [1, 2].map { SafeView(id: $0) }[0]", ""),
        ("let view = SafeView().padding() as! AnyView", ""),
        ("let fixture = Fixture(); let view = fixture.screen", "struct Fixture { let screen = SafeView() }"),
        ("let view = themed(SafeView())", ViewHostingReach.themed),
        (
            "let view = twice(SafeView())",
            "func twice(_ v: some View) -> some View { themed(themed(v)) }; \(ViewHostingReach.themed)"
        ),
        (
            "let view = wrap { SafeView() }",
            "func wrap<V: View>(@ViewBuilder _ content: () -> V) -> some View { content() }"
        ),
        ("let view = isWide ? SafeView() : SafeView(isWide: false)", ""),
        ("let view = narrow", "var narrow: some View { if isWide { SafeView() } else { SafeView().padding() } }"),
    ])
    func safeViewWithinTheFile(subject: String, helper: String) {
        #expect(linesOfSafeTest(subject, helpers: helper).isEmpty)
    }
}
