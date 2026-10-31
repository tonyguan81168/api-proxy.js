import Foundation
import SwiftData

/// Turns a received recording into an organized memo:
/// audio -> on-device transcript -> server (Claude) -> SwiftData -> summary back to the watch.
@MainActor
final class MemoPipeline: ObservableObject {
    static let shared = MemoPipeline()

    private var container: ModelContainer?
    private var inFlight: Set<UUID> = []

    func attach(_ container: ModelContainer) {
        self.container = container
    }

    /// Called by WatchReceiver after the audio file has been moved into Recordings/.
    func ingest(id: UUID, fileName: String, recordedAt: Date, duration: TimeInterval) {
        guard let context = container?.mainContext else { return }
        let existing = try? context.fetch(FetchDescriptor<Memo>(predicate: #Predicate { $0.id == id }))
        if existing?.isEmpty == false { return }

        let memo = Memo(id: id, recordedAt: recordedAt, duration: duration, audioFileName: fileName)
        context.insert(memo)
        try? context.save()
        process(memo)
    }

    /// Picks up memos left unfinished, e.g. if the app was killed mid-processing.
    func resumePending() {
        guard let context = container?.mainContext else { return }
        let done = MemoStatus.done.rawValue
        let failed = MemoStatus.failed.rawValue
        let pending = (try? context.fetch(FetchDescriptor<Memo>(
            predicate: #Predicate { $0.statusRaw != done && $0.statusRaw != failed }
        ))) ?? []
        pending.forEach(process)
    }

    func process(_ memo: Memo) {
        guard !inFlight.contains(memo.id) else { return }
        inFlight.insert(memo.id)
        Task {
            defer { inFlight.remove(memo.id) }
            await run(memo)
        }
    }

    private func run(_ memo: Memo) async {
        let settings = AppSettings()
        do {
            memo.errorMessage = nil
            if memo.rawTranscript == nil {
                memo.status = .transcribing
                memo.rawTranscript = try await Transcriber(localeIdentifier: settings.localeIdentifier)
                    .transcribe(memo.audioURL)
                save()
            }

            memo.status = .organizing
            save()
            let client = APIClient(baseURL: settings.serverURL, token: settings.token)
            let result = try await client.organize(OrganizeRequest(
                transcript: memo.rawTranscript ?? "",
                recordedAt: memo.recordedAt.ISO8601Format(),
                durationSec: memo.duration,
                locale: settings.localeIdentifier
            ))
            apply(result, to: memo)
            memo.status = .done
            save()
            WatchReceiver.shared.sendSummary(for: memo)
        } catch {
            memo.status = .failed
            memo.errorMessage = error.localizedDescription
            save()
        }
    }

    private func apply(_ result: OrganizeResponse, to memo: Memo) {
        memo.title = result.title
        memo.summary = result.summary
        memo.keyPoints = result.keyPoints
        memo.tags = result.tags
        memo.people = result.people
        memo.category = result.category
        memo.mood = result.mood
        memo.cleanedTranscript = result.cleanedTranscript

        memo.todos.forEach { container?.mainContext.delete($0) }
        memo.todos = result.todos.map {
            TodoItem(text: $0.text, due: $0.due.flatMap(Self.parseDate), priority: $0.priority)
        }
    }

    private func save() {
        try? container?.mainContext.save()
    }

    private static func parseDate(_ string: String) -> Date? {
        if let date = try? Date(string, strategy: .iso8601) { return date }
        // Date-only values like "2026-11-01".
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: String(string.prefix(10)))
    }
}

/// User-editable settings, stored in UserDefaults (see SettingsView).
struct AppSettings {
    static let serverURLKey = "serverURL"
    static let tokenKey = "serverToken"
    static let localeKey = "speechLocale"

    var serverURL: String { UserDefaults.standard.string(forKey: Self.serverURLKey) ?? "" }
    var token: String { UserDefaults.standard.string(forKey: Self.tokenKey) ?? "" }
    var localeIdentifier: String { UserDefaults.standard.string(forKey: Self.localeKey) ?? "zh-CN" }
}
