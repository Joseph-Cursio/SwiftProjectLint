Feature: Leaving files out with excluded_paths

  `excluded_paths` in .swiftprojectlint.yml leaves files out of the report. At the top level it covers every rule, and
  under a rule in `rules:` it covers that rule alone. Patterns are compared with a file's path from the project's root.

  Background:
    Given a project with a force try in each of these files:
      | Sources/App.swift                 |
      | Sources/Views/HomeView.swift      |
      | Sources/Views/HomeViewModel.swift |
      | Tests/AppTests.swift              |
      | UITests/LoginTests.swift          |

  Rule: A pattern with no * leaves out every path that contains it

    Scenario: A folder name also matches a longer one that ends with it
      Given the configuration file:
        """yaml
        excluded_paths:
          - "Tests/"
        """
      When the project is linted
      Then force tries are reported in these files:
        | Sources/App.swift                 |
        | Sources/Views/HomeView.swift      |
        | Sources/Views/HomeViewModel.swift |

    Scenario: Part of a file name matches too
      Given the configuration file:
        """yaml
        excluded_paths:
          - "HomeView"
        """
      When the project is linted
      Then force tries are reported in these files:
        | Sources/App.swift        |
        | Tests/AppTests.swift     |
        | UITests/LoginTests.swift |

    Scenario: Upper and lower case differ
      Given the configuration file:
        """yaml
        excluded_paths:
          - "sources/"
          - "Tests/"
        """
      When the project is linted
      Then force tries are reported in these files:
        | Sources/App.swift                 |
        | Sources/Views/HomeView.swift      |
        | Sources/Views/HomeViewModel.swift |

    Scenario: A rule's own patterns work the same way
      Given the configuration file:
        """yaml
        rules:
          "Force Try":
            excluded_paths:
              - "Tests/"
        """
      When the project is linted
      Then force tries are reported in these files:
        | Sources/App.swift                 |
        | Sources/Views/HomeView.swift      |
        | Sources/Views/HomeViewModel.swift |

    # A file at the top of the project was once taken for one of the same name in a folder.
    Scenario: Files that share a name are told apart
      Given a project with a force try in each of these files:
        | App.swift           |
        | HomeView.swift      |
        | HomeViewModel.swift |
      And the configuration file:
        """yaml
        rules:
          "Force Try":
            excluded_paths:
              - "Sources/"
        """
      When the project is linted
      Then force tries are reported in these files:
        | App.swift                |
        | HomeView.swift           |
        | HomeViewModel.swift      |
        | Tests/AppTests.swift     |
        | UITests/LoginTests.swift |

  Rule: In a rule's own excluded_paths, a pattern with a * must match the whole path

    Scenario: The * matches folders as well as names
      Given the configuration file:
        """yaml
        rules:
          "Force Try":
            excluded_paths:
              - "Sources/*"
        """
      When the project is linted
      Then force tries are reported in these files:
        | Tests/AppTests.swift     |
        | UITests/LoginTests.swift |

    Scenario: The pattern starts at the project's root
      Given the configuration file:
        """yaml
        rules:
          "Force Try":
            excluded_paths:
              - "Views/*"
        """
      When the project is linted
      Then force tries are reported in these files:
        | Sources/App.swift                 |
        | Sources/Views/HomeView.swift      |
        | Sources/Views/HomeViewModel.swift |
        | Tests/AppTests.swift              |
        | UITests/LoginTests.swift          |

  Rule: In a rule's own excluded_paths, what follows **/ must match the file's name

    Scenario: The name, in any folder
      Given the configuration file:
        """yaml
        rules:
          "Force Try":
            excluded_paths:
              - "**/*View.swift"
        """
      When the project is linted
      Then force tries are reported in these files:
        | Sources/App.swift                 |
        | Sources/Views/HomeViewModel.swift |
        | Tests/AppTests.swift              |
        | UITests/LoginTests.swift          |

    Scenario: A folder after **/ matches nothing, as a file's name has no folder in it
      Given the configuration file:
        """yaml
        rules:
          "Force Try":
            excluded_paths:
              - "**/Views/*.swift"
        """
      When the project is linted
      Then force tries are reported in these files:
        | Sources/App.swift                 |
        | Sources/Views/HomeView.swift      |
        | Sources/Views/HomeViewModel.swift |
        | Tests/AppTests.swift              |
        | UITests/LoginTests.swift          |

  # The top-level list once looked for the pattern in the path as plain text, * included, so it left nothing out.
  Rule: The top-level excluded_paths reads a * as a rule's own list does

    Scenario: A * at the top level
      Given the configuration file:
        """yaml
        excluded_paths:
          - "Sources/*"
        """
      When the project is linted
      Then force tries are reported in these files:
        | Tests/AppTests.swift     |
        | UITests/LoginTests.swift |

    Scenario: A **/ at the top level
      Given the configuration file:
        """yaml
        excluded_paths:
          - "**/*View.swift"
        """
      When the project is linted
      Then force tries are reported in these files:
        | Sources/App.swift                 |
        | Sources/Views/HomeViewModel.swift |
        | Tests/AppTests.swift              |
        | UITests/LoginTests.swift          |

    # A folder that a pattern with no * matches is left out with everything in it.
    Scenario: A folder whose name matches a **/ pattern is not left out
      Given the configuration file:
        """yaml
        excluded_paths:
          - "**/View*"
        """
      When the project is linted
      Then force tries are reported in these files:
        | Sources/App.swift                 |
        | Sources/Views/HomeView.swift      |
        | Sources/Views/HomeViewModel.swift |
        | Tests/AppTests.swift              |
        | UITests/LoginTests.swift          |
