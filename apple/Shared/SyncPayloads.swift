import Foundation

/// Keys for data exchanged between the watch and the phone over WatchConnectivity.
enum SyncKey {
    // Metadata attached to a recording sent watch -> phone with transferFile.
    static let recordingID = "recordingID"
    static let recordedAt = "recordedAt"
    static let duration = "duration"

    // UserInfo sent phone -> watch once a memo has been organized.
    static let memoSummary = "memoSummary"
}

/// The compact result the phone sends back to the watch for display.
struct WatchMemoSummary: Codable, Identifiable, Hashable {
    var id: UUID
    var recordedAt: Date
    var title: String
    var summary: String
    var todos: [String]
}
