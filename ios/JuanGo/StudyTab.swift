import SwiftUI
import SwiftData

// MARK: - Dashboard

struct StudyTab: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var ctx
    @Query private var words: [Word]
    @Query(sort: \ReviewLog.date, order: .reverse) private var logs: [ReviewLog]
    @Query(sort: \WordList.createdAt) private var lists: [WordList]

    @State private var flow: StudyRequest?
    @State private var showHistory = false
    @State private var exam: Exam?
    @State private var showBattle = false
    @State private var showWordWar = false
    /// Switches to the Explore tab when the daily goal needs more words than are saved.
    var onFindWords: () -> Void = {}

    /// the home screen only shows today's count and the streak, which come from the logs alone
    private var stats: Stats { Stats(logs: logs, words: []) }

    /// What the home screen shows, worked out once per redraw: these used to be computed properties that each
    /// filtered every word again (six passes over the whole library on every redraw).
    struct Home {
        let studyable: [Word], due: [Word], newWords: [Word]
        var nothingQueued: Bool { due.isEmpty && newWords.isEmpty }
        init(words: [Word], newLeft: Int) {
            studyable = words.filter { $0.inMyWords || !$0.lists.isEmpty }
            due = studyable.filter(\.isDue)
            newWords = Array(studyable.filter(\.isNew).sorted { $0.addedAt < $1.addedAt }.prefix(newLeft))
        }
    }

    var body: some View {
        let plan = ExamPlan(settings: settings, words: words, newToday: stats.newToday)
        let h = Home(words: words, newLeft: newLeft(plan))
        NavigationStack {
            List { Group {
                if WordQuota.isOver(words) { Section { QuotaBanner(words: words) }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
                Section {
                    if let plan { countdownRow(plan) }
                    todayRing(h, plan: plan)
                    startButton(h, plan: plan).listRowSeparator(.hidden)
                } header: {
                    Text(Date.now.formatted(.dateTime.month().day().weekday(.wide).locale(.zh)))
                }
                Section {
                    // 兩個放同一列，分隔線自己畫：單獨一列會被撐高，系統分隔線在色底上有多餘細線
                    VStack(spacing: 8) {
                        gameRow("單字對戰", "即時配對，比準也比快", ["10 回合", "每題 10 秒", "積分配對"], asset: "IllusBattle") { showBattle = true }
                        Rectangle().fill(Color.onAccent.opacity(0.3)).frame(height: 1).accessibilityHidden(true)
                        gameRow("字庫戰爭", "招募單字，組隊闖關", ["J1～J6", "70 層", "回合制"], asset: "IllusWordWar") { showWordWar = true }
                    }
                } header: { Text("單字遊戲") }
                    .listRowBackground(Color.themeAccent)
                    .listRowSeparator(.hidden)
                Section {
                    actionRow("自由練習", "隨機測驗尚未掌握的單字", icon: { LIcon("infinity", size: 22).fontWeight(.semibold).foregroundStyle(Color.themeAccent) }) {
                        flow = StudyRequest(title: "自由練習", words: h.studyable.filter { !$0.isMastered }.shuffled())
                    }
                    .disabled(h.studyable.isEmpty)
                    actionRow("學習紀錄", "查看每日練習的單字", icon: { LIcon("calendar").font(.app(.title3)).foregroundStyle(.tint) }) {
                        showHistory = true
                    }
                }
                Section { MasteryCard(distribution: Stats(logs: [], words: h.studyable).distribution, boxed: false) }
                Section {
                    listRow("我的單字", icon: "character.book.closed.fill", words: words.filter(\.inMyWords))
                    listRow("喜歡", icon: "heart.fill", words: words.filter(\.favorite))
                    ForEach(lists) { l in listRow(l.name, icon: "list.bullet.rectangle", words: l.words) }
                    // made from the log: the words to go over again, without building a list by hand
                    let missed = recentlyMissed()
                    if !missed.isEmpty { listRow("最近答錯", icon: "exclamationmark.circle.fill", words: missed) }
                } header: { Text("我的清單") } footer: { QuotaUsage(words: words) }
                Section {
                    ForEach(ExamStore.all) { e in
                        actionRow(e.title, "\(e.questionCount) 題・詞彙 綜合 文意 篇章 閱讀", icon: {
                            Text(String(e.year)).font(.app(.subheadline, .bold)).monospacedDigit().foregroundStyle(Color.hsnuNavy)
                                .lineLimit(1).fixedSize()
                        }) { exam = e }
                    }
                } header: {
                    Text("大考考古題")
                } footer: {
                    Text("題目取自大考中心公布試題。")
                }
                Section {
                    deckRows
                } header: {
                    Text("大考詞彙")
                }
                Section {
                    deckRows(Deck.testDecks)
                } header: {
                    Text("國中小・檢定考試")
                } footer: {
                    Text("尚未學習的單字將加入「我的單字」。")
                }
            }.listRowBackground(Color.cardFill) }
            .listStyle(.insetGrouped)
            .navigationTitle("主頁")
            .themedBackground(title: "主頁")
            .fullScreenCover(item: $flow) { StudyFlow(request: $0) }
            .fullScreenCover(item: $exam) { ExamView(exam: $0) }
            .fullScreenCover(isPresented: $showBattle) { BattleView() }
            // 要掛在清單外面：掛在列上的話，裡面跳題目時整個會被收掉
            .fullScreenCover(isPresented: $showWordWar) { NavigationStack { WordWarView() } }
            #if DEBUG
            .task {   // JUANGO_BATTLE=<step> opens the battle screen with sample data
                if ProcessInfo.processInfo.environment["JUANGO_BATTLE"] != nil || BattleModel.autoDelay != nil { showBattle = true }
            }
            .task {   // simulator testing: SIMCTL_CHILD_JUANGO_STUDY=setup | q:英翻中 | summary | streak
                if ProcessInfo.processInfo.environment["JUANGO_STUDY"] != nil, flow == nil {
                    flow = StudyRequest(title: "我的單字", words: words.filter(\.inMyWords).shuffled())
                }
            }
            #endif
            .sheet(isPresented: $showHistory) { HistoryView(logs: logs) }
            .onChange(of: AppRouter.shared.startToday, initial: true) { _, go in
                guard go else { return }
                // cleared a moment later, so the tab bar sees it too and switches here
                Task { @MainActor in AppRouter.shared.startToday = false }
                let plan = ExamPlan(settings: settings, words: words, newToday: stats.newToday)
                let h = Home(words: words, newLeft: newLeft(plan))
                let today = todayWords(h, plan: plan)
                if flow == nil, !today.isEmpty { flow = StudyRequest(title: "今日學習", words: today) }
            }
            // the summary screen and the reminders read the day's goal from the settings
            .onChange(of: ExamPlan(settings: settings, words: words, newToday: stats.newToday)?.perDay, initial: true) { _, g in
                settings.examGoal = g
            }
        }
    }

    private func newLeft(_ plan: ExamPlan?) -> Int { max(0, (plan?.perDay ?? settings.dailyGoal) - stats.newToday) }

    /// Today's words. With the countdown on and too few new words saved, target words are added to 我的單字.
    private func todayWords(_ h: Home, plan: ExamPlan?) -> [Word] {
        var fresh = h.newWords
        let want = newLeft(plan)
        if let plan, fresh.count < want {
            let have = Set(words.map(\.term))
            fresh += plan.pool(excluding: have).prefix(want - fresh.count).compactMap { Library.add($0, in: ctx) }
        }
        return h.due + fresh
    }

    /// 距學測 N 天 and what the countdown asks of today.
    private func countdownRow(_ p: ExamPlan) -> some View {
        HStack(spacing: 16) {
            VStack(spacing: 0) {
                Text("\(p.daysLeft)").font(.app(size: 34, .bold)).monospacedDigit().foregroundStyle(Color.themeAccent)
                Text("天").font(.app(.caption, .bold)).foregroundStyle(.secondary)
            }
            .frame(minWidth: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(p.daysLeft == 0 ? "今天就是\(p.name)" : "距\(p.name)還有 \(p.daysLeft) 天").font(.app(.headline))
                Text(p.daysLeft == 0 ? "請放鬆心情，您已準備充分。"
                     : p.reviewOnly ? "最後兩週只複習，不再加新字"
                     : p.remaining == 0 ? "第 1–\(p.top) 級均已學習，請專注複習"
                     : "每天\(p.capped ? "上限" : "") \(p.perDay) 個新字・還剩 \(p.remaining) 字")
                    .font(.app(.caption)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    /// Words whose latest answer in the past two weeks was 不會 (the logs come newest first).
    private func recentlyMissed() -> [Word] {
        let since = Calendar.current.date(byAdding: .day, value: -14, to: .now) ?? .distantPast
        var latest: [String: Int] = [:]
        for l in logs {
            if l.date < since { break }
            if latest[l.term] == nil { latest[l.term] = l.result }
        }
        let missed = Set(latest.filter { $0.value == Grade.again.rawValue }.keys)
        return missed.isEmpty ? [] : words.filter { missed.contains($0.term) }
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    /// Today's new words as a ring beside the day's numbers.
    private func todayRing(_ h: Home, plan: ExamPlan?) -> some View {
        @Bindable var settings = settings
        let goal = plan?.perDay ?? settings.dailyGoal
        let progress = goal == 0 ? 1 : Double(stats.newToday) / Double(goal)
        // at accessibility text sizes the numbers go under the ring instead of wrapping beside it
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(spacing: 22))
        return layout {
            ZStack {
                Circle().stroke(Color.themeAccent.opacity(0.12), lineWidth: 12)
                Circle().trim(from: 0, to: min(1, progress))
                    .stroke(Color.themeAccent, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(duration: 0.8), value: progress)
                VStack(spacing: 0) {
                    Text("\(stats.newToday)").font(.app(size: 34, .bold)).contentTransition(.numericText())
                    Text("/ \(goal) 新字").font(.app(.caption, .semibold)).foregroundStyle(.secondary)
                }
            }
            .frame(width: 112, height: 112)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("今天新字 \(stats.newToday) 個，目標 \(goal) 個")
            VStack(alignment: .leading, spacing: 12) {
                statLine("arrow.triangle.2.circlepath", "待複習", "\(h.due.count) 個")
                if plan != nil {
                    // the countdown sets the goal; it's changed by moving the exam date
                    statLine("target", "每日目標", "\(goal) 個")
                } else {
                    AppPopMenu {
                        AppMenuHeader("每日新字")
                        AppChoices(selection: $settings.dailyGoal, options: [5, 10, 15, 20, 30, 50].map { ("\($0) 個", $0) })
                    } label: {
                        statLine("target", "每日目標", "\(settings.dailyGoal) 個 ▾")
                    }
                    .buttonStyle(.borderless)
                }
                statLine("flame.fill", "連續", "\(stats.streak) 天")
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
    }

    private func startButton(_ h: Home, plan: ExamPlan?) -> some View {
        let newLeft = newLeft(plan)
        // the countdown fills up the day with target words, so there's something to start while any are left
        let empty = h.nothingQueued && !(plan.map { $0.remaining > 0 && newLeft > 0 } ?? false)
        return VStack(spacing: 8) {
            Button {
                if empty { onFindWords() } else { flow = StudyRequest(title: "今日學習", words: todayWords(h, plan: plan)) }
            } label: {
                Label(empty ? (newLeft > 0 ? "去探索找新字" : "今日任務已完成") : "開始今日學習",
                      pulso: empty ? (newLeft > 0 ? "sparkles" : "checkmark") : "play.fill")
            }
            .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
            .disabled(empty && newLeft == 0)
            if h.studyable.isEmpty && empty {
                Text("請先至「新增」或「探索」加入單字。").font(.app(.caption)).foregroundStyle(.secondary)
            } else if empty {
                // with today done, say what tomorrow holds
                let cal = Calendar.current
                let end = cal.date(byAdding: .day, value: 2, to: cal.startOfDay(for: .now)) ?? .distantFuture
                let tomorrow = h.studyable.count { !$0.isNew && ($0.dueDate ?? .distantPast) < end }
                if tomorrow > 0 { Text("明天有 \(tomorrow) 個字要複習").font(.app(.caption)).foregroundStyle(.secondary) }
            }
        }
        .padding(.bottom, 4)
    }

    private func statLine(_ icon: String, _ label: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            LIcon(icon).font(.app(.subheadline, .semibold)).foregroundStyle(.tint).frame(width: 20)
            Text(label).font(.app(.subheadline)).foregroundStyle(Color.secondary)
            Text(value).font(.app(.subheadline, .semibold)).foregroundStyle(Color.primary)
        }
    }

    /// A tappable list row: icon, title over subtitle, chevron.
    /// The way into 單字對戰: a theme-coloured card with what a match is like at a glance.
    /// 單字遊戲的列：強調色當底，版面照原本的對戰卡
    private func gameRow(_ title: String, _ sub: String, _ tags: [String], asset: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).font(.app(.title2, .bold))
                    Text(sub).font(.app(.subheadline)).opacity(0.85).lineLimit(1).minimumScaleFactor(0.8)
                    HStack(spacing: 6) {
                        ForEach(tags, id: \.self) { t in
                            Text(t).font(.app(.caption, .semibold)).lineLimit(1).fixedSize()
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(Color.onAccent.opacity(0.18)))
                        }
                    }
                    .padding(.top, 2)
                }
                Spacer(minLength: 0)
                Image(asset)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 40, height: 40)
                    .padding(10)
                    .background(Circle().fill(Color.onAccent.opacity(0.18)))
            }
            .foregroundStyle(Color.onAccent)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)   // 同一列有兩個按鈕，plain 會一起觸發
        .accessibilityLabel("\(title)，\(sub)")
    }

    private func actionRow<I: View>(_ title: String, _ sub: String, @ViewBuilder icon: () -> I, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                icon().frame(minWidth: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(Color.primary)
                    Text(sub).font(.app(.caption)).foregroundStyle(Color.secondary)
                }
                Spacer()
                LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.tertiary)
            }
        }
    }

    private func listRow(_ name: String, icon: String, words: [Word]) -> some View {
        Button { flow = StudyRequest(title: name, words: words.shuffled()) } label: {
            HStack(spacing: 14) {
                LIcon(icon).foregroundStyle(.tint).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).foregroundStyle(Color.primary).lineLimit(1)
                    // which list needs practising today, without opening it
                    let due = words.count(where: \.isDue)
                    if due > 0 { Text("\(due) 個待複習").font(.app(.caption)).foregroundStyle(Color.secondary) }
                }
                Spacer()
                Text("\(words.count) 個").foregroundStyle(Color.secondary)
                LIcon("play.circle.fill").font(.app(.title3)).foregroundStyle(words.isEmpty ? Color.secondary.opacity(0.4) : Color.themeAccent)
            }
        }
        .disabled(words.isEmpty)
    }

    @ViewBuilder private var deckRows: some View { deckRows(Deck.examDecks) }

    @ViewBuilder private func deckRows(_ decks: [Deck]) -> some View {
        ForEach(decks) { d in
            let entries = Dictionary_.entries(deck: d)
            Button {
                // one set of saved terms instead of a database lookup for each of the deck's (up to 6,000) words
                let have = Set(words.map(\.term))
                let picked = entries.filter { !have.contains($0.w.lowercased()) }.shuffled().prefix(settings.dailyGoal)
                let ws = picked.compactMap { Library.add($0, in: ctx) }
                guard !ws.isEmpty else { return }
                flow = StudyRequest(title: d.rawValue, words: ws)
            } label: {
                HStack(spacing: 14) {
                    Text(String(d.rawValue.prefix(1))).font(.app(.headline))
                        .foregroundStyle(.tint).frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(d.rawValue).foregroundStyle(Color.primary)
                        Text("\(entries.count) 個單字・\(d.subtitle)").font(.app(.caption)).foregroundStyle(Color.secondary).lineLimit(1)
                    }
                    Spacer()
                    LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.tertiary)
                }
            }
        }
    }
}

struct StudyRequest: Identifiable {
    let id = UUID()
    let title: String
    let words: [Word]
}

// MARK: - Question types

enum QType: String, CaseIterable, Identifiable {
    case flashcard = "翻卡片", enToZh = "英翻中", zhToEn = "中翻英", cloze = "克漏字", spelling = "拼單字"
    case listenZh = "聽音選中文", listenEn = "聽音選英文", listenSpell = "聽音拼字"
    var id: String { rawValue }
    static func smart(for w: Word, listening: Bool) -> QType {
        switch w.srsLevel {
        case 0, 1: return .flashcard
        case 2: return listening && Bool.random() ? .listenZh : .enToZh
        case 3: return listening && Bool.random() ? .listenEn : .zhToEn
        case 4: return w.clozeSentence != nil ? .cloze : .zhToEn
        default: return listening && Bool.random() ? .listenSpell : .spelling
        }
    }

    /// The type a word is actually asked as (the round and the setup screen's breakdown both use this).
    static func fitted(_ t: QType, for w: Word) -> QType {
        var t = t
        // a phrase with sth / sb / … in it isn't spelled out letter by letter (nobody types "sth" in a test):
        // it's asked as the exam asks it, a cloze with its blanks, or 中翻英 when the example can't be used
        if t == .spelling || t == .listenSpell, WordMatch.blankParts(for: w.term).joined(separator: " ") != w.term { t = .cloze }
        if t == .cloze, w.clozeSentence == nil { t = .zhToEn }   // nothing to blank out in this word's example
        return t
    }
}

extension Word {
    /// The example with the word blanked out, or nil when the example doesn't contain it
    /// (e.g. "machinery" in a sentence that says "machines").
    var clozeSentence: String? {
        guard let pattern = WordMatch.pattern(for: term),
              example.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        return example.replacingOccurrences(of: pattern, with: WordMatch.clozeTemplate(for: term), options: [.regularExpression, .caseInsensitive])
    }
}
