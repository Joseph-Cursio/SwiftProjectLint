Feature: Force Cast

  Reports each `as!`, which crashes the program if the value has another type. The examples are those on the rule's page,
  Docs/rules/force-cast.md.

  Rule: Every as! is reported, as a warning

    Scenario: The violating examples
      Given the Swift file:
        """swift
        // Force cast — traps on a type mismatch
        let name = value as! String
        let controller = segue.destination as! DetailViewController
        """
      When the file is checked for "Force Cast"
      Then these issues are reported:
        | line | severity |
        | 2    | warning  |
        | 3    | warning  |

  Rule: as and as? are not

    Scenario: The non-violating examples
      Given the Swift file:
        """swift
        // Conditional cast — returns nil rather than trapping
        let name = value as? String

        // Widening cast — cannot fail
        let anything = number as Any
        """
      When the file is checked for "Force Cast"
      Then nothing is reported
