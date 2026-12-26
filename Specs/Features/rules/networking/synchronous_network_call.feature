Feature: Synchronous Network Call

  Reports `Data(contentsOf:)` with a web address, which makes its thread wait for the network. The rule's page is
  Docs/rules/synchronous-network-call.md.

  Rule: A web address is reported, as an error

    Scenario: Written in the call
      Given the Swift file:
        """swift
        let data = try Data(contentsOf: URL(string: "https://example.com/data")!)
        """
      When the file is checked for "Synchronous Network Call"
      Then these issues are reported:
        | line | severity |
        | 1    | error    |

    Scenario: In a variable with a name that says so
      Given the Swift file:
        """swift
        let data = try Data(contentsOf: remoteURL)
        """
      When the file is checked for "Synchronous Network Call"
      Then these issues are reported:
        | line | severity |
        | 1    | error    |

    # "profile" has "file" in it.
    Scenario Outline: An address with a word for a local file in it: <address>
      Given the Swift file:
        """swift
        let data = try Data(contentsOf: URL(string: <address>)!)
        """
      When the file is checked for "Synchronous Network Call"
      Then these issues are reported:
        | line | severity |
        | 1    | error    |

      Examples:
        | address                           |
        | "https://example.com/profile"     |
        | "https://example.com/config.json" |
        | "https://example.com/" + path     |

  Rule: A local file, or no address at all, is not

    Scenario Outline: In a variable with a general name: <name>
      Given the Swift file:
        """swift
        let data = try Data(contentsOf: <name>)
        """
      When the file is checked for "Synchronous Network Call"
      Then nothing is reported

      Examples:
        | name        |
        | url         |
        | manifestURL |
        | item.url    |

    Scenario: The non-violating examples
      Given the Swift file:
        """swift
        // Async with URLSession — correct approach for remote data
        Task {
            let (data, _) = try await URLSession.shared.data(from: url)
        }

        // Local file reads — Data(contentsOf:) is fine here
        let settings = try Data(contentsOf: URL(fileURLWithPath: "/tmp/data.json"))
        let cached = try Data(contentsOf: cacheFilePath)
        let rules = try Data(contentsOf: dir.appendingPathComponent("rules.json"))
        let bundled = try Data(contentsOf: Bundle.main.url(forResource: "data", withExtension: "json")!)
        let temporary = try Data(contentsOf: tempURL)
        let hosts = try Data(contentsOf: URL(string: "file:///etc/hosts")!)
        let report = try Data(contentsOf: URL(string: "file:///tmp/" + name)!)
        let page = try Data(contentsOf: URL(string: name, relativeTo: folder)!)

        // Data() without contentsOf — fine
        let emptyData = Data()
        let fixedData = Data([1, 2, 3])
        """
      When the file is checked for "Synchronous Network Call"
      Then nothing is reported
