import Charts
import SwiftData
import SwiftUI

struct StatsView: View {
    @Query(sort: \Memo.recordedAt, order: .reverse) private var memos: [Memo]
    @State private var range: Period = .week

    enum Period: String, CaseIterable, Identifiable {
        case week = "7 天"
        case month = "30 天"
        case all = "全部"
        var id: Self { self }

        var days: Int? {
            switch self {
            case .week: 7
            case .month: 30
            case .all: nil
            }
        }
    }

    private var inRange: [Memo] {
        guard let days = range.days,
              let start = Calendar.current.date(byAdding: .day, value: -(days - 1), to: Calendar.current.startOfDay(for: .now))
        else { return memos }
        return memos.filter { $0.recordedAt >= start }
    }

    var body: some View {
        NavigationStack {
            List {
                Picker("范围", selection: $range) {
                    ForEach(Period.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)

                Section {
                    let todos = inRange.flatMap(\.todos)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        StatTile(title: "录音条数", value: "\(inRange.count)")
                        StatTile(title: "总时长", value: formatMinutes(inRange.reduce(0) { $0 + $1.duration }))
                        StatTile(title: "待办完成", value: "\(todos.filter(\.isDone).count)/\(todos.count)")
                        StatTile(title: "转写字数", value: "\(inRange.reduce(0) { $0 + ($1.rawTranscript?.count ?? 0) })")
                    }
                    .padding(.vertical, 4)
                }

                if !inRange.isEmpty {
                    Section("每天录音时长（分钟）") {
                        Chart(dailyMinutes, id: \.day) { item in
                            BarMark(
                                x: .value("日期", item.day, unit: .day),
                                y: .value("分钟", item.minutes)
                            )
                        }
                        .frame(height: 180)
                    }

                    Section("分类") {
                        Chart(categoryCounts, id: \.label) { item in
                            BarMark(
                                x: .value("条数", item.count),
                                y: .value("分类", item.label)
                            )
                            .annotation(position: .trailing) {
                                Text("\(item.count)").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .chartXAxis(.hidden)
                        .frame(height: CGFloat(max(categoryCounts.count, 1)) * 32)
                    }

                    if !topTags.isEmpty {
                        Section("常用标签") {
                            ForEach(topTags, id: \.label) { item in
                                HStack {
                                    Text("#\(item.label)")
                                    Spacer()
                                    Text("\(item.count)").foregroundStyle(.secondary)
                                }
                            }
                        }
                    }

                    let open = inRange.flatMap(\.todos).filter { !$0.isDone }
                    if !open.isEmpty {
                        Section("未完成待办") {
                            ForEach(open.sorted(by: dueOrder)) { TodoRow(todo: $0) }
                        }
                    }
                }
            }
            .navigationTitle("统计")
        }
    }

    private var dailyMinutes: [DayMinutes] {
        let grouped = Dictionary(grouping: inRange) { Calendar.current.startOfDay(for: $0.recordedAt) }
        return grouped.map { DayMinutes(day: $0.key, minutes: $0.value.reduce(0) { $0 + $1.duration } / 60) }
            .sorted { $0.day < $1.day }
    }

    private var categoryCounts: [LabelCount] {
        let done = inRange.filter { $0.status == .done }
        let grouped = Dictionary(grouping: done) { MemoCategory.label(for: $0.category) }
        return grouped.map { LabelCount(label: $0.key, count: $0.value.count) }.sorted { $0.count > $1.count }
    }

    private var topTags: [LabelCount] {
        var counts: [String: Int] = [:]
        for tag in inRange.flatMap(\.tags) { counts[tag, default: 0] += 1 }
        return counts.map { LabelCount(label: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.label < $1.label }
            .prefix(10)
            .map { $0 }
    }

    private func dueOrder(_ a: TodoItem, _ b: TodoItem) -> Bool {
        (a.due ?? .distantFuture) < (b.due ?? .distantFuture)
    }

    private func formatMinutes(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        return minutes >= 60 ? "\(minutes / 60) 小时 \(minutes % 60) 分" : "\(minutes) 分钟"
    }
}

private struct DayMinutes {
    let day: Date
    let minutes: Double
}

private struct LabelCount {
    let label: String
    let count: Int
}

private struct StatTile: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}
