//
//  RuleSelectionDialog.swift
//  SwiftProjectLint
//
//  Created by Joseph Cursio on 7/1/25.
//

import SwiftProjectLintModels
import SwiftProjectLintRegistry
import SwiftUI

// swiftprojectlint:disable:next large-view-body
/// A two-panel dialog for selecting lint rules and browsing their documentation.
///
/// The left sidebar lists all available rules grouped by category with toggle controls
/// and per-rule exclusion checkboxes for Tests/ and *View.swift files.
/// Selecting any rule shows its full documentation in the right detail panel.
struct RuleSelectionDialog: View {
    let allPatternsByCategory: [PatternCategoryInfo]
    @Binding var enabledRuleNames: Set<RuleIdentifier>
    @Binding var ruleExclusions: [RuleIdentifier: RuleExclusions]
    var configIsDirty: Bool
    var onSave: () -> Void
    var onSaveConfig: () -> Void
    var onDismiss: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    @State private var selectedRule: RuleIdentifier?
    @State private var selectedCategory: PatternCategory?

    private func enabledBinding(for rule: RuleIdentifier) -> Binding<Bool> {
        Binding(
            get: { enabledRuleNames.contains(rule) },
            set: { isOn in
                selectedRule = rule
                if isOn {
                    enabledRuleNames.insert(rule)
                } else {
                    enabledRuleNames.remove(rule)
                }
            }
        )
    }

    private func excludeTestsBinding(for rule: RuleIdentifier) -> Binding<Bool> {
        Binding(
            get: { ruleExclusions[rule]?.excludeTests ?? false },
            set: { isOn in
                var exc = ruleExclusions[rule] ?? RuleExclusions()
                exc.excludeTests = isOn
                ruleExclusions[rule] = exc
            }
        )
    }

    private func excludeViewsBinding(for rule: RuleIdentifier) -> Binding<Bool> {
        Binding(
            get: { ruleExclusions[rule]?.excludeViews ?? false },
            set: { isOn in
                var exc = ruleExclusions[rule] ?? RuleExclusions()
                exc.excludeViews = isOn
                ruleExclusions[rule] = exc
            }
        )
    }

    private func closeWindow() {
        if let onDismiss {
            RuleSelectionWindowController.shared.close()
            onDismiss()
        } else {
            dismiss()
        }
    }

    private var allRuleNames: Set<RuleIdentifier> {
        Set(allPatternsByCategory.flatMap { $0.patterns.map(\.name) })
    }

    private var filteredPatternsByCategory: [PatternCategoryInfo] {
        let source = selectedCategory == nil
            ? allPatternsByCategory
            : allPatternsByCategory.filter { $0.category == selectedCategory }
        return source
            .sorted { $0.display < $1.display }
            .map { group in
                PatternCategoryInfo(
                    category: group.category,
                    display: group.display,
                    patterns: group.patterns.sorted { $0.name.rawValue < $1.name.rawValue },
                    useSwiftSyntax: group.useSwiftSyntax
                )
            }
    }

    // swiftprojectlint:disable:next large-view-body
    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            listAndDetail
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var toolbar: some View {
        HStack {
            categoryPicker
            bulkActionButtons
            Spacer()
            if configIsDirty {
                Button("Save Config", action: onSaveConfig)
                    .help("Save rule exclusions to .swiftprojectlint.yml")
            }
            Button("Cancel") { closeWindow() }
            Button("Save") { onSave(); closeWindow() }
                .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var categoryPicker: some View {
        Picker("Category", selection: $selectedCategory) {
            Text("All Categories").tag(nil as PatternCategory?)
            Divider()
            ForEach(allPatternsByCategory.sorted { $0.display < $1.display }, id: \.category) { group in
                Text(group.display).tag(group.category as PatternCategory?)
            }
        }
        .frame(width: 220)
    }

    @ViewBuilder
    private var bulkActionButtons: some View {
        Button("Select All") { selectAll() }
        Button("Deselect All") { deselectAll() }
        Button("Reset to Default") { resetToDefault() }
    }

    /// Enable every rule **this dialog is showing**.
    ///
    /// Not the same set as `resetToDefault()`, and the difference is the reason both exist.
    /// `allRuleNames` comes from `allPatternsByCategory`, which is whatever the caller handed in;
    /// `RuleIdentifier.allCases` is every rule the linter has. A rule with no registered pattern
    /// is enabled by Reset and not by Select All.
    private func selectAll() {
        enabledRuleNames = allRuleNames
    }

    /// Disable every rule, and drop the detail pane's selection with them.
    ///
    /// The second write is the one that needs saying: the detail pane renders from
    /// `selectedRule`, so leaving it set after emptying the enabled set shows the configuration
    /// of a rule the list no longer offers.
    private func deselectAll() {
        selectedRule = nil
        enabledRuleNames = []
    }

    /// Return to the shipped configuration: every rule enabled, no per-rule exclusion ticked. Paths the project's file
    /// excludes for a rule without a checkbox for them stay, as this dialog doesn't show them, and so do the file's
    /// rule lists when every rule was selected already.
    ///
    /// The exclusions half had no test until this method existed — the dialog's suite passed
    /// `.constant([:])` for that binding, so a Reset that forgot to clear them would have gone
    /// unnoticed.
    private func resetToDefault() {
        enabledRuleNames = Set(RuleIdentifier.allCases)
        ruleExclusions = [:]
    }

    private var listAndDetail: some View {
        HStack(spacing: 0) {
            rulesList
            Divider()
            detailPanel
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var rulesList: some View {
        List(selection: $selectedRule) {
            ForEach(filteredPatternsByCategory, id: \.category) { group in
                Section {
                    ForEach(group.patterns, id: \.name) { pattern in
                        ruleRow(for: pattern)
                    }
                } header: {
                    Text(group.display)
                        .font(.title3)
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                        .textCase(nil)
                }
            }
        }
        .listStyle(.sidebar)
        .frame(width: 400)
    }

    @ViewBuilder
    private var detailPanel: some View {
        if let rule = selectedRule {
            VStack(alignment: .leading, spacing: 0) {
                ruleControlsBar(for: rule)
                Divider()
                RuleDocView(rule: rule)
            }
        } else {
            ContentUnavailableView(
                "No Rule Selected",
                systemImage: "doc.text.magnifyingglass",
                description: Text(
                    "Select a rule from the sidebar "
                    + "to view its documentation."
                )
            )
        }
    }

    private func ruleControlsBar(for rule: RuleIdentifier) -> some View {
        HStack(spacing: 16) {
            Toggle("Enabled", isOn: enabledBinding(for: rule))
                .toggleStyle(.checkbox)
            Divider().frame(height: 16)
            Toggle("Exclude Tests/", isOn: excludeTestsBinding(for: rule))
                .toggleStyle(.checkbox)
                .help("Exclude test files (Tests/) from this rule")
            Toggle("Exclude *View.swift", isOn: excludeViewsBinding(for: rule))
                .toggleStyle(.checkbox)
                .help("Exclude *View.swift files from this rule")
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func ruleRow(for pattern: DetectionPattern) -> some View {
        HStack(spacing: 10) {
            // Label set (for VoiceOver) but hidden visually — the rule name is
            // shown by the adjacent Text. Without it this is an unlabeled checkbox.
            Toggle(pattern.name.rawValue, isOn: enabledBinding(for: pattern.name))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .focusable(false)
            VStack(alignment: .leading, spacing: 2) {
                Text(pattern.name.rawValue)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Text(pattern.suggestion)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
        }
        .contentShape(Rectangle())
        .tag(pattern.name)
    }
}

// periphery:ignore
/// Sample data for the `#Preview` below. Periphery does not index preview
/// macros, so it reports this as unused; the consumer is 25 lines down.
private let previewPatterns: [PatternCategoryInfo] = [
    PatternCategoryInfo(
        category: .stateManagement,
        display: "State Management",
        patterns: [
            DetectionPattern(
                name: .relatedDuplicateStateVariable,
                severity: .warning,
                message: "Related Duplicate State Variable",
                suggestion: "Create a shared ObservableObject for state variables",
                category: .stateManagement
            ),
            DetectionPattern(
                name: .unusedStateVariable,
                severity: .warning,
                message: "Unused State Variable",
                suggestion: "Remove unused @State variables",
                category: .stateManagement
            ),
        ],
        useSwiftSyntax: true
    ),
]

#Preview {
    RuleSelectionDialog(
        allPatternsByCategory: previewPatterns,
        enabledRuleNames: .constant([.relatedDuplicateStateVariable]),
        ruleExclusions: .constant([:]),
        configIsDirty: false,
        onSave: {},
        onSaveConfig: {}
    )
}
