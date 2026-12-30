Feature: Related Duplicate State Variable

  Reports a view that keeps its own copy of state that the view showing it also keeps. The two look like one value, and
  a change to either never reaches the other. The views are usually in different files, so a linter that reads one file
  at a time can't see it. This is the mistake the project was started to catch.

  Rule: A child with its parent's state under the same name is reported, at the child's declaration

    Scenario: A view and the view it shows, in files of their own
      Given the file ParentView.swift in MyApp:
        """swift
        struct ParentView: View {
            @State private var isLoggedIn = false
            var body: some View { ChildView() }
        }
        """
      And the file ChildView.swift in MyApp:
        """swift
        struct ChildView: View {
            @State private var isLoggedIn = false
            var body: some View { Text(isLoggedIn ? "Signed in" : "Signed out") }
        }
        """
      When the project is checked for "Related Duplicate State Variable"
      Then these places are reported:
        | file            | line |
        | ChildView.swift | 2    |

    Scenario Outline: However the child is shown: <shown>
      Given the file ParentView.swift in MyApp:
        """swift
        struct ParentView: View {
            @State private var isLoggedIn = false
            var body: some View {
                <shown>
            }
        }
        """
      And the file ChildView.swift in MyApp:
        """swift
        struct ChildView: View {
            @State private var isLoggedIn = false
            var body: some View { Text("Child") }
        }
        """
      When the project is checked for "Related Duplicate State Variable"
      Then these places are reported:
        | file            | line |
        | ChildView.swift | 2    |

      Examples:
        | shown                                                    |
        | List { ForEach(rows) { _ in ChildView() } }              |
        | Text("Home").sheet(isPresented: $isOpen) { ChildView() } |
        | NavigationLink("Details") { ChildView() }                |

  Rule: Views that share the state, or never show each other, are not

    Scenario: The usual fix, a binding to the parent's state
      Given the file ParentView.swift in MyApp:
        """swift
        struct ParentView: View {
            @State private var isLoggedIn = false
            var body: some View { ChildView(isLoggedIn: $isLoggedIn) }
        }
        """
      And the file ChildView.swift in MyApp:
        """swift
        struct ChildView: View {
            @Binding var isLoggedIn: Bool
            var body: some View { Toggle("Signed in", isOn: $isLoggedIn) }
        }
        """
      When the project is checked for "Related Duplicate State Variable"
      Then nothing is reported

    Scenario: Two views that have a name in common and nothing else
      Given the file InboxView.swift in MyApp:
        """swift
        struct InboxView: View {
            @State private var isLoading = false
            var body: some View { Text("Inbox") }
        }
        """
      And the file SettingsView.swift in MyApp:
        """swift
        struct SettingsView: View {
            @State private var isLoading = false
            var body: some View { Text("Settings") }
        }
        """
      When the project is checked for "Related Duplicate State Variable"
      Then nothing is reported

  # The rule goes by the name alone. Taking its advice here would open the library's alert for an error in the settings.
  # All nine findings read in five real apps were false alarms, and eight of them were of this kind.
  Rule: A child with an alert or a loading flag of its own

    @undecided @issue:408
    Scenario: It is reported too, though neither view wants the other's value
      Given the file LibraryView.swift in MyApp:
        """swift
        struct LibraryView: View {
            @State private var showError = false
            var body: some View {
                NavigationLink("Settings") { SettingsView() }
                    .alert("Couldn't refresh", isPresented: $showError) {}
            }
        }
        """
      And the file SettingsView.swift in MyApp:
        """swift
        struct SettingsView: View {
            @State private var showError = false
            var body: some View {
                Text("Settings").alert("Couldn't save", isPresented: $showError) {}
            }
        }
        """
      When the project is checked for "Related Duplicate State Variable"
      Then these places are reported:
        | file               | line |
        | SettingsView.swift | 2    |

  # The page says so: a name two types share takes part in no pair. Nothing tells the user that a view was left out.
  Rule: A view whose name another type has is left out

    @undecided @issue:408
    Scenario: A stand-in for the child in the tests hides the mistake in the app
      Given the file ParentView.swift in MyApp:
        """swift
        struct ParentView: View {
            @State private var isLoggedIn = false
            var body: some View { ChildView() }
        }
        """
      And the file ChildView.swift in MyApp:
        """swift
        struct ChildView: View {
            @State private var isLoggedIn = false
            var body: some View { Text("Child") }
        }
        """
      And the file Tests/Stubs.swift in MyApp:
        """swift
        struct ChildView: View {
            var body: some View { Text("Stub") }
        }
        """
      When the project is checked for "Related Duplicate State Variable"
      Then nothing is reported
