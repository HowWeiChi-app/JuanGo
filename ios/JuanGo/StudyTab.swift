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
    @State private var showContrastQuiz = false
    @State private var exam: Exam?
    @State private var showBattle = false
    @State private var showFriends = false
    @AppStorage("ownBar") private var ownBar = true
    @AppStorage("examKind") private var examKind = ExamKind.gsat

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
            newWords = Array(studyable.filter(\.isNew).sorted(on: \.addedAt, by: <).prefix(newLeft))
        }
    }

    var body: some View {
        let s = stats   // 每讀一次都要算一遍紀錄，一次重畫只算一次
        let plan = ExamPlan(settings: settings, words: words, newToday: s.newToday)
        let h = Home(words: words, newLeft: newLeft(plan, done: s.newToday))
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if WordQuota.isOver(words) { QuotaBanner(words: words) }
                    sectionBox(header: Date.now.formatted(.dateTime.month().day().weekday(.wide).locale(.zh)), verticalPadding: 14, tour: "today") {
                        VStack(spacing: 12) {
                            if let plan {
                                countdownRow(plan)
                                Divider()
                            }
                            todayRing(h, plan: plan, stats: s)
                            startButton(h, plan: plan, stats: s)
                        }
                    }
                    sectionBox(header: "單字遊戲", fill: Color.themeAccent, tour: "battle") {
                        gameRow("單字對戰", "即時配對，比較準確度與速度", ["10 回合", "每題 10 秒", "積分配對"], asset: "IllusBattle") { showBattle = true }
                    }
                    sectionBox(header: "練習") {
                        VStack(spacing: 0) {
                            actionRow("自由練習", "隨機測驗尚未掌握的單字", icon: { LIcon("infinity", size: 22).fontWeight(.semibold).foregroundStyle(Color.themeAccent) }) {
                                flow = StudyRequest(title: "自由練習", words: h.studyable.filter { !$0.isMastered }.shuffled())
                            }
                            .disabled(h.studyable.isEmpty)
                            if !SenseStore.shared.contrastTerms.isEmpty {
                                Divider().padding(.leading, 42)
                                actionRow("對照字練習", "練習同形異義字", icon: { LIcon("checklist").font(.app(.title3)).foregroundStyle(Color.themeAccent) }) {
                                    showContrastQuiz = true
                                }
                            }
                            Divider().padding(.leading, 42)
                            actionRow("學習紀錄", "查看每日練習的單字", icon: { LIcon("calendar").font(.app(.title3)).foregroundStyle(Color.themeAccent) }) {
                                showHistory = true
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        sectionBox(header: "我的清單") {
                            VStack(spacing: 0) {
                                listRow("我的單字", icon: "character.book.closed.fill", words: words.filter(\.inMyWords))
                                Divider().padding(.leading, 42)
                                listRow("喜歡", icon: "heart.fill", words: words.filter(\.favorite))
                                ForEach(lists) { l in
                                    Divider().padding(.leading, 42)
                                    listRow(l.name, icon: "list.bullet.rectangle", words: l.words)
                                }
                                let missed = recentlyMissed()
                                if !missed.isEmpty {
                                    Divider().padding(.leading, 42)
                                    listRow("最近答錯", icon: "exclamationmark.circle.fill", words: missed)
                                }
                            }
                        }
                        QuotaUsage(words: words)
                            .font(.app(.footnote)).foregroundStyle(.textSecondary)
                            .padding(.horizontal, 14)
                    }
                    sectionBox(header: "考古題", footer: "題目取自\(examKind.org)公布試題。", tour: "exams") {
                        VStack(spacing: 0) {
                            OutlinedSegmentedPicker(selection: $examKind, options: ExamKind.allCases.map { ($0, $0.name) })
                                .padding(.vertical, 8)
                            ForEach(DictionaryLoad.shared.ready ? ExamStore.all.filter { $0.kind == examKind } : []) { e in
                                Divider().padding(.leading, 42)
                                actionRow(e.title, "\(e.questionCount) 題・" + e.sections.map { $0.hasSuffix("字") ? $0 : String($0.prefix(2)) }.joined(separator: " "), icon: {
                                    Text(String(e.year)).font(.app(.subheadline, .bold)).monospacedDigit().foregroundStyle(Color.hsnuNavy)
                                        .lineLimit(1).fixedSize()
                                }) { exam = e }
                            }
                        }
                    }
                    sectionBox(header: "大考詞彙") {
                        VStack(spacing: 0) { deckRows(Deck.examDecks) }
                    }
                    sectionBox(header: "國中小・檢定考試", footer: "尚未學習的單字將加入「我的單字」。") {
                        VStack(spacing: 0) { deckRows(Deck.testDecks) }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .hingeCentered()
            }
            .scrollsToTopOnReselect(.study)
            .navigationTitle("主頁")
            .themedBackground(title: "主頁", tabRoot: true)
            .ownBarItems([OwnBarButton(title: "好友與群組", icon: "person.2.fill") { showFriends = true }], back: false)
            .toolbar { if !ownBar { ToolbarItem { Button("好友與群組", pulso: "person.2.fill") { showFriends = true } } } }
            .navigationDestination(isPresented: $showFriends) { FriendsView() }
            .fullScreenCover(item: $flow) { StudyFlow(request: $0) }
            .fullScreenCover(item: $exam) { ExamView(exam: $0) }
            .fullScreenCover(isPresented: $showBattle) { BattleView() }
            // 要掛在清單外面：掛在列上的話，裡面跳題目時整個會被收掉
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
            .sheet(isPresented: $showContrastQuiz) { ContrastQuizView() }
            .onChange(of: AppRouter.shared.startToday, initial: true) { _, go in
                guard go else { return }
                // cleared a moment later, so the tab bar sees it too and switches here
                Task { @MainActor in
                    AppRouter.shared.startToday = false
                    await DictionaryLoad.shared.wait()   // 從捷徑冷啟動：字典讀好才知道今天要學幾個
                    let plan = ExamPlan(settings: settings, words: words, newToday: stats.newToday)
                    let h = Home(words: words, newLeft: newLeft(plan))
                    let today = todayWords(h, plan: plan)
                    if flow == nil, !today.isEmpty { flow = StudyRequest(title: "今日學習", words: today) }
                }
            }
            // the summary screen and the reminders read the day's goal from the settings
            .onChange(of: plan.map { $0.waiting ? -1 : $0.perDay }, initial: true) { _, g in
                if g != -1 { settings.examGoal = g }
            }
        }
    }

    private func newLeft(_ plan: ExamPlan?, done: Int? = nil) -> Int { max(0, (plan?.perDay ?? settings.dailyGoal) - (done ?? stats.newToday)) }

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
                Text("天").font(.app(.caption, .bold)).foregroundStyle(.textSecondary)
            }
            .frame(minWidth: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(p.daysLeft == 0 ? "今天就是\(p.name)" : "距\(p.name)還有 \(p.daysLeft) 天").font(.app(.headline))
                Text(p.daysLeft == 0 ? "請放鬆心情，您已準備充分。"
                     : p.reviewOnly ? "最後兩週僅複習，不再新增單字"
                     : p.remaining == 0 ? "第 1–\(p.top) 級均已學習，請專注複習"
                     : "每天\(p.capped ? "上限" : "") \(p.perDay) 個新字・還剩 \(p.remaining) 字")
                    .font(.app(.caption)).foregroundStyle(.textSecondary)
                    .opacity(p.waiting ? 0 : 1)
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

    /// Today's new words as a ring beside the day's numbers.
    private func todayRing(_ h: Home, plan: ExamPlan?, stats: Stats) -> some View {
        @Bindable var settings = settings
        let goal = plan?.perDay ?? settings.dailyGoal, waiting = plan?.waiting == true
        let progress = waiting ? 0 : goal == 0 ? 1 : Double(stats.newToday) / Double(goal)
        return HStack(spacing: 22) {
            ZStack {
                Circle().stroke(Color.themeAccent.opacity(0.22), lineWidth: 12)
                Circle().trim(from: 0, to: min(1, progress))
                    .stroke(Color.themeAccent, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(duration: 0.8), value: progress)
                VStack(spacing: 0) {
                    Text("\(stats.newToday)").font(.app(size: 34, .bold)).contentTransition(.numericText())
                    Text("/ \(goal) 新字").font(.app(.caption, .semibold)).foregroundStyle(.textSecondary).opacity(waiting ? 0 : 1)
                }
            }
            .frame(width: 112, height: 112)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("今天新字 \(stats.newToday) 個，目標 \(goal) 個")
            VStack(alignment: .leading, spacing: 12) {
                if stats.newToday == 0 {
                    Text("今日尚未開始").font(.app(.subheadline, .semibold)).foregroundStyle(Color.themeAccent)
                }
                statLine("arrow.triangle.2.circlepath", "待複習", "\(h.due.count) 個")
                if plan != nil {
                    // the countdown sets the goal; it's changed by moving the exam date
                    statLine("target", "每日目標", waiting ? " " : "\(goal) 個")
                } else {
                    AppPopMenu {
                        AppMenuHeader("每日新字")
                        AppChoices(selection: $settings.dailyGoal, options: [5, 10, 15, 20, 30, 50].map { ("\($0) 個", $0) })
                    } label: {
                        statLine("target", "每日目標", "\(settings.dailyGoal) 個 ▾")
                    }
                    .buttonStyle(.press)
                }
                statLine("juango.flame", "連續", "\(stats.streak) 天", iconColor: Color.phoenixPop != nil ? Color(red: 0.86, green: 0.58, blue: 0.05) : .themeAccent)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
    }

    private func startButton(_ h: Home, plan: ExamPlan?, stats: Stats) -> some View {
        let newLeft = newLeft(plan, done: stats.newToday)
        // the countdown fills up the day with target words, so there's something to start while any are left
        let waiting = plan?.waiting == true
        let empty = !waiting && h.nothingQueued && !(plan.map { $0.remaining > 0 && newLeft > 0 } ?? false)
        return VStack(spacing: 8) {
            Button {
                if empty { AppRouter.shared.findWords = true } else { flow = StudyRequest(title: "今日學習", words: todayWords(h, plan: plan)) }
            } label: {
                Label(empty ? (newLeft > 0 ? "前往探索新單字" : "今日任務已完成") : "開始今日學習",
                      pulso: empty ? (newLeft > 0 ? "sparkles" : "checkmark") : "play.fill")
            }
            .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
            .disabled(empty && newLeft == 0)
            .allowsHitTesting(!waiting)
            if h.studyable.isEmpty && empty {
                Text("請先至「新增」或「探索」加入單字。").font(.app(.caption)).foregroundStyle(.textSecondary)
            } else if empty {
                // with today done, say what tomorrow holds
                let cal = Calendar.current
                let end = cal.date(byAdding: .day, value: 2, to: cal.startOfDay(for: .now)) ?? .distantFuture
                let tomorrow = h.studyable.count { !$0.isNew && ($0.dueDate ?? .distantPast) < end }
                if tomorrow > 0 { Text("明天有 \(tomorrow) 個單字待複習").font(.app(.caption)).foregroundStyle(.textSecondary) }
            }
        }
        .padding(.bottom, 4)
    }

    private func statLine(_ icon: String, _ label: String, _ value: String, iconColor: Color = .themeAccent) -> some View {
        HStack(spacing: 8) {
            LIcon(icon).font(.app(.subheadline, .semibold)).foregroundStyle(iconColor).frame(width: 20)
            Text(label).font(.app(.subheadline)).foregroundStyle(Color.secondary)
            Text(value).font(.app(.subheadline, .semibold)).foregroundStyle(Color.primary)
        }
        .lineLimit(1).minimumScaleFactor(0.7)   // 字放大時縮小，不要折成兩行
    }

    /// A tappable list row: icon, title over subtitle, chevron.
    /// The way into 單字對戰: a theme-coloured card with what a match is like at a glance.
    /// 單字遊戲的列：強調色當底，版面照原本的對戰卡
    private func gameRow(_ title: String, _ sub: String, _ tags: [String], asset: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).font(.app(.title2, .bold))
                    Text(sub).font(.app(.subheadline)).opacity(0.85).lineLimit(2).fixedSize(horizontal: false, vertical: true)   // 手寫字體較寬：一行放不下就換行，不要截成「…」
                    HStack(spacing: 6) {
                        ForEach(tags, id: \.self) { t in
                            Text(t).font(.app(.caption, .semibold)).lineLimit(1).fixedSize()
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(Color.onAccent.opacity(0.18)))
                        }
                    }
                    .padding(.top, 2)
                }
                .multilineTextAlignment(.leading)   // a Button centres wrapped lines
                .layoutPriority(1)   // the text gets the width first; the Spacer used to take half and wrap it early
                Spacer(minLength: 0)
                ZStack {
                    Circle()
                        .fill(Color.inkShadow)
                        .frame(width: 54, height: 54)
                        .offset(x: 1.5, y: 2)
                    Circle()
                        .fill(Color.onAccent)
                        .overlay {
                            Circle()
                                .strokeBorder(Color.inkOutline, lineWidth: 2)
                        }
                        .frame(width: 54, height: 54)
                    Image(asset)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 30, height: 30)
                        .foregroundStyle(Color.themeAccent)
                }
                .frame(width: 54, height: 54)
                .padding(.trailing, 1.5)
                .padding(.bottom, 2)
            }
            .foregroundStyle(Color.onAccent)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel("\(title)，\(sub)")
    }

    private func sectionBox<C: View>(header: String? = nil, footer: String? = nil, fill: Color? = nil, verticalPadding: CGFloat? = nil, tour: String? = nil, @ViewBuilder content: @escaping () -> C) -> some View {
        SectionBox(header: header, footer: footer, fill: fill, verticalPadding: verticalPadding ?? (fill != nil ? 12 : 4), tour: tour, content: content)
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
                LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }

    private func listRow(_ name: String, icon: String, words: [Word]) -> some View {
        Button { flow = StudyRequest(title: name, words: words.shuffled()) } label: {
            HStack(spacing: 14) {
                LIcon(icon).foregroundStyle(Color.themeAccent).frame(width: 28)
                ZStack(alignment: .leading) {
                    // 隱藏的兩行樣板：沒有「待複習」那行的列也和其他列等高，名稱置中
                    VStack(alignment: .leading, spacing: 2) {
                        Text(" ")
                        Text(" ").font(.app(.caption))
                    }
                    .hidden()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).foregroundStyle(Color.primary).lineLimit(1)
                        // which list needs practising today, without opening it
                        let due = words.count(where: \.isDue)
                        if due > 0 { Text("\(due) 個待複習").font(.app(.caption)).foregroundStyle(Color.secondary) }
                    }
                }
                Spacer()
                Text("\(words.count) 個").foregroundStyle(Color.secondary)
                LIcon("play.circle.fill").font(.app(.title3)).foregroundStyle(words.isEmpty ? Color.secondary.opacity(0.4) : Color.themeAccent)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(words.isEmpty)
    }

    private func deckRows(_ decks: [Deck]) -> some View {
        let ready = DictionaryLoad.shared.ready   // 字典還在背景讀：列先排好，數量等一下才出現
        return ForEach(Array(decks.enumerated()), id: \.element.id) { i, d in
            if i > 0 { Divider().padding(.leading, 42) }
            let entries = ready ? Dictionary_.entries(deck: d) : []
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
                        .foregroundStyle(Color.themeAccent).frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(d.rawValue).foregroundStyle(Color.primary)
                        Text("\(entries.count) 個單字・\(d.subtitle)").font(.app(.caption)).foregroundStyle(Color.secondary).lineLimit(1)
                            .opacity(ready ? 1 : 0)
                    }
                    Spacer()
                    LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .allowsHitTesting(ready)
        }
    }
}

struct StudyRequest: Identifiable {
    let id = UUID()
    let title: String
    let words: [Word]
    /// set: skip 本輪設定 and start right away with these question types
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
