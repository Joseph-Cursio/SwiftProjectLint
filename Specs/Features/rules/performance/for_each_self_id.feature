Feature: ForEach Self ID

  Reports a `ForEach` that tells its rows apart by their whole value or its hash, so that a changed row is a new one. Two
  rules do this, one under Performance and one under UI Patterns. The first examples are those on their pages,
  Docs/rules/for-each-self-id.md and for-each-with-self-id.md, inside a view.

  Rule: id: \.self and id: \.hashValue are reported, as a warning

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

    Scenario Outline: Other ways to write them: <id>
      Given the Swift file:
        """swift
        ForEach(items, id: <id>) { item in
            Text(item.name)
        }
        """
      When the file is checked for "ForEach Self ID"
      Then these issues are reported:
        | line | severity |
        | 1    | warning  |

      Examples:
        | id               |
        | \Item.self       |
        | \.name.hashValue |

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

    Scenario Outline: A property with a name that only starts the same, or reached through self: <id>
      Given the Swift file:
        """swift
        ForEach(items, id: <id>) { item in
            Text(item.name)
        }
        """
      When the file is checked for "ForEach Self ID"
      Then nothing is reported

      Examples:
        | id          |
        | \.selfie    |
        | \.self.name |

  Rule: Nor are elements that are their own ids

    Scenario Outline: \.self with <collection>
      Given the Swift file:
        """swift
        ForEach(<collection>, id: \.self) { item in
            Text(item.name)
        }
        """
      When the file is checked for "ForEach Self ID"
      Then nothing is reported

      Examples:
        | collection     |
        | [100, 85, 70]  |
        | Theme.allCases |
