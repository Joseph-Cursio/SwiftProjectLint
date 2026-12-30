Feature: Inline suppression comments

  A `// swiftprojectlint:` comment hides issues from the report. What it hides depends on its directive (`disable`,
  `enable`, `disable:next` or `disable:this`) and on the rules it names.

  Each scenario lists the issues the rules found, by line, and then the ones left once the comments are applied.

  Rule: disable:next covers the next line of code

    Scenario: The line after the comment
      Given the Swift file:
        """swift
        // swiftprojectlint:disable:next force-try
        let model = try! load()
        let other = try! load()
        """
      And the issues found are:
        | line | rule      |
        | 2    | Force Try |
        | 3    | Force Try |
      When inline suppression is applied
      Then the issues left are:
        | line | rule      |
        | 3    | Force Try |

    # It once covered line + 1 and nothing else, so a doc comment took the suppression meant for its declaration.
    Scenario: disable:next skips a doc comment and suppresses only the rules it names
      Given the Swift file:
        """swift
        // swiftprojectlint:disable:next force-try
        /// Loads the model.
        let model = try! load(42)
        """
      And the issues found are:
        | line | rule         |
        | 3    | Force Try    |
        | 3    | Magic Number |
      When inline suppression is applied
      Then the issues left are:
        | line | rule         |
        | 3    | Magic Number |

    Scenario: Blank lines and several comment lines are skipped too
      Given the Swift file:
        """swift
        // swiftprojectlint:disable:next force-try

        // The file ships with the app.
        /// Loads the model.
        ///
        /// It never fails.

        let model = try! load()
        """
      And the issues found are:
        | line | rule      |
        | 8    | Force Try |
      When inline suppression is applied
      Then no issues are left

    Scenario: It stops at the first line of code, even one with no issue
      Given the Swift file:
        """swift
        // swiftprojectlint:disable:next force-try
        let name = "model"
        let model = try! load(name)
        """
      And the issues found are:
        | line | rule      |
        | 3    | Force Try |
      When inline suppression is applied
      Then the issues left are:
        | line | rule      |
        | 3    | Force Try |

    # Only lines that start with // once counted as comments, so the /** */ line took the suppression.
    Scenario: A block comment is skipped like any other comment
      Given the Swift file:
        """swift
        // swiftprojectlint:disable:next force-try
        /** Loads the model. */
        let model = try! load()
        """
      And the issues found are:
        | line | rule      |
        | 3    | Force Try |
      When inline suppression is applied
      Then no issues are left

    Scenario: A block comment over several lines is skipped whole
      Given the Swift file:
        """swift
        // swiftprojectlint:disable:next force-try
        /*
        Loads the model.
        let old = try! load(1)

        /* It never fails. */
        */
        let model = try! load()
        let other = try! load()
        """
      And the issues found are:
        | line | rule      |
        | 8    | Force Try |
        | 9    | Force Try |
      When inline suppression is applied
      Then the issues left are:
        | line | rule      |
        | 9    | Force Try |

    Scenario: Code on the line where a block comment ends is the next line of code
      Given the Swift file:
        """swift
        // swiftprojectlint:disable:next force-try
        /* Loads
        the model. */ let model = try! load()
        let other = try! load()
        """
      And the issues found are:
        | line | rule      |
        | 3    | Force Try |
        | 4    | Force Try |
      When inline suppression is applied
      Then the issues left are:
        | line | rule      |
        | 4    | Force Try |

  Rule: disable:this covers the line the comment is on

    # It was once ignored here, which is where README.md and the user guide show it.
    Scenario: A comment at the end of a line of code
      Given the Swift file:
        """swift
        let limit = 42 // swiftprojectlint:disable:this magic-number
        let other = 42
        """
      And the issues found are:
        | line | rule         |
        | 1    | Magic Number |
        | 2    | Magic Number |
      When inline suppression is applied
      Then the issues left are:
        | line | rule         |
        | 2    | Magic Number |

    Scenario: On a line of its own, it doesn't reach the code below
      Given the Swift file:
        """swift
        // swiftprojectlint:disable:this magic-number
        let limit = 42
        """
      And the issues found are:
        | line | rule         |
        | 2    | Magic Number |
      When inline suppression is applied
      Then the issues left are:
        | line | rule         |
        | 2    | Magic Number |

  Rule: disable, enable and disable:next need a line of their own

    # A disable after code most likely means that line. Reading it would hide the rest of the file's issues too.
    Scenario Outline: After code, the comment is ignored
      Given the Swift file:
        """swift
        let first = try! load() // swiftprojectlint:<directive> force-try
        let second = try! load()
        """
      And the issues found are:
        | line | rule      |
        | 1    | Force Try |
        | 2    | Force Try |
      When inline suppression is applied
      Then the issues left are:
        | line | rule      |
        | 1    | Force Try |
        | 2    | Force Try |

      Examples:
        | directive    |
        | disable      |
        | disable:next |

    Scenario: An enable after code doesn't end a disable
      Given the Swift file:
        """swift
        // swiftprojectlint:disable force-try
        let first = try! load() // swiftprojectlint:enable force-try
        let second = try! load()
        """
      And the issues found are:
        | line | rule      |
        | 2    | Force Try |
        | 3    | Force Try |
      When inline suppression is applied
      Then no issues are left

  Rule: disable covers everything from the comment to the matching enable

    Scenario: The lines between the two comments
      Given the Swift file:
        """swift
        let first = try! load()
        // swiftprojectlint:disable force-try
        let second = try! load()
        let third = try! load()
        // swiftprojectlint:enable force-try
        let fourth = try! load()
        """
      And the issues found are:
        | line | rule      |
        | 1    | Force Try |
        | 3    | Force Try |
        | 4    | Force Try |
        | 6    | Force Try |
      When inline suppression is applied
      Then the issues left are:
        | line | rule      |
        | 1    | Force Try |
        | 6    | Force Try |

    Scenario: With no enable, it covers the rest of the file
      Given the Swift file:
        """swift
        let first = try! load()
        // swiftprojectlint:disable force-try
        let second = try! load()

        let third = try! load()
        """
      And the issues found are:
        | line | rule      |
        | 1    | Force Try |
        | 3    | Force Try |
        | 5    | Force Try |
      When inline suppression is applied
      Then the issues left are:
        | line | rule      |
        | 1    | Force Try |

    Scenario: enable turns back on only the rules it names
      Given the Swift file:
        """swift
        // swiftprojectlint:disable force-try magic-number
        let first = try! load(42)
        // swiftprojectlint:enable force-try
        let second = try! load(42)
        """
      And the issues found are:
        | line | rule         |
        | 2    | Force Try    |
        | 2    | Magic Number |
        | 4    | Force Try    |
        | 4    | Magic Number |
      When inline suppression is applied
      Then the issues left are:
        | line | rule      |
        | 4    | Force Try |

    # The reference says to leave the names out "to target every rule", which reads as if this enable should end the
    # force-try region. It ends only a disable that named no rules either.
    @undecided @issue:355
    Scenario: An enable with no names doesn't end a disable that has some
      Given the Swift file:
        """swift
        // swiftprojectlint:disable force-try
        let first = try! load()
        // swiftprojectlint:enable
        let second = try! load()
        """
      And the issues found are:
        | line | rule      |
        | 2    | Force Try |
        | 4    | Force Try |
      When inline suppression is applied
      Then no issues are left

    # The user guide says enable will "re-enable a suppressed rule", which force-try is here.
    @undecided @issue:355
    Scenario: An enable with a name doesn't turn that rule back on after a disable with none
      Given the Swift file:
        """swift
        // swiftprojectlint:disable
        let first = try! load()
        // swiftprojectlint:enable force-try
        let second = try! load()
        """
      And the issues found are:
        | line | rule      |
        | 2    | Force Try |
        | 4    | Force Try |
      When inline suppression is applied
      Then no issues are left

  Rule: The names on a comment decide which rules it covers

    Scenario: No names means every rule
      Given the Swift file:
        """swift
        // swiftprojectlint:disable:next
        let model = try! load(42)
        """
      And the issues found are:
        | line | rule         |
        | 2    | Force Try    |
        | 2    | Magic Number |
      When inline suppression is applied
      Then no issues are left

    Scenario: Several names, separated by spaces, cover each of those rules
      Given the Swift file:
        """swift
        // swiftprojectlint:disable:next force-try magic-number
        let model = try! load(42)!
        """
      And the issues found are:
        | line | rule         |
        | 2    | Force Try    |
        | 2    | Force Unwrap |
        | 2    | Magic Number |
      When inline suppression is applied
      Then the issues left are:
        | line | rule         |
        | 2    | Force Unwrap |

    # It once suppressed every rule, as if the comment had named none.
    Scenario: A comment whose names are all unknown covers no rule
      Given the Swift file:
        """swift
        // swiftprojectlint:disable no-such-rule
        let model = try! load(42)
        """
      And the issues found are:
        | line | rule         |
        | 2    | Force Try    |
        | 2    | Magic Number |
      When inline suppression is applied
      Then the issues left are:
        | line | rule         |
        | 2    | Force Try    |
        | 2    | Magic Number |

    Scenario: An unknown name beside a known one is ignored
      Given the Swift file:
        """swift
        // swiftprojectlint:disable:next no-such-rule force-try
        let model = try! load(42)
        """
      And the issues found are:
        | line | rule         |
        | 2    | Force Try    |
        | 2    | Magic Number |
      When inline suppression is applied
      Then the issues left are:
        | line | rule         |
        | 2    | Magic Number |

  Rule: Only a comment is a directive

    # Suppression comments were once looked for line by line, in strings too.
    Scenario: A directive inside a multi-line string suppresses nothing
      Given the Swift file:
        ```swift
        let help = """
        // swiftprojectlint:disable
        """
        let model = try! load()
        ```
      And the issues found are:
        | line | rule      |
        | 4    | Force Try |
      When inline suppression is applied
      Then the issues left are:
        | line | rule      |
        | 4    | Force Try |

    Scenario: A directive quoted in a string on the same line suppresses nothing
      Given the Swift file:
        """swift
        let help = "// swiftprojectlint:disable:this force-try" + (try! load())
        """
      And the issues found are:
        | line | rule      |
        | 1    | Force Try |
      When inline suppression is applied
      Then the issues left are:
        | line | rule      |
        | 1    | Force Try |

    Scenario: A directive inside a block comment suppresses nothing
      Given the Swift file:
        """swift
        /*
        // swiftprojectlint:disable
        */
        let model = try! load()
        """
      And the issues found are:
        | line | rule      |
        | 4    | Force Try |
      When inline suppression is applied
      Then the issues left are:
        | line | rule      |
        | 4    | Force Try |

  # An issue about a modifier is given the line its view starts on, so the comment has to go there. Nothing says that this
  # one had no effect.
  Rule: A comment on a modifier covers the issue about that modifier

    @wip @issue:418
    Scenario: A deprecated modifier, some lines below the view it is for
      Given the file Panel.swift in MyApp:
        """swift
        struct Panel: View {
            var body: some View {
                Text("Panel")
                    .padding()
                    .foregroundColor(.red) // swiftprojectlint:disable:this foreground-color-deprecated
            }
        }
        """
      When the project is checked for "Foreground Color Deprecated"
      Then nothing is reported
