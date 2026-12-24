Feature: Unnecessary View Update

  Meant to report a state variable that is set to the value it may already have. The examples are those on the rule's page,
  Docs/rules/unnecessary-view-update.md.

  Rule: Setting state to a constant is reported, as info

    # No form of the assignment that was tried is reported. The rule may be removed instead of repaired.
    @wip @issue:368
    Scenario: The violating example
      Given the Swift file:
        """swift
        struct MyView: View {
            @State private var label = "Hello"
            var body: some View {
                Button("Reset") {
                    label = "Hello"  // potentially the same value — causes unnecessary redraw
                }
            }
        }
        """
      When the file is checked for "Unnecessary View Update"
      Then these issues are reported:
        | line | severity |
        | 5    | info     |

  Rule: A change that always changes the value is not

    Scenario: The non-violating example
      Given the Swift file:
        """swift
        struct ToggleView: View {
            @State private var isOn = false
            var body: some View {
                Button("Toggle") {
                    isOn.toggle()  // only mutates when the logical value changes
                }
            }
        }
        """
      When the file is checked for "Unnecessary View Update"
      Then nothing is reported
