Feature: Print Statement

  Reports `print` and `debugPrint`, which write to standard output, where an app's user never looks. The examples are
  those on the rule's page, Docs/rules/print-statement.md.

  Rule: A call that a release build runs is reported, as a warning

    Scenario: The violating examples
      Given the Swift file:
        """swift
        // Production code — warning
        print("User logged in: \(user.name)")
        print("x:", someValue)

        // debugPrint outside #if DEBUG — likely left over from debugging
        debugPrint(object)
        """
      When the file is checked for "Print Statement"
      Then these issues are reported:
        | line | severity |
        | 2    | warning  |
        | 3    | warning  |
        | 6    | warning  |

    # Everything between #if DEBUG and #endif is left alone, though a release build compiles the #else.
    @wip @issue:359
    Scenario: The #else of an #if DEBUG
      Given the Swift file:
        """swift
        #if DEBUG
        print("debug")
        #else
        print("release")
        #endif
        """
      When the file is checked for "Print Statement"
      Then these issues are reported:
        | line | severity |
        | 4    | warning  |

  Rule: Logging, debug-only code and other types' print methods are not

    Scenario: The non-violating examples
      Given the Swift file:
        """swift
        // Structured logging
        logger.info("hello")

        // Inside #if DEBUG — compiled out, suppressed
        #if DEBUG
        print("debug info: \(data)")
        debugPrint(response)
        #endif

        // Member access — not a bare print call
        textField.print()
        """
      When the file is checked for "Print Statement"
      Then nothing is reported
