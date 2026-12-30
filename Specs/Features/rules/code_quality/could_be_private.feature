Feature: Could Be Private

  Reports a type that only its own file uses, which could be `private`. It takes the whole project to know. The first
  examples are based on those on the rule's page, Docs/rules/could-be-private.md.

  Rule: A type that no other file names is reported

    Scenario: A helper view beside the view that shows it
      Given the file MyView.swift in MyApp:
        """swift
        struct MyView: View {
            var body: some View { BadgeView() }
        }

        struct BadgeView: View {
            var body: some View { Text("badge") }
        }
        """
      And the file MyApp.swift in MyApp:
        """swift
        @main
        struct MyApp: App {
            var body: some Scene { WindowGroup { MyView() } }
        }
        """
      When the project is checked for "Could Be Private"
      Then these places are reported:
        | file         | line |
        | MyView.swift | 5    |

  Rule: One that another file names is not

    # Consumer is public here because, as the page has it, it is reported itself: no other file names it.
    Scenario: A model that a view in another file has
      Given the file SharedModel.swift in MyApp:
        """swift
        struct SharedModel {
            let name: String
        }
        """
      And the file Consumer.swift in MyApp:
        """swift
        public struct Consumer: View {
            let model: SharedModel
            public var body: some View { Text(model.name) }
        }
        """
      When the project is checked for "Could Be Private"
      Then nothing is reported

  # Making it private stops the project compiling: "'theme' is inaccessible due to 'private' protection level".
  Rule: Nor is one that another file uses without naming it

    @wip @issue:410
    Scenario: Through a property of a type that it does name
      Given the file Store.swift in MyApp:
        """swift
        struct Settings {
            var theme = "Light"
        }

        struct Store {
            var settings = Settings()
        }
        """
      And the file main.swift in MyApp:
        """swift
        print(Store().settings.theme)
        """
      When the project is checked for "Could Be Private"
      Then nothing is reported
