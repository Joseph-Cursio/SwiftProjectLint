Feature: User Defaults Sensitive Data

  Reports a password, key or token saved in the user defaults, which aren't encrypted. The examples are those on the rule's
  page, Docs/rules/user-defaults-sensitive-data.md.

  Rule: A key that names a secret is reported, as an error

    Scenario: The app's own defaults
      Given the Swift file:
        """swift
        UserDefaults.standard.set(apiKey, forKey: "apiKey")
        UserDefaults.standard.set(token, forKey: "authToken")
        UserDefaults.standard.set(pwd, forKey: "userPassword")
        @AppStorage("userPassword") var password: String = ""
        """
      When the file is checked for "User Defaults Sensitive Data"
      Then these issues are reported:
        | line | severity |
        | 1    | error    |
        | 2    | error    |
        | 3    | error    |
        | 4    | error    |

    Scenario: Another suite's defaults
      Given the Swift file:
        """swift
        UserDefaults(suiteName: "com.example")?.set(secret, forKey: "token")
        UserDefaults(suiteName: "com.example")!.set(secret, forKey: "token")
        (UserDefaults(suiteName: "com.example") ?? .standard).set(secret, forKey: "token")
        """
      When the file is checked for "User Defaults Sensitive Data"
      Then these issues are reported:
        | line | severity |
        | 1    | error    |
        | 2    | error    |
        | 3    | error    |

  Rule: A key that only mentions one is not

    Scenario: A yes or no, a count or a screen
      Given the Swift file:
        """swift
        // Boolean/verb prefix
        UserDefaults.standard.set(true, forKey: "hasSeenAuth")
        UserDefaults.standard.set(true, forKey: "isTokenExpired")
        @AppStorage("showOnboardingToken") var show: Bool = false

        // Non-sensitive qualifier follows sensitive word
        UserDefaults.standard.set(3, forKey: "tokenCount")
        UserDefaults.standard.set("Login", forKey: "authScreen")
        """
      When the file is checked for "User Defaults Sensitive Data"
      Then nothing is reported
