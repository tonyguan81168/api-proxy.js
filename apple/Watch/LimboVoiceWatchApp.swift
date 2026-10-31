import SwiftUI

@main
struct LimboVoiceWatchApp: App {
    @StateObject private var recorder = AudioRecorder()
    @StateObject private var connector = PhoneConnector.shared

    init() {
        PhoneConnector.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            TabView {
                RecordView()
                SummaryListView()
            }
            .tabViewStyle(.verticalPage)
            .environmentObject(recorder)
            .environmentObject(connector)
        }
    }
}
