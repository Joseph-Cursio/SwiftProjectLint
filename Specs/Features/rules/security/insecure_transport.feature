Feature: Insecure Transport

  Reports an address that sends data unencrypted. The first examples are those on the rule's page,
  Docs/rules/insecure-transport.md.

  Rule: An address with an unencrypted scheme is reported, as a warning

    Scenario: The violating examples
      Given the Swift file:
        """swift
        let endpoint = "http://api.myservice.com/v1/users"
        let imageURL = URL(string: "http://cdn.myservice.com/photo.jpg")!
        let socket = "ws://chat.myservice.com/connect"
        let files = "ftp://files.mycompany.com/uploads"
        let broker = "mqtt://iot.myservice.com:1883/topic"
        """
      When the file is checked for "Insecure Transport"
      Then these issues are reported:
        | line | severity |
        | 1    | warning  |
        | 2    | warning  |
        | 3    | warning  |
        | 4    | warning  |
        | 5    | warning  |

    # The page leaves these to Unsafe URL, which warns about the id, and only inside `URL(string:)`. No rule says that the
    # address is unencrypted.
    @wip @issue:406
    Scenario Outline: With a value put into it: <address>
      Given the Swift file:
        """swift
        let address = "<address>"
        """
      When the file is checked for "Insecure Transport"
      Then these issues are reported:
        | line | severity |
        | 1    | warning  |

      Examples:
        | address                              |
        | http://api.myservice.com/users/\(id) |
        | ws://chat.myservice.com/\(room)      |

  Rule: An encrypted one is not, nor one for this Mac, an example domain or a debug build

    Scenario: The non-violating examples
      Given the Swift file:
        """swift
        let endpoint = "https://api.myservice.com/v1/users"
        let socket = "wss://chat.myservice.com/connect"
        let files = "sftp://files.mycompany.com/uploads"
        let devServer = "http://localhost:8080/api"
        let devSocket = "ws://localhost:8080/ws"
        let demo = "http://example.com/path"

        #if DEBUG
        let devURL = "http://dev.myservice.com/api"
        #endif
        """
      When the file is checked for "Insecure Transport"
      Then nothing is reported
