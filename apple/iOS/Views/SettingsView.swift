import SwiftUI

struct SettingsView: View {
    @AppStorage(AppSettings.serverURLKey) private var serverURL = ""
    @AppStorage(AppSettings.tokenKey) private var token = ""
    @AppStorage(AppSettings.localeKey) private var locale = "zh-CN"
    @State private var checkResult: String?

    private let locales = [("zh-CN", "普通话"), ("zh-HK", "粤语"), ("zh-TW", "台湾国语"), ("en-US", "English")]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://your-server.example.com", text: $serverURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("访问令牌（服务器的 APP_TOKEN）", text: $token)
                    Button("测试连接") { Task { await check() } }
                    if let checkResult {
                        Text(checkResult).font(.footnote).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("整理服务器")
                } footer: {
                    Text("录音在 iPhone 上转写成文字后，只把文字发给这个服务器，由 Claude 整理。")
                }

                Section("识别语言") {
                    Picker("语言", selection: $locale) {
                        ForEach(locales, id: \.0) { Text($0.1).tag($0.0) }
                    }
                }
            }
            .navigationTitle("设置")
        }
    }

    private func check() async {
        guard let url = URL(string: serverURL)?.appendingPathComponent("health") else {
            checkResult = "地址格式不正确"
            return
        }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            checkResult = status == 200 ? "连接正常：\(String(decoding: data, as: UTF8.self))" : "服务器返回 \(status)"
        } catch {
            checkResult = "连接失败：\(error.localizedDescription)"
        }
    }
}
