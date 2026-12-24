Feature: Leaving files out with excluded_filenames

  `excluded_filenames` in .swiftprojectlint.yml leaves files out of the report by name, wherever they are.

  Background:
    Given a project with a force try in each of these files:
      | Sources/Home/Constants.swift    |
      | Sources/Home/HomeView.swift     |
      | Sources/Profile/Constants.swift |

  Scenario: Every file with the name, in any folder
    Given the configuration file:
      """yaml
      excluded_filenames:
        - "Constants.swift"
      """
    When the project is linted
    Then force tries are reported in these files:
      | Sources/Home/HomeView.swift |

  Scenario Outline: The name must be the whole file name, exactly: <name>
    Given the configuration file:
      """yaml
      excluded_filenames:
        - "<name>"
      """
    When the project is linted
    Then force tries are reported in these files:
      | Sources/Home/Constants.swift    |
      | Sources/Home/HomeView.swift     |
      | Sources/Profile/Constants.swift |

    Examples:
      | name                         |
      | Constants                    |
      | constants.swift              |
      | *.swift                      |
      | Sources/Home/Constants.swift |
