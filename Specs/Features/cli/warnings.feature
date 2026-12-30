Feature: Warnings about the setup

  A mistake in the configuration file or in a suppression comment can make a run check less than its author thinks. The
  tool says so on standard error, and carries on with the run.

  Each scenario lists the lines of the warning that name a mistake, in order.

  Background:
    Given a project MyApp whose issues are "none"

  Rule: Mistakes in the configuration file

    Scenario: A name that is no rule's, with the rule it probably meant
      Given the configuration file:
        """yaml
        disabled_rules:
          - "magic-number"
          - "ForceTry"
          - "No Such Rule"
        """
      When "swiftprojectlint MyApp" is run
      Then the tool warns:
        | disabled_rules: 'magic-number' is not a rule, so it is ignored. Did you mean 'Magic Number'? |
        | disabled_rules: 'ForceTry' is not a rule, so it is ignored. Did you mean 'Force Try'?        |
        | disabled_rules: 'No Such Rule' is not a rule, so it is ignored. No rule has that name.       |

    Scenario: A name under rules: is checked too
      Given the configuration file:
        """yaml
        rules:
          "force-try":
            severity: info
        """
      When "swiftprojectlint MyApp" is run
      Then the tool warns:
        | rules: 'force-try' is not a rule, so it is ignored. Did you mean 'Force Try'? |

    Scenario: An enabled_only that names no rule, which would otherwise look like a clean run
      Given the configuration file:
        """yaml
        enabled_only:
          - "No Such Rule"
        """
      When "swiftprojectlint MyApp" is run
      Then the tool warns:
        | enabled_only: 'No Such Rule' is not a rule, so it is ignored. No rule has that name. |
        | enabled_only: names no known rule, so this run checks nothing.                       |
      And the exit code is 0

    Scenario: An enabled_only that disabled_rules overrides
      Given the configuration file:
        """yaml
        disabled_rules:
          - "Force Try"
        enabled_only:
          - "Magic Number"
        """
      When "swiftprojectlint MyApp" is run
      Then the tool warns:
        | enabled_only: ignored, because disabled_rules is also set. |

    Scenario: A rule list that isn't a list
      Given the configuration file:
        """yaml
        disabled_rules: "Force Try"
        """
      When "swiftprojectlint MyApp" is run
      Then the tool warns:
        | disabled_rules: expected a list of rule names, so it is read as empty. |

    Scenario Outline: A file that isn't YAML with settings in it: <text>
      Given the configuration file:
        """yaml
        <text>
        """
      When "swiftprojectlint MyApp" is run
      Then the tool warns:
        | MyApp/.swiftprojectlint.yml: not a YAML mapping, so the default configuration is used. |

      Examples:
        | text                         |
        | disabled_rules: ["Force Try" |
        | Force Try                    |

    Scenario: A file named with --config that isn't there
      When "swiftprojectlint MyApp --config strict.yml" is run
      Then the tool warns:
        | strict.yml: no such file, so the default configuration is used. |

    Scenario Outline: An empty configuration is no mistake: <text>
      Given the configuration file:
        """yaml
        <text>
        """
      When "swiftprojectlint MyApp" is run
      Then the tool gives no warnings

      Examples:
        | text           |
        | # Nothing yet. |
        | ---            |

    # The reference promises a warning for each mistake that changes which rules run, and the first of these does. The
    # second changes which files are checked, which the reference doesn't mention. Both are silent.
    @wip @issue:412
    Scenario Outline: A setting there isn't: <setting>
      Given the configuration file:
        """yaml
        <setting>:
          - "<value>"
        """
      When "swiftprojectlint MyApp" is run
      Then the tool warns:
        | <setting>: is not a setting, so it is ignored. Did you mean '<meant>'? |

      Examples:
        | setting       | value     | meant          |
        | disable_rules | Force Try | disabled_rules |
        | exclude_paths | Tests/    | excluded_paths |

  Rule: Suppression comments that name no rule

    Scenario: The file, the line and the rule it probably meant
      Given the file Sources/Model.swift in MyApp:
        """swift
        import Foundation

        // swiftprojectlint:disable:next legacy-observable-object
        final class Model {}
        """
      When "swiftprojectlint MyApp" is run
      Then the tool warns:
        | Sources/Model.swift:3: unknown rule 'legacy-observable-object' — did you mean 'legacy-observableobject'? This directive now suppresses nothing. |

    Scenario: Beside a known name, the comment still works
      Given the file Sources/Model.swift in MyApp:
        """swift
        // swiftprojectlint:disable:next force-try no-such-rule
        let model = try! load()
        """
      When "swiftprojectlint MyApp" is run
      Then the tool warns:
        | Sources/Model.swift:1: unknown rule 'no-such-rule' — no rule by that name. |
      And the exit code is 0
