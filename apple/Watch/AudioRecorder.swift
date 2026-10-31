import AVFoundation
import Foundation

@MainActor
final class AudioRecorder: NSObject, ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var level: Float = 0
    @Published var errorMessage: String?

    private var recorder: AVAudioRecorder?
    private var startedAt: Date?
    private var timer: Timer?

    struct Recording {
        let id: UUID
        let url: URL
        let recordedAt: Date
        let duration: TimeInterval
    }

    static var recordingsDirectory: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func start() async {
        guard !isRecording else { return }
        guard await AVAudioApplication.requestRecordPermission() else {
            errorMessage = "请在 iPhone 的「Watch」App 里允许麦克风权限"
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .default)
            try session.setActive(true)

            // Record into tmp and move into Recordings on stop, so a half-written
            // file is never picked up for transfer.
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).m4a")
            // 16 kHz mono AAC is plenty for speech and keeps transfers to the phone small.
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
            ]
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder.isMeteringEnabled = true
            guard recorder.record() else {
                errorMessage = "无法开始录音"
                return
            }
            self.recorder = recorder
            startedAt = Date()
            elapsed = 0
            isRecording = true
            errorMessage = nil
            timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
        } catch {
            errorMessage = "录音失败：\(error.localizedDescription)"
        }
    }

    /// Stops recording and returns the finished file, or nil if nothing usable was recorded.
    func stop() -> Recording? {
        guard let recorder, let startedAt else { return nil }
        let duration = recorder.currentTime
        recorder.stop()
        timer?.invalidate()
        timer = nil
        self.recorder = nil
        self.startedAt = nil
        isRecording = false
        level = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

        // Discard accidental taps.
        guard duration >= 1 else {
            try? FileManager.default.removeItem(at: recorder.url)
            return nil
        }
        let id = UUID(uuidString: recorder.url.deletingPathExtension().lastPathComponent) ?? UUID()
        let destination = Self.recordingsDirectory.appendingPathComponent(recorder.url.lastPathComponent)
        do {
            try FileManager.default.moveItem(at: recorder.url, to: destination)
        } catch {
            errorMessage = "保存录音失败：\(error.localizedDescription)"
            return nil
        }
        return Recording(id: id, url: destination, recordedAt: startedAt, duration: duration)
    }

    private func tick() {
        guard let recorder else { return }
        recorder.updateMeters()
        elapsed = recorder.currentTime
        // Map -60...0 dB to 0...1 for the level indicator.
        let power = recorder.averagePower(forChannel: 0)
        level = max(0, min(1, (power + 60) / 60))
    }
}
