import Foundation
import SwiftParser
import SwiftProjectLintModels
@testable import SwiftProjectLintRules
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

private func analyze(_ source: String, filePath: String = "ContentView.swift") -> [LintIssue] {
    let visitor = UnreachableEffectClosureVisitor(patternCategory: .testability)
    let syntax = Parser.parse(source: source)
    visitor.setSourceLocationConverter(
        SourceLocationConverter(fileName: filePath, tree: syntax)
    )
    visitor.setFilePath(filePath)
    visitor.walk(syntax)
    return visitor.detectedIssues.filter { $0.ruleName == .unreachableEffectClosure }
}

/// Condition 4: the effect has to have somewhere to be observed from.
///
/// The rule's description makes a testability claim — *"no test can reach its effect … naming it
/// gives the effect one"* — and for a write to the enclosing view's own `@State` that claim is
/// false. `Tests/AppTests/StateSeamHarnessTests.swift` is the measurement: calling the extracted
/// method on an uninstalled view leaves the property unchanged, reading it back through the
/// rendered body shows the same, and firing the button through ViewInspector reaches it no better.
/// The seam a test uses is the button, and the button exists in both forms.
///
/// The same harness shows where the promise *does* hold, which is what these tests pin: `@Binding`
/// writes into storage a test supplies, `@AppStorage` writes straight through to the defaults
/// store, and a member write lands on an object that outlives the view.
@Suite("A write to the view's own @State has no seam to gain")
struct UnreachableEffectClosureViewStateTests {

    // MARK: - Gated

    @Test("a Button writing only the view's own @State is not reported")
    func stateOnlyButtonIsNotReported() {
        let issues = analyze("""
        struct LoginView: View {
            @State private var showingConfig = false

            var body: some View {
                Button("Configure") {
                    showingConfig = true
                }
            }
        }
        """)
        #expect(issues.isEmpty)
    }

    @Test("several @State writes in one body are still gated")
    func multipleStateWritesAreGated() {
        // The corpus shape: an alert's OK button clearing two flags at once.
        let issues = analyze("""
        struct ContentView: View {
            @State private var errorMessage: String?
            @State private var showError = false

            var body: some View {
                Button("OK") {
                    errorMessage = nil
                    showError = false
                }
            }
        }
        """)
        #expect(issues.isEmpty)
    }

    @Test("toggle and compound assignment on @State are gated too")
    func toggleAndCompoundAssignmentAreGated() {
        let issues = analyze("""
        struct ContentView: View {
            @State private var isExpanded = false
            @State private var step = 0

            var body: some View {
                Button("More") {
                    isExpanded.toggle()
                    step += 1
                }
            }
        }
        """)
        #expect(issues.isEmpty)
    }

    @Test("@FocusState is gated on the same measurement")
    func focusStateIsGated() {
        let issues = analyze("""
        struct ContentView: View {
            @FocusState private var focus: Field?

            var body: some View {
                Button("Name") {
                    focus = .name
                }
            }
        }
        """)
        #expect(issues.isEmpty)
    }

    // MARK: - Still reported, because the seam is real

    @Test("a @Binding write is reported — the parent owns the storage")
    func bindingWriteIsReported() throws {
        // A test supplies its own `Binding(get:set:)` and reads the write back, so the extracted
        // method genuinely becomes assertable. Fifteen of the corpus write targets are these.
        let issues = analyze("""
        struct ConfigRow: View {
            @Binding var serverURL: String

            var body: some View {
                Button("Local Development") {
                    serverURL = "http://localhost:8080"
                }
            }
        }
        """)
        let issue = try #require(issues.first)
        #expect(issue.message.contains("Button"))
    }

    @Test("an @AppStorage write is reported — it lands in the defaults store")
    func appStorageWriteIsReported() {
        let issues = analyze("""
        struct SizeCommands: View {
            @AppStorage("textSizeStep") private var textSizeStep = 0

            var body: some View {
                Button("Larger Text") {
                    textSizeStep = min(textSizeStep + 1, 4)
                }
            }
        }
        """)
        #expect(issues.count == 1)
    }

    @Test("a member write is reported — the object outlives the view")
    func memberWriteIsReported() {
        let issues = analyze("""
        struct SearchBar: View {
            @Bindable var viewModel: SearchViewModel

            var body: some View {
                Button("Clear") {
                    viewModel.searchQuery = ""
                    viewModel.searchResults = []
                }
            }
        }
        """)
        #expect(issues.count == 1)
    }

    @Test("one non-@State write anywhere keeps the whole finding")
    func mixedBodyIsReported() {
        // The gate's claim is about the *only* thing the body does, so a body that clears a flag
        // and also touches a model is not gated. Under-gating is the safe direction here.
        let issues = analyze("""
        struct ContentView: View {
            @State private var showingSheet = false
            let viewModel: ViewModel

            var body: some View {
                Button("Apply") {
                    showingSheet = false
                    viewModel.apply()
                    viewModel.dirty = true
                }
            }
        }
        """)
        #expect(issues.count == 1)
    }

    @Test("a body of nothing but mutating calls is reported")
    func mutatingCallsAloneAreReported() {
        // A call to one of the standard library's mutating methods is a write, as an assignment is.
        // As in the next test, syntax can't tell whether `items` is a value the view owns or an
        // object it references, so the finding is kept.
        let issues = analyze("""
        struct ContentView: View {
            @State private var items: [Int] = []

            var body: some View {
                Button("Add") {
                    items.append(1)
                    items.append(2)
                }
            }
        }
        """)
        #expect(issues.count == 1)
    }

    @Test("comparing a captured object is not a write", arguments: ["===", "!=="])
    func identityComparisonIsNotAWrite(oper: String) {
        let issues = analyze("""
        struct ContentView: View {
            let viewModel: ViewModel

            var body: some View {
                Button("Open") {
                    let isSame = viewModel.selected \(oper) viewModel.current
                    open(isSame)
                }
            }
        }
        """)
        #expect(issues.isEmpty)
    }

    @Test("a mutating call beside an assignment disqualifies the gate")
    func mutatingCallBesideAnAssignmentIsReported() {
        // Where the disqualifier is reachable. Whether `items` is a value the view owns or an
        // object it merely references cannot be told from syntax, so the finding is kept.
        let issues = analyze("""
        struct ContentView: View {
            @State private var isAdding = false
            @State private var items: [Int] = []

            var body: some View {
                Button("Add") {
                    isAdding = false
                    items.append(1)
                }
            }
        }
        """)
        #expect(issues.count == 1)
    }

    // MARK: - Per type, not per file

    @Test("the same name is @State in one view and @Binding in another")
    func stateNamesAreKeyedByType() throws {
        // Two views in one file routinely use the same property name for different storage. A
        // file-wide set would let the first view's `@State private var text` gate the second
        // view's `@Binding var text`, which the harness says is a real seam.
        let issues = analyze("""
        struct OwnerView: View {
            @State private var text = ""

            var body: some View {
                Button("Clear") { text = "" }
            }
        }

        struct ChildView: View {
            @Binding var text: String

            var body: some View {
                Button("Reset") { text = "" }
            }
        }
        """)
        #expect(issues.count == 1)
        let issue = try #require(issues.first)
        #expect(issue.symbol == "body")
    }

    // MARK: - Condition 5: a single store through a setter

    @Test("a single store into a model property is not reported")
    func singleStoreThroughASetterIsNotReported() {
        // The property is readable, so a test asserts on this effect today with no extraction.
        // Condition 3 exempts a single call because a call is a named seam; a member assignment
        // is a call to a named setter.
        let issues = analyze("""
        struct SortMenu: View {
            let viewModel: InspectorViewModel

            var body: some View {
                Button("Severity") {
                    viewModel.sortOption = option
                }
            }
        }
        """)
        #expect(issues.isEmpty)
    }

    @Test("a store whose right-hand side computes is still reported")
    func computedRightHandSideIsReported() {
        // The rule's own motivating shape. `hitNode(at:)` is computation the closure owns and
        // nothing else can reach, which is exactly what naming it makes assertable.
        let issues = analyze("""
        struct Canvas: View {
            let viewport: Viewport

            var body: some View {
                Rectangle().onHover { _ in
                    viewport.hoveredNodeId = hitNode(at: location)?.id
                }
            }
        }
        """)
        #expect(issues.count == 1)
    }

    @Test("two stores that must happen together are still reported")
    func twoStoresAreReported() {
        // One write is plumbing; two writes that belong together are a contract worth naming, and
        // `clearSearch()` on the model is a sentence a test can state.
        let issues = analyze("""
        struct SearchBar: View {
            let viewModel: SearchViewModel

            var body: some View {
                Button("Clear") {
                    viewModel.searchQuery = ""
                    viewModel.searchResults = []
                }
            }
        }
        """)
        #expect(issues.count == 1)
    }

    @Test("a bare assignment is not a store through a setter")
    func bareAssignmentIsStillReported() {
        // `serverURL = "http://localhost:8080"` writes a `@Binding`, whose storage the parent owns
        // and a test supplies. There is no member setter being named here, and the literal is a
        // fact only this closure knows — so it keeps reporting.
        let issues = analyze("""
        struct QuickSetup: View {
            @Binding var serverURL: String

            var body: some View {
                Button("Local Development") {
                    serverURL = "http://localhost:8080"
                }
            }
        }
        """)
        #expect(issues.count == 1)
    }
}
