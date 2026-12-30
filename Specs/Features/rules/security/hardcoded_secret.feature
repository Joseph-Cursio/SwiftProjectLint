Feature: Hardcoded Secret

  Reports a password, key or token written in the code, by the variable's name or by the look of the value. The examples
  are those on the rule's page, Docs/rules/hardcoded-secret.md. None of the values is a real secret.

  Rule: A secret is reported, as an error

    Scenario: By the variable's name
      Given the Swift file:
        """swift
        let apiKey = "sk-12345"
        let secret = "topsecret"
        let password = "hunter2"
        let token = "abcdef"
        """
      When the file is checked for "Hardcoded Secret"
      Then these issues are reported:
        | line | severity |
        | 1    | error    |
        | 2    | error    |
        | 3    | error    |
        | 4    | error    |

    Scenario: By the look of the value, whatever the variable is called
      Given the Swift file:
        """swift
        let jwtHeader = "eyJhbGci...eyJzdWI...signature"  // JWT detection
        let config = "ghp_abcdef1234567890"  // known GitHub token prefix
        let awsKey = "AKIAIOSFODNN7EXAMPLE"  // known AWS prefix
        """
      When the file is checked for "Hardcoded Secret"
      Then these issues are reported:
        | line | severity |
        | 1    | error    |
        | 2    | error    |
        | 3    | error    |

    Scenario: The #else of an #if DEBUG, which a release build compiles
      Given the Swift file:
        """swift
        #if DEBUG
        let token = "test-key-12345"
        #else
        let token = "live-key-12345"
        #endif
        """
      When the file is checked for "Hardcoded Secret"
      Then these issues are reported:
        | line | severity |
        | 4    | error    |

    # The page looks for these values and doesn't say where. Only a variable's own value is looked at today.
    @wip @issue:404
    Scenario Outline: Wherever the value is written: <place>
      Given the Swift file:
        """swift
        <code>
        """
      When the file is checked for "Hardcoded Secret"
      Then these issues are reported:
        | line | severity |
        | 1    | error    |

      Examples:
        | place                         | code                                                      |
        | Passed to a call              | connect(key: "sk_live_abcdef1234567890ABCDEF")            |
        | Assigned to a property        | client.apiKey = "sk_live_abcdef1234567890ABCDEF"          |
        | In a dictionary               | let headers = ["X-Key": "sk_live_abcdef1234567890ABCDEF"] |

  Rule: A value that gives nothing away is not

    Scenario: The non-violating examples
      Given the Swift file:
        """swift
        // Read from Keychain at runtime
        let storedKey = KeychainService.shared.retrieve(key: "apiKey")

        // Environment variable injected at build time
        let token = ProcessInfo.processInfo.environment["API_TOKEN"] ?? ""

        // Non-secret key-suffixed variables with string literals — fine
        let onboardingKey = "com.myapp.hasCompletedOnboarding"
        let sortKey = "name"

        // Placeholder values — not flagged
        let apiKey = "YOUR_API_KEY_HERE"

        // Inside #if DEBUG — compiled out in release
        #if DEBUG
        let testToken = "test-key-12345"
        #endif
        """
      When the file is checked for "Hardcoded Secret"
      Then nothing is reported
