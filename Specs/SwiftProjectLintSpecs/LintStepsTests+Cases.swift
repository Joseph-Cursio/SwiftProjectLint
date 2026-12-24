/// The false scenarios, by the steps they are for.
extension LintStepsTests {
    private static let swiftFile = """
        Given the Swift file:
          \"\"\"swift
          // swiftprojectlint:disable:next force-try
          let first = try! load()
          let second = try! load()
          \"\"\"

        """
    private static let oneFile = """
        Given a project with a force try in each of these files:
          | Sources/App.swift |

        """
    private static let forceTryTurnedOff = """
        Given the configuration file:
          \"\"\"yaml
          disabled_rules: ["Force Try"]
          \"\"\"
        When the rules to run are worked out

        """

    private static let misspelledRule = """
        Given a project MyApp whose issues are "none"
        And the configuration file:
          \"\"\"yaml
          disabled_rules: ["force-try"]
          \"\"\"
        When "swiftprojectlint MyApp" is run

        """

    private static func found(line: Int, rule: String = "Force Try") -> String {
        swiftFile + "And the issues found are:\n  | line | rule |\n  | \(line) | \(rule) |\n"
    }

    static let suppression: [Case] = [
        Case(
            testDescription: "an issue said to be left that was suppressed",
            steps: found(line: 2) + """
                When inline suppression is applied
                Then the issues left are:
                  | line | rule      |
                  | 2    | Force Try |
                """,
            failingStep: "the issues left are:",
            message: "the feature has 1 row, and the result has 0 rows"
        ),
        Case(
            testDescription: "an issue left that isn't mentioned",
            steps: found(line: 3) + "When inline suppression is applied\nThen no issues are left",
            failingStep: "no issues are left",
            message: "+ | 3    | Force Try |"
        ),
        Case(
            testDescription: "none left when there were none",
            steps: swiftFile + """
                And the issues found are:
                  | line | rule |
                When inline suppression is applied
                Then no issues are left
                """,
            failingStep: "no issues are left",
            message: "No issues were found to begin with."
        ),
        Case(
            testDescription: "an issue past the end of the file",
            steps: found(line: 9),
            failingStep: "the issues found are:",
            message: "There is no line \"9\": the Swift file has 3."
        ),
        Case(
            testDescription: "an issue of a rule there isn't",
            steps: found(line: 2, rule: "force-try"),
            failingStep: "the issues found are:",
            message: "No rule is called \"force-try\"."
        ),
        Case(
            testDescription: "a Swift file that doesn't parse",
            steps: "Given the Swift file:\n  \"\"\"swift\n  let = try! load(\n  \"\"\"",
            failingStep: "the Swift file:",
            message: "The Swift file doesn't parse"
        ),
    ]

    static let projects: [Case] = [
        Case(
            testDescription: "a file whose force try isn't mentioned",
            steps: oneFile + """
                When the project is linted
                Then force tries are reported in these files:
                  | Sources/Other.swift |
                """,
            failingStep: "force tries are reported in these files:",
            message: "+ | Sources/App.swift   |"
        ),
        Case(
            testDescription: "a force try with the wrong severity",
            steps: oneFile + """
                When the project is linted
                Then force tries are reported with these severities:
                  | file              | severity |
                  | Sources/App.swift | info     |
                """,
            failingStep: "force tries are reported with these severities:",
            message: "+ | Sources/App.swift | warning  |"
        ),
        Case(
            testDescription: "an issue with the wrong severity",
            steps: swiftFile + """
                When the file is checked for "Force Try"
                Then these issues are reported:
                  | line | severity |
                  | 3    | error    |
                """,
            failingStep: "these issues are reported:",
            message: "+ | 3    | warning  |"
        ),
        Case(
            testDescription: "nothing reported in a file with an issue",
            steps: swiftFile + "When the file is checked for \"Force Try\"\nThen nothing is reported",
            failingStep: "nothing is reported",
            message: "+ | 3    | Force Try |"
        ),
        Case(
            testDescription: "nothing reported before anything was checked",
            steps: swiftFile + "Then nothing is reported",
            failingStep: "nothing is reported",
            message: "Nothing was checked yet"
        ),
    ]

    static let ruleSelection: [Case] = [
        Case(
            testDescription: "a rule turned off that is said to run",
            steps: forceTryTurnedOff + "Then every rule that is on by default runs",
            failingStep: "every rule that is on by default runs",
            message: "+ | Force Try doesn't run |"
        ),
        Case(
            testDescription: "the wrong rule turned off",
            steps: forceTryTurnedOff + "Then every rule that is on by default runs, except:\n  | Magic Number |",
            failingStep: "every rule that is on by default runs, except:",
            message: "+ | Magic Number runs"
        ),
        Case(
            testDescription: "an opt-in rule as an exception to those on by default",
            steps: forceTryTurnedOff + "Then every rule that is on by default runs, except:\n  | Hardcoded Strings |",
            failingStep: "every rule that is on by default runs, except:",
            message: "Hardcoded Strings isn't on by default"
        ),
        Case(
            testDescription: "one rule said to run when others do",
            steps: forceTryTurnedOff + "Then these rules run:\n  | Magic Number |",
            failingStep: "these rules run:",
            message: "The rules that run: the feature has 1 row"
        ),
        Case(
            testDescription: "no rules said to run when some do",
            steps: forceTryTurnedOff + "Then no rules run",
            failingStep: "no rules run",
            message: "The rules that run: the feature has 0 rows"
        ),
        Case(
            testDescription: "a rule turned off among those said to run",
            steps: forceTryTurnedOff + "Then the rules that run include:\n  | Magic Number |\n  | Force Try |",
            failingStep: "the rules that run include:",
            message: "Force Try doesn't run."
        ),
        Case(
            testDescription: "a rule that runs said not to",
            steps: forceTryTurnedOff + "Then these rules don't run:\n  | Force Try |\n  | Magic Number |",
            failingStep: "these rules don't run:",
            message: "Magic Number runs."
        ),
        Case(
            testDescription: "a category there isn't",
            steps: "When the rules to run are worked out with --categories style",
            failingStep: "the rules to run are worked out with --categories style",
            message: "No category is called \"style\"."
        ),
    ]

    static let tool: [Case] = [
        Case(
            testDescription: "the wrong exit code",
            steps: """
                Given a project MyApp whose issues are "warning"
                When "swiftprojectlint MyApp" is run
                Then the exit code is 0
                """,
            failingStep: "the exit code is 0",
            message: "actual:   1"
        ),
        Case(
            testDescription: "a warning that isn't given",
            steps: misspelledRule + """
                Then the tool warns:
                  | enabled_only: ignored, because disabled_rules is also set. |
                """,
            failingStep: "the tool warns:",
            message: "+ | disabled_rules: 'force-try' is not a rule, so it is ignored. Did you mean 'Force Try'?"
        ),
        Case(
            testDescription: "no warnings when there is one",
            steps: misspelledRule + "Then the tool gives no warnings",
            failingStep: "the tool gives no warnings",
            message: "'force-try' is not a rule"
        ),
        Case(
            testDescription: "a severity there isn't",
            steps: "Given a project MyApp whose issues are \"info, fatal\"",
            failingStep: "a project MyApp whose issues are \"info, fatal\"",
            message: "No severity is called \"fatal\"."
        ),
        Case(
            testDescription: "a command that isn't the tool's",
            steps: "Given a project MyApp whose issues are \"none\"\nWhen \"swiftlint MyApp\" is run",
            failingStep: "\"swiftlint MyApp\" is run",
            message: "A command starts with swiftprojectlint."
        ),
    ]
}
