Feature: Code that only a debug build compiles

  Five rules leave out code that never ships, because only a build with DEBUG set compiles it. Which branch of an `#if`
  that is depends on its condition, and is the same for all five.

  Rule: Code that a release build compiles is reported

    Scenario Outline: The #else of an #if DEBUG: <rule>
      Given the Swift file:
        """swift
        #if DEBUG
        <code>
        #else
        <code>
        #endif
        <code>
        """
      When the file is checked for "<rule>"
      Then these issues are reported:
        | line | severity   |
        | 4    | <severity> |
        | 6    | <severity> |

      Examples:
        | rule                   | code                                       | severity |
        | Print Statement        | print("hello")                             | warning  |
        | Hardcoded Secret       | let password = "hunter2"                   | error    |
        | Logging Sensitive Data | logger.info("Token: \(authToken)")         | warning  |
        | Insecure Transport     | let address = "http://api.acme.com/orders" | warning  |
        | Direct Instantiation   | let service = NetworkService()             | warning  |

    Scenario Outline: A condition that a release build can meet: <condition>
      Given the Swift file:
        """swift
        #if <condition>
        print("hello")
        #endif
        """
      When the file is checked for "Print Statement"
      Then these issues are reported:
        | line | severity |
        | 2    | warning  |

      Examples:
        | condition        |
        | !DEBUG           |
        | DEBUG \|\| BETA  |
        | os(iOS)          |
        | DEBUG_MENU       |

  Rule: Code that only a debug build compiles is not

    Scenario Outline: The rest of a debug branch, after an #if inside it: <rule>
      Given the Swift file:
        """swift
        #if DEBUG
        #if os(iOS)
        <code>
        #endif
        <code>
        #endif
        """
      When the file is checked for "<rule>"
      Then nothing is reported

      Examples:
        | rule                   | code                                       |
        | Print Statement        | print("hello")                             |
        | Hardcoded Secret       | let password = "hunter2"                   |
        | Logging Sensitive Data | logger.info("Token: \(authToken)")         |
        | Insecure Transport     | let address = "http://api.acme.com/orders" |
        | Direct Instantiation   | let service = NetworkService()             |

    Scenario Outline: The #else of a condition that every other build meets: <condition>
      Given the Swift file:
        """swift
        #if <condition>
        #else
        print("hello")
        #endif
        """
      When the file is checked for "Print Statement"
      Then nothing is reported

      Examples:
        | condition            |
        | !DEBUG               |
        | !(DEBUG && os(iOS))  |

    Scenario: DEBUG with something else
      Given the Swift file:
        """swift
        #if DEBUG && os(iOS)
        print("hello")
        #endif
        """
      When the file is checked for "Print Statement"
      Then nothing is reported
