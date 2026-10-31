import Foundation
import Speech

enum TranscriberError: LocalizedError {
    case notAuthorized
    case unavailable
    case empty

    var errorDescription: String? {
        switch self {
        case .notAuthorized: "没有语音识别权限，请到「设置」里打开"
        case .unavailable: "当前语言的语音识别不可用"
        case .empty: "没有识别到语音内容"
        }
    }
}

/// Transcribes an audio file with Apple's speech recognizer, on device when possible.
struct Transcriber {
    var localeIdentifier: String

    func transcribe(_ url: URL) async throws -> String {
        guard await Self.requestAuthorization() else { throw TranscriberError.notAuthorized }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeIdentifier)),
              recognizer.isAvailable else { throw TranscriberError.unavailable }

        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        // On-device recognition has no length limit and keeps audio off Apple's servers.
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        let text: String = try await withCheckedThrowingContinuation { continuation in
            var finished = false
            _ = recognizer.recognitionTask(with: request) { result, error in
                guard !finished else { return }
                if let error {
                    finished = true
                    continuation.resume(throwing: error)
                } else if let result, result.isFinal {
                    finished = true
                    continuation.resume(returning: result.bestTranscription.formattedString)
                }
            }
        }
        withExtendedLifetime(recognizer) {}

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TranscriberError.empty }
        return trimmed
    }

    static func requestAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }
}
