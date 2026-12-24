Feature: Expensive Operation in View Body

  Reports sorting, filtering and the like in a view's `body`, which runs again on each redraw. The examples are based on
  those on the rule's page, Docs/rules/expensive-operation-in-view-body.md.

  Rule: An expensive operation in a body is reported, as a warning

    Scenario: The violating example
      Given the Swift file:
        """swift
        struct ItemListView: View {
            let items: [Item]
            var body: some View {
                // sorted runs on every redraw
                List(items.sorted { $0.name < $1.name }) { Text($0.name) }
            }
        }
        """
      When the file is checked for "Expensive Operation in View Body"
      Then these issues are reported:
        | line | severity |
        | 5    | warning  |

  Rule: One that runs elsewhere is not

    Scenario: The non-violating example
      Given the Swift file:
        """swift
        class ItemViewModel: ObservableObject {
            @Published var sortedItems: [Item] = []

            func loadItems(_ raw: [Item]) {
                sortedItems = raw.sorted { $0.name < $1.name }
            }
        }

        struct ItemListView: View {
            @StateObject private var vm = ItemViewModel()
            var body: some View {
                List(vm.sortedItems) { Text($0.name) }
            }
        }
        """
      When the file is checked for "Expensive Operation in View Body"
      Then nothing is reported

    Scenario Outline: In code that runs later: <statement>
      Given the Swift file:
        """swift
        struct ItemListView: View {
            @State private var items: [Item] = []
            var body: some View {
                <statement>
            }
        }
        """
      When the file is checked for "Expensive Operation in View Body"
      Then nothing is reported

      Examples:
        | statement                                                      |
        | Button("Sort") { items = items.sorted() }                      |
        | List(items) { Row($0) }.onAppear { items = items.sorted() }    |

  Rule: Nor is one that costs little

    Scenario Outline: <statement>
      Given the Swift file:
        """swift
        struct ItemListView: View {
            let items: [Item]
            let subtitle: String?
            var body: some View {
                <statement>
            }
        }
        """
      When the file is checked for "Expensive Operation in View Body"
      Then nothing is reported

      Examples:
        | statement                                                   |
        | ForEach(items.lazy.filter { $0.isOpen }) { Row($0) }        |
        | ForEach(Theme.allCases.filter { $0 != .plain }) { Row($0) } |
        | subtitle.map { Text($0) }                                   |
