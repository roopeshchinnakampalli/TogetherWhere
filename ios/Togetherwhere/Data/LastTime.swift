import Foundation

/// What the app knew the last time it loaded, kept on the phone so that it opens with the trips at once.
/// It has everything the trips need to be shown the right way: who is blocked, and that the age question was answered.
struct LastTime: Codable {
    let userId: String
    let name: String
    let look: Look
    let blocked: Set<String>
    let home: Home
    /// The trips as the server sent them
    let answer: Data

    var trips: [Trip]? { try? JSONDecoder().decode([Trip].self, from: answer) }

    // One at a time and in order, so that nothing is written after it was all forgotten
    private static let line = DispatchQueue(label: "LastTime", qos: .userInitiated)
    // The phone doesn't back this folder up
    private static let file = URL.cachesDirectory.appending(path: "LastTime.json")

    func keep(in file: URL = file) {
        // Can't be read while the phone is locked
        Self.line.async { try? JSONEncoder().encode(self).write(to: file, options: [.atomic, .completeFileProtection]) }
    }

    /// Nothing when it was someone else, or an older version of the app that kept it differently
    static func read(for userId: String, in file: URL = file) async -> (LastTime, [Trip])? {
        await withCheckedContinuation { done in
            line.async {
                let last = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(LastTime.self, from: $0) }
                done.resume(returning: last.flatMap { last in last.userId == userId ? last.trips.map { (last, $0) } : nil })
            }
        }
    }

    /// When someone signs out or deletes their account, nothing of theirs stays on the phone
    static func forget(in file: URL = file) { line.async { try? FileManager.default.removeItem(at: file) } }
}
