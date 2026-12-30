Feature: Impure Call in View Body

  Reports a view that reads or changes something outside itself each time it is drawn. The first examples are those on
  the rule's page, Docs/rules/impure-call-in-view-body.md.

  Rule: A call that body makes is reported, as a warning

    Scenario: The violating example
      Given the Swift file:
        """swift
        struct FeedView: View {
            var body: some View {
                let _ = print("rendering feed")
                let cached = FileManager.default.fileExists(atPath: path)
                Text(cached ? "cached" : "fresh")
            }
        }
        """
      When the file is checked for "Impure Call in View Body"
      Then these issues are reported:
        | line | severity |
        | 3    | warning  |
        | 4    | warning  |

  Rule: One that waits for an action is not

    Scenario: In a method of the view
      Given the Swift file:
        """swift
        struct ProfileView: View {
            func save() { UserDefaults.standard.set(true, forKey: "seen") }
            var body: some View { Text("Profile") }
        }
        """
      When the file is checked for "Impure Call in View Body"
      Then nothing is reported

    # The rule's own advice is to move the call to an action or onAppear. Of its 11 findings in six real projects, six
    # were in a closure that runs later. The other five were the publisher given to onReceive, which has no other place.
    @wip @issue:416
    Scenario Outline: In a closure that runs later, or as the publisher to listen to: <code>
      Given the Swift file:
        """swift
        struct ProfileView: View {
            var body: some View {
                <code>
            }
        }
        """
      When the file is checked for "Impure Call in View Body"
      Then nothing is reported

      Examples:
        | code                                                                               |
        | Button("Save") { UserDefaults.standard.set(true, forKey: "seen") }                 |
        | Text("Hi").onAppear { UserDefaults.standard.set(true, forKey: "seen") }            |
        | Text("Hi").onReceive(NotificationCenter.default.publisher(for: .refresh)) { _ in } |
