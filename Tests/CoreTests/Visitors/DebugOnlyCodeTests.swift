import SwiftParser
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

/// `isInDebugOnlyCode`: whether a node is in a branch that is compiled only when `DEBUG` is set.
@Suite
struct DebugOnlyCodeTests {

    /// The names of the functions called in debug-only code.
    private static func debugOnlyCalls(in source: String) -> [String] {
        final class Finder: SyntaxVisitor {
            var names: [String] = []

            override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
                if node.isInDebugOnlyCode { names.append(node.calledExpression.trimmedDescription) }
                return .visitChildren
            }
        }
        let finder = Finder(viewMode: .sourceAccurate)
        finder.walk(Parser.parse(source: source))
        return finder.names
    }

    // MARK: - One #if and its #else

    struct Branches: Sendable, CustomTestStringConvertible {
        let condition: String
        /// Which of `first()`, under the condition, and `second()`, in the `#else`, are debug-only.
        let debugOnly: [String]
        var testDescription: String { condition }
    }

    @Test(arguments: [
        Branches(condition: "DEBUG", debugOnly: ["first"]),
        Branches(condition: "(DEBUG)", debugOnly: ["first"]),
        Branches(condition: "!DEBUG", debugOnly: ["second"]),
        Branches(condition: "!(!DEBUG)", debugOnly: ["first"]),
        Branches(condition: "DEBUG && os(iOS)", debugOnly: ["first"]),
        Branches(condition: "canImport(UIKit) && DEBUG && swift(>=6)", debugOnly: ["first"]),
        Branches(condition: "!DEBUG || os(iOS)", debugOnly: ["second"]),
        Branches(condition: "!(os(iOS) && DEBUG)", debugOnly: ["second"]),
        Branches(condition: "DEBUG && A || DEBUG && B", debugOnly: ["first"]),
        // Another build can compile either branch.
        Branches(condition: "DEBUG || BETA", debugOnly: []),
        Branches(condition: "!DEBUG && swift(>=6)", debugOnly: []),
        Branches(condition: "A || B && DEBUG", debugOnly: []),
        Branches(condition: "os(iOS)", debugOnly: []),
        // A name with DEBUG in it is another flag.
        Branches(condition: "DEBUG_MENU", debugOnly: []),
        Branches(condition: "RELEASE", debugOnly: []),
    ])
    func branches(_ branches: Branches) {
        let source = """
        #if \(branches.condition)
        first()
        #else
        second()
        #endif
        outside()
        """
        #expect(Self.debugOnlyCalls(in: source) == branches.debugOnly)
    }

    // MARK: - Shape

    @Test("an #elseif is judged by its own condition and those before it")
    func elseif() {
        let source = """
        #if os(iOS)
        phone()
        #elseif DEBUG
        debug()
        #elseif !DEBUG
        release()
        #else
        neither()
        #endif
        """
        // No build compiles neither(). It comes after `!DEBUG`, so it counts as debug-only.
        #expect(Self.debugOnlyCalls(in: source) == ["debug", "neither"])
    }

    @Test("a nested #if doesn't end the branch around it")
    func nested() {
        let source = """
        #if DEBUG
        before()
        #if PHONE
        inner()
        #else
        innerElse()
        #endif
        after()
        #else
        #if PHONE
        release()
        #endif
        #endif
        """
        #expect(Self.debugOnlyCalls(in: source) == ["before", "inner", "innerElse", "after"])
    }

    @Test("a branch deep in a declaration counts, and the code around it doesn't")
    func insideDeclarations() {
        let source = """
        struct Screen {
            func load() {
                always()
                #if DEBUG
                items.forEach { item in debug(item) }
                #endif
            }
        }
        """
        #expect(Self.debugOnlyCalls(in: source) == ["items.forEach", "debug"])
    }

    @Test("in a chain of modifiers, only the modifiers in the branch count")
    func postfix() {
        let source = """
        text()
            #if DEBUG
            .border(red())
            #else
            .border(clear())
            #endif
        """
        let calls = Self.debugOnlyCalls(in: source)
        #expect(calls.contains("red"))
        #expect(calls.contains("clear") == false)
        #expect(calls.contains("text") == false)
    }

    @Test("a condition isn't code in its own branch")
    func condition() {
        let source = """
        #if DEBUG && canImport(UIKit)
        first()
        #endif
        """
        #expect(Self.debugOnlyCalls(in: source) == ["first"])
    }

    // MARK: - Against every build

    /// An `#if` condition over three flags, which can be evaluated for a build.
    indirect enum Condition {
        case flag(String)
        case not(Self)
        case both(Self, Self)
        case either(Self, Self)

        var source: String {
            switch self {
            case .flag(let name): name
            case .not(let operand): "!(\(operand.source))"

            // No parentheses round an `&&`, so that precedence is tested too.
            case let .both(left, right): "\(left.operand) && \(right.operand)"
            case let .either(left, right): "\(left.source) || \(right.source)"
            }
        }

        private var operand: String {
            if case .either = self { "(\(source))" } else { source }
        }

        func holds(in build: Set<String>) -> Bool {
            switch self {
            case .flag(let name): build.contains(name)
            case .not(let operand): operand.holds(in: build) == false
            case let .both(left, right): left.holds(in: build) && right.holds(in: build)
            case let .either(left, right): left.holds(in: build) || right.holds(in: build)
            }
        }

        static func all(depth: Int) -> [Self] {
            let flags = ["DEBUG", "A", "B"].map(Self.flag)
            guard depth > 0 else { return flags }
            let smaller = all(depth: depth - 1)
            return flags
                + smaller.map(Self.not)
                + smaller.flatMap { left in smaller.flatMap { [.both(left, $0), .either(left, $0)] } }
        }
    }

    /// Code called debug-only is hidden from five rules, so this must never be said of a branch
    /// that a build without `DEBUG` compiles.
    @Test("no branch that a build without DEBUG compiles is called debug-only")
    func neverHidesReleaseCode() {
        let releases: [Set<String>] = [[], ["A"], ["B"], ["A", "B"]]
        let conditions = Condition.all(depth: 2)
        var checked = 0
        for condition in conditions {
            let calls = Self.debugOnlyCalls(in: "#if \(condition.source)\nfirst()\n#else\nsecond()\n#endif")
            let shipsFirst = releases.contains { condition.holds(in: $0) }
            let shipsSecond = releases.contains { condition.holds(in: $0) == false }
            if calls.contains("first"), shipsFirst { Issue.record("#if \(condition.source) hides its branch") }
            if calls.contains("second"), shipsSecond { Issue.record("#if \(condition.source) hides its #else") }
            checked += calls.count
        }
        // The check would pass for an answer that is always no.
        #expect(checked > 100)
    }
}
