Feature: Legacy Formatter

  Reports the creation of a `DateFormatter`, `NumberFormatter` or `MeasurementFormatter`, which is slow, and which
  `formatted()` replaces. The examples are those on the rule's page, Docs/rules/legacy-formatter.md.

  Rule: Creating a formatter is reported, as info

    Scenario: The violating examples
      Given the Swift file:
        """swift
        let formatter = DateFormatter()
        formatter.dateStyle = .medium

        func format(_ value: Double) -> String {
            let fmt = NumberFormatter()
            fmt.numberStyle = .decimal
            return fmt.string(from: NSNumber(value: value)) ?? ""
        }

        class DataExporter {
            func export(_ measurement: Measurement<UnitLength>) -> String {
                let fmt = MeasurementFormatter()
                return fmt.string(from: measurement)
            }
        }
        """
      When the file is checked for "Legacy Formatter"
      Then these issues are reported:
        | line | severity |
        | 1    | info     |
        | 5    | info     |
        | 12   | info     |

    Scenario: In a computed static property, which creates one each time
      Given the Swift file:
        """swift
        extension DateFormatter {
            static var medium: DateFormatter {
                let fmt = DateFormatter()
                fmt.dateStyle = .medium
                return fmt
            }
        }
        """
      When the file is checked for "Legacy Formatter"
      Then these issues are reported:
        | line | severity |
        | 3    | info     |

  Rule: A formatter kept in a static property, which the finding suggests, is not

    Scenario: A formatter kept in a static property
      Given the Swift file:
        """swift
        extension DateFormatter {
            static let medium: DateFormatter = {
                let fmt = DateFormatter()
                fmt.dateStyle = .medium
                return fmt
            }()
        }
        """
      When the file is checked for "Legacy Formatter"
      Then nothing is reported

  Rule: Its replacement, and what another rule reports, are not

    Scenario: formatted(), and a formatter in a view body, which Formatter in View Body reports
      Given the Swift file:
        """swift
        let formatted = date.formatted(.dateTime.month().day().year())
        let price = amount.formatted(.currency(code: "USD"))

        struct MyView: View {
            var body: some View {
                Text(DateFormatter().string(from: date))
            }
        }
        """
      When the file is checked for "Legacy Formatter"
      Then nothing is reported
