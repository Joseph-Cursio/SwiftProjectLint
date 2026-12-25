import SwiftParser
@testable import SwiftProjectLintEngine
@testable import SwiftProjectLintRules
import SwiftSyntax
import Testing

@Suite("Whether a URL is local, by its text")
struct LocalURLHeuristicTests {
    private func isLikelyLocal(_ url: String) -> Bool {
        var parser = Parser(url)
        return LocalURLHeuristic.isLikelyLocal(ExprSyntax.parse(from: &parser))
    }

    @Test("a web address is remote, whatever words are in it", arguments: [
        #"URL(string: "https://example.com/data")!"#,
        #"URL(string: "https://example.com/profile")!"#,
        #"URL(string: "https://example.com/config.json")!"#,
        #"URL(string: "HTTP://example.com/path")!"#,
        #"(URL(string: "https://example.com/profile")!)"#,
        #"URL(string: "https://\(domain)/profile")!"#,
        #"URL(string: "\(base)/profile")!"#,
        #"URL(string: address)!"#,
        #"URL(string: "/profile", relativeTo: apiBase)!"#,
        #"URL(string: "https://example.com/profile", relativeTo: nil)!"#,
        #"URL(string: "https://example.com/profile") ?? fallback"#,
        #"makeURL("https://example.com/profile")"#,
        #"URL.init(string: "https://example.com/\(path)")!"#,
        // Joined with a name that has such a word
        #"URL(string: "https://example.com/" + path)!"#,
        #"URL(string: "https://example.com/\(path)") ?? fallback"#,
        #"URL(string: "https://example.com/\(path)")!.absoluteURL"#,
        #"isOn ? URL(string: "https://example.com/" + path)! : fallback"#,
        #"makeURL("https://example.com/\(path)")"#,
        #"makeURL("https://example.com/\(Bundle.main.bundleIdentifier!)")"#,
        #"URL(string: String(format: "https://example.com/profile/%d", profileID))!"#,
        #"URL(string: "https://example.com/\(q)".addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!)!"#,
        #"URL(string: "\(server)/\(path)")!"#,
        #"URL(string: server + path)!"#,
        #"URL(string: (server + path))!"#,
        #"URL(string: address.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!)!"#,
        #"URL(string: String(format: "%@/%d", server, fileID))!"#,
        #"URL(string: [server, path].joined(separator: "/"))!"#,
        #"URL(string: "\(server)/apps/\(appBundleID)")!"#,
        #"URL(string: "\(server)/apps/\(Bundle.main.bundleIdentifier!)")!"#,
        #"URL(string: user.profileImageURL)!"#,
        #"URL(string: urlTemplate.replacingOccurrences(of: "{id}", with: id))!"#,
        #"URL(string: AppConfig.baseURL + "/users")!"#,
        #"URL(string: Bundle.main.object(forInfoDictionaryKey: "ServerURL") as! String)!"#,
        // On a base that says nothing
        #"URL(string: "/api/users", relativeTo: baseURL)!"#,
        #"URL(string: "\(server)/users", relativeTo: baseURL)!"#,
        #"URL(string: "/users", relativeTo: AppConfig.apiURL)!"#,
        // A project's own initializer
        #"URL("https://example.com/data")!"#,
        #"URL("\(server)/users")!"#,
        #"URL(endpoint: .users)!"#,
    ])
    func webAddress(_ url: String) {
        #expect(isLikelyLocal(url) == false)
    }

    @Test("an address that needs no network is local", arguments: [
        #"URL(string: "file:///tmp/remote.json")!"#,
        #"URL(string: "data:text/plain;base64,SGk=")!"#,
        #"URL(string: "file:///tmp/\(remoteName)")!"#,
        #"URL(string: "file:///tmp/" + remoteName)!"#,
        #"URL(string: ("file:///etc/hosts"))!"#,
        #"URL(string: isOn ? "file:///etc/a" : "file:///etc/b")!"#,
        #"URL(string: String(format: "file:///tmp/%d.json", id))!"#,
        #"URL(string: "a.txt", relativeTo: folder)!"#,
        #"URL(string: name, relativeTo: folder)!"#,
        #"URL(string: name + ".json", relativeTo: URL(fileURLWithPath: "/tmp"))!"#,
        #"URL(string: name, relativeTo: Bundle.main.resourceURL)!"#,
        #"URL(string: remoteName, relativeTo: folder)!"#,
        #"URL(string: Bundle.main.url(forResource: "server", withExtension: "json")!.absoluteString)!"#,
        #"URL(string: URL(fileURLWithPath: remoteName).absoluteString)!"#,
        #"URL(string: cache.location(for: "https://example.com/data"))!"#,
        #"URL(for: .documentDirectory, in: .userDomainMask)"#,
        #"Bundle.module.url(forResource: "api_response", withExtension: "json")!"#,
        #"URL(string: Bundle.main.bundleURL.absoluteString + "a.json")!"#,
        #"URL(string: "\(filePath)")!"#,
        #"URL(string: fileAddress)!"#,
        #"cacheFile(for: "https://example.com/data")"#,
        #"URL(fileURLWithPath: "/tmp/remote.json")"#,
        #"URL(filePath: remotePath)"#,
        #"remote.appendingPathComponent("rules.json")"#,
        #"Bundle.main.url(forResource: "server", withExtension: "json")!"#,
    ])
    func localAddress(_ url: String) {
        #expect(isLikelyLocal(url))
    }

    @Test("a name goes by its hints, a local one first, and is local without any", arguments: [
        ("remoteURL", false), ("self.endpoint", false), ("api.url(for: .users)", false),
        ("url", true), ("manifestURL", true), ("cacheFilePath", true), ("remoteFileURL", true),
        (#"api.url(for: "config")"#, true), ("remoteProfileURL", false), ("profileURL", true),
        (#"URL(string: "users", relativeTo: baseURL)!"#, true),
        (#"URL(string: "downloads/\(fileName)", relativeTo: documentsURL)!"#, true),
    ])
    func name(_ url: String, isLocal: Bool) {
        #expect(isLikelyLocal(url) == isLocal)
    }

    @Test("a chain of a thousand calls is read, on the stacks that a run uses", .timeLimit(.minutes(1)))
    func longChain() async {
        let chain = String(repeating: ".next()", count: 1_000)
        let isLocal = await LargeStackWorkers.withExecutor {
            [isLikelyLocal("url" + chain), isLikelyLocal("URL(string: address" + chain + ")!")]
        }
        #expect(isLocal == [true, false])
    }
}
