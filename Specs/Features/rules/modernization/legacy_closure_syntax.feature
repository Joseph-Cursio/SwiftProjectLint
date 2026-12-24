Feature: Legacy Closure Syntax

  Reports the types on a closure's parameters where the compiler can work them out. The examples are based on those on the
  rule's page, Docs/rules/legacy-closure-syntax.md.

  Rule: Types that could be left out are reported, as info

    Scenario: The violating examples
      Given the Swift file:
        """swift
        let names = users.map { (user: User) -> String in
            return user.name
        }

        let adults = users.filter { (user: User) -> Bool in
            user.age >= 18
        }
        """
      When the file is checked for "Legacy Closure Syntax"
      Then these issues are reported:
        | line | severity |
        | 1    | info     |
        | 5    | info     |

  Rule: Closures without them, or that need them, are not

    Scenario: The non-violating examples without types
      Given the Swift file:
        """swift
        let names = users.map { user in user.name }
        let adults = users.filter { $0.age >= 18 }
        let sorted = items.sorted { lhs, rhs in lhs.date < rhs.date }
        """
      When the file is checked for "Legacy Closure Syntax"
      Then nothing is reported

    # Without them the compiler can't tell what [:] holds.
    @wip @issue:371
    Scenario: Types that give an empty dictionary its type
      Given the Swift file:
        """swift
        let counts = words.reduce(into: [:]) { (result: inout [String: Int], word: String) in
            result[word, default: 0] += 1
        }
        """
      When the file is checked for "Legacy Closure Syntax"
      Then nothing is reported
