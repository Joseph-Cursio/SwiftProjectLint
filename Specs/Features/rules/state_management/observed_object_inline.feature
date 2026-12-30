Feature: ObservedObject Inline

  Reports a view that makes an object and holds it in `@ObservedObject`, which doesn't keep it: each time the view that
  shows it is drawn again it gets a new one, and what the old one held is lost. The first examples are those on the rule's page,
  Docs/rules/observed-object-inline.md, inside a view.

  Rule: An object made where it is declared is reported, as a warning

    Scenario: The violating examples
      Given the Swift file:
        """swift
        struct ProfileView: View {
            @ObservedObject var viewModel = ViewModel()
            @ObservedObject var store = DataStore()
            var body: some View { Text(viewModel.name) }
        }
        """
      When the file is checked for "ObservedObject Inline"
      Then these issues are reported:
        | line | severity |
        | 2    | warning  |
        | 3    | warning  |

  Rule: One that comes from elsewhere, or that the view keeps, is not

    Scenario: The non-violating examples
      Given the Swift file:
        """swift
        struct ProfileView: View {
            @ObservedObject var viewModel: ViewModel
            @StateObject var store = DataStore()
            @State var count = 0
            var body: some View { Text(viewModel.name) }
        }
        """
      When the file is checked for "ObservedObject Inline"
      Then nothing is reported

    # There is only ever one, so it isn't made again. All 21 findings in six real projects were of this kind.
    @wip @issue:416
    Scenario: The app's one shared object
      Given the Swift file:
        """swift
        struct ProfileView: View {
            @ObservedObject var preferences = Preferences.shared
            var body: some View { Text(preferences.name) }
        }
        """
      When the file is checked for "ObservedObject Inline"
      Then nothing is reported
