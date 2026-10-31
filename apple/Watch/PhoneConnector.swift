import Foundation
import WatchConnectivity

/// Sends recordings to the phone and receives organized summaries back.
@MainActor
final class PhoneConnector: NSObject, ObservableObject {
    static let shared = PhoneConnector()

    @Published private(set) var summaries: [WatchMemoSummary] = []
    @Published private(set) var pendingUploads = 0

    private let summariesKey = "summaries"
    private let maxSummaries = 30

    override private init() {
        super.init()
        if let data = UserDefaults.standard.data(forKey: summariesKey),
           let saved = try? JSONDecoder().decode([WatchMemoSummary].self, from: data) {
            summaries = saved
        }
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Queues a recording for transfer. WatchConnectivity keeps retrying in the
    /// background until the phone is reachable, so the file stays on disk until
    /// `didFinish` reports success.
    func send(_ recording: AudioRecorder.Recording) {
        let metadata: [String: Any] = [
            SyncKey.recordingID: recording.id.uuidString,
            SyncKey.recordedAt: recording.recordedAt.timeIntervalSince1970,
            SyncKey.duration: recording.duration,
        ]
        WCSession.default.transferFile(recording.url, metadata: metadata)
        refreshPendingCount()
    }

    /// Re-queues recordings whose transfer was lost (e.g. the app was killed mid-transfer).
    private func resendOrphanedRecordings() {
        let queued = Set(WCSession.default.outstandingFileTransfers.map { $0.file.fileURL.lastPathComponent })
        let files = (try? FileManager.default.contentsOfDirectory(
            at: AudioRecorder.recordingsDirectory,
            includingPropertiesForKeys: [.creationDateKey]
        )) ?? []
        for url in files where url.pathExtension == "m4a" && !queued.contains(url.lastPathComponent) {
            let created = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
            let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent) ?? UUID()
            WCSession.default.transferFile(url, metadata: [
                SyncKey.recordingID: id.uuidString,
                SyncKey.recordedAt: created.timeIntervalSince1970,
            ])
        }
        refreshPendingCount()
    }

    private func refreshPendingCount() {
        pendingUploads = WCSession.default.outstandingFileTransfers.count
    }

    private func store(_ summary: WatchMemoSummary) {
        summaries.removeAll { $0.id == summary.id }
        summaries.insert(summary, at: 0)
        summaries.sort { $0.recordedAt > $1.recordedAt }
        if summaries.count > maxSummaries { summaries.removeLast(summaries.count - maxSummaries) }
        if let data = try? JSONEncoder().encode(summaries) {
            UserDefaults.standard.set(data, forKey: summariesKey)
        }
    }
}

extension PhoneConnector: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        guard activationState == .activated else { return }
        Task { @MainActor in self.resendOrphanedRecordings() }
    }

    nonisolated func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        let url = fileTransfer.file.fileURL
        if error == nil {
            try? FileManager.default.removeItem(at: url)
        }
        Task { @MainActor in
            if error != nil {
                // Try again later; the file is still on disk.
                self.resendOrphanedRecordings()
            } else {
                self.refreshPendingCount()
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let data = userInfo[SyncKey.memoSummary] as? Data,
              let summary = try? JSONDecoder().decode(WatchMemoSummary.self, from: data) else { return }
        Task { @MainActor in self.store(summary) }
    }
}
