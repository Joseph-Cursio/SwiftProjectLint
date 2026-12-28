/// The false scenarios about the layer rules.
extension LintStepsTests {
    private static let forbiddenImport = """
        Given the configuration file:
          \"\"\"yaml
          architectural_layers:
            domain:
              paths: ["Domain/"]
              forbidden_imports: ["CoreData"]
          \"\"\"
        And the file Domain/Store.swift in MyApp:
          \"\"\"swift
          import CoreData
          \"\"\"

        """

    static let layers: [Case] = [
        Case(
            testDescription: "a forbidden import on the wrong line",
            steps: forbiddenImport + """
                When the project is linted
                Then the layer rules report:
                  | file               | line | problem                                              |
                  | Domain/Store.swift | 2    | 'CoreData' must not be imported in the 'domain' layer |
                """,
            failingStep: "the layer rules report:",
            message: "+ | Domain/Store.swift | 1 "
        ),
        Case(
            testDescription: "a table of layer problems with no rows",
            steps: forbiddenImport + """
                When the project is linted
                Then the layer rules report:
                  | file | line | problem |
                """,
            failingStep: "the layer rules report:",
            message: "say \"the layer rules report nothing\""
        ),
        Case(
            testDescription: "no layer problems when there is one",
            steps: forbiddenImport + "When the project is linted\nThen the layer rules report nothing",
            failingStep: "the layer rules report nothing",
            message: "'CoreData' must not be imported"
        ),
    ]
}
