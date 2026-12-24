Feature: Hardcoded Strings

  Reports text in the interface that is written in the code and can't be translated. The examples are those on the rule's
  page, Docs/rules/hardcoded-strings.md, inside a view.

  Rule: Text shown to the user is reported, as info

    Scenario: The violating examples
      Given the Swift file:
        """swift
        struct ContentView: View {
            var body: some View {
                Text("Welcome to the app")
                Button("Delete this item") { delete() }
                NavigationLink("Account Settings") { SettingsView() }
                VStack {
                    Text("Please try again later")
                }
                .navigationTitle("My Dashboard")
                TextField("Your name", text: $name)
                Image("banner").accessibilityLabel("A mountain lake")
            }
        }
        """
      When the file is checked for "Hardcoded Strings"
      Then these issues are reported:
        | line | severity |
        | 3    | info     |
        | 4    | info     |
        | 5    | info     |
        | 7    | info     |
        | 9    | info     |
        | 10   | info     |
        | 11   | info     |

  Rule: Other strings are not

    Scenario: Addresses, symbols, short strings and text outside the interface
      Given the Swift file:
        """swift
        struct ContentView: View {
            var body: some View {
                // URL — skipped
                Text("https://api.example.com/v1/users")

                // SF Symbol names — skipped
                Image(systemName: "checkmark.circle.fill")

                // Short strings — skipped
                Text("•")
                Text("OK")
            }
        }

        // Non-UI context — not flagged
        let errorMessage = "Something went wrong"
        logger.info("Processing completed")
        """
      When the file is checked for "Hardcoded Strings"
      Then nothing is reported

    Scenario: Text that is already localized
      Given the Swift file:
        """swift
        struct ContentView: View {
            var body: some View {
                Text(String(localized: "welcome_message"))
                Text(NSLocalizedString("welcome_message", comment: "The first line"))
                Text("welcome_message".localized)
            }
        }
        """
      When the file is checked for "Hardcoded Strings"
      Then nothing is reported

    Scenario: Strings inside a user-facing call that aren't its text
      Given the Swift file:
        """swift
        struct ContentView: View {
            var body: some View {
                Section {
                    Text(verbatim: "swift build")
                    Text(status == "active" ? on : off)
                    Image("banner").accessibilityIdentifier("banner_image")
                    Button(title) { print("some log text") }
                }
            }
        }
        """
      When the file is checked for "Hardcoded Strings"
      Then nothing is reported
