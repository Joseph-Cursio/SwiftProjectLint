import PropertyBased
@testable import SwiftProjectLintConfig
import Testing

/// A `Package.swift` means the same thing whichever line ending it uses.
///
/// `ManifestText` walks `Character`s, and `"\r\n"` is one `Character`, unequal to `"\n"`. A `//`
/// comment in a CRLF manifest therefore never ended, and since a manifest opens with
/// `// swift-tools-version`, nothing in it was read.
@Suite
struct ManifestLineEndingTests {

    private static func withCRLF(_ text: String) -> String {
        text.replacing("\n", with: "\r\n")
    }

    private static func declarations(in text: String) -> [String] {
        ManifestText.topLevelDeclarations(in: text).map { "\($0.name):\($0.value.replacing("\r\n", with: "\n"))" }
    }

    @Test("finds the default isolation after a line comment", arguments: ["\n", "\r\n", "\r"])
    func readsPastLineComments(ending: String) {
        let manifest = [
            "// swift-tools-version: 6.2",
            "import PackageDescription",
            "",
            "let uiSettings: [SwiftSetting] = [ // shared by the UI targets",
            "    .defaultIsolation(MainActor.self),",
            "]",
            "let package = Package(name: \"Demo\", targets: [",
            "    .executableTarget(name: \"App\", swiftSettings: uiSettings),",
            "    // .target(name: \"Old\", swiftSettings: uiSettings),",
            "    .target(name: \"Core\"),",
            "])",
        ].joined(separator: ending)

        #expect(DefaultIsolationDetector.targetPaths(manifest: manifest) == ["Sources/App/"])
    }

    /// The scanner doesn't know raw strings, so it reads the `\"` in `#"C:\"#` as an escaped quote.
    /// The end of the line is what stops it from taking the rest of the manifest for a string.
    @Test("an unclosed string ends with its line", arguments: ["\n", "\r\n", "\r"])
    func unclosedStringEndsWithItsLine(ending: String) {
        let manifest = [
            ##"let root = #"C:\"#"##,
            "let package = Package(name: \"Demo\", targets: [",
            "    // .target(name: \"Old\", swiftSettings: [.defaultIsolation(MainActor.self)]),",
            "    .target(name: \"UI\", swiftSettings: [.defaultIsolation(MainActor.self)]),",
            "])",
        ].joined(separator: ending)

        #expect(DefaultIsolationDetector.targetPaths(manifest: manifest) == ["Sources/UI/"])
    }

    @Test("a declaration with no type or value ends with its line", arguments: ["\n", "\r\n", "\r"])
    func bareDeclarationEndsWithItsLine(ending: String) {
        let manifest = ["let first // set below", "first = 1", "let second = 2"].joined(separator: ending)
        let code = ManifestText.strippingComments(manifest)

        #expect(ManifestText.topLevelDeclarations(in: code).map(\.name) == ["second"])
    }

    /// Swift ends a line only at `\n` and `\r`. `Character.isNewline` is wider than that.
    @Test("other Unicode line breaks do not end a comment", arguments: ["\u{2028}", "\u{85}", "\u{0C}"])
    func otherLineBreaksStayInTheComment(separator: String) {
        #expect(ManifestText.strippingComments("// one\(separator)two\nlet value = 1") == "\nlet value = 1")
    }

    private static let sourceGen = Gen<String?>
        .element(of: [
            "let ", "var ", "name", " = ", ": ", "(", ")", "\n", "\n",
            "\"", "\"\"\"", "\\", "#", "//", "/*", "*/",
        ])
        .map { $0 ?? "\n" }
        .array(of: 0...30)
        .map { $0.joined() }

    private func expectSameReading(of source: String) {
        let stripped = ManifestText.strippingComments(source)
        #expect(ManifestText.strippingComments(Self.withCRLF(source)) == Self.withCRLF(stripped))
        #expect(Self.declarations(in: Self.withCRLF(source)) == Self.declarations(in: source))
    }

    @Test("any text reads the same with either line ending")
    func readsTheSameWithEitherLineEnding() async {
        await propertyCheck(count: 300, input: Self.sourceGen) { expectSameReading(of: $0) }
    }

    /// Random text rarely reaches two of the four places a line ending matters. Between them these
    /// reach all four: putting any one back makes at least one of these read differently.
    @Test("text that depends on one line ending reads the same", arguments: [
        "var name\"\n = ",
        "\\\"\nlet name\"//\" = /*(\\name(\"",
        "let name*//*\n = /*#",
    ])
    func readsKnownSamplesTheSame(source: String) {
        expectSameReading(of: source)
    }
}
