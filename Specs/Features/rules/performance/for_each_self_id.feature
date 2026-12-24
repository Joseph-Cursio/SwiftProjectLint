Feature: ForEach Self ID

  Reports a `ForEach` that tells its rows apart by their whole value or its hash, so that a changed row is a new one. Two
  rules do this, one under Performance and one under UI Patterns. The examples are those on their pages,
  Docs/rules/for-each-self-id.md and for-each-with-self-id.md, inside a view.

  Rule: id: \.self and id: \.hashValue are reported, as a warning

    # Neither rule reports anything when it is the only one that runs.
    @wip @issue:363
    Scenario Outline: The violating examples: <rule>
      Given the Swift file:
        """swift
        struct ItemList: View {
            let items: [Item]
            var body: some View {
                ForEach(items, id: \.self) { item in
                    Text(item.name)
                }
            }
        }

        struct HashedItemList: View {
            let items: [Item]
            var body: some View {
                ForEach(items, id: \.hashValue) { item in
                    Text(item.name)
                }
            }
        }
        """
      When the file is checked for "<rule>"
      Then these issues are reported:
        | line | severity |
        | 4    | warning  |
        | 13   | warning  |

      Examples:
        | rule                 |
        | ForEach Self ID      |
        | ForEach With Self ID |

  Rule: Other ids are not

    Scenario Outline: The non-violating example: <rule>
      Given the Swift file:
        """swift
        struct ItemList: View {
            let items: [Item]
            var body: some View {
                ForEach(items, id: \.id) { item in
                    Text(item.name)
                }
            }
        }
        """
      When the file is checked for "<rule>"
      Then nothing is reported

      Examples:
        | rule                 |
        | ForEach Self ID      |
        | ForEach With Self ID |
