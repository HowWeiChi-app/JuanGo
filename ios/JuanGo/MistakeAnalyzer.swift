import SwiftUI
import SwiftData

/// AI 錯因分析：呼叫 AI、存結果。結果只留在這支手機；用的 AI 和順序照「AI 功能」的設定，
/// 但不用 Apple Intelligence：手機上的模型太小，會把沒關係的字湊成一組、說明也不對。
@MainActor @Observable final class MistakeAnalyzer {
    static let shared = MistakeAnalyzer()
    private static let reportKey = "mistakeReport", consentKey = "mistakeAIConsent"
    private let d = UserDefaults.standard

    private(set) var report: MistakeReport?
    private(set) var running = false
    private(set) var error: String?
    /// 清除紀錄或登出後，還在路上的回覆不能再存進來
    @ObservationIgnored private var round = 0

    private init() {
        report = d.data(forKey: Self.reportKey).flatMap { try? JSONDecoder().decode(MistakeReport.self, from: $0) }
        if report?.source == WordTranslator.shared.name(.onDevice) { clear() }   // 開發版用 Apple Intelligence 分析過的，不可靠
    }

    /// 同意把常錯的單字送到手機以外的 AI
    var consent: Bool {
        get { d.bool(forKey: Self.consentKey) }
        set { d.set(newValue, forKey: Self.consentKey) }
    }

    func clear(consent all: Bool = false) {
        round += 1; report = nil; error = nil; running = false
        d.removeObject(forKey: Self.reportKey)
        if all { d.removeObject(forKey: Self.consentKey) }
    }

    /// 能分析錯因的 AI：雲端 AI 和自訂 API
    static var sources: [WordTranslator.Provider] { WordTranslator.shared.sources.filter { $0 != .onDevice } }

    static var disclosure: String {
        let to = sources.map { $0 == .api ? "您設定的 API" : "捲字伺服器及 Anthropic 公司的 Claude AI" }.joined(separator: "或")
        return "常錯的單字（含詞性、意思）、錯誤次數與答錯時的答案會傳送至\(to)進行分析，不會附上您的姓名或 Email。分析結果僅儲存於此手機。"
    }

    func run(_ mistakes: [Mistake], words: [String: Word]) async {
        let sources = Self.sources
        guard !running, !sources.isEmpty, mistakes.count >= Mistake.minWords else { return }
        round += 1
        let mine = round
        running = true; error = nil
        defer { if mine == round { running = false } }
        let lines = mistakes.map { m in
            let w = words[m.term]
            return MistakePrompt.Line(word: m.term, pos: w?.pos ?? "", meaning: w?.meanings.prefix(3).joined(separator: "、") ?? "", count: m.count, answers: m.answers)
        }
        let sent = Set(mistakes.map(\.term)), known = { (w: String) in Dictionary_.lookup(w)?.w == w }
        let s = AppSettings.shared
        var failure = "AI 沒有回傳可用的分析，請稍後再試"
        for source in sources {
            var groups: [MistakeReport.Group] = [], reply = ""
            do {
                switch source {
                case .api:
                    reply = try await ChatAPI.complete(MistakePrompt.user(lines), system: MistakePrompt.system, baseURL: s.apiBaseURL,
                                                       model: s.apiModel, key: APIKey.value)
                case .cloud:
                    let body: [String: Any] = ["task": "analysis", "words": lines.map {
                        ["word": $0.word, "pos": $0.pos, "meaning": $0.meaning, "count": $0.count, "answers": $0.answers] as [String: Any]
                    }]
                    reply = try await ChatAPI.send(body, baseURL: CloudAI.baseURL, key: try await Cloud.shared.bearer(), cloud: true,
                                                   timeout: 100)   // 伺服器最多想 90 秒
                case .onDevice, .none: break
                }
                groups = MistakeReport.parse(reply, sent: sent, known: known)
            } catch {
                failure = error.localizedDescription
            }
            guard mine == round else { return }
            if !groups.isEmpty {
                let new = MistakeReport(groups: groups, date: .now, source: WordTranslator.shared.name(source))
                report = new
                if let data = try? JSONEncoder().encode(new) { d.set(data, forKey: Self.reportKey) }
                return
            }
            // 有回答，只是沒有共同原因：舊的結果不能留著，和這句話會矛盾
            if MistakeReport.foundNone(reply) {
                report = nil
                d.removeObject(forKey: Self.reportKey)
                error = "近期答錯的單字沒有明顯的共同原因，累積更多練習後可再分析一次。"
                return
            }
        }
        error = failure
    }

    /// 開發者選項的示範資料
    static let demo = MistakeReport(groups: [
        .init(title: "字形相近", why: "adapt 與 adopt 只差一個母音，您曾將 adapt 選成 adopt；兩者意思完全不同。",
              tip: "adapt 含有 apt（合適的），表示調整到合適；adopt 含有 opt（選擇），表示選擇採用。", words: ["adapt", "adopt"]),
        .init(title: "字尾不同", why: "considerable 與 considerate 可能因開頭相同而混淆，前者形容數量或程度，後者形容人。",
              tip: "-ate 結尾的 considerate 用來形容體貼的人。", words: ["considerable", "considerate"]),
    ], date: .now, source: "示範資料")
}

/// 進階分析裡的「AI 錯因分析」
struct MistakeSection: View {
    @Query private var words: [Word]
    let mistakes: [Mistake]
    let demo: Bool
    let practice: ([Word]) -> Void
    @State private var ask = false
    @State private var settings = false
    private var ai: MistakeAnalyzer { .shared }

    var body: some View {
        let report = demo ? MistakeAnalyzer.demo : ai.report
        SectionBox(header: "AI 錯因分析", footer: "由 AI 依近 \(Mistake.days) 天答錯的單字推測，內容可能有誤。") {
            VStack(alignment: .leading, spacing: 0) {
                if let report {
                    let byTerm = Swift.Dictionary(words.map { ($0.term, $0) }, uniquingKeysWith: { a, _ in a })
                    ForEach(Array(report.groups.enumerated()), id: \.offset) { i, g in
                        if i > 0 { Divider() }
                        group(g, byTerm)
                    }
                    Divider()
                    HStack {
                        Text("\(report.date.formatted(.dateTime.month().day().locale(.zh)))・\(report.source)")
                            .font(.app(.footnote)).foregroundStyle(.textSecondary)
                        Spacer(minLength: 0)
                    }
                    .padding(.top, 10).padding(.bottom, 2)
                }
                // 灰字：主題色是紅色時，紅字會和下面的按鈕分不出來
                if let e = ai.error, !demo {
                    Text(e).font(.app(.subheadline)).foregroundStyle(.textSecondary).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                }
                action(again: report != nil)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .appAlert("傳送常錯的單字？", isPresented: $ask) {
            Button("同意") { ai.consent = true; run() }
            Button("不同意", role: .cancel) {}
        } message: { Text(MistakeAnalyzer.disclosure) }
        .sheet(isPresented: $settings) { SettingsView(openAI: true) }
    }

    @ViewBuilder private func action(again: Bool) -> some View {
        if ai.running, !demo {
            HStack(spacing: 10) { ProgressView(); Text("正在分析…").foregroundStyle(.textSecondary) }.sectionRow()
        } else if mistakes.count < Mistake.minWords, !demo {
            if !again { Text("答錯的單字滿 \(Mistake.minWords) 個後，即可分析錯因。").foregroundStyle(.textSecondary).sectionRow() }
        } else if MistakeAnalyzer.sources.isEmpty, !demo {
            Button { settings = true } label: {
                HStack {
                    Text("開啟雲端 AI").foregroundStyle(Color.themeAccent)
                    Spacer(minLength: 8)
                    LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                }
                .sectionRow().contentShape(Rectangle())
            }
            .buttonStyle(.press)
        } else {
            Button { if !demo { if ai.consent { run() } else { ask = true } } } label: {
                HStack { Text(again ? "重新分析" : "分析錯因").foregroundStyle(Color.themeAccent); Spacer(minLength: 0) }
                    .sectionRow().contentShape(Rectangle())
            }
            .buttonStyle(.press)
        }
    }

    private func run() {
        let byTerm = Swift.Dictionary(words.map { ($0.term, $0) }, uniquingKeysWith: { a, _ in a })
        Task { await ai.run(mistakes, words: byTerm) }
    }

    private func group(_ g: MistakeReport.Group, _ byTerm: [String: Word]) -> some View {
        let mine = g.words.compactMap { byTerm[$0] }
        return VStack(alignment: .leading, spacing: 8) {
            Text(g.title).font(.app(.headline))
            VStack(alignment: .leading, spacing: 4) {
                ForEach(g.words, id: \.self) { w in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(w).font(.app(.subheadline, .semibold)).layoutPriority(1)
                        Text(byTerm[w]?.primaryMeaning ?? Dictionary_.lookup(w)?.zh.first ?? "").font(.app(.subheadline)).foregroundStyle(.textSecondary).lineLimit(1)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Text(g.why).font(.app(.subheadline)).fixedSize(horizontal: false, vertical: true)
            if !g.tip.isEmpty {
                Text("記法：\(g.tip)").font(.app(.subheadline)).foregroundStyle(.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            if !mine.isEmpty {
                Button { practice(mine) } label: {
                    Text("練習這 \(mine.count) 個單字").font(.app(.subheadline, .semibold)).foregroundStyle(Color.themeAccent).padding(.vertical, 6).contentShape(Rectangle())
                }
                .buttonStyle(.press)
            }
        }
        .padding(.vertical, 12)
    }
}
