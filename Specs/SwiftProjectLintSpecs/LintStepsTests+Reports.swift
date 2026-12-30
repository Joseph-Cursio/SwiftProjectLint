/// Steps that check one rule across a project, and what the tool prints.
extension LintStepsTests {
    private static let twoFiles = """
        Given the file A.swift in MyApp:
          \"\"\"swift
          let first = try! load()
          \"\"\"
        And the file B.swift in MyApp:
          \"\"\"swift
          let second = 2
          \"\"\"

        """

    static let reports: [Case] = [
        Case(
            testDescription: "a place that isn't reported",
            steps: twoFiles + """
                When the project is checked for "Force Try"
                Then these places are reported:
                  | file    | line |
                  | A.swift | 1    |
                  | B.swift | 1    |
                """,
            failingStep: "these places are reported:",
            message: "- | B.swift | 1    |"
        ),
        Case(
            testDescription: "a configuration file and a check for one rule",
            steps: twoFiles + """
                And the configuration file:
                  \"\"\"yaml
                  disabled_rules: ["Magic Number"]
                  \"\"\"
                When the project is checked for "Force Try"
                """,
            failingStep: "the project is checked for \"Force Try\"",
            message: "Lint the project instead."
        ),
        Case(
            testDescription: "a check of a project with no files",
            steps: "When the project is checked for \"Force Try\"",
            failingStep: "the project is checked for \"Force Try\"",
            message: "The project has no files."
        ),
        Case(
            testDescription: "a file of the project that doesn't parse",
            steps: """
                Given the file A.swift in MyApp:
                  \"\"\"swift
                  let first = {
                  \"\"\"
                """,
            failingStep: "the file A.swift in MyApp:",
            message: "doesn't parse"
        ),
        Case(
            testDescription: "a report that isn't what was printed",
            steps: """
                Given a project MyApp whose issues are "none"
                When "swiftprojectlint MyApp" is run
                Then the tool prints:
                  \"\"\"
                  All is well.
                  \"\"\"
                """,
            failingStep: "the tool prints:",
            message: "No issues found."
        ),
        Case(
            testDescription: "a JSON report without its issue",
            steps: """
                Given a project MyApp whose issues are "warning"
                When "swiftprojectlint MyApp --format json" is run
                Then the JSON report lists:
                  | file | line | rule | severity | kind |
                """,
            failingStep: "the JSON report lists:",
            message: "Force Unwrap"
        ),
    ]
}
