Feature: Apps and libraries

  `public` means nothing in an app and everything in a library, so Public in App Target depends on which of them is
  linted. So does Unused Protocol Abstraction, when a nested package is left out. A folder with a Package.swift counts as
  a library, and any other as an app. `--target-type` says otherwise.

  Background:
    Given the file Sources/Profile.swift in MyApp:
      """swift
      public struct Profile {}
      """
    And the configuration file:
      """yaml
      enabled_only:
        - "Public in App Target"
      """

  Rule: In an app, public is reported

    Scenario: A folder with no Package.swift
      When "swiftprojectlint MyApp --format json" is run
      Then the JSON report lists:
        | file                  | line | rule                 | severity | kind   |
        | Sources/Profile.swift | 1    | Public in App Target | info     | defect |

    Scenario: A folder with one, said to be an app
      Given the file Package.swift in MyApp:
        """swift
        let package = Package(name: "MyApp", targets: [.target(name: "Sources")])
        """
      When "swiftprojectlint MyApp --format json --target-type app" is run
      Then the JSON report lists:
        | file                  | line | rule                 | severity | kind   |
        | Sources/Profile.swift | 1    | Public in App Target | info     | defect |

  Rule: In a library, it is not

    Scenario: A folder with a Package.swift
      Given the file Package.swift in MyApp:
        """swift
        let package = Package(name: "MyApp", targets: [.target(name: "Sources")])
        """
      When "swiftprojectlint MyApp --format json" is run
      Then the JSON report lists:
        | file | line | rule | severity | kind |

    Scenario: A folder without one, said to be a library
      When "swiftprojectlint MyApp --format json --target-type library" is run
      Then the JSON report lists:
        | file | line | rule | severity | kind |
