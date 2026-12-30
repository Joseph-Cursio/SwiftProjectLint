Feature: Long Animation Duration

  Reports an animation that takes more than two seconds, which feels slow. The examples are those on the rule's page,
  Docs/rules/long-animation-duration.md.

  Rule: More than two seconds is reported, as info

    Scenario Outline: The violating examples: <animation>
      Given the Swift file:
        """swift
        struct SlowView: View {
            @State private var isVisible = false

            var body: some View {
                Text("Hello")
                    .animation(<animation>, value: isVisible)
            }
        }
        """
      When the file is checked for "Long Animation Duration"
      Then these issues are reported:
        | line | severity |
        | 6    | info     |

      Examples:
        | animation               |
        | .easeIn(duration: 3.0)  |
        | .spring(duration: 5.0)  |

    # Three visitors for animations serve several rules each, and only the first of those rules runs. So this rule,
    # Animation in High Frequency Update, Animation Without State Change and Default Animation Curve report nothing in a
    # run with the defaults.
    @wip @issue:405
    Scenario: Whichever other rules are on
      Given the file SlowView.swift in MyApp:
        """swift
        struct SlowView: View {
            @State private var isVisible = false

            var body: some View {
                Text("Hello")
                    .animation(.easeIn(duration: 3.0), value: isVisible)
            }
        }
        """
      And the configuration file:
        """yaml
        enabled_only:
          - "Excessive Spring Animations"
          - "Long Animation Duration"
        """
      When the project is linted
      Then these places are reported:
        | file           | line |
        | SlowView.swift | 6    |

  Rule: Two seconds or less is not

    Scenario Outline: The non-violating examples: <animation>
      Given the Swift file:
        """swift
        struct NormalView: View {
            @State private var isVisible = false

            var body: some View {
                Text("Hello")
                    .animation(<animation>, value: isVisible)
            }
        }
        """
      When the file is checked for "Long Animation Duration"
      Then nothing is reported

      Examples:
        | animation              |
        | .easeIn(duration: 0.5) |
        | .easeIn(duration: 2.0) |
