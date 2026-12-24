Feature: Potential Retain Cycle

  Reports a `@StateObject` declared with a type and given a new object of that same type, a hint that the two may keep each
  other alive. The examples are those on the rule's page, Docs/rules/potential-retain-cycle.md.

  Rule: The same type twice is reported, as a warning

    Scenario: The violating example
      Given the Swift file:
        """swift
        struct ContentView: View {
            @StateObject var viewModel: ContentViewModel = ContentViewModel()
            var body: some View { Text("Hello") }
        }
        """
      When the file is checked for "Potential Retain Cycle"
      Then these issues are reported:
        | line | severity |
        | 2    | warning  |

  Rule: Another type, or no object, is not

    Scenario: The non-violating examples
      Given the Swift file:
        """swift
        // Initialized with a different type (e.g., a subclass or mock)
        struct MockedView: View {
            @StateObject var viewModel: ContentViewModel = DifferentViewModel()
            var body: some View { Text("Hello") }
        }

        // No initializer — injected externally
        struct ContentView: View {
            @StateObject var viewModel: ContentViewModel
            var body: some View { Text("Hello") }
        }
        """
      When the file is checked for "Potential Retain Cycle"
      Then nothing is reported

  Rule: The rule's own excluded_paths apply

    # The rule reports its findings in a file called "unknown", so no path matches.
    @wip @issue:365
    Scenario: Leaving a file out with the rule's excluded_paths
      Given a project MyApp whose issues are "none"
      And the file Legacy/ContentView.swift in MyApp:
        """swift
        struct ContentView: View {
            @StateObject var viewModel: ContentViewModel = ContentViewModel()
            var body: some View { Text("Hello") }
        }
        """
      And the configuration file:
        """yaml
        enabled_only: ["Potential Retain Cycle"]
        rules:
          "Potential Retain Cycle":
            excluded_paths:
              - "Legacy/"
        """
      When "swiftprojectlint MyApp" is run
      Then the exit code is 0
