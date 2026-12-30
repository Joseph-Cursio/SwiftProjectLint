/// Where an issue in the command line tool's JSON report is.
struct JSONReportLocation: Decodable {
    let filePath: String
    let lineNumber: Int
}
