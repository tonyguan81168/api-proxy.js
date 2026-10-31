import AVFoundation
import SwiftData
import SwiftUI

struct MemoDetailView: View {
    @Bindable var memo: Memo
    @StateObject private var player = AudioPlayer()
    @State private var showRawTranscript = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(memo.displayTitle).font(.title2.bold())
                    HStack {
                        Text(memo.recordedAt, format: .dateTime.year().month().day().hour().minute())
                        Text("·")
                        Text(Duration.seconds(memo.duration).formatted(.time(pattern: .minuteSecond)))
                    }
                    .font(.subheadline).foregroundStyle(.secondary)
                    if !memo.tags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                Text(MemoCategory.label(for: memo.category))
                                    .tagStyle(.accentColor)
                                ForEach(memo.tags, id: \.self) { Text("#\($0)").tagStyle(.secondary) }
                            }
                        }
                    }
                }
                Button {
                    player.toggle(memo.audioURL)
                } label: {
                    Label(player.isPlaying ? "暂停" : "播放录音", systemImage: player.isPlaying ? "pause.circle" : "play.circle")
                }
            }

            if memo.status != .done {
                Section {
                    HStack {
                        StatusBadge(status: memo.status)
                        if memo.status == .failed {
                            Spacer()
                            Button("重试") { MemoPipeline.shared.process(memo) }
                        }
                    }
                    if let error = memo.errorMessage {
                        Text(error).font(.footnote).foregroundStyle(.red)
                    }
                }
            }

            if let summary = memo.summary {
                Section("摘要") { Text(summary) }
            }

            if !memo.keyPoints.isEmpty {
                Section("要点") {
                    ForEach(memo.keyPoints, id: \.self) { Label($0, systemImage: "smallcircle.filled.circle") }
                }
            }

            if !memo.todos.isEmpty {
                Section("待办") {
                    ForEach(memo.todos) { TodoRow(todo: $0) }
                }
            }

            if !memo.people.isEmpty {
                Section("提到的人") { Text(memo.people.joined(separator: "、")) }
            }

            if let transcript = memo.cleanedTranscript ?? memo.rawTranscript {
                Section {
                    Text(showRawTranscript ? (memo.rawTranscript ?? transcript) : transcript)
                        .textSelection(.enabled)
                } header: {
                    HStack {
                        Text("全文")
                        Spacer()
                        if memo.cleanedTranscript != nil {
                            Button(showRawTranscript ? "看整理稿" : "看原始转写") { showRawTranscript.toggle() }
                                .font(.caption).textCase(nil)
                        }
                    }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if memo.status == .done, let text = shareText {
                ShareLink(item: text)
            }
        }
        .onDisappear { player.stop() }
    }

    private var shareText: String? {
        guard let summary = memo.summary else { return nil }
        var lines = ["# \(memo.displayTitle)", "", summary]
        if !memo.keyPoints.isEmpty { lines += ["", "要点："] + memo.keyPoints.map { "- \($0)" } }
        if !memo.todos.isEmpty { lines += ["", "待办："] + memo.todos.map { "- [\($0.isDone ? "x" : " ")] \($0.text)" } }
        return lines.joined(separator: "\n")
    }
}

struct TodoRow: View {
    @Bindable var todo: TodoItem

    var body: some View {
        Button {
            todo.isDone.toggle()
        } label: {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: todo.isDone ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(todo.isDone ? .green : priorityColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(todo.text).strikethrough(todo.isDone).foregroundStyle(todo.isDone ? .secondary : .primary)
                    if let due = todo.due {
                        Text("截止 \(due.formatted(.dateTime.month().day()))").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var priorityColor: Color {
        switch todo.priority {
        case "high": .red
        case "low": .secondary
        default: .orange
        }
    }
}

private extension View {
    func tagStyle(_ color: Color) -> some View {
        font(.caption)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(color.opacity(0.15), in: Capsule())
    }
}

@MainActor
final class AudioPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var isPlaying = false
    private var player: AVAudioPlayer?

    func toggle(_ url: URL) {
        if isPlaying {
            player?.pause()
            isPlaying = false
            return
        }
        if player?.url != url {
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            player = try? AVAudioPlayer(contentsOf: url)
            player?.delegate = self
        }
        isPlaying = player?.play() ?? false
    }

    func stop() {
        player?.stop()
        isPlaying = false
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.isPlaying = false }
    }
}
