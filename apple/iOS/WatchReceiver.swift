import Foundation
import WatchConnectivity

/// Receives recordings from the watch and sends organized summaries back.
final class WatchReceiver: NSObject, WCSessionDelegate {
    static let shared = WatchReceiver()

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    @MainActor
    func sendSummary(for memo: Memo) {
        guard WCSession.default.activationState == .activated,
              WCSession.default.isWatchAppInstalled else { return }
        let summary = WatchMemoSummary(
            id: memo.id,
            recordedAt: memo.recordedAt,
            title: memo.displayTitle,
            summary: memo.summary ?? "",
            todos: memo.todos.map(\.text)
        )
        guard let data = try? JSONEncoder().encode(summary) else { return }
        WCSession.default.transferUserInfo([SyncKey.memoSummary: data])
    }

    func session(_ session: WCSession, didReceive file: WCSessionFile) {
        let metadata = file.metadata ?? [:]
        let id = (metadata[SyncKey.recordingID] as? String).flatMap(UUID.init(uuidString:)) ?? UUID()
        let recordedAt = (metadata[SyncKey.recordedAt] as? TimeInterval).map(Date.init(timeIntervalSince1970:)) ?? Date()
        let duration = metadata[SyncKey.duration] as? TimeInterval ?? 0

        // The system deletes the incoming file when this method returns, so move it now.
        let fileName = "\(id.uuidString).m4a"
        let destination = Memo.recordingsDirectory.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: destination)
        do {
            try FileManager.default.moveItem(at: file.fileURL, to: destination)
        } catch {
            return
        }

        Task { @MainActor in
            MemoPipeline.shared.ingest(id: id, fileName: fileName, recordedAt: recordedAt, duration: duration)
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) {
        // Re-activate so a newly paired watch can connect.
        WCSession.default.activate()
    }
}
