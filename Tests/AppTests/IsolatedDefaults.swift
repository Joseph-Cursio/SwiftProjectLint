import Foundation

/// A `UserDefaults` store of one test's own, deleted when the test lets go of it.
///
/// `UserDefaults.standard` is the test process's domain, which every test process on the machine shares. A mutation
/// tester runs several at once, so a test that wrote a fixed key there read another process's value, and was killed,
/// or not, by whichever wrote last. A fixed suite name would be shared the same way, so each store has a folder of its
/// own.
///
/// The suite's name is a path in that temporary folder, and it is saved there. One with a plain name is saved in the
/// developer's own `~/Library/Preferences`, where `removePersistentDomain(forName:)` empties the file but leaves it.
final class IsolatedDefaults: @unchecked Sendable { // `UserDefaults` is thread-safe
    let defaults: UserDefaults
    private let folder: URL

    init() {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftProjectLintTests-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            preconditionFailure("No folder for a test's settings: \(error)")
        }
        // Only a name `UserDefaults` reserves, such as the app's own domain, gives nil.
        guard let store = UserDefaults(suiteName: folder.appendingPathComponent("settings").path) else {
            preconditionFailure("UserDefaults refused a path in \(folder.path)")
        }
        defaults = store
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }
}
