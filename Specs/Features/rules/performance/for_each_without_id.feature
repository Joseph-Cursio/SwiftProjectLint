Feature: ForEach Without ID

  Reports a `ForEach` with no `id:` over elements that aren't known to be `Identifiable`, which SwiftUI would need an id
  for.

  Rule: Elements that aren't Identifiable are reported, as a warning

    Scenario: The violating example
      Given the Swift file:
        """swift
        struct ItemListView: View {
            let items: [String]
            var body: some View {
                ForEach(items) { item in
                    Text(item)
                }
            }
        }
        """
      When the file is checked for "ForEach Without ID"
      Then these issues are reported:
        | line | severity |
        | 4    | warning  |

  Rule: Elements that are Identifiable, or that are given an id, are not

    Scenario: The non-violating examples
      Given the Swift file:
        """swift
        struct Item: Identifiable {
            let id: UUID
            let name: String
        }

        struct ItemListView: View {
            let items: [Item]
            let names: [String]
            var body: some View {
                ForEach(items) { item in Text(item.name) }
                ForEach(names, id: \.self) { name in Text(name) }
            }
        }
        """
      When the file is checked for "ForEach Without ID"
      Then nothing is reported

    Scenario: Whichever file says that they are
      Given the file Item.swift in MyApp:
        """swift
        struct Item: Identifiable {
            let id: UUID
        }
        """
      And the file ItemListView.swift in MyApp:
        """swift
        struct ItemListView: View {
            let items: [Item]
            var body: some View {
                ForEach(items) { item in Text("Item") }
            }
        }
        """
      When the project is checked for "ForEach Without ID"
      Then nothing is reported

    # Each of these compiles only because the elements are Identifiable. All 34 findings in six real projects were like
    # them.
    @wip @issue:407
    Scenario Outline: Where it takes more than a written type to see it: <case>
      Given the file Model.swift in MyApp:
        """swift
        struct Item: Identifiable {
            let id: UUID
            var name = ""
            var isNew = true
        }

        @Observable final class Model {
            var items = [Item(id: UUID())]
            var saved: [Item] = []
        }
        """
      And the file ItemListView.swift in MyApp:
        """swift
        struct ItemListView: View {
            let model: Model
            var body: some View {
                ForEach(<elements>) { item in Text(item.name) }
            }
        }
        """
      When the project is checked for "ForEach Without ID"
      Then nothing is reported

      Examples:
        | case                         | elements                     |
        | The type is inferred         | model.items                  |
        | The elements are filtered    | model.saved.filter(\.isNew)  |
        | Only the first few are shown | model.saved.prefix(3)        |
