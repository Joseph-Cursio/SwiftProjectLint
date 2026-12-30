Feature: Runs that check nothing

  `No issues found` and an exit code of 0 are what a script takes for a clean project. A run that had no Swift file to
  check says the same.

  # A build pointed at the wrong folder would pass for ever. The reference says only that the path is a folder.
  Rule: With no Swift file to check, the run passes and says nothing about it

    @undecided @issue:411
    Scenario: A folder with no Swift in it
      Given the file README.md in MyApp:
        """
        Nothing here yet.
        """
      When "swiftprojectlint MyApp" is run
      Then the tool prints:
        """
        No issues found.
        """
      And the tool gives no warnings
      And the exit code is 0

    @undecided @issue:411
    Scenario: One file instead of a folder, though it has an issue
      Given a project MyApp whose issues are "error"
      When "swiftprojectlint MyApp/error.swift" is run
      Then the tool prints:
        """
        No issues found.
        """
      And the tool gives no warnings
      And the exit code is 0

    @undecided @issue:411
    Scenario: Every file left out by the configuration
      Given a project MyApp whose issues are "error"
      And the configuration file:
        """yaml
        excluded_paths:
          - "*"
        """
      When "swiftprojectlint MyApp" is run
      Then the tool prints:
        """
        No issues found.
        """
      And the tool gives no warnings
      And the exit code is 0
