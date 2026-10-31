# Limbo Voice

在 Apple Watch 上录音，iPhone 自动转写，再由 Claude 整理成标题、摘要、要点、待办和标签，并做统计。整理好的摘要会同步回手表。

```
Apple Watch                 iPhone                              server/ (本仓库)            Claude
───────────                 ──────                              ────────────────            ──────
录音 (m4a, 16kHz) ──文件──▶ 语音识别 (设备端, SFSpeech) ──文字──▶ POST /v1/organize ──────▶ 结构化 JSON
       ▲                    SwiftData 存储 + 统计图表  ◀──────────────────────────────────────┘
       └──── 摘要/待办 ◀──── transferUserInfo
```

- **只有文字离开手机**：音频在 iPhone 上转写，服务器只收到转写文本。
- **API key 只放在服务器**：App 用一个你自己设的 `APP_TOKEN` 访问服务器，Anthropic API key 不进 App。

## 目录

| 路径 | 内容 |
|---|---|
| `server/` | Node.js 服务（无框架），用 `@anthropic-ai/sdk` 调用 Claude，输出固定 JSON 结构 |
| `apple/Watch/` | watchOS App：录音、电平动画、离线排队同步、查看整理结果 |
| `apple/iOS/` | iOS App：接收录音、转写、调用服务器、记录列表/详情/待办、统计页、设置 |
| `apple/Shared/` | 两端共用的同步数据结构 |
| `apple/project.yml` | XcodeGen 工程描述 |

## 1. 启动服务器

```bash
cd server
npm install
export ANTHROPIC_API_KEY=sk-ant-...      # 你的 Anthropic API key
export APP_TOKEN=$(openssl rand -hex 24) # App 访问服务器用的令牌，记下来
npm start                                # 默认端口 8787，可用 PORT 修改
```

测试：

```bash
curl localhost:8787/health
curl -X POST localhost:8787/v1/organize \
  -H "Authorization: Bearer $APP_TOKEN" -H "Content-Type: application/json" \
  -d '{"transcript":"嗯那个明天下午三点要给张三回电话，然后周五之前把报价单发出去","recordedAt":"2026-10-31T09:44:00+08:00","durationSec":12}'
```

返回字段：`title`、`summary`、`key_points`、`todos[{text,due,priority}]`、`people`、`tags`、`category`（work/meeting/idea/study/life/health/other）、`mood`、`cleaned_transcript`。

默认模型是 `claude-opus-5-5`，可用环境变量 `CLAUDE_MODEL` 改。服务器开启了 `fallbacks: "default"`，模型拒答时会自动换备用模型重试。

真机要访问服务器，需要把它部署到有 HTTPS 的地方（任意 VPS、Fly.io、Railway 等），或者开发时用同一 Wi‑Fi 下电脑的局域网 IP（已允许局域网 HTTP）。

## 2. 构建 App（需要 Mac + Xcode 16）

```bash
brew install xcodegen
cd apple
xcodegen            # 生成 LimboVoice.xcodeproj
open LimboVoice.xcodeproj
```

1. 在 `project.yml` 里把 `bundleIdPrefix` / `PRODUCT_BUNDLE_IDENTIFIER` 改成你自己的，并填上 `DEVELOPMENT_TEAM`（或在 Xcode 的 Signing 里选团队）。
2. 选 `LimboVoice` scheme，装到 iPhone，手表 App 会跟着安装。
3. 打开 iPhone App →「设置」，填服务器地址和 `APP_TOKEN`，点「测试连接」。
4. 在手表上打开 Limbo Voice，轻点麦克风录音，再点一次停止。录音会自动传到 iPhone 处理，整理结果出现在 iPhone「记录」页，以及手表上往下滑的「整理」页。

## 已知限制 / 后续可做

- 代码是在 Linux 上写的，**还没在 Xcode 里编译过**，第一次构建可能要修一些小的编译错误。
- iPhone 在后台时转写可能被系统暂停，下次打开 App 会自动继续处理没完成的录音；失败的录音在详情页可以点「重试」。
- 手表离开 iPhone 时录音会排队，连回来后自动同步。
- 可以继续加：Apple Watch 表盘复杂功能一键录音、待办导出到「提醒事项」、每周 AI 回顾、iCloud 同步。
