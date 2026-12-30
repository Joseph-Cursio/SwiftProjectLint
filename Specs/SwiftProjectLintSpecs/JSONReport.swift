/// The parts of the command line tool's JSON report that the steps look at.
struct JSONReport: Decodable {
    struct Issue: Decodable {
        let kind: String
        let locations: [JSONReportLocation]
        let ruleName: String
        let severity: String
    }

    let issues: [Issue]
}
