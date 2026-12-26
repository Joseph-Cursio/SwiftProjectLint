import Foundation
import SwiftProjectLintConfig
import SwiftProjectLintModels
import Testing

@Suite("LintConfigurationWriter")
struct LintConfigurationWriterTests {

    // MARK: - Helpers

    private func writtenContent(_ config: LintConfiguration) throws -> String {
        let tempFile = NSTemporaryDirectory() + "writer-test-\(UUID().uuidString).yml"
        LintConfigurationWriter.write(config, to: tempFile)
        defer { try? FileManager.default.removeItem(atPath: tempFile) }
        return try String(contentsOfFile: tempFile, encoding: .utf8)
    }

    // MARK: - Individual Sections

    @Test("writes disabled_rules section")
    func writesDisabledRules() throws {
        let config = LintConfiguration(
            disabledRules: [.magicNumber, .printStatement]
        )
        let content = try writtenContent(config)
        #expect(content.contains("disabled_rules:"))
        #expect(content.contains("\"Magic Number\""))
        #expect(content.contains("\"Print Statement\""))
    }

    @Test("writes enabled_only section")
    func writesEnabledOnly() throws {
        let config = LintConfiguration(
            enabledOnlyRules: [.forceTry, .forceUnwrap]
        )
        let content = try writtenContent(config)
        #expect(content.contains("enabled_only:"))
        #expect(content.contains("\"Force Try\""))
        #expect(content.contains("\"Force Unwrap\""))
        // Should not contain disabled_rules since none were set
        #expect(content.contains("disabled_rules:") == false)
    }

    @Test("writes excluded_paths section")
    func writesExcludedPaths() throws {
        let config = LintConfiguration(
            excludedPaths: ["Tests/", "Generated/"]
        )
        let content = try writtenContent(config)
        #expect(content.contains("excluded_paths:"))
        #expect(content.contains("\"Tests/\""))
        #expect(content.contains("\"Generated/\""))
    }

    @Test("writes per-rule severity overrides")
    func writesRuleSeverityOverride() throws {
        let config = LintConfiguration(
            ruleOverrides: [
                .magicNumber: .init(severity: .info)
            ]
        )
        let content = try writtenContent(config)
        #expect(content.contains("rules:"))
        #expect(content.contains("\"Magic Number\":"))
        #expect(content.contains("severity: info"))
    }

    @Test("writes per-rule excluded_paths overrides")
    func writesRuleExcludedPathsOverride() throws {
        let config = LintConfiguration(
            ruleOverrides: [
                .printStatement: .init(excludedPaths: ["Tests/", "Scripts/"])
            ]
        )
        let content = try writtenContent(config)
        #expect(content.contains("rules:"))
        #expect(content.contains("\"Print Statement\":"))
        #expect(content.contains("excluded_paths:"))
        #expect(content.contains("\"Tests/\""))
        #expect(content.contains("\"Scripts/\""))
    }

    @Test("writes severity with all three values",
          arguments: [
              (IssueSeverity.error, "error"),
              (IssueSeverity.warning, "warning"),
              (IssueSeverity.info, "info"),
          ])
    func writesSeverityValues(severity: IssueSeverity, expected: String) throws {
        let config = LintConfiguration(
            ruleOverrides: [.magicNumber: .init(severity: severity)]
        )
        let content = try writtenContent(config)
        #expect(content.contains("severity: \(expected)"))
    }

    @Test("skips individual rule entry with neither severity nor excluded_paths")
    func skipsEmptyOverride() throws {
        let config = LintConfiguration(
            ruleOverrides: [.magicNumber: .init()]
        )
        let content = try writtenContent(config)
        // The individual rule entry is skipped (no "Magic Number":) even though the rules: header exists
        #expect(content.contains("\"Magic Number\":") == false)
    }

    // MARK: - Combined Config

    @Test("writes combined config with multiple sections")
    func writesCombinedConfig() throws {
        let config = LintConfiguration(
            disabledRules: [.printStatement],
            excludedPaths: ["Generated/"],
            ruleOverrides: [
                .magicNumber: .init(severity: .info, excludedPaths: ["Tests/"])
            ]
        )
        let content = try writtenContent(config)
        #expect(content.contains("disabled_rules:"))
        #expect(content.contains("excluded_paths:"))
        #expect(content.contains("rules:"))
        #expect(content.contains("severity: info"))
    }

    @Test("writes empty config as empty string")
    func writesEmptyConfig() throws {
        let config = LintConfiguration.default
        let content = try writtenContent(config)
        #expect(content.isEmpty)
    }

    // MARK: - Round-trip

    @Test("round-trip: write then load produces equivalent config for disabled_rules")
    func roundTripDisabledRules() {
        let original = LintConfiguration(
            disabledRules: [.forceTry, .forceUnwrap, .magicNumber]
        )
        let tempFile = NSTemporaryDirectory() + "roundtrip-\(UUID().uuidString).yml"
        defer { try? FileManager.default.removeItem(atPath: tempFile) }

        LintConfigurationWriter.write(original, to: tempFile)
        let loaded = LintConfigurationLoader.load(from: tempFile)

        #expect(loaded.disabledRules == original.disabledRules)
    }

    @Test("round-trip: write then load produces equivalent config for enabled_only")
    func roundTripEnabledOnly() {
        let original = LintConfiguration(
            enabledOnlyRules: [.hardcodedSecret, .unsafeURL]
        )
        let tempFile = NSTemporaryDirectory() + "roundtrip-\(UUID().uuidString).yml"
        defer { try? FileManager.default.removeItem(atPath: tempFile) }

        LintConfigurationWriter.write(original, to: tempFile)
        let loaded = LintConfigurationLoader.load(from: tempFile)

        #expect(loaded.enabledOnlyRules == original.enabledOnlyRules)
    }

    @Test("round-trip: write then load produces equivalent config for excluded_paths")
    func roundTripExcludedPaths() {
        let original = LintConfiguration(
            excludedPaths: ["Tests/", "Generated/", "Vendor/"]
        )
        let tempFile = NSTemporaryDirectory() + "roundtrip-\(UUID().uuidString).yml"
        defer { try? FileManager.default.removeItem(atPath: tempFile) }

        LintConfigurationWriter.write(original, to: tempFile)
        let loaded = LintConfigurationLoader.load(from: tempFile)

        #expect(loaded.excludedPaths == original.excludedPaths)
    }

    @Test("round-trip: write then load preserves rule overrides")
    func roundTripRuleOverrides() {
        let original = LintConfiguration(
            ruleOverrides: [
                .magicNumber: .init(severity: .info, excludedPaths: ["Tests/"]),
                .printStatement: .init(severity: .error),
            ]
        )
        let tempFile = NSTemporaryDirectory() + "roundtrip-\(UUID().uuidString).yml"
        defer { try? FileManager.default.removeItem(atPath: tempFile) }

        LintConfigurationWriter.write(original, to: tempFile)
        let loaded = LintConfigurationLoader.load(from: tempFile)

        #expect(loaded.ruleOverrides[.magicNumber]?.severity == .info)
        #expect(loaded.ruleOverrides[.magicNumber]?.excludedPaths == ["Tests/"])
        #expect(loaded.ruleOverrides[.printStatement]?.severity == .error)
    }

    @Test("round-trip: full config survives write and reload")
    func roundTripFullConfig() {
        let original = LintConfiguration(
            disabledRules: [.todoComment, .catchWithoutHandling],
            excludedPaths: ["Vendor/"],
            ruleOverrides: [
                .lawOfDemeter: .init(severity: .warning, excludedPaths: ["Views/"])
            ]
        )
        let tempFile = NSTemporaryDirectory() + "roundtrip-\(UUID().uuidString).yml"
        defer { try? FileManager.default.removeItem(atPath: tempFile) }

        LintConfigurationWriter.write(original, to: tempFile)
        let loaded = LintConfigurationLoader.load(from: tempFile)

        #expect(loaded.disabledRules == original.disabledRules)
        #expect(loaded.excludedPaths == original.excludedPaths)
        #expect(loaded.ruleOverrides[.lawOfDemeter]?.severity == .warning)
        #expect(loaded.ruleOverrides[.lawOfDemeter]?.excludedPaths == ["Views/"])
    }

    @Test("rules are written in sorted order")
    func rulesSortedOrder() throws {
        let config = LintConfiguration(
            disabledRules: [.printStatement, .forceTry, .catchWithoutHandling]
        )
        let content = try writtenContent(config)
        let lines = content.components(separatedBy: "\n")
        let ruleLines = lines.filter { $0.contains("- \"") }
            .map { $0.trimmingCharacters(in: .whitespaces) }
        // Sorted alphabetically: Catch Without Handling, Force Try, Print Statement
        #expect(ruleLines.count == 3)
        let first = try #require(ruleLines.first)
        #expect(first.contains("Catch Without Handling"))
        let last = try #require(ruleLines.last)
        #expect(last.contains("Print Statement"))
    }

    private func reloaded(_ config: LintConfiguration) throws -> LintConfiguration {
        let tempFile = NSTemporaryDirectory() + "roundtrip-\(UUID().uuidString).yml"
        defer { try? FileManager.default.removeItem(atPath: tempFile) }
        try LintConfigurationWriter.render(config).write(toFile: tempFile, atomically: true, encoding: .utf8)
        return LintConfigurationLoader.load(from: tempFile)
    }

    @Test("round-trip: write then load preserves every other key")
    func roundTripOtherKeys() throws {
        let loaded = try reloaded(LintConfiguration(
            excludedFilenames: ["Constants.swift", "Deprecations.swift"],
            architecturalLayers: [
                LayerPolicy(name: "core", paths: ["Core/"], allowedImports: [], mayDependOn: []),
                LayerPolicy(
                    name: "domain", paths: ["Domain/", "UseCases/"], forbiddenImports: ["UIKit"],
                    forbiddenTypes: ["URLSession"], allowedImports: ["Foundation"], mayDependOn: ["core"]
                ),
                LayerPolicy(name: "ui: \"new\" #1", paths: ["UI/"]),
            ],
            enabledFrameworkAllowlists: ["Foundation", "Logging"],
            includeNestedPackages: true
        ))
        #expect(loaded.excludedFilenames == ["Constants.swift", "Deprecations.swift"])
        #expect(loaded.enabledFrameworkAllowlists == ["Foundation", "Logging"])
        #expect(loaded.includeNestedPackages)
        #expect(loaded.architecturalLayers.map(\.name) == ["core", "domain", "ui: \"new\" #1"])
        let core = loaded.architecturalLayers[0]
        // An empty allowlist admits nothing, and a missing one admits everything.
        #expect(core.allowedImports?.isEmpty == true)
        #expect(core.mayDependOn?.isEmpty == true)
        let domain = loaded.architecturalLayers[1]
        #expect(domain.paths == ["Domain/", "UseCases/"])
        #expect(domain.forbiddenImports == ["UIKit"])
        #expect(domain.forbiddenTypes == ["URLSession"])
        #expect(domain.allowedImports == ["Foundation"])
        #expect(domain.mayDependOn == ["core"])
        #expect(loaded.architecturalLayers[2].allowedImports == nil)
        #expect(loaded.architecturalLayers[2].mayDependOn == nil)
    }

    @Test("round-trip: an empty list is not a missing one")
    func roundTripEmptyLists() throws {
        let loaded = try reloaded(LintConfiguration(enabledOnlyRules: [], enabledFrameworkAllowlists: []))
        #expect(loaded.enabledOnlyRules?.isEmpty == true)
        #expect(loaded.enabledFrameworkAllowlists?.isEmpty == true)
    }

    @Test("round-trip: quotes, backslashes and line breaks in a pattern")
    func roundTripSpecialCharacters() throws {
        let patterns = [
            #"Old \"Code\"/"#, #"Odd\[1]/*"#, "Tab\tand\nline", "# not a comment", "- x: y", "Icon\r/", "a\r\nb",
            "a \u{2028} b", "a \u{2029} b", "\u{0}\u{1B}\u{7F}\u{85}\u{2028}\u{FEFF}\u{FFFE}",
        ]
        let loaded = try reloaded(LintConfiguration(
            excludedPaths: patterns, ruleOverrides: [.forceTry: .init(excludedPaths: patterns)]
        ))
        #expect(loaded.excludedPaths == patterns)
        #expect(loaded.ruleOverrides[.forceTry]?.excludedPaths == patterns)
    }
}
