Feature: SwiftProjectLint Suppression

  Reports each rule that a `// swiftprojectlint:disable` comment names, so that a project can see how often its rules are
  bypassed. A comment that names none hides every rule, this one too, and so isn't reported.

  Rule: A comment that suppresses a rule is reported

    Scenario: A violating example, with the comment after the code
      Given the Swift file:
        """swift
        func helper() { } // swiftprojectlint:disable:this could-be-private
        """
      When the file is checked for "SwiftProjectLint Suppression"
      Then these issues are reported:
        | line | severity |
        | 1    | warning  |

    @undecided @issue:413
    Scenario: The other violating examples, reported at the line below the comment
      Given the Swift file:
        """swift
        // swiftprojectlint:disable force-try
        let val = try! something()

        // swiftprojectlint:disable:next magic-number
        let timeout = 30

        // swiftprojectlint:disable force-try force-unwrap magic-number
        let other = 1

        /* swiftprojectlint:disable print-statement */
        print("debug")
        """
      When the file is checked for "SwiftProjectLint Suppression"
      Then these issues are reported:
        | line | severity |
        | 2    | warning  |
        | 5    | warning  |
        | 8    | warning  |
        | 8    | warning  |
        | 8    | warning  |
        | 11   | warning  |

    @undecided @issue:413
    Scenario: A comment that names no rule hides its own report
      Given the Swift file:
        """swift
        // swiftprojectlint:disable
        let val = try! something()
        """
      When the file is checked for "SwiftProjectLint Suppression"
      Then nothing is reported

  Rule: Turning a rule back on, or suppressing one of SwiftLint's, is not

    Scenario: The non-violating examples
      Given the Swift file:
        """swift
        // This is a normal comment
        let value = 42

        // swiftprojectlint:enable force-try
        let restored = try! something()

        // swiftlint:disable force_cast
        let val = foo as! Bar
        """
      When the file is checked for "SwiftProjectLint Suppression"
      Then nothing is reported

  # The guides teach the comment and don't mention this. The rule is on by default, and a warning.
  Rule: Suppressing a finding the way the guides show

    Background:
      Given the configuration file:
        """yaml
        enabled_only:
          - "Print Statement"
          - "SwiftProjectLint Suppression"
        rules:
          "Print Statement":
            severity: info
        """

    Scenario: A build with an info issue passes
      Given the file Shop.swift in MyApp:
        """swift
        public func show() {
            print("Open")
        }
        """
      When "swiftprojectlint MyApp --format json" is run
      Then the JSON report lists:
        | file       | line | rule            | severity | kind   |
        | Shop.swift | 2    | Print Statement | info     | defect |
      And the exit code is 0

    @undecided @issue:413
    Scenario: The same build fails once the issue is suppressed
      Given the file Shop.swift in MyApp:
        """swift
        public func show() {
            print("Open") // swiftprojectlint:disable:this print-statement
        }
        """
      When "swiftprojectlint MyApp --format json" is run
      Then the JSON report lists:
        | file       | line | rule                         | severity | kind   |
        | Shop.swift | 2    | SwiftProjectLint Suppression | warning  | defect |
      And the exit code is 1
