import SwiftParser
import SwiftProjectLintModels
@testable import SwiftProjectLintRules
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

/// An extension sees the extended type's generic parameters, or the protocol's associated types, and declares none of
/// them. The declaration is usually in another file, so a pre-scan finds it: `PlaceholderTypeCatalog`.
@Suite("A placeholder named in an extension is not reported as a concrete type")
struct ConcreteTypeUsageExtensionTests {

    /// The lines reported in `source`, with `otherFiles` known from the pre-scan.
    private func lines(_ source: String, otherFiles: [String] = []) -> [Int] {
        let visitor = ConcreteTypeUsageVisitor(patternCategory: .architecture)
        let syntax = Parser.parse(source: source)
        if otherFiles.isEmpty == false {
            visitor.knownPlaceholderTypes = .build(from: [syntax] + otherFiles.map { Parser.parse(source: $0) })
        }
        visitor.setSourceLocationConverter(SourceLocationConverter(fileName: "Subject.swift", tree: syntax))
        visitor.setFilePath("Subject.swift")
        visitor.walk(syntax)
        return visitor.detectedIssues.filter { $0.ruleName == .concreteTypeUsage }.map(\.lineNumber)
    }

    @Test("a generic parameter and an associated type, declared in the same file")
    func sameFile() {
        #expect(lines("""
        struct FileMiddleware<Provider: FileProvider> { }
        extension FileMiddleware {
            func serve(from provider: Provider) { }
        }
        protocol ApplicationTester {
            associatedtype Client: TestClientProtocol
        }
        extension ApplicationTester {
            func reset(_ client: Client) { }
        }
        """).isEmpty)
    }

    @Test("the same, declared in another file")
    func anotherFile() {
        let source = """
        extension FileMiddleware {
            func serve(from provider: Provider) { }
            struct Request { let provider: Provider }
        }
        extension ApplicationTester {
            func reset(_ client: Client) { }
        }
        """
        #expect(lines(source, otherFiles: [
            "struct FileMiddleware<Provider: FileProvider> { }",
            "protocol ApplicationTester { associatedtype Client: TestClientProtocol }",
        ]).isEmpty)
        // Without those files, nothing says that the names are placeholders.
        #expect(lines(source, otherFiles: ["struct Unrelated { }"]) == [2, 3, 6])
    }

    @Test("an extension of a nested type sees the outer type's parameters, and a module's name is skipped")
    func qualifiedNames() {
        let router = "struct Router<Handler: RouteHandling> { struct Route { } }"
        #expect(lines("extension Router.Route { func run(_ handler: Handler) { } }", otherFiles: [router]).isEmpty)
        #expect(lines("extension Web.Router { func run(_ handler: Handler) { } }", otherFiles: [router]).isEmpty)
    }

    @Test("a protocol sees the associated types of the ones it refines")
    func refinedProtocol() {
        let source = """
        protocol LiveTester: ApplicationTester {
            var client: Client { get }
        }
        extension LiveTester {
            func reset(_ client: Client) { }
        }
        """
        let base = "protocol ApplicationTester { associatedtype Client: TestClientProtocol }"
        #expect(lines(source, otherFiles: [base]).isEmpty)
    }

    @Test("an associated type behind #if counts")
    func conditionalAssociatedType() {
        #expect(lines("""
        protocol ApplicationTester {
            #if canImport(Network)
            associatedtype Client: TestClientProtocol
            #endif
            func run(with client: Client)
        }
        extension ApplicationTester {
            func reset(_ client: Client) { }
        }
        """).isEmpty)
    }

    @Test("a protocol reached through a composition or `where Self:` adds its associated types")
    func otherWaysToRefine() {
        let tester = "protocol Tester { associatedtype Client: TestClientProtocol }"
        for header in [
            "protocol Both: Tester & Sendable { }; extension Both",
            "protocol Both where Self: Tester { }; extension Both",
            "protocol Resetting { }; extension Resetting where Self: Tester",
            "extension Resetting where Self: Tester & Sendable",
            "typealias Both = Tester & Sendable; protocol Third: Both { }; extension Third",
            "typealias Both = Tester & Sendable; extension Both",
            "typealias Both = Tester & Sendable; extension Resetting where Self: Both",
        ] {
            let source = header + " { func reset(_ client: Client) { } }"
            #expect(lines(source, otherFiles: [tester]).isEmpty, "\(header)")
        }
        let unrelated = "extension Resetting where Self: Sendable { func reset(_ client: Client) { } }"
        #expect(lines(unrelated, otherFiles: [tester]) == [1])
    }

    @Test("an extension through an alias of a generic type sees its parameters")
    func aliasOfGenericType() {
        let declarations = "struct Middleware<Provider: FileProvider> { }; typealias Local = Middleware<Disk>"
        #expect(lines("extension Local { func serve(from p: Provider) { } }", otherFiles: [declarations]).isEmpty)
    }

    // MARK: - Negative controls

    @Test("an extension of another type still reports the name")
    func anotherTypesExtension() {
        #expect(lines("""
        struct FileMiddleware<Provider: FileProvider> { }
        struct StaticSite { }
        extension StaticSite {
            func serve(from provider: Provider) { }
        }
        """) == [4])
    }

    @Test("a conforming type's extension still reports the type it bound")
    func conformingTypesExtension() {
        #expect(lines("""
        protocol ApplicationTester { associatedtype Client: TestClientProtocol }
        struct LiveTester: ApplicationTester { typealias Client = HTTPTestClient }
        extension LiveTester {
            func reset(_ client: Client) { }
        }
        """) == [4])
    }

    // Type-checked with `swiftc`: the name is the nested type's in the first, and the parameter's in the second.
    @Test("a type nested closer hides the parameter, and a type's own parameter hides its nested type")
    func shadowing() {
        #expect(lines("""
        struct Outer<Provider: FileProvider> { struct Inner { final class Provider { } } }
        extension Outer.Inner {
            func serve(from provider: Provider) { }
        }
        """) == [3])
        #expect(lines("""
        struct Outer<Provider: FileProvider> { final class Provider { } }
        extension Outer {
            func serve(from provider: Provider) { }
        }
        """).isEmpty)
    }

    @Test("a concrete type in a generic type's extension is still reported")
    func concreteTypeInExtension() {
        #expect(lines("""
        struct FileMiddleware<Provider: FileProvider> { }
        extension FileMiddleware {
            func log(to store: SessionStore) { }
        }
        """) == [3])
    }
}
