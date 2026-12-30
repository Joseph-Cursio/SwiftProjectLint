Feature: Missing Accessibility Label

  Reports an image that nobody has given a name for VoiceOver, which then reads the name of its file, or nothing. The
  first examples are those on the rule's page, Docs/rules/missing-accessibility-label.md, inside a view.

  Rule: An image with no label is reported, as a warning

    Scenario: The violating examples
      Given the Swift file:
        """swift
        struct Badge: View {
            var body: some View {
                Image(systemName: "star.fill")
                Image("custom-icon")
            }
        }
        """
      When the file is checked for "Missing Accessibility Label"
      Then these issues are reported:
        | line | severity |
        | 3    | warning  |
        | 4    | warning  |

  Rule: One that has a label, or is there for its looks, is not

    Scenario: The non-violating examples
      Given the Swift file:
        """swift
        struct Badge: View {
            var body: some View {
                Image(systemName: "star.fill")
                    .accessibilityLabel("Favorited")
                Image("decorative-divider")
                    .accessibilityHidden(true)
                Label("Settings", systemImage: "gear")
            }
        }
        """
      When the file is checked for "Missing Accessibility Label"
      Then nothing is reported

    # Today each of these is reported. The label that the report asks for would do nothing, or replace a name that is
    # there already.
    @wip @issue:415
    Scenario Outline: However it is said: <case>
      Given the Swift file:
        """swift
        struct Badge: View {
            var body: some View {
                <code>
            }
        }
        """
      When the file is checked for "Missing Accessibility Label"
      Then nothing is reported

      Examples:
        | case                                | code                                                                      |
        | SwiftUI's own decorative image      | Image(decorative: "divider")                                              |
        | A label given with the image        | Image("chart", label: Text("Sales chart"))                                |
        | Hidden with the stack it is in      | HStack { Image("rule"); Text("or") }.accessibilityHidden(true)            |
        | Named with the stack it is in       | HStack { Image("star") }.accessibilityElement(children: .ignore).accessibilityLabel("Favorite") |
