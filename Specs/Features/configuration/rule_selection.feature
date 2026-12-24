Feature: Choosing which rules run

  Most rules are on by default, and a few are opt-in. In .swiftprojectlint.yml, `disabled_rules` turns rules off, and
  `enabled_only` runs the rules it lists and no others. Both take rules' display names.

  Rule: Without either list, the rules that are on by default run

    Scenario: No configuration file
      When the rules to run are worked out
      Then every rule that is on by default runs
      And these rules don't run:
        | Hardcoded Strings   |
        | Magic Layout Number |

    Scenario: A configuration file that isn't valid YAML counts as none
      Given the configuration file:
        """yaml
        disabled_rules: ["Force Try"
        """
      When the rules to run are worked out
      Then every rule that is on by default runs

    # Each of these rules' pages says that it is opt-in. RULES.md and the reference don't, and the rules run.
    @undecided @issue:361
    Scenario: Rules that run by default though their own pages say they don't
      When the rules to run are worked out
      Then the rules that run include:
        | GeometryReader Overuse       |
        | Legacy Array Init            |
        | Legacy Closure Syntax        |
        | Nested Generic Complexity    |
        | View Model Direct DB Access  |
        | iOS 17 Observation Migration |
        | onReceive Without Debounce   |

  Rule: disabled_rules turns off the rules it names

    Scenario: Two rules turned off
      Given the configuration file:
        """yaml
        disabled_rules:
          - "Force Try"
          - "Magic Number"
        """
      When the rules to run are worked out
      Then every rule that is on by default runs, except:
        | Force Try    |
        | Magic Number |

    Scenario: A name that is no rule's is ignored
      Given the configuration file:
        """yaml
        disabled_rules:
          - "Force Try"
          - "No Such Rule"
        """
      When the rules to run are worked out
      Then every rule that is on by default runs, except:
        | Force Try |

    Scenario: A single name that isn't in a list turns nothing off
      Given the configuration file:
        """yaml
        disabled_rules: "Force Try"
        """
      When the rules to run are worked out
      Then every rule that is on by default runs

  Rule: enabled_only runs only the rules it names

    Scenario: An opt-in rule runs when it is listed
      Given the configuration file:
        """yaml
        enabled_only:
          - "Force Try"
          - "Hardcoded Strings"
        """
      When the rules to run are worked out
      Then these rules run:
        | Force Try         |
        | Hardcoded Strings |

    # The CLI warns about each of these, as the run then reports nothing and exits 0.
    Scenario Outline: An enabled_only that names no rule runs none
      Given the configuration file:
        """yaml
        enabled_only: <value>
        """
      When the rules to run are worked out
      Then no rules run

      Examples:
        | value                             |
        | ["No Such Rule"]                  |
        | []                                |
        |                                   |
        | "Force Try"                       |
        | ["Unknown", "File Parsing Error"] |

  Rule: disabled_rules wins when both are given

    Scenario: enabled_only is ignored
      Given the configuration file:
        """yaml
        disabled_rules:
          - "Force Try"
        enabled_only:
          - "Magic Number"
        """
      When the rules to run are worked out
      Then every rule that is on by default runs, except:
        | Force Try |

    Scenario: Unless disabled_rules names nothing known
      Given the configuration file:
        """yaml
        disabled_rules:
          - "No Such Rule"
        enabled_only:
          - "Magic Number"
        """
      When the rules to run are worked out
      Then these rules run:
        | Magic Number |

    # The reference says disabled_rules wins when it "names at least one known rule", and that Unknown and File Parsing
    # Error are identifiers the linter uses internally, not rules. So Magic Number alone should run. The loader counts
    # them as known, and the CLI says both that 'Unknown' is ignored and that enabled_only is.
    @undecided @issue:356
    Scenario Outline: An internal identifier in disabled_rules counts as a known rule
      Given the configuration file:
        """yaml
        disabled_rules:
          - "<identifier>"
        enabled_only:
          - "Magic Number"
        """
      When the rules to run are worked out
      Then every rule that is on by default runs

      Examples:
        | identifier         |
        | Unknown            |
        | File Parsing Error |

  Rule: --categories narrows whatever the configuration chose

    Scenario: Only the listed rules in the category run
      Given the configuration file:
        """yaml
        enabled_only:
          - "Force Try"
          - "Hardcoded Secret"
        """
      When the rules to run are worked out with --categories security
      Then these rules run:
        | Hardcoded Secret |

    Scenario: It doesn't turn on the category's opt-in rules
      When the rules to run are worked out with --categories codeQuality
      Then these rules don't run:
        | Hardcoded Strings |
        | Hardcoded Secret  |
