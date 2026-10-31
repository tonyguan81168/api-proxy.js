import SwiftUI
import WatchKit

struct RecordView: View {
    @EnvironmentObject private var recorder: AudioRecorder
    @EnvironmentObject private var connector: PhoneConnector

    var body: some View {
        VStack(spacing: 8) {
            Text(timeString(recorder.elapsed))
                .font(.system(.title2, design: .rounded).monospacedDigit())
                .foregroundStyle(recorder.isRecording ? .red : .secondary)

            Button(action: toggle) {
                ZStack {
                    Circle()
                        .fill(recorder.isRecording ? Color.red.opacity(0.25) : Color.red)
                        .scaleEffect(recorder.isRecording ? 1 + CGFloat(recorder.level) * 0.25 : 1)
                        .animation(.easeOut(duration: 0.2), value: recorder.level)
                    Image(systemName: recorder.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 90, height: 90)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(recorder.isRecording ? "停止录音" : "开始录音")

            if let error = recorder.errorMessage {
                Text(error).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center)
            } else if connector.pendingUploads > 0 {
                Label("\(connector.pendingUploads) 条等待同步到 iPhone", systemImage: "arrow.triangle.2.circlepath")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text(recorder.isRecording ? "正在录音…" : "轻点开始录音")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding()
    }

    private func toggle() {
        if recorder.isRecording {
            if let recording = recorder.stop() {
                connector.send(recording)
                WKInterfaceDevice.current().play(.success)
            }
        } else {
            Task {
                await recorder.start()
                if recorder.isRecording { WKInterfaceDevice.current().play(.start) }
            }
        }
    }

    private func timeString(_ t: TimeInterval) -> String {
        let s = Int(t)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}
