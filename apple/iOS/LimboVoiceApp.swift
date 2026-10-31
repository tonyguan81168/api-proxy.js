import SwiftData
import SwiftUI

@main
struct LimboVoiceApp: App {
    let container: ModelContainer

    init() {
        do {
            container = try ModelContainer(for: Memo.self, TodoItem.self)
        } catch {
            fatalError("无法打开数据库：\(error)")
        }
        MemoPipeline.shared.attach(container)
        WatchReceiver.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            TabView {
                MemoListView()
                    .tabItem { Label("记录", systemImage: "waveform") }
                StatsView()
                    .tabItem { Label("统计", systemImage: "chart.bar") }
                SettingsView()
                    .tabItem { Label("设置", systemImage: "gearshape") }
            }
            .task { MemoPipeline.shared.resumePending() }
        }
        .modelContainer(container)
    }
}
