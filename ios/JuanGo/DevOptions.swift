import SwiftUI
import SwiftData

// 設定 › 開發者選項：只有「捲字 Dev」登入開發者帳號才出現（ProStore.devUnlocked）。Android 的在 dev_demo.dart，兩邊要一起改。

/// 還沒對外開放、或平常看不到的狀態，打開來測。其他人一律是關的。
/// 新增還沒開放的功能時在這裡加一項，用 ProStore.shared.dev(.名稱) 判斷
enum DevSwitch: String, CaseIterable, Identifiable {
    case markWords, markPhrases, markGrammar
    case friends, groups, bookWords, mySubmissions, stats
    case marsBadge
    case quotaUsing, quotaFull
    case badgesMixed, badgesTop, badgesNone
    case limitGrace, limitPaused

    enum Group: String, CaseIterable {
        case marks = "課文自動標註", demo = "示範資料", supporter = "火星贊助者", quota = "雲端 AI 額度", badges = "成就徽章", limit = "單字超過上限"
        var exclusive: Bool { self == .quota || self == .badges || self == .limit }
        var footer: String? {
            switch self {
            case .marks: "沒有拍單字表的課文，直接用內建資料標在句子上。"
            case .demo: "用示範資料看畫面；新增、投稿等動作仍會連線。"
            case .supporter: "平常贊助過才會出現在成就裡。活動徽章請在後台的「活動」分頁按「先發給自己」。"
            default: nil
            }
        }
    }

    var id: String { rawValue }
    var group: Group {
        switch self {
        case .markWords, .markPhrases, .markGrammar: .marks
        case .friends, .groups, .bookWords, .mySubmissions, .stats: .demo
        case .marsBadge: .supporter
        case .quotaUsing, .quotaFull: .quota
        case .badgesMixed, .badgesTop, .badgesNone: .badges
        case .limitGrace, .limitPaused: .limit
        }
    }
    var title: String {
        switch self {
        case .markWords: "標註重點單字"
        case .markPhrases: "標註片語"
        case .markGrammar: "標註文法句型"
        case .friends: "好友與積分榜"
        case .groups: "群組與共同清單"
        case .bookWords: "已公開的課本單字"
        case .mySubmissions: "我的投稿（未通過）"
        case .stats: "進階分析的數字"
        case .marsBadge: "顯示徽章"
        case .quotaUsing: "使用中（32%、42%）"
        case .quotaFull: "今日已用完"
        case .badgesMixed: "全部取得，五種等級"
        case .badgesTop: "全部最高級"
        case .badgesNone: "全部未取得"
        case .limitGrace: "寬限期，還有 7 天"
        case .limitPaused: "已暫停新增"
        }
    }
}

/// 平常一天或一版只出現一次的畫面
enum DevScreen: String, CaseIterable, Identifiable {
    case streak = "連續學習慶祝頁", whatsNew = "本次更新內容", update = "有新版本提醒", paywall = "付費頁"
    case juango = "慶祝動畫：捲字 Pro", gos = "慶祝動畫：GOs PRO", pass180 = "慶祝動畫：考前衝刺包", mars = "慶祝動畫：火星贊助者"
    /// 平常是全螢幕的畫面
    var full: Bool { [.juango, .gos, .pass180, .mars].contains(self) }
    var id: String { rawValue }
}

struct DevOptionsView: View {
    @State private var screen: DevScreen?
    @State private var raised: String?
    @Environment(AppSettings.self) private var settings
    private var pro: ProStore { .shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionBox(header: "Pro 功能", footer: "關閉「捲字 Pro」後整個 App 依免費版運作；也可以只關閉其中幾項。") {
                    VStack(spacing: 0) {
                        Toggle("捲字 Pro", isOn: Binding(get: { pro.devPro }, set: { pro.devPro = $0 })).sectionRow()
                        if pro.devPro {
                            ForEach(ProFeature.allCases) { f in
                                Divider()
                                Toggle(f.title, isOn: Binding(get: { !pro.devOff.contains(f) }, set: { pro.setDev(f, on: $0) })).sectionRow()
                            }
                        }
                    }
                }
                ForEach(DevSwitch.Group.allCases, id: \.self) { g in
                    let items = DevSwitch.allCases.filter { $0.group == g }
                    SectionBox(header: g.rawValue, footer: g.footer) {
                        VStack(spacing: 0) {
                            ForEach(items) { s in
                                if s != items.first { Divider() }
                                Toggle(s.title, isOn: Binding(get: { pro.devOn.contains(s) }, set: { pro.setDev(s, on: $0) })).sectionRow()
                            }
                        }
                    }
                }
                SectionBox(header: "活動徽章") { link("查看徽章與慶祝動畫", "gift") { DevBadgesView() } }
                SectionBox(header: "每日計畫", footer: "會真的改變單字程度，可於「每日計畫」改回。") {
                    Button {
                        settings.levelYear = AppSettings.schoolYear(.now) - 1
                        raised = settings.raiseLevelForNewYear().map { "單字程度已提高至\(levelLabel($0))" } ?? "已是最高第 6 級，不再提高"
                    } label: {
                        HStack { Text("模擬 8 月初升級").foregroundStyle(Color.themeAccent); Spacer() }
                            .sectionRow().contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                }
                SectionBox(header: "紀錄", footer: "僅在點選「回報問題」時才會上傳 Log。") {
                    VStack(spacing: 0) {
                        link("Log 紀錄", "doc.text.magnifyingglass") { DevLogView() }
                        Divider()
                        link("回報問題", "exclamationmark.bubble") { DevReportView() }
                    }
                }
                SectionBox(header: "開啟畫面") {
                    VStack(spacing: 0) {
                        ForEach(DevScreen.allCases) { s in
                            if s != DevScreen.allCases.first { Divider() }
                            Button { screen = s } label: {
                                HStack { Text(s.rawValue).foregroundStyle(Color.themeAccent); Spacer() }
                                    .sectionRow().contentShape(Rectangle())
                            }
                            .buttonStyle(.press)
                        }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .font(.app(.body))
        .themedBackground(title: "開發者選項")
        .navigationTitle("開發者選項")
        .sheet(item: Binding(get: { screen?.full == true ? nil : screen }, set: { screen = $0 })) { DevScreenView(screen: $0) }
        .fullScreenCover(item: Binding(get: { screen?.full == true ? screen : nil }, set: { screen = $0 })) { DevScreenView(screen: $0) }
        .appAlert(raised ?? "", isPresented: Binding(get: { raised != nil }, set: { if !$0 { raised = nil } })) { Button("好") {} }
    }

    private func link<V: View>(_ title: String, _ icon: String, @ViewBuilder to: @escaping () -> V) -> some View {
        NavigationLink(destination: to) {
            HStack {
                Label(title, pulso: icon).foregroundStyle(.primary)
                Spacer()
                LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
            }
            .sectionRow().contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }
}

/// 活動徽章：後台設定過的活動（草稿也有），點了就播慶祝動畫。
/// 清單來自伺服器的 dev_badges，只有開發帳號拿得到；在這裡看不影響自己的成就
private struct DevBadgesView: View {
    @State private var badges: [BadgeKind]?
    /// 每一枚現在的狀態
    @State private var steps: [String: String] = [:]
    @State private var failure: String?
    @State private var playing: ProPurchase?
    @State private var silent = false

    var body: some View {
        ScrollView {
            SectionBox(footer: "列出後台「活動」分頁的所有活動，點選即可播放慶祝動畫。在後台修改後，按「重新載入」更新。") {
                VStack(spacing: 0) {
                    if let badges, !badges.isEmpty, failure == nil {
                        ForEach(badges) { row($0); Divider() }
                    } else {
                        HStack { Text(failure ?? (badges == nil ? "載入中…" : "還沒有活動")).foregroundStyle(.textSecondary); Spacer() }.sectionRow()
                        Divider()
                    }
                    Button { Task { await load() } } label: {
                        HStack { Text("重新載入").foregroundStyle(Color.themeAccent); Spacer() }.sectionRow().contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .font(.app(.body))
        .themedBackground(title: "活動徽章")
        .navigationTitle("活動徽章")
        .task { await load() }
        .fullScreenCover(item: $playing) { ProCelebrationView(purchase: $0) }
        .appAlert("這個活動沒有設定慶祝畫面", isPresented: $silent) { Button("好") {} }
    }

    private func row(_ k: BadgeKind) -> some View {
        HStack(spacing: 12) {
            MedalCoin(kind: k, tier: 1, size: 52) { play(k) }
            VStack(alignment: .leading, spacing: 2) {
                Text(k.title)
                Text([steps[k.id] ?? "", k.note].filter { !$0.isEmpty }.joined(separator: "・")).font(.app(.footnote)).foregroundStyle(.textSecondary)
            }
            Spacer(minLength: 0)
            LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
        }
        .sectionRow().contentShape(Rectangle())
        .onTapGesture { play(k) }
        .accessibilityAddTraits(.isButton)
    }

    private func play(_ k: BadgeKind) {
        if k.party == nil { silent = true } else { playing = ProPurchase(kind: .event, badge: k) }
    }

    private func load() async {
        failure = nil
        do {
            let data = try await Cloud.shared.rpc("dev_badges", timeout: 10)
            badges = EventBadges.parse(data) ?? []
            let names = ["draft": "草稿", "sent": "草稿", "seen": "草稿", "scheduled": "已預約", "live": "發送中", "stopped": "已停止"]
            for case let j as [String: Any] in (try? JSONSerialization.jsonObject(with: data) as? [Any]) ?? [] {
                if let id = j["id"] as? String, let step = j["step"] as? String { steps[id] = names[step] }
            }
        } catch {
            failure = error.localizedDescription
        }
    }
}

private struct DevScreenView: View {
    let screen: DevScreen
    @Query private var words: [Word]
    @Query(sort: \ReviewLog.date) private var logs: [ReviewLog]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        switch screen {
        case .streak: StreakView(stats: Stats(logs: logs, words: words)) { dismiss() }
        case .whatsNew: WhatsNewTour(items: WhatsNew.items)
        case .update:
            UpdateSheet(release: StoreRelease(version: "9.9.9", releaseNotes: "・示範用的更新項目\n・另一個項目",
                                              trackViewUrl: URL(string: "https://apps.apple.com")!))
        case .paywall: ProPaywall()
        case .juango: ProCelebrationView(purchase: ProPurchase(kind: .juango))
        case .gos: ProCelebrationView(purchase: ProPurchase(kind: .gos))
        case .pass180: ProCelebrationView(purchase: ProPurchase(kind: .pass180))
        case .mars: ProCelebrationView(purchase: ProPurchase(kind: .mars))
        }
    }
}
