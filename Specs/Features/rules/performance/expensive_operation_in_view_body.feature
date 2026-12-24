Feature: Expensive Operation in View Body

  Reports sorting, filtering and the like in a view's `body`, which runs again on each redraw. The examples are those on
  the rule's page, Docs/rules/expensive-operation-in-view-body.md.

  Rule: An expensive operation in a body is reported, as a warning

    # Only a function called by its bare name is reported, as in sorted(items), and never a method.
    @wip @issue:364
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
