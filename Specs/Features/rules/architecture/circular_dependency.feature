Feature: Circular Dependency

  Reports two types that each keep the other in a property, in whichever files they are. Neither can be tested or changed
  without the other.

  Rule: Two types that hold each other are reported once

    Scenario Outline: One of them holds the other as <property>
      Given the file UserManager.swift in MyApp:
        """swift
        final class UserManager {
            <property>
        }
        """
      And the file SessionManager.swift in MyApp:
        """swift
        final class SessionManager {
            var userManager: UserManager
        }
        """
      When the project is checked for "Circular Dependency"
      Then these places are reported:
        | file                 | line |
        | SessionManager.swift | 1    |

      Examples:
        | property                            |
        | var sessionManager: SessionManager  |
        | var sessionManager: SessionManager? |
        | var sessions: [SessionManager]      |

  Rule: A weak reference, or a protocol in between, is not

    Scenario: The one that points back is weak
      Given the file Parent.swift in MyApp:
        """swift
        final class Parent {
            var child: Child
        }
        """
      And the file Child.swift in MyApp:
        """swift
        final class Child {
            weak var parent: Parent?
        }
        """
      When the project is checked for "Circular Dependency"
      Then nothing is reported

    Scenario: One of them knows the other by a protocol
      Given the file UserManager.swift in MyApp:
        """swift
        final class UserManager {
            var sessions: SessionProviding
        }
        """
      And the file SessionManager.swift in MyApp:
        """swift
        protocol SessionProviding {}

        final class SessionManager: SessionProviding {
            var userManager: UserManager
        }
        """
      When the project is checked for "Circular Dependency"
      Then nothing is reported

  # Today none of these is found, and the run looks clean.
  Rule: The way the other type is written makes no difference

    @wip @issue:409
    Scenario Outline: <case>
      Given the file UserManager.swift in MyApp:
        """swift
        final class UserManager {
            <first>
            <second>
        }
        """
      And the file SessionManager.swift in MyApp:
        """swift
        final class SessionManager {
            var userManager: UserManager
        }
        """
      When the project is checked for "Circular Dependency"
      Then these places are reported:
        | file                 | line |
        | SessionManager.swift | 1    |

      Examples:
        | case                           | first                              | second                                        |
        | A nested struct comes first    | struct Options { var quiet = false } | var sessionManager: SessionManager          |
        | The type isn't written         | let sessionManager = SessionManager() |                                            |
        | In a dictionary                | var sessions: [String: SessionManager] = [:] |                                     |
        | The property has an observer   | var sessionManager: SessionManager? { didSet { save() } } |                        |

  # SwiftData asks for this: the inverse of a relationship is a property on each side.
  Rule: SwiftData models that point at each other

    @wip @issue:409
    Scenario: The two sides of one relationship are not a mistake
      Given the file Folder.swift in MyApp:
        """swift
        @Model final class Folder {
            @Relationship(deleteRule: .cascade, inverse: \Note.folder) var notes: [Note] = []
        }
        """
      And the file Note.swift in MyApp:
        """swift
        @Model final class Note {
            var folder: Folder?
        }
        """
      When the project is checked for "Circular Dependency"
      Then nothing is reported
