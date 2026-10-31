import Foundation

struct OrganizeRequest: Encodable {
    var transcript: String
    var recordedAt: String
    var durationSec: Double
    var locale: String
}

struct OrganizeResponse: Decodable {
    struct Todo: Decodable {
        var text: String
        var due: String?
        var priority: String
    }

    var title: String
    var summary: String
    var keyPoints: [String]
    var todos: [Todo]
    var people: [String]
    var tags: [String]
    var category: String
    var mood: String
    var cleanedTranscript: String
}

enum APIError: LocalizedError {
    case notConfigured
    case server(status: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: "请先在「设置」里填写服务器地址和访问令牌"
        case let .server(status, message): "服务器错误 \(status)：\(message)"
        }
    }
}

/// Talks to the limbo voice server (server/ in this repo), which calls Claude.
struct APIClient {
    var baseURL: String
    var token: String

    func organize(_ body: OrganizeRequest) async throws -> OrganizeResponse {
        guard let base = URL(string: baseURL.trimmingCharacters(in: .whitespaces)), !token.isEmpty else {
            throw APIError.notConfigured
        }
        var request = URLRequest(url: base.appendingPathComponent("v1/organize"))
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            let message = (try? JSONDecoder().decode([String: String].self, from: data))?["error"]
                ?? String(decoding: data, as: UTF8.self)
            throw APIError.server(status: status, message: message)
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(OrganizeResponse.self, from: data)
    }
}
