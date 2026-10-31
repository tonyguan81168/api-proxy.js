import Foundation
import SwiftData

enum MemoStatus: String, Codable {
    case received      // audio arrived from the watch
    case transcribing
    case organizing
    case done
    case failed

    var label: String {
        switch self {
        case .received: "等待处理"
        case .transcribing: "转写中"
        case .organizing: "AI 整理中"
        case .done: "已整理"
        case .failed: "失败"
        }
    }
}

@Model
final class Memo {
    @Attribute(.unique) var id: UUID
    var recordedAt: Date
    var duration: TimeInterval
    var audioFileName: String

    var statusRaw: String
    var errorMessage: String?

    var rawTranscript: String?
    var cleanedTranscript: String?
    var title: String?
    var summary: String?
    var keyPoints: [String] = []
    var tags: [String] = []
    var people: [String] = []
    var category: String?
    var mood: String?

    @Relationship(deleteRule: .cascade, inverse: \TodoItem.memo)
    var todos: [TodoItem] = []

    init(id: UUID, recordedAt: Date, duration: TimeInterval, audioFileName: String) {
        self.id = id
        self.recordedAt = recordedAt
        self.duration = duration
        self.audioFileName = audioFileName
        self.statusRaw = MemoStatus.received.rawValue
    }

    var status: MemoStatus {
        get { MemoStatus(rawValue: statusRaw) ?? .failed }
        set { statusRaw = newValue.rawValue }
    }

    var audioURL: URL { Memo.recordingsDirectory.appendingPathComponent(audioFileName) }

    var displayTitle: String {
        title ?? recordedAt.formatted(.dateTime.month().day().hour().minute()) + " 录音"
    }

    static var recordingsDirectory: URL {
        let dir = URL.documentsDirectory.appendingPathComponent("Recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}

@Model
final class TodoItem {
    var text: String
    var due: Date?
    var priority: String
    var isDone: Bool = false
    var memo: Memo?

    init(text: String, due: Date?, priority: String) {
        self.text = text
        self.due = due
        self.priority = priority
    }
}

enum MemoCategory: String, CaseIterable {
    case work, meeting, idea, study, life, health, other

    var label: String {
        switch self {
        case .work: "工作"
        case .meeting: "会议"
        case .idea: "想法"
        case .study: "学习"
        case .life: "生活"
        case .health: "健康"
        case .other: "其他"
        }
    }

    static func label(for raw: String?) -> String {
        raw.flatMap(MemoCategory.init(rawValue:))?.label ?? "未分类"
    }
}
