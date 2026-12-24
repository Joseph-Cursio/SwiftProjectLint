Feature: Magic Number

  Reports a number of 10 or more that is written at least twice in a file, in a call's arguments or as a variable's first
  value. The examples are based on those on the rule's page, Docs/rules/magic-number.md.

  Rule: A repeated number is reported each time, as info

    Scenario: The second violating example, a value and an argument
      Given the Swift file:
        """swift
        // Business logic number repeated
        let maxItems = 100
        Text("\(items.count)").tag(100)
        """
      When the file is checked for "Magic Number"
      Then these issues are reported:
        | line | severity |
        | 2    | info     |
        | 3    | info     |

    # The page gives this as a violating example, but says the rule checks initial values and arguments, and a comparison
    # is neither.
    @undecided @issue:360
    Scenario: The first violating example, a comparison, isn't reported
      Given the Swift file:
        """swift
        // Score thresholds repeated without a named constant
        if score >= 80 { grade = "B" }
        if score >= 80 { showBadge = true }
        """
      When the file is checked for "Magic Number"
      Then nothing is reported

  Rule: Other numbers are not

    Scenario: The non-violating examples
      Given the Swift file:
        """swift
        // Named constant
        let maxRetries = 3
        let defaultTimeout: TimeInterval = 30

        func configure() {
            connection.timeout = defaultTimeout
            retry(count: maxRetries)
        }

        // SwiftUI layout values — not flagged
        Text("Hello")
            .padding(16)
            .frame(width: 300, height: 200)
            .cornerRadius(12)
        """
      When the file is checked for "Magic Number"
      Then nothing is reported

    Scenario: One written once, or below 10
      Given the Swift file:
        """swift
        send(retries: 42)
        wait(9)
        wait(9)
        """
      When the file is checked for "Magic Number"
      Then nothing is reported

    Scenario: A repeated layout value
      Given the Swift file:
        """swift
        Text("Name").padding(16)
        Text("Email").padding(16)
        """
      When the file is checked for "Magic Number"
      Then nothing is reported
