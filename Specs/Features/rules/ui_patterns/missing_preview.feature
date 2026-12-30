Feature: Missing Preview

  Reports a view that can't be seen in Xcode's canvas, as nothing in its file previews it. The examples are those on the
  rule's page, Docs/rules/missing-preview.md.

  Rule: The first view in a file is reported when the file has no preview

    Scenario: The violating examples: one that other modules can use is a warning, and any other is info
      Given the file PublicView.swift in MyApp:
        """swift
        public struct PublicView: View {
            public var body: some View {
                VStack {
                    Text("Hello")
                    Text("World")
                    Text("Detail")
                }
            }
        }
        """
      And the file ContentView.swift in MyApp:
        """swift
        struct ContentView: View {
            var body: some View {
                VStack {
                    Text("Hello")
                    Text("Subtitle")
                    Button("Action") { }
                }
            }
        }
        """
      And the configuration file:
        """yaml
        enabled_only:
          - "Missing Preview"
        """
      When "swiftprojectlint MyApp --format json" is run
      Then the JSON report lists:
        | file              | line | rule            | severity | kind   |
        | ContentView.swift | 1    | Missing Preview | info     | defect |
        | PublicView.swift  | 1    | Missing Preview | warning  | defect |

  Rule: A small view, or one for its own file only, is not

    Scenario Outline: A view that is <access>
      Given the Swift file:
        """swift
        <access> struct HelperView: View {
            var body: some View {
                VStack {
                    Text("A")
                    Text("B")
                    Text("C")
                }
            }
        }
        """
      When the file is checked for "Missing Preview"
      Then nothing is reported

      Examples:
        | access      |
        | private     |
        | fileprivate |

    Scenario: A view of a line or two
      Given the Swift file:
        """swift
        struct SimpleWrapper: View {
            var body: some View { Text("Hello") }
        }
        """
      When the file is checked for "Missing Preview"
      Then nothing is reported

  # Adding the preview it asks for doesn't settle it. In six real projects, 71 of its 114 findings were on such views.
  Rule: Nor is one that has a preview

    @wip @issue:416
    Scenario Outline: <preview>
      Given the Swift file:
        """swift
        struct ContentView: View {
            var body: some View {
                VStack {
                    Text("Hello")
                    Text("Subtitle")
                    Button("Action") { }
                }
            }
        }

        <preview>
        """
      When the file is checked for "Missing Preview"
      Then nothing is reported

      Examples:
        | preview                                                                               |
        | #Preview { ContentView() }                                                            |
        | struct Previews: PreviewProvider { static var previews: some View { ContentView() } } |
