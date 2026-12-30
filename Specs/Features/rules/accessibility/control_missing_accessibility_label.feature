Feature: Control Missing Accessibility Label

  Reports a control whose label is there but empty, which VoiceOver calls only "button" or "switch". The first examples
  are those on the rule's page, Docs/rules/control-missing-accessibility-label.md, inside a view.

  Rule: A control with an empty label is reported, as a warning

    Scenario: The violating examples
      Given the Swift file:
        """swift
        struct Settings: View {
            var body: some View {
                Toggle("", isOn: $isEnabled).labelsHidden()
                Button("", action: save)
                Toggle(isOn: $isEnabled) { }
                Slider(value: $volume, in: 0...1) { EmptyView() }
                Stepper("", value: $count)
            }
        }
        """
      When the file is checked for "Control Missing Accessibility Label"
      Then these issues are reported:
        | line | severity |
        | 3    | warning  |
        | 4    | warning  |
        | 5    | warning  |
        | 6    | warning  |
        | 7    | warning  |

    # The page counts an empty label closure as an empty label. For these two controls it isn't seen.
    @wip @issue:415
    Scenario Outline: An empty label: closure: <control>
      Given the Swift file:
        """swift
        struct Settings: View {
            var body: some View {
                <control>
            }
        }
        """
      When the file is checked for "Control Missing Accessibility Label"
      Then these issues are reported:
        | line | severity |
        | 3    | warning  |

      Examples:
        | control                                                               |
        | Button { save() } label: { EmptyView() }                              |
        | Picker(selection: $theme) { Text("Light").tag(0) } label: { EmptyView() } |

  Rule: One that has a name for VoiceOver is not, whether or not it shows

    Scenario: The non-violating examples
      Given the Swift file:
        """swift
        struct Settings: View {
            var body: some View {
                Toggle("Bold", isOn: $isBold)
                Toggle(rule.name, isOn: $isEnabled).labelsHidden()
                Toggle("", isOn: $isEnabled)
                    .accessibilityLabel("Enable rule")
                Picker("Theme", selection: $theme) {
                    Text("Light").tag(0)
                    Text("Dark").tag(1)
                }
                Slider(value: $volume, in: 0...1)
                HStack {
                    Text("Bold")
                    Toggle("", isOn: $isBold).labelsHidden()
                }
                .accessibilityElement(children: .combine)
            }
        }
        """
      When the file is checked for "Control Missing Accessibility Label"
      Then nothing is reported
