import SwiftData
import SwiftUI

struct MemoListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Memo.recordedAt, order: .reverse) private var memos: [Memo]
    @State private var search = ""

    private var filtered: [Memo] {
        guard !search.isEmpty else { return memos }
        return memos.filter { memo in
            [memo.title, memo.summary, memo.rawTranscript].compactMap { $0 }.contains { $0.localizedCaseInsensitiveContains(search) }
                || memo.tags.contains { $0.localizedCaseInsensitiveContains(search) }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if memos.isEmpty {
                    ContentUnavailableView(
                        "还没有录音",
                        systemImage: "applewatch",
                        description: Text("在 Apple Watch 上打开 Limbo Voice 录一段，录音会自动同步过来整理。")
                    )
                } else {
                    List {
                        ForEach(filtered) { memo in
                            NavigationLink(value: memo) { MemoRow(memo: memo) }
                        }
                        .onDelete(perform: delete)
                    }
                    .searchable(text: $search, prompt: "搜索标题、内容、标签")
                }
            }
            .navigationTitle("语音记录")
            .navigationDestination(for: Memo.self) { MemoDetailView(memo: $0) }
        }
    }

    private func delete(_ offsets: IndexSet) {
        for index in offsets {
            let memo = filtered[index]
            try? FileManager.default.removeItem(at: memo.audioURL)
            context.delete(memo)
        }
        try? context.save()
    }
}

private struct MemoRow: View {
    let memo: Memo

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(memo.displayTitle).font(.headline).lineLimit(1)
                Spacer()
                StatusBadge(status: memo.status)
            }
            if let summary = memo.summary {
                Text(summary).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
            HStack(spacing: 8) {
                Text(memo.recordedAt, format: .dateTime.month().day().hour().minute())
                Text(Duration.seconds(memo.duration).formatted(.time(pattern: .minuteSecond)))
                if memo.status == .done {
                    Text(MemoCategory.label(for: memo.category))
                }
                let openTodos = memo.todos.filter { !$0.isDone }.count
                if openTodos > 0 {
                    Label("\(openTodos)", systemImage: "checklist")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

struct StatusBadge: View {
    let status: MemoStatus

    var body: some View {
        switch status {
        case .done:
            EmptyView()
        case .failed:
            Label(status.label, systemImage: "exclamationmark.triangle.fill")
                .font(.caption).foregroundStyle(.red)
        default:
            HStack(spacing: 4) {
                ProgressView().controlSize(.mini)
                Text(status.label)
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }
}
