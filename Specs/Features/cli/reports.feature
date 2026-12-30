Feature: The report

  The text report is for reading, and the JSON one for scripts. Both list the issues in the same order whatever the run,
  so two reports can be compared to see what a change fixed.

  Rule: The text report says where each issue is and what to do, and counts them

    Scenario: One issue
      Given the file Sources/Model.swift in MyApp:
        """swift
        let model = try! load()
        """
      And the configuration file:
        """yaml
        enabled_only:
          - "Force Try"
        """
      When "swiftprojectlint MyApp" is run
      Then the tool prints:
        """
        Sources/Model.swift:1: warning: [Force Try] Force try (try!) will crash on error — use try/catch or try? instead
          suggestion: Use do/catch for error handling or try? to return nil on failure.

        Found 1 issue (1 warning)
        """

    Scenario: None
      Given the file Sources/Model.swift in MyApp:
        """swift
        let model = 1
        """
      And the configuration file:
        """yaml
        enabled_only:
          - "Force Try"
        """
      When "swiftprojectlint MyApp" is run
      Then the tool prints:
        """
        No issues found.
        """

  Rule: Issues are listed by file, then by line, then by rule

    Scenario: The JSON report
      Given the file Sources/B.swift in MyApp:
        """swift
        let first = try! load()
        """
      And the file Sources/A.swift in MyApp:
        """swift
        let second = optional!
        let third = try! load(optional!)
        """
      And the configuration file:
        """yaml
        enabled_only:
          - "Force Unwrap"
          - "Force Try"
        """
      When "swiftprojectlint MyApp --format json" is run
      Then the JSON report lists:
        | file            | line | rule         | severity | kind   |
        | Sources/A.swift | 1    | Force Unwrap | warning  | defect |
        | Sources/A.swift | 2    | Force Try    | warning  | defect |
        | Sources/A.swift | 2    | Force Unwrap | warning  | defect |
        | Sources/B.swift | 1    | Force Try    | warning  | defect |

    Scenario: The text report
      Given the file Sources/B.swift in MyApp:
        """swift
        let first = try! load()
        """
      And the file Sources/A.swift in MyApp:
        """swift
        let second = 2
        let third = try! load()
        let fourth = try! load()
        """
      And the configuration file:
        """yaml
        enabled_only:
          - "Force Try"
        """
      When "swiftprojectlint MyApp" is run
      Then the tool prints:
        """
        Sources/A.swift:2: warning: [Force Try] Force try (try!) will crash on error — use try/catch or try? instead
          suggestion: Use do/catch for error handling or try? to return nil on failure.
        Sources/A.swift:3: warning: [Force Try] Force try (try!) will crash on error — use try/catch or try? instead
          suggestion: Use do/catch for error handling or try? to return nil on failure.
        Sources/B.swift:1: warning: [Force Try] Force try (try!) will crash on error — use try/catch or try? instead
          suggestion: Use do/catch for error handling or try? to return nil on failure.

        Found 3 issues (3 warnings)
        """

  Rule: A run that leaves out a nested package says so

    Background:
      Given the file Packages/Core/Package.swift in MyApp:
        """swift
        let package = Package(name: "Core")
        """
      And the file Packages/Core/Sources/Core.swift in MyApp:
        """swift
        let core = try! load()
        """

    Scenario: In the text report
      When "swiftprojectlint MyApp" is run
      Then the tool prints:
        """
        No issues found. — excludes nested package Core; re-run with --include-nested-packages
        """

    Scenario: With --include-nested-packages its issues are reported
      Given the configuration file:
        """yaml
        enabled_only:
          - "Force Try"
        """
      When "swiftprojectlint MyApp --include-nested-packages --format json" is run
      Then the JSON report lists:
        | file                             | line | rule      | severity | kind   |
        | Packages/Core/Sources/Core.swift | 1    | Force Try | warning  | defect |
