Feature: Force Try

  Reports each `try!`, which crashes the program if the call throws. The examples are those on the rule's page,
  Docs/rules/force-try.md.

  Rule: Every try! is reported, as a warning

    Scenario: The violating examples
      Given the Swift file:
        """swift
        // Force try — crashes on error
        let data = try! JSONDecoder().decode(Model.self, from: jsonData)
        let value = try! someFunc()
        """
      When the file is checked for "Force Try"
      Then these issues are reported:
        | line | severity |
        | 2    | warning  |
        | 3    | warning  |

    Scenario: A try! inside a closure or another call
      Given the Swift file:
        """swift
        let models = files.map { file in
            try! decode(file)
        }
        show(try! someFunc())
        """
      When the file is checked for "Force Try"
      Then these issues are reported:
        | line | severity |
        | 2    | warning  |
        | 4    | warning  |

  Rule: try and try? are not

    Scenario: The non-violating examples
      Given the Swift file:
        """swift
        // Regular try inside do/catch
        do {
            let result = try someFunc()
        } catch {
            handleError(error)
        }

        // Optional try
        let result = try? someFunc()
        """
      When the file is checked for "Force Try"
      Then nothing is reported

    Scenario: The fix the page suggests
      Given the Swift file:
        """swift
        let data = try? JSONDecoder().decode(Model.self, from: jsonData)

        do {
            let result = try riskyOperation()
        } catch {
            print(error)
        }
        """
      When the file is checked for "Force Try"
      Then nothing is reported

    Scenario: The text try! in a comment or a string
      Given the Swift file:
        """swift
        // Don't write try! here.
        let advice = "Don't write try! here."
        """
      When the file is checked for "Force Try"
      Then nothing is reported
