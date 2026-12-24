Feature: Changing a rule's severity

  `severity` under a rule in `rules:` replaces the severity the rule reports with. Force Try's own is warning.

  Background:
    Given a project with a force try in each of these files:
      | Sources/App.swift |

  Scenario Outline: The severity given is the one reported: <severity>
    Given the configuration file:
      """yaml
      rules:
        "Force Try":
          severity: <severity>
      """
    When the project is linted
    Then force tries are reported with these severities:
      | file              | severity   |
      | Sources/App.swift | <reported> |

    Examples:
      | severity | reported |
      | error    | error    |
      | info     | info     |
      | ERROR    | error    |

  Scenario: A rule's excluded_paths alone leaves its severity as it was
    Given the configuration file:
      """yaml
      rules:
        "Force Try":
          excluded_paths:
            - "Legacy/"
      """
    When the project is linted
    Then force tries are reported with these severities:
      | file              | severity |
      | Sources/App.swift | warning  |

  Scenario: Giving an opt-in rule a severity doesn't turn it on
    Given the configuration file:
      """yaml
      rules:
        "Hardcoded Strings":
          severity: error
      """
    When the rules to run are worked out
    Then every rule that is on by default runs

  # The tool warns about a rule name it doesn't know, but not about this.
  @undecided @issue:362
  Scenario: A severity there isn't is ignored without a warning
    Given a project MyApp whose issues are "warning"
    And the configuration file:
      """yaml
      enabled_only: ["Force Unwrap"]
      rules:
        "Force Unwrap":
          severity: critical
      """
    When "swiftprojectlint MyApp --threshold error" is run
    Then the tool gives no warnings
    And the exit code is 0
