Feature: Keeping an app's layers apart with architectural_layers

  In an app with one target, the layers are only folders, and nothing in the build keeps them apart.
  `architectural_layers` says which folders make up a layer and what its files may use. Two rules read it:
  Architectural Boundary looks at the frameworks and types a layer may not use, and Layer Dependency at the other
  layers. Without it, they find nothing.

  Rule: A layer can forbid frameworks and types

    Scenario: A forbidden import, and a forbidden type each time it is used
      URLSession comes with Foundation, so forbidding an import wouldn't keep it out.

      Given the configuration file:
        """yaml
        architectural_layers:
          domain:
            paths: ["Domain/"]
            forbidden_imports: ["CoreData"]
            forbidden_types: ["URLSession"]
        """
      And the file Domain/OrderService.swift in MyApp:
        """swift
        import Foundation
        import CoreData

        let session: URLSession = .shared
        let other = URLSession.shared
        """
      When the project is linted
      Then the layer rules report:
        | file                      | line | problem                                               |
        | Domain/OrderService.swift | 2    | 'CoreData' must not be imported in the 'domain' layer |
        | Domain/OrderService.swift | 4    | 'URLSession' must not be used in the 'domain' layer   |
        | Domain/OrderService.swift | 5    | 'URLSession' must not be used in the 'domain' layer   |

    Scenario: A file outside every layer may use anything
      Given the configuration file:
        """yaml
        architectural_layers:
          domain:
            paths: ["Domain/"]
            forbidden_imports: ["CoreData"]
        """
      And the file App/Main.swift in MyApp:
        """swift
        import CoreData
        """
      When the project is linted
      Then the layer rules report nothing

    # Only the exact name is looked for.
    @wip @issue:399
    Scenario: Part of a forbidden module is forbidden too
      Given the configuration file:
        """yaml
        architectural_layers:
          domain:
            paths: ["Domain/"]
            forbidden_imports: ["CoreData"]
        """
      And the file Domain/Store.swift in MyApp:
        """swift
        import class CoreData.NSPersistentContainer
        import CoreData.NSManagedObject
        """
      When the project is linted
      Then the layer rules report:
        | file               | line | problem                                                                     |
        | Domain/Store.swift | 1    | 'CoreData.NSPersistentContainer' must not be imported in the 'domain' layer |
        | Domain/Store.swift | 2    | 'CoreData.NSManagedObject' must not be imported in the 'domain' layer       |

    # Today line 2 is reported, and line 3 isn't.
    @wip @issue:400
    Scenario: A type is told by what is in front of its name
      Given the configuration file:
        """yaml
        architectural_layers:
          domain:
            paths: ["Domain/"]
            forbidden_types: ["URLSession"]
        """
      And the file Domain/Service.swift in MyApp:
        """swift
        enum Kind { case URLSession }
        let kind = Kind.URLSession
        let session: Foundation.URLSession? = nil
        """
      When the project is linted
      Then the layer rules report:
        | file                 | line | problem                                             |
        | Domain/Service.swift | 3    | 'URLSession' must not be used in the 'domain' layer |

  Rule: A layer can list the only frameworks it may import

    Scenario: Any other import is reported
      The standard library is always allowed, and so is part of a module on the list.

      Given the configuration file:
        """yaml
        architectural_layers:
          domain:
            paths: ["Domain/"]
            allowed_imports: ["Foundation", "UIKit"]
        """
      And the file Domain/OrderService.swift in MyApp:
        """swift
        import Swift
        import Foundation
        import UIKit.UIGestureRecognizerSubclass
        import Alamofire
        """
      When the project is linted
      Then the layer rules report:
        | file                      | line | problem                                                    |
        | Domain/OrderService.swift | 4    | 'Alamofire' is not an allowed import in the 'domain' layer |

    Scenario: An empty list allows none
      Given the configuration file:
        """yaml
        architectural_layers:
          domain:
            paths: ["Domain/"]
            allowed_imports: []
        """
      And the file Domain/OrderService.swift in MyApp:
        """swift
        import Foundation
        """
      When the project is linted
      Then the layer rules report:
        | file                      | line | problem                                                     |
        | Domain/OrderService.swift | 1    | 'Foundation' is not an allowed import in the 'domain' layer |

    Scenario: An import that is forbidden and isn't on the list is reported once
      Given the configuration file:
        """yaml
        architectural_layers:
          domain:
            paths: ["Domain/"]
            allowed_imports: ["Foundation"]
            forbidden_imports: ["CoreData"]
        """
      And the file Domain/OrderService.swift in MyApp:
        """swift
        import CoreData
        """
      When the project is linted
      Then the layer rules report:
        | file                      | line | problem                                               |
        | Domain/OrderService.swift | 1    | 'CoreData' must not be imported in the 'domain' layer |

  Rule: A layer can list the only other layers whose types it may use

    Background:
      Given the configuration file:
        """yaml
        architectural_layers:
          domain:
            paths: ["Domain/"]
            may_depend_on: []
          persistence:
            paths: ["Persistence/"]
            may_depend_on: ["domain"]
          presentation:
            paths: ["Presentation/"]
            may_depend_on: ["domain"]
        """
      And the file Domain/Order.swift in MyApp:
        """swift
        struct Order {}
        protocol OrderStore {}
        """
      And the file Persistence/DiskStore.swift in MyApp:
        """swift
        final class DiskStore: OrderStore {
            struct Request {}
        }
        func makeStore() -> DiskStore { DiskStore() }
        """

    Scenario: A type from any other layer is reported, once for each file
      Presentation may use the domain's types, and its own. A nested type counts as a use of the type it is in.

      Given the file Presentation/Checkout.swift in MyApp:
        """swift
        let order: Order? = nil
        let store: DiskStore? = nil
        let other = DiskStore()
        """
      And the file Presentation/Orders.swift in MyApp:
        """swift
        let request: DiskStore.Request? = nil
        """
      When the project is linted
      Then the layer rules report:
        | file                        | line | problem                                                                                                  |
        | Presentation/Checkout.swift | 2    | The 'presentation' layer references 'DiskStore' from the 'persistence' layer, which it may not depend on |
        | Presentation/Orders.swift   | 1    | The 'presentation' layer references 'DiskStore' from the 'persistence' layer, which it may not depend on |

    Scenario: Files outside every layer may use any type
      So the app can be put together somewhere.

      Given the file App/Main.swift in MyApp:
        """swift
        let store: OrderStore = DiskStore()
        """
      When the project is linted
      Then the layer rules report nothing

    Scenario: A layer that doesn't list any is not checked
      Leaving the key out is not the same as an empty list, which allows none.

      Given the configuration file:
        """yaml
        architectural_layers:
          persistence:
            paths: ["Persistence/"]
            may_depend_on: []
          presentation:
            paths: ["Presentation/"]
        """
      And the file Presentation/Checkout.swift in MyApp:
        """swift
        let store = DiskStore()
        """
      When the project is linted
      Then the layer rules report nothing

    Scenario: Where the name alone can't tell, nothing is reported
      The rule reads names, not types. So it leaves out a value whose type isn't written, a name that is declared in two
      places, and one that the file declares itself.

      Given the file Persistence/Cache.swift in MyApp:
        """swift
        struct Cache {}
        """
      And the file App/Cache.swift in MyApp:
        """swift
        struct Cache {}
        """
      And the file Presentation/Inferred.swift in MyApp:
        """swift
        let store = makeStore()
        """
      And the file Presentation/TwoTypes.swift in MyApp:
        """swift
        let cache: Cache? = nil
        """
      And the file Presentation/OwnType.swift in MyApp:
        """swift
        enum Preview {
            struct DiskStore {}
            static let store = DiskStore()
        }
        """
      When the project is linted
      Then the layer rules report nothing

  Rule: A path is the start of a file's path from the project's root

    Scenario: The folder has to be at the root, and the name can go on
      A / at the end keeps out folders whose names only start the same.

      Given the configuration file:
        """yaml
        architectural_layers:
          domain:
            paths: ["Domain"]
            forbidden_imports: ["CoreData"]
        """
      And the file Domain/Store.swift in MyApp:
        """swift
        import CoreData
        """
      And the file DomainTests/StoreTests.swift in MyApp:
        """swift
        import CoreData
        """
      And the file Sources/Domain/Store.swift in MyApp:
        """swift
        import CoreData
        """
      When the project is linted
      Then the layer rules report:
        | file                         | line | problem                                               |
        | Domain/Store.swift           | 1    | 'CoreData' must not be imported in the 'domain' layer |
        | DomainTests/StoreTests.swift | 1    | 'CoreData' must not be imported in the 'domain' layer |

    Scenario: The longest path decides between two layers
      Given the configuration file:
        """yaml
        architectural_layers:
          features:
            paths: ["Features/"]
            forbidden_imports: ["CoreData"]
          payments:
            paths: ["Features/Payments/"]
            forbidden_imports: ["UIKit"]
        """
      And the file Features/Home.swift in MyApp:
        """swift
        import CoreData
        import UIKit
        """
      And the file Features/Payments/Pay.swift in MyApp:
        """swift
        import CoreData
        import UIKit
        """
      When the project is linted
      Then the layer rules report:
        | file                        | line | problem                                                 |
        | Features/Home.swift         | 1    | 'CoreData' must not be imported in the 'features' layer |
        | Features/Payments/Pay.swift | 2    | 'UIKit' must not be imported in the 'payments' layer    |

  Rule: The tool warns about layers that check less than they seem to

    Scenario: A path with no files, a layer there isn't, and layers that may use each other
      Given the configuration file:
        """yaml
        architectural_layers:
          domain:
            paths: ["Domain/", "Domian/"]
            may_depend_on: ["persistence", "network"]
          persistence:
            paths: ["Persistence/"]
            may_depend_on: ["domain"]
        """
      And the file Domain/Order.swift in MyApp:
        """swift
        struct Order {}
        """
      And the file Persistence/DiskStore.swift in MyApp:
        """swift
        struct DiskStore {}
        """
      When "swiftprojectlint MyApp" is run
      Then the tool warns:
        | layer 'domain': path 'Domian/' matches no analysed file, so nothing in it is checked.         |
        | layer 'domain': may_depend_on names 'network', but no layer has that name.                    |
        | layers 'domain' → 'persistence' → 'domain' may depend on each other, so they are not layered. |

    # Every other mistake here that hides a problem gets a warning. Should these?
    @undecided @issue:401
    Scenario: A layer it can't read is ignored without a warning
      The domain's paths aren't a list, and the presentation's key is misspelled.

      Given the configuration file:
        """yaml
        architectural_layers:
          domain:
            paths: "Domain/"
            forbidden_imports: ["CoreData"]
          presentation:
            paths: ["Presentation/"]
            forbidden_import: ["CoreData"]
        """
      And the file Domain/Store.swift in MyApp:
        """swift
        import CoreData
        """
      And the file Presentation/View.swift in MyApp:
        """swift
        import CoreData
        """
      When the project is linted
      Then the layer rules report nothing
      When "swiftprojectlint MyApp" is run
      Then the tool gives no warnings
