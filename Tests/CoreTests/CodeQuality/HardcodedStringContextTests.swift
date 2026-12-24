import Foundation
import SwiftParser
import SwiftProjectLintModels
@testable import SwiftProjectLintRules
import SwiftProjectLintVisitors
import SwiftSyntax
import Testing

/// The Hardcoded Strings rule goes by the innermost call around a string, not by any call further out.
@Suite("Hardcoded Strings: which call a string belongs to")
struct HardcodedStringContextTests {

    /// The strings reported in a view whose body is `Section { … }`, a user-facing call around everything.
    private func reported(_ expression: String) -> [String] {
        let source = "struct V: View {\n var body: some View {\n Section {\n\(expression)\n}\n}\n}"
        let visitor = HardcodedStringVisitor(patternCategory: .codeQuality)
        visitor.setFilePath("Sources/MyView.swift")
        visitor.walk(Parser.parse(source: source))
        return visitor.detectedIssues.map { issue in
            issue.message.replacingOccurrences(of: "Consider localizing hardcoded text: ", with: "")
                .trimmingCharacters(in: ["\""])
        }
    }

    @Test("a string that isn't the text of the call around it", arguments: [
        #"Text(String(localized: "welcome_message"))"#,
        #"Text(NSLocalizedString("welcome_message", comment: "The first line"))"#,
        #"Text(LocalizedStringKey("welcome_message"))"#,
        #"Text(#localized("welcome_message"))"#,
        #"Text("welcome_message".localized)"#,
        #"Text("welcome_message".localized())"#,
        #"Text(verbatim: "swift build")"#,
        #"Text(verbatim: isOn ? "swift build" : "swift test")"#,
        #"Text(names["home"])"#,
        #"Text(status == "active" ? on : off)"#,
        #"Text(isOn ? on : status == "active" ? on : off)"#,
        #"Text("\(status == "active")")"#,
        #"Toggle(title, isOn: status == "active")"#,
        #"ShareLink(item: "some shared text")"#,
        #"Text(String(format: "%.0f points", score))"#,
        #"Text("\(score, specifier: "%.0f points")")"#,
        #"Text(lines.joined(separator: " and "))"#,
        #"Button(title) { print("some log text") }"#,
        #"Button(title) { message = "some text" }"#,
        #"Button(title) { let message = "some text"; show(message) }"#,
        #"Image("banner")"#,
        #"Image(name).accessibilityIdentifier("banner_image")"#,
        #"Label(title, image: "banner")"#,
    ])
    func notItsText(_ expression: String) {
        #expect(reported(expression).isEmpty)
    }

    @Test("a string that is", arguments: [
        (#"Text("Welcome", tableName: "Main", comment: "The first line")"#, ["Welcome"]),
        (#"Text(isOn ? "Enabled" : "Disabled")"#, ["Enabled", "Disabled"]),
        (#"Text(status == "active" ? "Enabled" : "Disabled")"#, ["Enabled", "Disabled"]),
        (#"Text(isA ? "First" : isB ? "Second" : "Third")"#, ["First", "Second", "Third"]),
        (#"Text(name ?? "Unnamed")"#, ["Unnamed"]),
        (#"Text(("Hello, " + name))"#, ["Hello, "]),
        (#"Text("Hello, \(name ?? "stranger")")"#, ["stranger"]),
        (#"Text("Hello, \(name, default: "stranger")")"#, ["stranger"]),
        (#"Button(title) { show(Text("Welcome")) }"#, ["Welcome"]),
        (#"SwiftUI.Text("Welcome")"#, ["Welcome"]),
        (#"TextField("Name", text: $name)"#, ["Name"]),
        (#"SecureField("Password", text: $password)"#, ["Password"]),
        (#"Stepper("Quantity", value: $quantity)"#, ["Quantity"]),
        (#"DatePicker("Due date", selection: $date)"#, ["Due date"]),
        (#"ColorPicker("Accent", selection: $color)"#, ["Accent"]),
        (#"LabeledContent("Status", value: "In review")"#, ["Status", "In review"]),
        (#"Link("Website", destination: url)"#, ["Website"]),
        (#"ShareLink("Share", item: url)"#, ["Share"]),
        (#"GroupBox("Details") { }"#, ["Details"]),
        (#"ControlGroup("Tools") { }"#, ["Tools"]),
        (#"Menu("Options") { }"#, ["Options"]),
        (#"ProgressView("Loading")"#, ["Loading"]),
        (#"ContentUnavailableView("No notes", systemImage: "tray", description: Text("Add one"))"#,
         ["No notes", "Add one"]),
        (#"list.searchable(text: $query, prompt: "Search notes")"#, ["Search notes"]),
        (#"button.accessibilityHint("Opens the note")"#, ["Opens the note"]),
        (#"button.accessibilityValue("Half full")"#, ["Half full"]),
        (#"button.accessibilityLabel(isOpen ? "Collapse" : "Expand")"#, ["Collapse", "Expand"]),
    ])
    func itsText(_ expression: String, _ texts: [String]) {
        #expect(reported(expression) == texts)
    }
}
