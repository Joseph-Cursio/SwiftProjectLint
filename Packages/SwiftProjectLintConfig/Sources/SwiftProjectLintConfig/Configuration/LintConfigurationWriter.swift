import Foundation
import SwiftProjectLintModels

/// Writes a `LintConfiguration` to a YAML file.
public enum LintConfigurationWriter {

    /// Renders the configuration as a YAML string.
    public static func render(_ config: LintConfiguration) -> String {
        var lines: [String] = []

        if !config.disabledRules.isEmpty {
            lines += listLines("disabled_rules", config.disabledRules.map(\.rawValue).sorted()) + [""]
        }
        if let enabledOnly = config.enabledOnlyRules {
            lines += listLines("enabled_only", enabledOnly.map(\.rawValue).sorted()) + [""]
        }
        if !config.excludedPaths.isEmpty {
            lines += listLines("excluded_paths", config.excludedPaths) + [""]
        }
        if !config.excludedFilenames.isEmpty {
            lines += listLines("excluded_filenames", config.excludedFilenames) + [""]
        }
        if config.includeNestedPackages {
            lines += ["include_nested_packages: true", ""]
        }
        if let frameworks = config.enabledFrameworkAllowlists {
            lines += listLines("enabled_framework_allowlists", frameworks.sorted()) + [""]
        }
        lines += layerLines(config.architecturalLayers)
        lines += ruleOverrideLines(config.ruleOverrides)

        return lines.joined(separator: "\n")
    }

    /// `key` with `values` below it. An empty list is written as `[]`: a key with nothing after it is null, which the
    /// loader reads as no list at all, and for some keys the two mean opposite things.
    private static func listLines(_ key: String, _ values: [String], indent: String = "") -> [String] {
        guard !values.isEmpty else { return ["\(indent)\(key): []"] }
        return ["\(indent)\(key):"] + values.map { "\(indent)  - \(quoted($0))" }
    }

    private static func layerLines(_ layers: [LayerPolicy]) -> [String] {
        guard !layers.isEmpty else { return [] }
        var lines = ["architectural_layers:"]
        for layer in layers.sorted(by: { $0.name < $1.name }) {
            lines.append("  \(quoted(layer.name)):")
            lines += listLines("paths", layer.paths, indent: "    ")
            if !layer.forbiddenImports.isEmpty {
                lines += listLines("forbidden_imports", layer.forbiddenImports.sorted(), indent: "    ")
            }
            if !layer.forbiddenTypes.isEmpty {
                lines += listLines("forbidden_types", layer.forbiddenTypes.sorted(), indent: "    ")
            }
            if let allowedImports = layer.allowedImports {
                lines += listLines("allowed_imports", allowedImports.sorted(), indent: "    ")
            }
            if let mayDependOn = layer.mayDependOn {
                lines += listLines("may_depend_on", mayDependOn.sorted(), indent: "    ")
            }
        }
        return lines + [""]
    }

    /// `text` as a double-quoted YAML string. One character that YAML doesn't allow in it would make the whole file
    /// unreadable, so each of those is written as its number.
    private static func quoted(_ text: String) -> String {
        let escaped = text.unicodeScalars.map { scalar -> String in
            switch scalar.value {
            case 0x22, 0x5C:
                return "\\\(scalar)"

            case 0...0x1F, 0x7F...0x9F, 0x2028, 0x2029, 0xFEFF, 0xFFFE, 0xFFFF:
                return "\\u" + String(format: "%04X", scalar.value)

            default:
                return String(scalar)
            }
        }
        return "\"\(escaped.joined())\""
    }

    static func ruleOverrideLines(
        _ overrides: [RuleIdentifier: LintConfiguration.RuleOverride]
    ) -> [String] {
        guard !overrides.isEmpty else { return [] }
        var lines = ["rules:"]
        for (rule, override) in overrides.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            let hasSeverity = override.severity != nil
            let hasPaths = !override.excludedPaths.isEmpty
            guard hasSeverity || hasPaths else { continue }

            lines.append("  \(quoted(rule.rawValue)):")
            if let severity = override.severity {
                lines.append("    severity: \(severityString(severity))")
            }
            if hasPaths {
                lines += listLines("excluded_paths", override.excludedPaths, indent: "    ")
            }
        }
        lines.append("")
        return lines
    }

    /// Writes the configuration to a `.swiftprojectlint.yml` file at the given path.
    public static func write(_ config: LintConfiguration, to path: String) {
        let content = render(config)
        try? content.write(toFile: path, atomically: true, encoding: .utf8)
    }

    private static func severityString(_ severity: IssueSeverity) -> String {
        switch severity {
        case .error: return "error"
        case .warning: return "warning"
        case .info: return "info"
        }
    }
}
