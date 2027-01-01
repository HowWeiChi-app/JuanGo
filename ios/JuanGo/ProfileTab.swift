import SwiftUI
import AuthenticationServices
import SwiftData

struct ProfileTab: View {
    @AppStorage("ownBar") private var ownBar = true
    @Query private var words: [Word]
    @Query(sort: \ReviewLog.date) private var logs: [ReviewLog]
    @State private var selectedDay: Date?
    @State private var showSettings = false
    @State private var openAI = false   // 打開設定後直接進「AI 功能」（新手導覽最後一步）
    @State private var story: StoryRequest?
    @State private var paywall = false
    #if DEBUG
    @State private var debugPaywall = false   // 截圖用：JUANGO_PAYWALL=1 直接打開付費頁
    #endif
    @State private var dayLogs: DayLogs?
    struct DayLogs: Identifiable { let id = UUID(); let logs: [ReviewLog] }

    /// iPhone Duo（內外螢幕短邊 466／669）：一般 iPhone 最寬 440
    private var isDuo: Bool {
        guard let b = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen.bounds else { return false }
        return min(b.width, b.height) > 450
    }

    /// 每讀一次就把整個字庫算一遍：body 裡只讀一次，再傳給各張卡片
    private var stats: Stats { Stats(logs: logs, words: words) }

    var body: some View {
        let s = stats
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SectionBox(verticalPadding: 14) { streakCard(s) }
                    SectionBox(header: "統計") {
                        VStack(spacing: 0) {
                            statRow("今天練習", s.studiedToday, "checklist")
                            Divider().padding(.leading, 38)
                            statRow("學過的字", s.learnedTotal, "book.pages")
                            Divider().padding(.leading, 38)
                            statRow("精通", s.masteredTotal, "crown")
                            Divider().padding(.leading, 38)
                            statRow("待複習", s.dueCount, "arrow.triangle.2.circlepath")
                            Divider().padding(.leading, 38)
                            advancedRow
                        }
                    }
                    SectionBox(verticalPadding: 14) { calendarCard(s) }
                    SectionBox(verticalPadding: 14) { badgesCard(s) }
                    SectionBox(verticalPadding: 14) { MasteryCard(distribution: s.distribution, boxed: false) }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .hingeCentered()
            }
            .scrollsToTopOnReselect(.profile)
            .navigationTitle("我的")
            .themedBackground(title: "我的", tabRoot: true)
            .ownBarItems([OwnBarButton(title: "設定", icon: "slider.horizontal.3", tour: "ai") { showSettings = true }], back: false)
            .toolbar { if !ownBar { ToolbarItem(placement: isDuo ? .topBarLeading : .automatic) { Button("設定", pulso: "slider.horizontal.3") { showSettings = true } } } }
            // Duo 的 sheet 四邊內縮：右上角會繞著時間那欄切一個弧，✓ 也對不上側欄，改全螢幕
            .sheet(isPresented: Binding(get: { showSettings && !isDuo }, set: { showSettings = $0 })) { SettingsView(openAI: openAI) }
            .fullScreenCover(isPresented: Binding(get: { showSettings && isDuo }, set: { showSettings = $0 })) { SettingsView(openAI: openAI) }
            .onChange(of: Tour.shared.opensAI) { _, on in if on { Tour.shared.opensAI = false; openAI = true; showSettings = true } }
            .onChange(of: showSettings) { _, on in if !on { openAI = false } }
            .sheet(item: $dayLogs) { HistoryView(logs: $0.logs) }
            .sheet(isPresented: $paywall) { ProPaywall() }
            #if DEBUG
            .task { if ProcessInfo.processInfo.environment["JUANGO_SETTINGS"] != nil { showSettings = true } }   // simulator testing
            .task { if ProcessInfo.processInfo.environment["JUANGO_PAYWALL"] != nil { debugPaywall = true } }
            .sheet(isPresented: $debugPaywall) { ProPaywall() }
            #endif
        }
    }

    /// Streak up front, drawn in the flame colour.
    private func streakCard(_ stats: Stats) -> some View {
        HStack(spacing: 16) {
            LIcon("juango.flame").font(.app(size: 40))
                .foregroundStyle(Color.themeAccent)
                .symbolEffect(.bounce, value: stats.streak)
                .frame(width: 64, height: 64)
                .background(Color.themeAccent.opacity(0.12))
                .outlinedHardShadow(radius: Radius.section, fill: .cardFill)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(stats.streak)").font(.app(size: 40, .bold))
                    Text("天連續學習").font(.app(.headline))
                }
                Text(stats.studiedToday > 0 ? "今日練習已完成。" : "今日尚未練習，請維持連續紀錄。")
                    .font(.app(.subheadline)).foregroundStyle(.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }

    private func statRow(_ title: String, _ n: Int, _ icon: String) -> some View {
        LabeledContent {
            Text("\(n)").font(.app(.body, .semibold)).monospacedDigit().contentTransition(.numericText())
        } label: {
            HStack(spacing: 14) {
                LIcon(icon).foregroundStyle(Color.themeAccent).frame(width: 24)
                Text(title)
            }
        }
        .sectionRow()
    }

    /// 學習建議、考試進度預估、弱點、每週報告：捲字 Pro 的功能，免費版點了開付費頁
    @ViewBuilder private var advancedRow: some View {
        let open = ProStore.shared.has(.stats)
        let label = HStack(spacing: 14) {
            LIcon("chart.bar.xaxis").foregroundStyle(Color.themeAccent).frame(width: 24)
            Text("進階分析").foregroundStyle(.primary)
            Spacer(minLength: 8)
            if !open { ProLock() }
            LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
        }
        .sectionRow().contentShape(Rectangle())
        if open { NavigationLink { AdvancedStatsView() } label: { label }.buttonStyle(.press) }
        else { Button { paywall = true } label: { label }.buttonStyle(.press) }
    }

    /// The last five weeks as a calendar grid; darker squares mean more words that day.
    private func calendarCard(_ stats: Stats) -> some View {
        let cal = Calendar(identifier: .iso8601)
        let today = cal.startOfDay(for: .now)
        let weekStart = cal.date(from: cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: today))!
        let first = cal.date(byAdding: .day, value: -28, to: weekStart)!
        let days = (0..<35).map { cal.date(byAdding: .day, value: $0, to: first)! }
        let counts = days.map { stats.count(on: $0) }
        let top = max(1, counts.max() ?? 1)
        let chosen = selectedDay ?? today
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("學習日曆").font(.app(.headline, .bold))
                Spacer()
                Text("近 5 週・\(counts.filter { $0 > 0 }.count) 天有練習").font(.app(.caption, .semibold)).foregroundStyle(.textSecondary)
            }
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) {
                        Text($0).font(.app(.caption2, .bold)).foregroundStyle(.textSecondary).frame(maxWidth: .infinity)
                    }
                }
                ForEach(0..<5, id: \.self) { week in
                    HStack(spacing: 6) {
                        ForEach(0..<7, id: \.self) { wd in
                            let k = week * 7 + wd, d = days[k], n = counts[k], future = d > today
                            Button { selectedDay = d } label: {
                                RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                                    .fill(future ? Color.clear : n == 0 ? Color.secondary.opacity(0.10) : Color.themeAccent.opacity(0.25 + 0.75 * Double(n) / Double(top)))
                                    .aspectRatio(1, contentMode: .fit)
                                    .overlay(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                                        .strokeBorder(cal.isDate(d, inSameDayAs: chosen) ? Color.primary : (future ? Color.secondary.opacity(0.25) : .clear), lineWidth: 1.5))
                                    .overlay {
                                        Text(d.formatted(.dateTime.day())).font(.app(size: 10, .semibold))
                                            .foregroundStyle(n > 0 && Double(n) / Double(top) > 0.4 ? Color.onAccent : Color.secondary)
                                    }
                            }
                            .buttonStyle(.press)
                            .disabled(future)
                            .frame(maxWidth: .infinity)
                            .accessibilityLabel("\(d.formatted(.dateTime.month().day().locale(.zh)))，\(n == 0 ? "沒有練習" : "練了 \(n) 個字")")
                            .accessibilityAddTraits(cal.isDate(d, inSameDayAs: chosen) ? .isSelected : [])
                        }
                    }
                }
            }
            // the chosen day's words, newest first, in the same list as 主頁's 學習紀錄
            Button {
                dayLogs = DayLogs(logs: logs.filter { cal.isDate($0.date, inSameDayAs: chosen) }.reversed())
            } label: {
                HStack {
                    Text(chosen.formatted(.dateTime.month().day().weekday().locale(.zh))).foregroundStyle(.primary)
                    Spacer()
                    Text("練習 \(stats.count(on: chosen)) 個單字").fontWeight(.bold).foregroundStyle(.primary)
                    if stats.count(on: chosen) > 0 { LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .disabled(stats.count(on: chosen) == 0)
            .font(.app(.subheadline))
        }
    }

    private func badgesCard(_ stats: Stats) -> some View {
        BadgeShelf(stats: stats) {
            Button { story = StoryRequest(achievement: stats) } label: { LIcon("square.and.arrow.up").font(.app(.body)).frame(width: 32, height: 32).contentShape(Rectangle()) }
                .buttonStyle(.press).foregroundStyle(Color.themeAccent).accessibilityLabel("分享到 Instagram 限時動態")
        }
        .storySharing($story)
    }
}

// MARK: - Settings

struct SettingsView: View {
    var openAI = false
    @State private var showAI = false
    @State private var openedAI = false
    @AppStorage("ownBar") private var ownBar = true
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Query private var words: [Word]
    @Query(sort: \ReviewLog.date) private var logs: [ReviewLog]
    @State private var confirmReplay = false
    @State private var confirmReset = false
    @State private var confirmWipe = false
    @State private var pickBackup = false
    @State private var pendingBackup: BackupFile?
    @State private var message: String?
    /// 在這個視窗裡改過外觀（見 `AppSettings.sheetScheme`）
    @State private var schemeChanged = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if ProStore.shared.devUnlocked {
                        SectionBox(verticalPadding: 6) {
                            settingsLink(DevOptionsView(), "wrench.and.screwdriver.fill", "開發者選項", "測試開關、Log 與回報問題")
                        }
                    }
                    SectionBox(header: "帳號", verticalPadding: 6) {
                        VStack(spacing: 0) {
                            settingsLink(AccountView(), "person.crop.circle.fill", "帳號",
                                         Cloud.shared.session.map { "已登入 \($0.email)" } ?? "登入後可使用雲端備份與單字對戰")
                            Divider().padding(.leading, 42)
                            settingsLink(ProSettingsView(), "sparkles", "捲字 Pro",
                                         ProStore.shared.plan.map { $0.name + (ProStore.shared.devUnlocked ? "・開發版" : "") } ?? "免費版")
                            Divider().padding(.leading, 42)
                            settingsLink(FriendsView(), "person.2.fill", "好友與群組", "好友積分榜、群組與共同清單")
                            #if DEBUG
                            // 只放在開發版的入口
                            Divider().padding(.leading, 42)
                            Button { openURL(URL(string: "wengo://open")!) { if !$0 { message = "這支手機沒有裝集問" } } } label: {
                                row("questionmark.bubble.fill", "集問", "卡住的題目匿名問同學")
                                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }
                            .buttonStyle(.press)
                            #endif
                            if Cloud.shared.signedIn {
                                Divider().padding(.leading, 42)
                                settingsLink(BattleSettingsView(), "hand.raised.fill", "排行榜與封鎖", "不顯示在排行榜、已封鎖的玩家")
                            }
                        }
                    }
                    SectionBox(header: "學習", verticalPadding: 6) {
                        VStack(spacing: 0) {
                            settingsLink(DailyPlanSettings(), "smallcircle.filled.circle", "每日計畫", planSummary)
                            Divider().padding(.leading, 42)
                            settingsLink(ReminderSettings(), "bell.fill", "通知", reminderSummary)
                        }
                    }
                    SectionBox(header: "單字", verticalPadding: 6) {
                        VStack(spacing: 0) {
                            settingsLink(SoundSettings(), "speaker.wave.2.fill", "發音與震動",
                                         "自動唸\(settings.autoSpeak ? "開" : "關")・震動\(settings.haptics ? "開" : "關")")
                            Divider().padding(.leading, 42)
                            settingsLink(DisplaySettings(), "text.book.closed.fill", "顯示內容", displaySummary)
                            Divider().padding(.leading, 42)
                            settingsLink(AITranslationSettings(), "sparkles", "AI 功能", WordTranslator.shared.providerName)
                        }
                    }
                    SectionBox(header: "外觀", footer: appearanceFooter, verticalPadding: 6) {
                        VStack(spacing: 0) {
                            AppMenuPicker(title: "外觀", selection: $settings.appearance,
                                          options: [("跟隨系統", 0), ("淺色", 1), ("深色", 2)])
                                .sectionRow()
                            Divider()
                            AppMenuPicker(title: "字體", selection: $settings.fontStyle,
                                          options: AppFont.options.enumerated().map { ($0.element.name, $0.offset) })
                                .sectionRow()
                            Divider()
                            ThemeGrid(selection: $settings.themeID).padding(.vertical, 10)
                        }
                    }
                    SectionBox(header: "備份", footer: "匯出檔不含 API key。") {
                        VStack(spacing: 0) {
                            settingsButton("匯出備份") {
                                do { presentShareSheet(try Backup.write(Backup.full(ctx))) }
                                catch { message = "匯出失敗：\(error.localizedDescription)" }
                            }
                            Divider()
                            settingsButton("從備份還原") { pickBackup = true }
                        }
                    }
                    SectionBox(header: "說明") {
                        VStack(spacing: 0) {
                            settingsButton("重看新手導覽") { dismiss(); Tour.shared.start(after: 0.7) }
                            Divider()
                            settingsButton("重看練習教學") {
                                settings.studyRulesSeen = false; settings.exploreTipsDone = false
                                message = "下次開始練習時將再次顯示教學。"
                            }
                            Divider()
                            settingsButton("重做初始設定") { confirmReplay = true }
                            Divider()
                            LabeledContent("字典", value: "\(Dictionary_.all.count) 個內建單字").sectionRow()
                            Divider()
                            LabeledContent("版本", value: "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")").sectionRow()
                            Divider()
                            NavigationLink { AboutView() } label: {
                                HStack {
                                    Text("關於與授權").foregroundStyle(.primary)
                                    Spacer()
                                    LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                                }
                                .sectionRow()
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.press)
                        }
                    }
                    SectionBox(header: "重設與清除") {
                        VStack(spacing: 0) {
                            settingsButton("重設所有學習進度", destructive: true) { confirmReset = true }
                            Divider()
                            settingsButton("清除所有單字與紀錄", destructive: true) { confirmWipe = true }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .hingeCentered()
            }
            .themedBackground(title: "設定")
            .navigationDestination(isPresented: $showAI) { AITranslationSettings() }
            .task {   // 等設定頁滑上來再進去，使用者才看得出這一頁在設定裡
                // 從 AI 頁返回時設定頁重新出現，這裡會再跑一次：只自動進去一次，否則永遠退不出來
                guard openAI, !openedAI else { return }
                openedAI = true
                try? await Task.sleep(for: .milliseconds(500))
                if !Task.isCancelled { showAI = true }
            }
            .navigationTitle("設定")
            .ownBarItems([OwnBarButton(title: "完成", icon: "checkmark") { dismiss() }], back: false)
            .toolbar { if !ownBar { ToolbarItem(placement: .confirmationAction) { Button(role: .confirm) { dismiss() } } } }
            .fileImporter(isPresented: $pickBackup, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url):
                    do { pendingBackup = try Backup.read(url) } catch { message = error.localizedDescription }
                case .failure(let e): message = e.localizedDescription
                }
            }
            .backupImport($pendingBackup, ctx: ctx) { message = "還原完成：\($0)" }
            #if DEBUG
            .task {   // simulator testing: SIMCTL_CHILD_JUANGO_EXPORT=1 opens the share sheet for a backup
                if ProcessInfo.processInfo.environment["JUANGO_EXPORT"] != nil, let url = try? Backup.write(Backup.full(ctx)) {
                    try? await Task.sleep(for: .seconds(1)); presentShareSheet(url)
                }
            }
            #endif
            .appAlert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("好") { message = nil }
            }
            .appAlert("重做初始設定？", isPresented: $confirmReplay) {
                Button("開始") { settings.welcomed = true; settings.onboarded = false; dismiss() }
                Button("取消", role: .cancel) {}
            } message: { Text("將重新進行程度測驗、每日新字與外觀設定。單字與學習紀錄將保留。") }
            .appAlert("重設所有學習進度？", isPresented: $confirmReset) {
                Button("重設", role: .destructive) { resetProgress() }
                Button("取消", role: .cancel) {}
            } message: { Text("單字將保留，進度與紀錄歸零。其他裝置同步後亦同，且無法復原。") }
            .appAlert("清除所有單字與紀錄？", isPresented: $confirmWipe) {
                Button("全部清除", role: .destructive) { wipe() }
                Button("取消", role: .cancel) {}
            } message: { Text("單字、清單與紀錄將全部刪除，包含雲端及其他裝置，且無法復原。") }
        }
        .preferredColorScheme(schemeChanged ? settings.sheetScheme : settings.colorScheme)
        .onChange(of: settings.appearance) { schemeChanged = true }
        // 打開設定、或從系統設定回來時，看一下通知有沒有被關掉
        .task { await NotificationAccess.shared.refresh() }
        .onChange(of: phase) { _, p in
            guard p == .active else { return }
            Task {
                let was = NotificationAccess.shared.denied
                await NotificationAccess.shared.refresh()
                if was, !NotificationAccess.shared.denied { Reminders.sync(settings) }
            }
        }
    }

    private var planSummary: String {
        if let p = ExamPlan(settings: settings, words: words, newToday: Stats(logs: logs, words: []).newToday) {
            return "\(p.name)倒數・今天 \(p.perDay) 個新字"
        }
        return "每天 \(settings.dailyGoal) 個・\(levelLabel(settings.level))"
    }

    private var reminderSummary: String {
        guard settings.reminderOn else { return "每日提醒已關閉" }
        return NotificationAccess.shared.denied ? "通知未開啟" : "每天 \(settings.reminderText)"
    }

    private var displaySummary: String {
        let on = [(settings.showTranslation, "例句翻譯"), (settings.listShowMeaning, "中文意思"), (settings.exploreShowIPA, "音標")]
            .filter(\.0).map(\.1)
        return on.isEmpty ? "全部隱藏" : "顯示" + on.joined(separator: "、")
    }

    private var appearanceFooter: String? {
        if let d = AppFont.shared.downloading { return "正在下載\(d)…" }
        if let f = AppFont.shared.failed { return "\(f)下載失敗，請連接網路後重新選擇。" }
        return nil
    }

    private func settingsLink<Dest: View>(_ dest: Dest, _ icon: String, _ title: String, _ sub: String) -> some View {
        NavigationLink { dest } label: {
            HStack(spacing: 12) {
                row(icon, title, sub)
                Spacer(minLength: 0)
                LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }

    private func settingsButton(_ title: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(destructive ? .red : Color.themeAccent)
                Spacer()
            }
            .sectionRow()
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }

    private func row(_ icon: String, _ title: String, _ sub: String) -> some View {
        HStack(alignment: .center, spacing: 12) {
            LIcon(icon).font(.app(.subheadline, .semibold)).foregroundStyle(Color.onAccent)
                .frame(width: 30, height: 30).background(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous).fill(Color.themeAccent))
            VStack(alignment: .leading, spacing: 2) { Text(title).font(.app(.headline)).foregroundStyle(.primary); Text(sub).font(.app(.footnote, .semibold)).foregroundStyle(.textSecondary) }
        }
        .padding(.vertical, 10)
    }

    private func resetProgress() { Library.resetProgress(in: ctx) }

    private func wipe() { Library.wipe(in: ctx) }
}

/// 設定 › 每日計畫: the exam countdown, new words a day and the word level.
struct DailyPlanSettings: View {
    @Environment(AppSettings.self) private var settings
    @Query private var words: [Word]
    @Query(sort: \ReviewLog.date) private var logs: [ReviewLog]

    var body: some View {
        @Bindable var settings = settings
        // with the countdown on, it decides the number of new words, so that is the number to show
        let plan = ExamPlan(settings: settings, words: words, newToday: Stats(logs: logs, words: []).newToday)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionBox(header: "考前倒數", footer: "自動計算每天的新字量，不足時將從大考詞彙補入「我的單字」。") {
                    VStack(spacing: 0) {
                        Toggle("考前倒數", isOn: $settings.examOn).sectionRow()
                        if settings.examOn {
                            Divider()
                            AppMenuPicker(title: "考試", selection: $settings.examName,
                                          options: ExamPlan.names.map { ($0, $0) }).sectionRow()
                            Divider()
                            AppDateRow(title: "考試日期", date: $settings.examDate, earliest: Calendar.current.startOfDay(for: .now)).sectionRow()
                            Divider()
                            AppMenuPicker(title: "要學完", selection: $settings.examTop,
                                          options: (2...6).map { ("大考第 1–\($0) 級", $0) }).sectionRow()
                        }
                    }
                }
                SectionBox(header: "每日新字", footer: plan.map(note) ?? (settings.examOn ? "考試日期已過。" : nil)) {
                    Group {
                        if let plan {
                            Text("\(plan.perDay) 個 / 天")
                        } else {
                            HStack(spacing: 8) {
                                Text("\(settings.dailyGoal) 個 / 天").monospacedDigit()
                                Spacer()
                                goalButton("minus", "減少", -1)
                                goalButton("plus", "增加", 1)
                            }
                        }
                    }
                    .sectionRow()
                }
                SectionBox(header: "單字程度", footer: "每年 8 月初自動提高一級，最高第 6 級。") {
                    VStack(spacing: 0) {
                        ForEach(Array(examLevels.enumerated()), id: \.element) { i, lv in
                            if i > 0 { Divider() }
                            Button { settings.level = lv } label: {
                                HStack {
                                    Text("\(levelLabel(lv))・\(LevelTest.blurb(lv))").foregroundStyle(.primary)
                                    Spacer()
                                    if settings.level == lv {
                                        LIcon("checkmark").foregroundStyle(Color.themeAccent).font(.app(.body, .semibold))
                                    }
                                }
                                .sectionRow()
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.press)
                        }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .themedBackground(title: "每日計畫")
        .navigationTitle("每日計畫")
    }

    /// 按住可以連續加減
    private func goalButton(_ icon: String, _ label: String, _ by: Int) -> some View {
        SearchCircleButton(icon: icon, label: label, size: 36) {
            settings.dailyGoal = min(100, max(1, settings.dailyGoal + by))
        }
        .buttonRepeatBehavior(.enabled)
        .disabled(by < 0 ? settings.dailyGoal <= 1 : settings.dailyGoal >= 100)
    }

    private func note(_ plan: ExamPlan) -> String {
        let why = plan.reviewOnly ? "考前兩週僅複習，不新增單字。"
            : plan.perDay == 0 ? "目標單字均已學習，不再新增。"
            : plan.capped ? "時間較緊迫，暫以每日上限 100 個安排。" : ""
        return why + "由考前倒數自動決定。"
    }
}

/// 設定 › 通知：每日提醒、公告通知
struct ReminderSettings: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var settings = settings
        let blocked = settings.reminderOn && NotificationAccess.shared.denied
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionBox(footer: blocked ? "通知未開啟，將無法收到提醒。" : nil) {
                    VStack(spacing: 0) {
                        Toggle("每日提醒", isOn: $settings.reminderOn).sectionRow()
                        if settings.reminderOn {
                            Divider()
                            AppDateRow(title: "提醒時間", date: $settings.reminderDate, time: true).sectionRow()
                        }
                        if blocked { systemSettings }
                    }
                }
                AnnouncementSection { if !blocked { systemSettings } }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .themedBackground(title: "通知")
        .navigationTitle("通知")
        .task { await Push.shared.refresh() }
    }

    @ViewBuilder private var systemSettings: some View {
        Divider()
        Button {
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
        } label: {
            HStack { Text("開啟系統設定").foregroundStyle(Color.themeAccent); Spacer() }
                .sectionRow().contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }
}

/// 公告通知的開關（設定 › 通知、初始設定共用說明文字）
private struct AnnouncementSection<Fix: View>: View {
    @ViewBuilder let fix: () -> Fix
    private var push: Push { .shared }
    var body: some View {
        let blocked = push.on && push.denied
        SectionBox(footer: blocked ? "通知未開啟，將無法收到公告。" : "新功能、活動與服務異動時通知您。") {
            VStack(spacing: 0) {
                Toggle("公告通知", isOn: Binding(get: { push.on }, set: { push.set($0) })).sectionRow()
                if blocked { fix() }
            }
        }
    }
}


/// 設定 › 發音與震動
struct SoundSettings: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionBox(header: "自動發音") {
                    VStack(spacing: 0) {
                        Toggle("練習與探索時自動朗讀", isOn: $settings.autoSpeak).sectionRow()
                        Divider()
                        Toggle("開啟單字詳情時自動朗讀", isOn: Binding { settings.detailSpeaks } set: { settings.detailAutoSpeak = $0 })
                            .disabled(!settings.autoSpeak).sectionRow()
                    }
                }
                SectionBox(header: "發音速度") {
                    VStack(spacing: 0) {
                        Slider(value: $settings.speechRate, in: 0.3...0.6) { Text("速度") } minimumValueLabel: { LIcon("tortoise").foregroundStyle(.textSecondary) } maximumValueLabel: { LIcon("hare").foregroundStyle(.textSecondary) }
                            .sectionRow()
                        Divider()
                        Button { Speech.say("resilient") } label: {
                            HStack { Text("試聽").foregroundStyle(Color.themeAccent); Spacer() }
                                .sectionRow().contentShape(Rectangle())
                        }
                        .buttonStyle(.press)
                    }
                }
                SectionBox {
                    Toggle("震動回饋", isOn: $settings.haptics).sectionRow()
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .themedBackground(title: "發音與震動")
        .navigationTitle("發音與震動")
    }
}

/// 設定 › 顯示內容
struct DisplaySettings: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionBox {
                    VStack(spacing: 0) {
                        Toggle("顯示例句翻譯", isOn: $settings.showTranslation).sectionRow()
                        Divider()
                        Toggle("清單顯示中文意思", isOn: $settings.listShowMeaning).sectionRow()
                        Divider()
                        Toggle("單字卡顯示音標", isOn: $settings.exploreShowIPA).sectionRow()
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .themedBackground(title: "顯示內容")
        .navigationTitle("顯示內容")
    }
}

/// 設定 › AI 功能: AI 翻譯（字典沒有的字用語言模型翻，預設開）和 Chunker (Beta)（開了才下載模型）
struct AITranslationSettings: View {
    @Environment(AppSettings.self) private var settings
    @State private var key = APIKey.value
    @State private var saved = !APIKey.value.isEmpty
    @State private var testing = false
    @State private var testResult: String?
    private var translator: WordTranslator { .shared }
    private var chunker: ChunkerModel { .shared }
    @State private var quota: AIQuota?
    @State private var quotaRead = false

    @State private var askCloud = false

    /// 只顯示百分比和重置時間，不寫次數（使用者決定）。還沒讀到時先留一樣高的空位，讀到後畫面不會跳
    private func quotaRow(_ title: String, _ w: AIQuota.Window?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                Text(w?.resetText() ?? " ").font(.app(.footnote)).foregroundStyle(.textSecondary)
                Spacer(minLength: 8)
                Text(w.map { "已使用 \($0.percent)%" } ?? "—").font(.app(.subheadline)).foregroundStyle(.textSecondary).monospacedDigit()
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            ProgressView(value: Double(w?.percent ?? 0) / 100).tint(Color.themeAccent)
        }
        .padding(.vertical, 2)
        .sectionRow()
        .accessibilityElement(children: .combine)
    }

    /// 雲端 AI 的開關、用量和資料說明放在同一塊
    private var cloudSection: some View {
        let usable = Cloud.shared.signedIn
        let on = usable && settings.cloudAI
        return SectionBox(header: "雲端 AI", footer: usable ? nil : "登入後即可使用雲端 AI。") {
            VStack(spacing: 0) {
                // 打開前先說明資料會送去哪裡
                Toggle("Anthropic Claude", isOn: Binding(get: { on }, set: { if $0 { askCloud = true } else { settings.cloudAI = false } }))
                    .disabled(!usable)
                    .sectionRow()
                if on {
                    Divider()
                    if quotaRead, quota == nil {
                        Text("目前無法讀取用量，請稍後再試。").foregroundStyle(.textSecondary)
                            .sectionRow().frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        quotaRow("今日", quota?.day)
                        Divider()
                        quotaRow("本週", quota?.week)
                    }
                }
                Divider()
                NavigationLink { AIDataView() } label: {
                    HStack {
                        Text("資料使用說明").foregroundStyle(.primary)
                        Spacer()
                        LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                    }
                    .sectionRow().contentShape(Rectangle())
                }
                .buttonStyle(.press)
            }
        }
        .appAlert("使用雲端 AI？", isPresented: $askCloud) {
            Button("同意") { settings.cloudAI = true }
            Button("不同意", role: .cancel) {}
        } message: { Text(CloudAI.disclosure) }
    }

    var body: some View {
        @Bindable var settings = settings
        // 有兩種以上的 AI 能用才需要選先用哪個
        let choices = translator.available
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionBox(header: "翻譯", footer: choices.count > 1 ? "無法使用所選的 AI 時，自動改用其他。"
                           : settings.aiTranslate ? "字典未收錄的單字以 AI 翻譯。" : "Apple 翻譯較快，但只有一個意思。") {
                    VStack(spacing: 0) {
                        Toggle("AI 翻譯", isOn: $settings.aiTranslate).sectionRow()
                        if choices.count > 1 {
                            Divider()
                            AppMenuPicker(title: "優先使用",
                                          selection: Binding(get: { translator.sources.first ?? .none }, set: { settings.aiFirst = $0.rawValue }),
                                          options: choices.map { (translator.name($0), $0) }).sectionRow()
                        } else if settings.aiTranslate {
                            Divider()
                            LabeledContent("目前使用", value: translator.providerName).sectionRow()
                        }
                    }
                }
                if ProStore.shared.has(.cloudAI) { cloudSection }
                SectionBox(header: "片語辨識", footer: chunker.on && chunker.ready ? "辨識文章與課文中的片語。"
                           : "辨識文章與課文中的片語。開啟時下載模型（約 \(ChunkerModel.size.formatted(.byteCount(style: .file)))）。") {
                    VStack(spacing: 0) {
                        Toggle("HWC \(chunker.name)", isOn: Binding(get: { chunker.on }, set: { chunker.set($0) })).sectionRow()
                        if ChunkerStatusRow.visible {
                            Divider()
                            ChunkerStatusRow()
                        }
                    }
                }
                .onAppear { chunker.ensure() }
                .task { await chunker.checkUpdate() }
                if settings.aiTranslate {
                    SectionBox(header: "進階", footer: "選填。Key 僅儲存於此裝置。") {
                        DisclosureGroup("自訂 API") {
                            VStack(spacing: 0) {
                                TextField("API 網址（https://…/v1）", text: $settings.apiBaseURL)
                                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                                    .sectionRow()
                                Divider()
                                TextField("模型", text: $settings.apiModel)
                                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                                    .sectionRow()
                                Divider()
                                SecureField("API key", text: $key)
                                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                                    .sectionRow()
                                Divider()
                                Button {
                                    APIKey.value = key; saved = !APIKey.value.isEmpty; testResult = nil
                                } label: {
                                    HStack { Text(saved ? "更新 key" : "儲存 key").foregroundStyle(Color.themeAccent); Spacer() }
                                        .sectionRow().contentShape(Rectangle())
                                }
                                .buttonStyle(.press)
                                .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty)
                                if saved {
                                    Divider()
                                    Button { Task { await test() } } label: {
                                        HStack { Text(testing ? "測試中…" : "測試翻譯 serendipity").foregroundStyle(Color.themeAccent); Spacer() }
                                            .sectionRow().contentShape(Rectangle())
                                    }
                                    .buttonStyle(.press).disabled(testing)
                                    if let testResult {
                                        Divider()
                                        Text(testResult).font(.app(.footnote)).foregroundStyle(.textSecondary).sectionRow()
                                    }
                                    Divider()
                                    Button { APIKey.value = ""; key = ""; saved = false; testResult = nil } label: {
                                        HStack { Text("移除 key").foregroundStyle(.red); Spacer() }
                                            .sectionRow().contentShape(Rectangle())
                                    }
                                    .buttonStyle(.press)
                                }
                            }
                        }
                        .disclosureGroupStyle(RowDisclosureStyle())
                        .sectionRow()
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .task(id: CloudAI.eligible) { if CloudAI.eligible { quota = await AIQuota.load(); quotaRead = true } }
        .themedBackground(title: "AI 功能")
        .navigationTitle("AI 功能")
    }

    private func test() async {
        testing = true; defer { testing = false }
        do {
            let r = try await ChatAPI.translate(["serendipity"], baseURL: settings.apiBaseURL, model: settings.apiModel, key: APIKey.value)
            if let i = r["serendipity"] { testResult = "成功：\(i.pos) \(i.meanings.joined(separator: "、"))" }
            else { testResult = "格式解析失敗" }
        } catch { testResult = "失敗：\(error.localizedDescription)" }
    }
}

/// AI 功能 › 資料使用說明：雲端 AI 會送出什麼、送到哪裡
private struct AIDataView: View {
    var body: some View {
        ScrollView {
            SectionBox(verticalPadding: 16) {
                Text(CloudAI.disclosure).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .themedBackground(title: "資料使用說明")
        .navigationTitle("資料使用說明")
    }
}

/// 設定 › 帳號: sign in with an emailed link; the backup syncs to the cloud, and share codes are listed here.
struct AccountView: View {
    @Environment(\.modelContext) private var ctx
    @State private var email = ""
    @State private var sending = false
    @State private var sentTo: String?
    @State private var code = ""
    @State private var verifying = false
    @State private var message: String?
    @State private var lists: [Cloud.SharedList] = []
    @State private var confirmDelete = false
    @State private var deleting = false
    @State private var confirmSignOut = false
    @State private var signingOut = false
    @State private var openList: Cloud.SharedList?
    @State private var passkeys: [Cloud.PasskeyItem] = []
    @State private var openPasskey: Cloud.PasskeyItem?
    @State private var passkeyBusy = false
    @Environment(\.authorizationController) private var authorization
    private var cloud: Cloud { .shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let s = cloud.session {
                    SectionBox(footer: "使用相同 Email 的裝置會自動同步。點選使用者 ID 可拷貝。") {
                        VStack(spacing: 0) {
                            LabeledContent("Email", value: s.email).sectionRow()
                            Divider()
                            LabeledContent("上次同步", value: cloud.lastSync?.formatted(date: .abbreviated, time: .shortened) ?? "尚未同步").sectionRow()
                            Divider()
                            Button {
                                Task { do { _ = try await cloud.sync(ctx); message = "已完成同步" } catch { message = error.localizedDescription } }
                            } label: {
                                HStack { Text(cloud.syncing ? "同步中…" : "立即同步").foregroundStyle(Color.themeAccent); Spacer() }
                                    .sectionRow().contentShape(Rectangle())
                            }
                            .buttonStyle(.press).disabled(cloud.syncing)
                            Divider()
                            Button {
                                if let id = cloud.account?.id { UIPasteboard.general.string = id; message = "已拷貝使用者 ID" }
                            } label: {
                                LabeledContent("使用者 ID") {
                                    Text(cloud.account?.id ?? "讀取中…").font(.app(.body).monospaced())
                                }
                                .foregroundStyle(.primary)
                                .sectionRow()
                            }
                            .buttonStyle(.press)
                        }
                    }
                    if cloud.passkeysEnabled {
                        SectionBox(header: "通行密鑰", footer: "下次可用 Face ID 或 Touch ID 登入，不用收驗證碼。") {
                            VStack(spacing: 0) {
                                ForEach(Array(passkeys.enumerated()), id: \.element.id) { i, k in
                                    if i > 0 { Divider() }
                                    Button { openPasskey = k } label: {
                                        LabeledContent(k.name) { Text(PasskeyPrompt.day(k.created_at)) }
                                            .foregroundStyle(.primary).sectionRow().contentShape(Rectangle())
                                    }
                                    .buttonStyle(.press)
                                }
                                // 這個系統已經有一個就不用再加；刪掉後會再出現
                                if !passkeys.contains(where: \.onThisSystem) {
                                    if !passkeys.isEmpty { Divider() }
                                    Button { Task { await addPasskey() } } label: {
                                        HStack { Text(passkeyBusy ? "處理中…" : "新增通行密鑰").foregroundStyle(Color.themeAccent); Spacer() }
                                            .sectionRow().contentShape(Rectangle())
                                    }
                                    .buttonStyle(.press).disabled(passkeyBusy)
                                }
                            }
                        }
                    }
                    SectionBox(header: "我分享的清單", footer: "代碼到期後失效，期限於分享時選擇（1 小時至 1 週）。點選可拷貝或停止分享。", horizontalPadding: 0) {
                        let active = lists.filter { $0.hoursLeft > 0 }
                        if active.isEmpty {
                            Text("目前沒有分享中的清單").foregroundStyle(.textSecondary).sectionRow().padding(.horizontal, 16)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(active.enumerated()), id: \.element.id) { i, l in
                                    if i > 0 { Divider().padding(.horizontal, 16) }
                                    SwipeToDeleteRow(edgeInset: 16, onTap: { openList = l }, onDelete: { stopSharing(l) }) {
                                        HStack {
                                            VStack(alignment: .leading) {
                                                Text(l.name).font(.app(.headline)).foregroundStyle(.primary)
                                                Text("\(l.word_count) 個字・剩 \(ShareHours.text(l.hoursLeft))").font(.app(.footnote)).foregroundStyle(.textSecondary)
                                            }
                                            Spacer()
                                            Text(Cloud.pretty(l.code)).font(.body.monospaced()).foregroundStyle(.primary)
                                        }
                                        .sectionRow()
                                    }
                                    .appContextMenu {
                                        AppMenuRow(title: "拷貝代碼", icon: "doc.on.doc") { UIPasteboard.general.string = Cloud.pretty(l.code) }
                                    }
                                }
                            }
                        }
                    }
                    SectionBox(footer: "登出將移除此裝置上的帳號資料，重新登入即可復原。刪除帳號將刪除雲端資料，此裝置的單字會保留。") {
                        VStack(spacing: 0) {
                            Button { confirmSignOut = true } label: {
                                HStack { Text(signingOut ? "登出中…" : "登出").foregroundStyle(.red); Spacer() }
                                    .sectionRow().contentShape(Rectangle())
                            }
                            .buttonStyle(.press).disabled(signingOut)
                            Divider()
                            Button { confirmDelete = true } label: {
                                HStack { Text(deleting ? "刪除中…" : "刪除帳號").foregroundStyle(.red); Spacer() }
                                    .sectionRow().contentShape(Rectangle())
                            }
                            .buttonStyle(.press).disabled(deleting)
                        }
                    }
                } else {
                    SectionBox(header: "登入", footer: "登入後可使用雲端同步與單字對戰。") {
                        VStack(spacing: 0) {
                            TextField("Email", text: $email)
                                .keyboardType(.emailAddress).textContentType(.emailAddress)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                .disabled(sentTo != nil)
                                .sectionRow()
                            if sentTo == nil {
                                Divider()
                                Button { Task { await sendCode() } } label: {
                                    HStack { Text(sending ? "寄送中…" : "寄驗證碼").foregroundStyle(Color.themeAccent); Spacer() }
                                        .sectionRow().contentShape(Rectangle())
                                }
                                .buttonStyle(.press)
                                .disabled(sending || !email.contains("@") || !email.contains("."))
                            }
                        }
                    }
                    if sentTo == nil, cloud.passkeysEnabled {
                        SectionBox(footer: "已在帳號裡新增過通行密鑰才能使用。") {
                            Button { Task { await passkeySignIn() } } label: {
                                HStack { Text(passkeyBusy ? "登入中…" : "用通行密鑰登入").foregroundStyle(Color.themeAccent); Spacer() }
                                    .sectionRow().contentShape(Rectangle())
                            }
                            .buttonStyle(.press).disabled(passkeyBusy)
                        }
                    }
                    if let sentTo {
                        SectionBox(header: "輸入驗證碼", footer: "已寄至 \(sentTo)。若未收到，請查看垃圾郵件，或確認信箱容量是否已滿。") {
                            VStack(spacing: 0) {
                                CodeBoxes(code: $code).onChange(of: code) { _, c in if c.count == 6 { Task { await verify() } } }
                                    .padding(.vertical, 8)
                                Divider()
                                Button { Task { await verify() } } label: {
                                    HStack { Text(verifying ? "登入中…" : "登入").foregroundStyle(Color.themeAccent); Spacer() }
                                        .sectionRow().contentShape(Rectangle())
                                }
                                .buttonStyle(.press).disabled(verifying || code.count != 6)
                                Divider()
                                Button { Task { await sendCode() } } label: {
                                    HStack { Text("重新寄送驗證碼").foregroundStyle(Color.themeAccent); Spacer() }
                                        .sectionRow().contentShape(Rectangle())
                                }
                                .buttonStyle(.press).disabled(sending)
                                Divider()
                                Button { self.sentTo = nil; code = "" } label: {
                                    HStack { Text("使用其他 Email").foregroundStyle(Color.themeAccent); Spacer() }
                                        .sectionRow().contentShape(Rectangle())
                                }
                                .buttonStyle(.press)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .systemSwipeContainer()
        .themedBackground(title: "帳號")
        .navigationTitle("帳號")
        .appAlert(openList?.name ?? "", isPresented: Binding(get: { openList != nil }, set: { if !$0 { openList = nil } }),
               presenting: openList) { l in
            Button("拷貝代碼") { UIPasteboard.general.string = Cloud.pretty(l.code) }
            Button("停止分享", role: .destructive) { stopSharing(l) }
            Button("好", role: .cancel) {}
        } message: { l in
            Text("代碼 \(Cloud.pretty(l.code))・\(l.word_count) 個字・剩 \(ShareHours.text(l.hoursLeft))")
        }
        .appAlert("刪除通行密鑰？", isPresented: Binding(get: { openPasskey != nil }, set: { if !$0 { openPasskey = nil } }),
               presenting: openPasskey) { k in
            Button("刪除", role: .destructive) { deletePasskey(k) }
            Button("取消", role: .cancel) {}
        } message: { k in
            Text("刪除後無法再用「\(k.name)」登入。裝置「密碼」App 裡的紀錄要另外刪除。")
        }
        .task { await cloud.loadPasskeysEnabled(); await loadPasskeys() }
        .task { await loadLists(); if cloud.signedIn, cloud.account == nil { await cloud.loadAccount() } }
        .appAlert("登出？", isPresented: $confirmSignOut) {
            Button("登出", role: .destructive) {
                Task {
                    signingOut = true; defer { signingOut = false }
                    do { try await cloud.signOut(ctx); lists = [] }
                    catch { message = error.localizedDescription }
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("系統會先將資料上傳至雲端，再自此裝置移除此帳號的單字、紀錄與設定。重新登入同一帳號即可復原。")
        }
        .onChange(of: cloud.signedIn) { _, _ in
            passkeys = []
            Task { await loadLists(); await loadPasskeys() }
        }
        .appAlert("刪除帳號？", isPresented: $confirmDelete) {
            Button("刪除帳號", role: .destructive) {
                Task {
                    deleting = true; defer { deleting = false }
                    do { try await cloud.deleteAccount(); lists = []; message = "帳號已刪除" }
                    catch { message = error.localizedDescription }
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("將永久刪除此帳號與雲端上的所有資料，且無法復原。此裝置上的單字與進度會保留。若有訂閱，需另行至 App Store 取消。")
        }
        .appAlert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("好") { message = nil }
        }
        .proMergePrompt()
    }

    private func loadLists() async {
        guard cloud.signedIn else { return }
        lists = (try? await cloud.myLists()) ?? []
    }

    private func loadPasskeys() async {
        guard cloud.signedIn, cloud.passkeysEnabled else { return }
        passkeys = (try? await cloud.passkeys()) ?? []
    }

    private func addPasskey() async {
        passkeyBusy = true; defer { passkeyBusy = false }
        do {
            try await cloud.addPasskey { try await PasskeyPrompt.create($0, using: authorization) }
            await loadPasskeys()
            message = "已新增通行密鑰"
        } catch { message = PasskeyPrompt.message(error) }
    }

    private func passkeySignIn() async {
        passkeyBusy = true; defer { passkeyBusy = false }
        do {
            try await cloud.signInWithPasskey { try await PasskeyPrompt.signIn($0, using: authorization) }
            let r = (try? await cloud.sync(ctx)) ?? ""
            message = "已登入 \(cloud.session?.email ?? "")\(r.isEmpty ? "" : "，\(r)")"
        } catch { message = PasskeyPrompt.message(error) }
    }

    private func deletePasskey(_ k: Cloud.PasskeyItem) {
        Task {
            do { try await cloud.deletePasskey(k.id) } catch { message = error.localizedDescription }
            await loadPasskeys()
        }
    }

    private func stopSharing(_ l: Cloud.SharedList) {
        Task {
            do { try await cloud.deleteList(l.code) } catch { message = error.localizedDescription }
            await loadLists()
        }
    }

    private func sendCode() async {
        sending = true; defer { sending = false }
        do { try await cloud.sendCode(to: email); sentTo = email.trimmingCharacters(in: .whitespaces); code = "" }
        catch { message = error.localizedDescription }
    }

    private func verify() async {
        guard let sentTo, code.count == 6, !verifying else { return }
        verifying = true; defer { verifying = false }
        do {
            try await cloud.verify(email: sentTo, code: code)
            self.sentTo = nil; code = ""
            let synced = (try? await cloud.sync(ctx)) != nil
            message = "已登入 \(cloud.session?.email ?? "")\(synced ? "，已完成同步" : "")"
        } catch { code = ""; message = error.localizedDescription }
    }
}

/// Six boxes for the emailed sign-in code; one hidden field takes the typing (and the code iOS suggests from Mail).
struct CodeBoxes: View {
    @Binding var code: String
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            TextField("", text: $code)
                .keyboardType(.numberPad).textContentType(.oneTimeCode)
                .focused($focused).opacity(0.02).accessibilityLabel("6 位數驗證碼")
                .onChange(of: code) { _, c in
                    let d = String(c.filter(\.isNumber).prefix(6))
                    if d != c { code = d }
                }
            HStack(spacing: 8) {
                ForEach(0..<6, id: \.self) { i in
                    let ch = i < code.count ? String(code[code.index(code.startIndex, offsetBy: i)]) : ""
                    Text(ch).font(.app(size: 24, .bold)).monospacedDigit()
                        .frame(maxWidth: .infinity).frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: Radius.md, style: .continuous).fill(Color.secondary.opacity(0.12)))
                        .overlay(RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                            .strokeBorder(focused && i == min(code.count, 5) ? Color.themeAccent : .clear, lineWidth: 2))
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .onAppear { focused = true }
        .padding(.vertical, 4)
    }
}

/// 可展開的一列：標題用主題色，箭頭和其他列一樣是次要色（系統的箭頭會是全白）
private struct RowDisclosureStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 0) {
            Button { withAnimation(.snappy) { configuration.isExpanded.toggle() } } label: {
                HStack {
                    configuration.label.foregroundStyle(Color.themeAccent)
                    Spacer()
                    LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                        .rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityValue(configuration.isExpanded ? "已展開" : "已收合")
            if configuration.isExpanded { configuration.content }
        }
    }
}
