Feature: Force Unwrap

  Reports each `!` that unwraps an optional, which crashes the program on nil. The examples are those on the rule's page,
  Docs/rules/force-unwrap.md.

  Rule: Every forced unwrap is reported, as a warning

    Scenario: The violating examples
      Given the Swift file:
        """swift
        // Force unwrap — crashes on nil
        let value = optional!
        let name = foo.bar!.baz
        """
      When the file is checked for "Force Unwrap"
      Then these issues are reported:
        | line | severity |
        | 2    | warning  |
        | 3    | warning  |

    Scenario: A URL written in the code is no exception
      Given the Swift file:
        """swift
        let link = URL(string: "https://example.com")!
        """
      When the file is checked for "Force Unwrap"
      Then these issues are reported:
        | line | severity |
        | 1    | warning  |

  Rule: Declaring an optional, and unwrapping it safely, are not

    Scenario: The non-violating examples
      Given the Swift file:
        """swift
        // Implicitly unwrapped optional declaration
        let value: String! = "hello"

        // Optional chaining
        let name = user?.name

        // Nil coalescing
        let other = optional ?? "default"
        """
      When the file is checked for "Force Unwrap"
      Then nothing is reported
