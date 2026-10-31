import SwiftUI

struct SummaryListView: View {
    @EnvironmentObject private var connector: PhoneConnector

    var body: some View {
        NavigationStack {
            Group {
                if connector.summaries.isEmpty {
                    ContentUnavailableView(
                        "还没有整理结果",
                        systemImage: "text.badge.checkmark",
                        description: Text("录音同步到 iPhone 并整理好后会出现在这里")
                    )
                } else {
                    List(connector.summaries) { item in
                        NavigationLink(value: item) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(.headline).lineLimit(2)
                                Text(item.recordedAt, format: .dateTime.month().day().hour().minute())
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("整理")
            .navigationDestination(for: WatchMemoSummary.self) { item in
                SummaryDetailView(item: item)
            }
        }
    }
}

private struct SummaryDetailView: View {
    let item: WatchMemoSummary

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(item.title).font(.headline)
                Text(item.summary).font(.body)
                if !item.todos.isEmpty {
                    Divider()
                    Text("待办").font(.caption).foregroundStyle(.secondary)
                    ForEach(item.todos, id: \.self) { todo in
                        Label(todo, systemImage: "circle").font(.footnote)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
