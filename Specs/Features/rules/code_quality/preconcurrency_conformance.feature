Feature: Preconcurrency Conformance

  Reports `@preconcurrency` on a conformance of one of the project's own types, where it hides isolation errors that the
  project can fix. The rule's page is Docs/rules/preconcurrency-conformance.md.

  Rule: On the project's own type it is reported, as a warning

    Scenario: A conformance of the project's own type
      Given the Swift file:
        """swift
        protocol Store { func load() }

        @MainActor
        final class ViewModel {}

        extension ViewModel: @preconcurrency Store {
            func load() {}
        }

        @MainActor
        final class Cache: @preconcurrency Store {
            func load() {}
        }
        """
      When the file is checked for "Preconcurrency Conformance"
      Then these issues are reported:
        | line | severity |
        | 6    | warning  |
        | 11   | warning  |

  Rule: Elsewhere it is not

    Scenario: An import, a type from another module, and an isolated conformance
      Given the Swift file:
        """swift
        @preconcurrency import SomeLegacySDK

        extension ExternalLibraryType: @preconcurrency MyProtocol {}

        // The conformance is on the main actor, which the compiler checks.
        @MainActor
        final class ViewModel: @MainActor MyProtocol {}
        """
      When the file is checked for "Preconcurrency Conformance"
      Then nothing is reported
