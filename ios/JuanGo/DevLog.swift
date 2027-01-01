import SwiftUI
import Translation
import UIKit

// MARK: - Log (dev build)

/// A small log kept on this iPhone for the dev build: launches, failed server calls, sync and scan results.
/// Nothing leaves the phone until the tester sends it with 「回報問題」 (開發者選項).
nonisolated enum DevLog {
    private static let queue = DispatchQueue(label: "JuanGo.devlog")
    private static let maxLines = 2000
    /// only 捲字 Dev records, whoever signs in (a friend's phone testing a crash)
    static let on = DevPhrases.isDevBuild
    private static var url: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("devlog.txt")
    }
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MM-dd HH:mm:ss"
        return f
    }()

    /// Adds one line, e.g. `DevLog.add("cloud", "POST rest/v1/pages → 403 …")`. Only the dev build records.
    static func add(_ tag: String, _ message: String) {
        guard on else { return }
        let line = "\(stamp.string(from: .now)) [\(tag)] \(message.replacingOccurrences(of: "\n", with: " "))\n"
        let write = {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let h = try? FileHandle(forWritingTo: url) {
                h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
            } else {
                try? Data(line.utf8).write(to: url)
            }
            trimIfNeeded()
        }
        // on disk (and in `devicectl --console`) before the next line of code runs, so the last step before a crash is kept
        fputs(line, stderr)
        queue.sync(execute: write)
    }

    nonisolated(unsafe) private static var writes = 0
    private static func trimIfNeeded() {
        writes += 1
        guard writes % 100 == 0, let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        guard lines.count > maxLines else { return }
        try? (lines.suffix(maxLines).joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    static func read() -> String {
        queue.sync { (try? String(contentsOf: url, encoding: .utf8)) ?? "" }
    }

    static func clear() {
        queue.sync { try? FileManager.default.removeItem(at: url) }
    }

    /// app version, build, iPhone model and iOS version, for the report and the launch line
    @MainActor static var deviceSummary: String {
        let info = Bundle.main.infoDictionary
        var sys = utsname(); uname(&sys)
        let model = withUnsafeBytes(of: &sys.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return "JuanGo \(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?")) · \(model) · iOS \(UIDevice.current.systemVersion)"
    }

    /// The settings that can change how a word is looked up and shown: written at launch and each time 確認單字 opens.
    /// No key, account or word data: the API key is only noted as set or not.
    @MainActor static func settings(_ when: String) async {
        guard on else { return }
        let s = AppSettings.shared, chunker = ChunkerModel.shared, process = ProcessInfo.processInfo
        func yes(_ b: Bool) -> String { b ? "開" : "關" }
        add("settings", "\(when) · AI 翻譯 \(yes(s.aiTranslate)) · 使用中 \(WordTranslator.shared.providerName) · 雲端 AI \(yes(s.cloudAI)) · 自備金鑰 \(APIKey.value.isEmpty ? "無" : "有") · Apple Intelligence \(ExampleStore.onDevice ? "可用" : "不可用") · Chunker \(yes(chunker.on))\(chunker.ready ? "（已下載）" : "")")
        add("settings", "\(when) · 登入 \(yes(Cloud.shared.signedIn)) · Pro \(yes(ProStore.shared.isPro)) · 程度 \(s.level) · 每日 \(s.dailyGoal) · 字體 \(s.fontStyle) · 主題 \(s.themeID) · 外觀 \(s.appearance) · 靜音 \(yes(s.muted)) · 顯示翻譯 \(yes(s.showTranslation)) · 震動 \(yes(s.haptics)) · App 語言 \(s.language)")
        add("settings", "\(when) · 系統語言 \(Locale.preferredLanguages.prefix(3).joined(separator: ",")) · 地區 \(Locale.current.region?.identifier ?? "?") · 字級 \(UIApplication.shared.preferredContentSizeCategory.rawValue) · 低耗電 \(yes(process.isLowPowerModeEnabled)) · 旁白 \(yes(UIAccessibility.isVoiceOverRunning)) · 減少動態 \(yes(UIAccessibility.isReduceMotionEnabled)) · 溫度 \(process.thermalState.rawValue)")
        let en = Locale.Language(identifier: "en"), pack = LanguageAvailability()
        let hant = await pack.status(from: en, to: Locale.Language(identifier: "zh-Hant"))
        let hans = await pack.status(from: en, to: Locale.Language(identifier: "zh-Hans"))
        add("settings", "\(when) · 翻譯語言包 英→繁 \(hant) · 英→簡 \(hans)")
    }
}

// MARK: - Launch timing (dev build)

/// 開 App 的時間花在哪裡。只有捲字 Dev 會記，開啟 6 秒後在紀錄裡寫一行，過程中不寫檔。
nonisolated enum LaunchClock {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var parts: [String] = []
    private static let start = ContinuousClock.now
    private static func ms(_ d: Duration) -> Int { Int((d / .milliseconds(1)).rounded()) }
    private static func note(_ s: String) { lock.withLock { parts.append(s) } }

    /// 到這裡為止過了多久
    static func mark(_ name: String) { if DevLog.on { note("\(name) @\(ms(start.duration(to: .now)))") } }
    /// 這一段花了多久
    static func time<T>(_ name: String, _ work: () -> T) -> T {
        guard DevLog.on else { return work() }
        let t = ContinuousClock.now
        defer { note("\(name) \(ms(t.duration(to: .now)))") }
        return work()
    }

    static func begin() {
        guard DevLog.on else { return }
        _ = start
        Task.detached(priority: .high) {
            // 每 8 毫秒請主執行緒回應一次，隔多久才回就是它卡了多久
            var worst = Duration.zero, stuck = Duration.zero
            while start.duration(to: .now) < .seconds(6) {
                let t = ContinuousClock.now
                await MainActor.run {}
                let wait = t.duration(to: .now)
                worst = max(worst, wait)
                if wait > .milliseconds(50) { stuck += wait }
                try? await Task.sleep(for: .milliseconds(8))
            }
            let all = lock.withLock { parts.joined(separator: " · ") }
            DevLog.add("launch", "毫秒 · \(all) · 主執行緒最久卡 \(ms(worst)) · 超過 50 的合計 \(ms(stuck))")
        }
    }
}

// MARK: - Screens in 開發者選項

struct DevLogView: View {
    @State private var text = ""
    @State private var confirmClear = false
    @AppStorage("ownBar") private var ownBar = true

    var body: some View {
        ScrollView {
            Text(text.isEmpty ? "尚無紀錄。" : text)
                .font(.app(.caption)).monospaced()
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
        }
        .defaultScrollAnchor(.bottom)
        .themedBackground()
        .navigationTitle("Log 紀錄")
        .navigationBarTitleDisplayMode(.inline)
        .ownBarItems(text.isEmpty ? [] : [OwnBarButton(title: "清除", icon: "trash") { confirmClear = true }])
        .toolbar {
            if !ownBar {
                ToolbarItem(placement: .primaryAction) {
                    Button("清除", role: .destructive) { confirmClear = true }.disabled(text.isEmpty)
                }
            }
        }
        .appAlert("清除這支手機上的 log？", isPresented: $confirmClear) {
            Button("清除", role: .destructive) { DevLog.clear(); text = "" }
            Button("取消", role: .cancel) {}
        }
        .task { text = DevLog.read() }
    }
}

struct DevReportView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var message = ""
    @State private var withLog = true
    @State private var sending = false
    @State private var result: String?
    @State private var sent = false
    @FocusState private var typing: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionBox(footer: "會一起送出：\(DevLog.deviceSummary)") {
                    TextField("請描述問題內容與發生經過", text: $message, axis: .vertical)
                        .lineLimit(5...12)
                        .focused($typing)
                        .padding(.vertical, 8)
                }
                SectionBox(footer: "按「送出」才會上傳。") {
                    VStack(spacing: 0) {
                        Toggle("附上 log 紀錄", isOn: $withLog).sectionRow()
                        Divider()
                        NavigationLink { DevLogView() } label: {
                            HStack {
                                Text("看看要送出的 log").foregroundStyle(.primary)
                                Spacer()
                                LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                            }
                            .sectionRow().contentShape(Rectangle())
                        }
                        .buttonStyle(.press)
                    }
                }
                SectionBox {
                    Button {
                        Task { await send() }
                    } label: {
                        HStack {
                            Text(sending ? "送出中…" : "送出").foregroundStyle(Color.themeAccent)
                            Spacer()
                            if sending { ProgressView() }
                        }
                        .sectionRow().contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .disabled(sending || message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .font(.app(.body))
        .themedBackground()
        .navigationTitle("回報問題")
        .navigationBarTitleDisplayMode(.inline)
        .appAlert(result ?? "", isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } })) {
            Button("好") { if sent { dismiss() } }
        }
        .onAppear { typing = true }
    }

    private func send() async {
        sending = true
        defer { sending = false }
        typing = false
        let info = Bundle.main.infoDictionary
        DevLog.add("report", "sending a report")
        let row: [String: Any] = [
            "app": "juango", "platform": "ios",
            "version": info?["CFBundleShortVersionString"] as? String ?? "",
            "build": info?["CFBundleVersion"] as? String ?? "",
            "device": DevLog.deviceSummary,
            "message": message.trimmingCharacters(in: .whitespacesAndNewlines),
            "log": withLog ? String(DevLog.read().suffix(200_000)) : "",
        ]
        do {
            let body = try JSONSerialization.data(withJSONObject: row)
            _ = try await Cloud.shared.sendRaw(CloudConfig.url.appendingPathComponent("rest/v1/juango_dev_reports"), method: "POST",
                                               body: body, prefer: "return=minimal")
            sent = true
            message = ""
            result = "已送出，謝謝回報！"
        } catch {
            let text = error.localizedDescription
            result = text.contains("dev_reports") || text.contains("relation") ? "回報伺服器尚未開通。" : "未能送出：\(text)"
        }
    }
}
