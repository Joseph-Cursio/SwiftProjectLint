Feature: Exit codes

  The exit code tells a script whether the run found an issue at or above the severity given by `--threshold`, which is
  `warning` when it is left out.

  Rule: 0 means there was no issue at or above the threshold

    Scenario Outline: <issues>, with <options>
      Given a project MyApp whose issues are "<issues>"
      When "swiftprojectlint MyApp <options>" is run
      Then the exit code is 0

      Examples:
        | issues        | options             |
        | none          | --threshold info    |
        | info          | --threshold warning |
        | info, warning | --threshold error   |

    Scenario: The threshold is warning by default
      Given a project MyApp whose issues are "info"
      When "swiftprojectlint MyApp" is run
      Then the exit code is 0

  Rule: 1 means there was a warning or info issue at or above the threshold

    Scenario Outline: <issues>, with <options>
      Given a project MyApp whose issues are "<issues>"
      When "swiftprojectlint MyApp <options>" is run
      Then the exit code is 1

      Examples:
        | issues        | options             |
        | info          | --threshold info    |
        | warning       | --threshold info    |
        | warning       | --threshold warning |
        | info, warning | --threshold warning |

  # The reference says 1 for any issue at or above the threshold, errors included, and 2 for invalid arguments.
  # Tests/CLITests/ExitCodeTests.swift pins 2 for errors, and the argument parser exits with 64 (EX_USAGE).
  Rule: Errors and invalid arguments have codes of their own

    @undecided @issue:357
    Scenario Outline: 2 means there was an error: <issues>, with <options>
      Given a project MyApp whose issues are "<issues>"
      When "swiftprojectlint MyApp <options>" is run
      Then the exit code is 2

      Examples:
        | issues               | options             |
        | error                | --threshold error   |
        | error                | --threshold warning |
        | info, warning, error | --threshold info    |

    @undecided @issue:357
    Scenario Outline: 64 means the arguments were wrong: <command>
      Given a project MyApp whose issues are "none"
      When "<command>" is run
      Then the exit code is 64

      Examples:
        | command                                      |
        | swiftprojectlint                             |
        | swiftprojectlint NoSuchFolder                |
        | swiftprojectlint MyApp --threshold fatal     |
        | swiftprojectlint MyApp --categories nonsense |
        | swiftprojectlint MyApp --no-such-option      |

  # It feeds swift-infer rather than gating a build, so issues don't stop a script that runs with `set -e`.
  Rule: --format pbt-seeds exits with 0 whatever it finds

    Scenario: An error
      Given a project MyApp whose issues are "error"
      When "swiftprojectlint MyApp --format pbt-seeds" is run
      Then the exit code is 0
