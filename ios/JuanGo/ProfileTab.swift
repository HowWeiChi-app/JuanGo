import SwiftUI
import AuthenticationServices
import SwiftData

struct ProfileTab: View {
    @Query private var words: [Word]
    @Query(sort: \ReviewLog.date) private var logs: [ReviewLog]
    @State private var selectedDay: Date?
    @State private var showSettings = false
    @State private var dayLogs: DayLogs?
    struct DayLogs: Identifiable { let id = UUID(); let logs: [ReviewLog] }

    /// iPhone Duo（內外螢幕短邊 466／669）：一般 iPhone 最寬 440
    private var isDuo: Bool {
        guard let b = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen.bounds else { return false }
        return min(b.width, b.height) > 450
    }

    private var stats: Stats { Stats(logs: logs, words: words) }

    var body: some View {
        NavigationStack {
            List { Group {
                Section { streakCard }
                Section("統計") {
                    statRow("今天練習", stats.studiedToday, "checklist")
                    statRow("學過的字", stats.learnedTotal, "book.pages")
                    statRow("精通", stats.masteredTotal, "crown")
                    statRow("待複習", stats.dueCount, "arrow.triangle.2.circlepath")
                }
                Section { calendarCard }
                Section { badgesCard }
                Section { MasteryCard(distribution: stats.distribution, boxed: false) }
            }.listRowBackground(Color.cardFill) }
            .listStyle(.insetGrouped)
            .navigationTitle("我的")
            .themedBackground(title: "我的")
            .toolbar { ToolbarItem(placement: isDuo ? .topBarLeading : .automatic) { Button("設定", pulso: "slider.horizontal.3") { showSettings = true } } }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(item: $dayLogs) { HistoryView(logs: $0.logs) }
            #if DEBUG
            .task { if ProcessInfo.processInfo.environment["JUANGO_SETTINGS"] != nil { showSettings = true } }   // simulator testing
            #endif
        }
    }

    /// Streak up front, drawn in the flame colour.
    private var streakCard: some View {
        HStack(spacing: 16) {
            LIcon("flame.fill").font(.app(size: 40))
                .foregroundStyle(Color.themeAccent)
                .frame(width: 64, height: 64)
                .background(RoundedRectangle(cornerRadius: Radius.section, style: .continuous).fill(Color.themeAccent.opacity(0.12)))
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(stats.streak)").font(.app(size: 40, .bold))
                    Text("天連續學習").font(.app(.headline))
                }
                Text(stats.studiedToday > 0 ? "今日練習已完成，明天見。" : "今日尚未練習，請維持連續紀錄。")
                    .font(.app(.subheadline)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }

    private func statRow(_ title: String, _ n: Int, _ icon: String) -> some View {
        LabeledContent {
            Text("\(n)").font(.app(.body, .semibold)).monospacedDigit().contentTransition(.numericText())
        } label: {
            Label { Text(title) } icon: { LIcon(icon).foregroundStyle(.tint) }
        }
    }

    /// The last five weeks as a calendar grid; darker squares mean more words that day.
    private var calendarCard: some View {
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
                Text("近 5 週・\(counts.filter { $0 > 0 }.count) 天有練習").font(.app(.caption, .semibold)).foregroundStyle(.secondary)
            }
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) {
                        Text($0).font(.app(.caption2, .bold)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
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
                            .buttonStyle(.plain)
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
                    if stats.count(on: chosen) > 0 { LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.tertiary) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(stats.count(on: chosen) == 0)
            .font(.app(.subheadline))
        }
        .padding(.vertical, 6)
    }

    private var badgesCard: some View {
        let earned = BadgeKind.all.map { $0.earned(for: BadgeKind.value($0.id, stats: stats)) }.reduce(0, +)
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("成就").font(.app(.headline, .bold))
                Spacer()
                Text("已解鎖 \(earned) 枚").font(.app(.caption, .semibold)).foregroundStyle(.secondary)
            }
            HStack(alignment: .top) {
                ForEach(BadgeKind.all) { k in
                    BadgeMedal(kind: k, value: BadgeKind.value(k.id, stats: stats), size: 56).frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Settings

struct SettingsView: View {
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

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            Form { Group {
                Section("帳號") {
                    NavigationLink { AccountView() } label: {
                        row("person.crop.circle.fill", "帳號",
                            Cloud.shared.session.map { "已登入 \($0.email)" } ?? "登入後可雲端備份和單字對戰")
                    }
                    NavigationLink { ProSettingsView() } label: {
                        row("sparkles", "捲字 Pro", ProStore.shared.plan.map { $0.name + (ProStore.shared.devUnlocked ? "・開發版" : "") } ?? "免費版")
                    }
                    if Cloud.shared.signedIn {
                        NavigationLink { BattleSettingsView() } label: {
                            row("hand.raised.fill", "排行榜與封鎖", "不顯示在排行榜、已封鎖的玩家")
                        }
                    }
                }
                Section("學習") {
                    NavigationLink { DailyPlanSettings() } label: {
                        row("smallcircle.filled.circle", "每日計畫", planSummary)
                    }
                    NavigationLink { ReminderSettings() } label: {
                        row("bell.fill", "每日提醒", reminderSummary)
                    }
                }
                Section("單字") {
                    NavigationLink { SoundSettings() } label: {
                        row("speaker.wave.2.fill", "發音與震動", "自動唸\(settings.autoSpeak ? "開" : "關")・震動\(settings.haptics ? "開" : "關")")
                    }
                    NavigationLink { DisplaySettings() } label: {
                        row("text.book.closed.fill", "顯示內容", displaySummary)
                    }
                    NavigationLink { AITranslationSettings() } label: {
                        row("sparkles", "AI 翻譯", WordTranslator.shared.providerName)
                    }
                }
                Section {
                    AppMenuPicker(title: "外觀", selection: $settings.appearance,
                                  options: [("跟隨系統", 0), ("淺色", 1), ("深色", 2)])
                    AppMenuPicker(title: "字體", selection: $settings.fontStyle,
                                  options: AppFont.options.enumerated().map { ($0.element.name, $0.offset) })
                    ThemeGrid(selection: $settings.themeID).padding(.vertical, 6)
                } header: { Text("外觀") } footer: {
                    if let d = AppFont.shared.downloading {
                        Text("正在下載\(d)…")
                    } else if let f = AppFont.shared.failed {
                        Text("\(f)下載失敗，連上網路後再選一次。")
                    }
                }
                Section {
                    Button("匯出備份") {
                        do { presentShareSheet(try Backup.write(Backup.full(ctx))) }
                        catch { message = "匯出失敗：\(error.localizedDescription)" }
                    }
                    Button("從備份還原") { pickBackup = true }
                } header: { Text("備份") } footer: {
                    Text("匯出檔不含 API key。")
                }
                Section {
                    Button("重看新手導覽") { confirmReplay = true }
                    Button("重看學習教學") {
                        settings.studyRulesSeen = false; settings.exploreTipsDone = false
                        message = "下次開始練習、回到探索時會再顯示教學。"
                    }
                    LabeledContent("字典", value: "\(Dictionary_.all.count) 個內建單字")
                    LabeledContent("版本", value: "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")(\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))")
                    NavigationLink("關於與授權") { AboutView() }
                } header: { Text("說明") }
                Section {
                    Button("重設所有學習進度", role: .destructive) { confirmReset = true }
                    Button("清除所有單字與紀錄", role: .destructive) { confirmWipe = true }
                } header: { Text("重設與清除") }
            }.listRowBackground(Color.cardFill) }.themedBackground(title: "設定")
            .navigationTitle("設定")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(role: .confirm) { dismiss() } } }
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
            .appAlert("重看新手導覽？", isPresented: $confirmReplay) {
                Button("開始") { settings.welcomed = true; settings.onboarded = false; dismiss() }
                Button("取消", role: .cancel) {}
            } message: { Text("單字和學習紀錄會保留。") }
            .appAlert("重設所有學習進度？", isPresented: $confirmReset) {
                Button("重設", role: .destructive) { resetProgress() }
                Button("取消", role: .cancel) {}
            } message: { Text("單字將保留，進度與紀錄歸零。其他裝置同步後亦同，且無法復原。") }
            .appAlert("清除所有單字與紀錄？", isPresented: $confirmWipe) {
                Button("全部清除", role: .destructive) { wipe() }
                Button("取消", role: .cancel) {}
            } message: { Text("單字、清單和紀錄會全部刪除，包含雲端和其他裝置，無法復原。") }
        }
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
        if let p = ExamPlan(settings: settings, words: words, newToday: Stats(logs: logs, words: words).newToday) {
            return "\(p.name)倒數・今天 \(p.perDay) 個新字"
        }
        return "每天 \(settings.dailyGoal) 個・\(levelLabel(settings.level))"
    }

    private var reminderSummary: String {
        guard settings.reminderOn else { return "關閉" }
        return NotificationAccess.shared.denied ? "通知未開啟" : "每天 \(settings.reminderText)"
    }

    private var displaySummary: String {
        let on = [(settings.showTranslation, "例句翻譯"), (settings.listShowMeaning, "中文意思"), (settings.exploreShowIPA, "音標")]
            .filter(\.0).map(\.1)
        return on.isEmpty ? "全部隱藏" : "顯示" + on.joined(separator: "、")
    }

    private func row(_ icon: String, _ title: String, _ sub: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) { Text(title).font(.app(.headline)); Text(sub).font(.app(.footnote, .semibold)).foregroundStyle(.secondary) }
        } icon: {
            LIcon(icon).font(.app(.subheadline, .semibold)).foregroundStyle(Color.onAccent)
                .frame(width: 30, height: 30).background(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous).fill(Color.themeAccent))
        }
        .padding(.vertical, 4)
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
        let plan = ExamPlan(settings: settings, words: words, newToday: Stats(logs: logs, words: words).newToday)
        Form { Group {
            Section {
                Toggle("考前倒數", isOn: $settings.examOn)
                if settings.examOn {
                    AppMenuPicker(title: "考試", selection: $settings.examName,
                                  options: ExamPlan.names.map { ($0, $0) })
                    AppDateRow(title: "考試日期", date: $settings.examDate, earliest: Calendar.current.startOfDay(for: .now))
                    AppMenuPicker(title: "要學完", selection: $settings.examTop,
                                  options: [2, 4, 6].map { ("大考第 1–\($0) 級", $0) })
                }
            } header: {
                Text("考前倒數")
            } footer: {
                Text("自動計算每天的新字量，不夠時從大考詞彙補進「我的單字」。")
            }
            Section {
                if let plan {
                    Text("\(plan.perDay) 個 / 天")
                } else {
                    Stepper("\(settings.dailyGoal) 個 / 天", value: $settings.dailyGoal, in: 1...100)
                }
            } header: {
                Text("每日新字")
            } footer: {
                if let plan { Text(note(plan)) }
                else if settings.examOn { Text("考試日期已過。") }
            }
            Section("單字程度") {
                Picker("程度", selection: $settings.level) {
                    ForEach(examLevels, id: \.self) { Text("\(levelLabel($0))・\(LevelTest.blurb($0))").tag($0) }
                }.pickerStyle(.inline).labelsHidden()
            }
        }.listRowBackground(Color.cardFill) }.themedBackground(title: "每日計畫")
        .navigationTitle("每日計畫")
    }

    private func note(_ plan: ExamPlan) -> String {
        let why = plan.reviewOnly ? "考前兩週只複習，不加新字。"
            : plan.perDay == 0 ? "目標單字均已學習，不再新增。"
            : plan.capped ? "時間較緊迫，暫以每日上限 100 個安排。" : ""
        return why + "由考前倒數自動決定。"
    }
}

/// 設定 › 每日提醒
struct ReminderSettings: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var settings = settings
        let blocked = settings.reminderOn && NotificationAccess.shared.denied
        Form { Group {
            Section {
                Toggle("每日提醒", isOn: $settings.reminderOn)
                if settings.reminderOn {
                    AppDateRow(title: "提醒時間", date: $settings.reminderDate, time: true)
                }
                if blocked {
                    Button("開啟系統設定") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                }
            } footer: {
                if blocked { Text("通知未開啟，收不到提醒。") }
            }
        }.listRowBackground(Color.cardFill) }.themedBackground(title: "每日提醒")
        .navigationTitle("每日提醒")
    }
}

/// 設定 › 發音與震動
struct SoundSettings: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Form { Group {
            Section("自動發音") {
                Toggle("練習和探索時自動唸", isOn: $settings.autoSpeak)
                Toggle("打開單字詳情時自動唸", isOn: $settings.detailAutoSpeak)
            }
            Section("發音速度") {
                Slider(value: $settings.speechRate, in: 0.3...0.6) { Text("速度") } minimumValueLabel: { LIcon("tortoise") } maximumValueLabel: { LIcon("hare") }
                Button("試聽") { Speech.say("resilient") }
            }
            Section {
                Toggle("震動回饋", isOn: $settings.haptics)
            }
        }.listRowBackground(Color.cardFill) }.themedBackground(title: "發音與震動")
        .navigationTitle("發音與震動")
    }
}

/// 設定 › 顯示內容
struct DisplaySettings: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Form { Group {
            Toggle("顯示例句翻譯", isOn: $settings.showTranslation)
            Toggle("清單顯示中文意思", isOn: $settings.listShowMeaning)
            Toggle("單字卡顯示音標", isOn: $settings.exploreShowIPA)
        }.listRowBackground(Color.cardFill) }.themedBackground(title: "顯示內容")
        .navigationTitle("顯示內容")
    }
}

/// 設定 › AI 翻譯: translate words the dictionary doesn't know with a language model (on by default).
struct AITranslationSettings: View {
    @Environment(AppSettings.self) private var settings
    @State private var key = APIKey.value
    @State private var saved = !APIKey.value.isEmpty
    @State private var testing = false
    @State private var testResult: String?
    private var translator: WordTranslator { .shared }

    var body: some View {
        @Bindable var settings = settings
        Form { Group {
            Section {
                Toggle("AI 翻譯", isOn: $settings.aiTranslate)
                if settings.aiTranslate { LabeledContent("目前使用", value: translator.providerName) }
            } footer: {
                Text(settings.aiTranslate
                     ? "字典未收錄的單字以 AI 翻譯。"
                     : "Apple 翻譯較快，但只有一個意思。")
            }
            if ProStore.shared.isPro {
                // Apple Intelligence answers on the device, so there the cloud is never asked
                let usable = Cloud.shared.signedIn && !ExampleStore.onDevice
                Section {
                    Toggle("雲端 AI（Anthropic Claude）", isOn: usable ? $settings.cloudAI : .constant(false))
                        .disabled(!usable)
                } footer: {
                    Text(ExampleStore.onDevice ? "此裝置支援 Apple Intelligence，翻譯與例句均於裝置上完成，不會使用雲端 AI。"
                         : Cloud.shared.signedIn ? CloudAI.disclosure : "登入後即可使用雲端 AI。")
                }
            }
            if settings.aiTranslate {
                Section {
                    DisclosureGroup("進階：自訂 API") {
                        TextField("API 網址（https://…/v1）", text: $settings.apiBaseURL)
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        TextField("模型", text: $settings.apiModel)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        SecureField("API key", text: $key)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button(saved ? "更新 key" : "儲存 key") {
                            APIKey.value = key; saved = !APIKey.value.isEmpty; testResult = nil
                        }.disabled(key.trimmingCharacters(in: .whitespaces).isEmpty)
                        if saved {
                            Button(testing ? "測試中…" : "測試翻譯 serendipity") { Task { await test() } }.disabled(testing)
                            if let testResult { Text(testResult).font(.app(.footnote)).foregroundStyle(.secondary) }
                            Button("移除 key", role: .destructive) { APIKey.value = ""; key = ""; saved = false; testResult = nil }
                        }
                    }
                } footer: {
                    Text("選填。key 只存在這台裝置。")
                }
                if translator.cache.count > 0 {
                    Section { LabeledContent("已翻譯", value: "\(translator.cache.count) 個字") }
                }
            }
        }.listRowBackground(Color.cardFill) }.themedBackground(title: "AI 翻譯")
        .navigationTitle("AI 翻譯")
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
        Form { Group {
            if let s = cloud.session {
                Section {
                    LabeledContent("Email", value: s.email)
                    LabeledContent("上次同步", value: cloud.lastSync?.formatted(date: .abbreviated, time: .shortened) ?? "尚未同步")
                    Button(cloud.syncing ? "同步中…" : "立即同步") {
                        Task { do { message = try await cloud.sync(ctx) } catch { message = error.localizedDescription } }
                    }.disabled(cloud.syncing)
                    Button {
                        if let id = cloud.account?.id { UIPasteboard.general.string = id; message = "已拷貝使用者 ID" }
                    } label: {
                        LabeledContent("使用者 ID") {
                            Text(cloud.account?.id ?? "讀取中…").font(.app(.body).monospaced())
                        }
                    }.tint(.primary)
                } footer: {
                    Text("同一個 Email 的裝置會自動同步。點使用者 ID 可拷貝。")
                }
                if cloud.passkeysEnabled {
                    Section {
                        ForEach(passkeys) { k in
                            Button { openPasskey = k } label: {
                                LabeledContent(k.name) { Text(PasskeyPrompt.day(k.created_at)) }
                            }.tint(.primary)
                        }
                        Button(passkeyBusy ? "處理中…" : "新增通行密鑰") { Task { await addPasskey() } }.disabled(passkeyBusy)
                    } header: { Text("通行密鑰") } footer: {
                        Text("下次可用 Face ID 或 Touch ID 登入，不用收驗證碼。")
                    }
                }
                Section {
                    if lists.allSatisfy({ $0.hoursLeft == 0 }) { Text("目前沒有分享中的清單").foregroundStyle(.secondary) }
                    ForEach(lists.filter { $0.hoursLeft > 0 }) { l in
                        Button { openList = l } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(l.name).font(.app(.headline))
                                    Text("\(l.word_count) 個字・剩 \(l.hoursLeft) 小時").font(.app(.footnote)).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(Cloud.pretty(l.code)).font(.body.monospaced())
                            }
                        }
                        .tint(.primary)
                        .swipeActions {
                            Button("停止分享", role: .destructive) { stopSharing(l) }
                        }
                        .appContextMenu {
                            AppMenuRow(title: "拷貝代碼", icon: "doc.on.doc") { UIPasteboard.general.string = Cloud.pretty(l.code) }
                        }
                    }
                } header: { Text("我分享的清單") } footer: {
                    Text("代碼 72 小時後失效。點按可拷貝或停止分享。")
                }
                Section {
                    Button(signingOut ? "登出中…" : "登出", role: .destructive) { confirmSignOut = true }.disabled(signingOut)
                    Button(deleting ? "刪除中…" : "刪除帳號", role: .destructive) { confirmDelete = true }.disabled(deleting)
                } footer: {
                    Text("登出將移除此裝置上的帳號資料，重新登入即可復原。刪除帳號將刪除雲端資料，此裝置的單字會保留。")
                }
            } else {
                Section {
                    TextField("Email", text: $email)
                        .keyboardType(.emailAddress).textContentType(.emailAddress)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .disabled(sentTo != nil)
                    if sentTo == nil {
                        Button(sending ? "寄送中…" : "寄驗證碼") { Task { await sendCode() } }
                            .disabled(sending || !email.contains("@") || !email.contains("."))
                    }
                } header: { Text("登入") } footer: {
                    Text("登入後可雲端同步和單字對戰。")
                }
                if sentTo == nil, cloud.passkeysEnabled {
                    Section {
                        Button(passkeyBusy ? "登入中…" : "用通行密鑰登入") { Task { await passkeySignIn() } }.disabled(passkeyBusy)
                    } footer: {
                        Text("已在帳號裡新增過通行密鑰才能使用。")
                    }
                }
                if let sentTo {
                    Section {
                        CodeBoxes(code: $code).onChange(of: code) { _, c in if c.count == 6 { Task { await verify() } } }
                        Button(verifying ? "登入中…" : "登入") { Task { await verify() } }
                            .disabled(verifying || code.count != 6)
                        Button("重新寄驗證碼") { Task { await sendCode() } }.disabled(sending)
                        Button("換一個 Email") { self.sentTo = nil; code = "" }
                    } header: { Text("輸入驗證碼") } footer: {
                        Text("已寄到 \(sentTo)。若未收到，請查看垃圾郵件。")
                    }
                }
            }
        }.listRowBackground(Color.cardFill) }.themedBackground(title: "帳號")
        .navigationTitle("帳號")
        .appAlert(openList?.name ?? "", isPresented: Binding(get: { openList != nil }, set: { if !$0 { openList = nil } }),
               presenting: openList) { l in
            Button("拷貝代碼") { UIPasteboard.general.string = Cloud.pretty(l.code) }
            Button("停止分享", role: .destructive) { stopSharing(l) }
            Button("好") {}
        } message: { l in
            Text("代碼 \(Cloud.pretty(l.code))・\(l.word_count) 個字・剩 \(l.hoursLeft) 小時")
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
            Text("會永久刪除這個帳號和雲端上的所有資料，無法復原。這台裝置上的單字和進度會保留。有訂閱的話，要另外到 App Store 取消。")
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
            let r = (try? await cloud.sync(ctx)) ?? ""
            message = "已登入 \(cloud.session?.email ?? "")\(r.isEmpty ? "" : "，\(r)")"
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
