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

    # The keys are reported, and so is the comment.
    @wip @issue:369
    Scenario: Text that is already localized
      Given the Swift file:
        """swift
        struct ContentView: View {
            var body: some View {
                Text(String(localized: "welcome_message"))
                Text(NSLocalizedString("welcome_message", comment: "The first line"))
            }
        }
        """
      When the file is checked for "Hardcoded Strings"
      Then nothing is reported
