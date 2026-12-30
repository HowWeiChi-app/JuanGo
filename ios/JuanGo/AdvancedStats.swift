import SwiftUI
import SwiftData

// 進階分析（捲字 Pro）：學習建議、考試進度預估、弱點（算法在 StudyAnalysis.swift），AI 錯因分析（MistakeAnalyzer.swift），再加常錯字、學測詞彙涵蓋率、每週報告。
// Android 的在 advanced_stats.dart，算法和文字兩邊要一樣。

struct AdvancedStats {
    /// 一週（週一開始）。`before` 是拿來比較的前一週；還沒過完的本週只和上週的同一段時間比
    struct Week {
        var start: Date
        /// 週一到週日，每天練了幾個不同的單字
        var days = [Int](repeating: 0, count: 7)
        var words = 0, answers = 0, good = 0, new = 0
        var beforeWords = 0, beforeAnswers = 0, beforeGood = 0

        var active: Int { days.filter { $0 > 0 }.count }
        var accuracy: Int? { Self.percent(good, answers) }
        var beforeAccuracy: Int? { Self.percent(beforeGood, beforeAnswers) }
        private static func percent(_ n: Int, _ of: Int) -> Int? { of == 0 ? nil : Int((Double(n) * 100 / Double(of)).rounded()) }

        /// 和前一週比的一句話；兩週都沒練就不寫
        func comparison(partial: Bool) -> String? {
            guard answers > 0 || beforeAnswers > 0 else { return nil }
            let than = partial ? "上週同期" : "前一週"
            if beforeAnswers == 0 { return "\(than)沒有練習紀錄。" }
            let d = words - beforeWords
            var s = d == 0 ? "練習的單字數和\(than)相同" : "比\(than)\(d > 0 ? "多" : "少")練 \(abs(d)) 個單字"
            if let a = accuracy, let b = beforeAccuracy {
                s += a == b ? "，答對率相同" : "，答對率\(a > b ? "提高" : "降低") \(abs(a - b))%"
            }
            return s + "。"
        }
    }
    struct Missed: Identifiable, Equatable {
        let term: String, count: Int
        var id: String { term }
    }
    struct Coverage: Identifiable, Equatable {
        let level: String, learned: Int, total: Int
        var id: String { level }
        var percent: Int { Self.percent(learned, total) }
        /// 學過就至少 1%，沒全部學完不寫 100%
        static func percent(_ n: Int, _ of: Int) -> Int { n <= 0 || of <= 0 ? 0 : n >= of ? 100 : min(99, max(1, Int((Double(n) * 100 / Double(of)).rounded()))) }
    }

    /// 常錯字：近 30 天答「不會」至少 2 次、還在字庫裡的字，最多 10 個
    static let missedDays = 30, missedMin = 2, missedTop = 10

    var thisWeek: Week, lastWeek: Week
    var missed: [Missed]
    var coverage: [Coverage]
    var learned: Int { coverage.reduce(0) { $0 + $1.learned } }
    var total: Int { coverage.reduce(0) { $0 + $1.total } }

    typealias Log = (term: String, date: Date, result: Int, wasNew: Bool)

    /// - Parameters:
    ///   - learnedTerms: 學過（練過一次）的單字
    ///   - saved: 字庫裡現有的單字
    init(logs: [Log], learnedTerms: [String], saved: Set<String>, dictionary: [DictEntry], lookup: (String) -> DictEntry?,
         now: Date = .now, calendar base: Calendar = .current) {
        var cal = base; cal.firstWeekday = 2
        let today = cal.startOfDay(for: now)
        let monday = cal.date(byAdding: .day, value: -((cal.component(.weekday, from: today) + 5) % 7), to: today)!
        func shift(_ d: Date, _ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: d)! }

        func week(_ start: Date, beforeEnd: Date) -> Week {
            var w = Week(start: start)
            let end = shift(start, 7), before = shift(start, -7)
            var days = [Set<String>](repeating: [], count: 7), new = Set<String>(), old = Set<String>()
            for l in logs {
                if l.date >= start, l.date < end {
                    days[min(6, max(0, cal.dateComponents([.day], from: start, to: cal.startOfDay(for: l.date)).day ?? 0))].insert(l.term)
                    w.answers += 1
                    if l.result == 2 { w.good += 1 }
                    if l.wasNew { new.insert(l.term) }
                } else if l.date >= before, l.date < beforeEnd {
                    old.insert(l.term)
                    w.beforeAnswers += 1
                    if l.result == 2 { w.beforeGood += 1 }
                }
            }
            w.days = days.map(\.count); w.words = days.reduce(into: Set()) { $0.formUnion($1) }.count
            w.new = new.count; w.beforeWords = old.count
            return w
        }
        thisWeek = week(monday, beforeEnd: shift(now, -7))
        lastWeek = week(shift(monday, -7), beforeEnd: shift(monday, -7))

        let since = shift(today, -(Self.missedDays - 1))
        var wrong: [String: (n: Int, last: Date)] = [:]
        for l in logs where l.result == 0 && l.date >= since && saved.contains(l.term) {
            let w = wrong[l.term]
            wrong[l.term] = ((w?.n ?? 0) + 1, max(w?.last ?? .distantPast, l.date))
        }
        // 錯最多的在前；一樣多就最近錯的在前，再一樣照字母
        missed = wrong.filter { $0.value.n >= Self.missedMin }
            .sorted { a, b in
                a.value.n != b.value.n ? a.value.n > b.value.n : a.value.last != b.value.last ? a.value.last > b.value.last : a.key < b.key
            }
            .prefix(Self.missedTop).map { Missed(term: $0.key, count: $0.value.n) }

        var totals: [String: Int] = [:], known: [String: Set<String>] = [:]
        for e in dictionary where examLevels.contains(e.lv) { totals[e.lv, default: 0] += 1 }
        for t in learnedTerms {
            if let e = lookup(t), examLevels.contains(e.lv) { known[e.lv, default: []].insert(e.w) }
        }
        coverage = examLevels.map { Coverage(level: $0, learned: known[$0]?.count ?? 0, total: totals[$0] ?? 0) }
    }

    @MainActor init(logs: [ReviewLog], words: [Word]) {
        if ProStore.shared.dev(.stats) { self = Self.demo(words); return }
        self.init(logs: logs.map { ($0.term, $0.date, $0.result, $0.wasNew) },
                  learnedTerms: words.filter { $0.srsLevel > 0 }.map(\.term), saved: Set(words.map(\.term)),
                  dictionary: Dictionary_.all, lookup: Dictionary_.lookup)
    }

    /// 開發者選項的示範資料
    @MainActor private static func demo(_ words: [Word]) -> AdvancedStats {
        var s = AdvancedStats(logs: [], learnedTerms: [], saved: [], dictionary: Dictionary_.all, lookup: { _ in nil })
        s.thisWeek.days = [24, 18, 0, 31, 12, 0, 0]
        s.thisWeek.words = 71; s.thisWeek.answers = 128; s.thisWeek.good = 101; s.thisWeek.new = 35
        s.thisWeek.beforeWords = 59; s.thisWeek.beforeAnswers = 96; s.thisWeek.beforeGood = 70
        s.lastWeek.days = [15, 22, 20, 0, 16, 30, 8]
        s.lastWeek.words = 88; s.lastWeek.answers = 150; s.lastWeek.good = 111; s.lastWeek.new = 42
        s.lastWeek.beforeWords = 90; s.lastWeek.beforeAnswers = 140; s.lastWeek.beforeGood = 104
        s.missed = zip(words.map(\.term).sorted().prefix(6), [7, 5, 4, 3, 2, 2]).map { Missed(term: $0, count: $1) }
        s.coverage = zip(s.coverage, [82, 61, 38, 19, 7, 2]).map { Coverage(level: $0.level, learned: $0.total * $1 / 100, total: $0.total) }
        return s
    }
}

extension StudyAnalysis {
    @MainActor init(logs: [ReviewLog], words: [Word], due: Int) {
        let settings = AppSettings.shared, newToday = Stats(logs: logs, words: words).newToday
        let exam = ExamPlan(settings: settings, words: words, newToday: newToday).map { plan in
            Exam(name: plan.name, top: plan.top, days: plan.daysLeft, need: (2...max(2, plan.top)).reduce(into: [:]) { need, top in
                if let p = ExamPlan(settings: settings, words: words, newToday: newToday, goal: top) { need[top] = p.capped ? 101 : p.perDay }
            })
        }
        self.init(logs: logs.map { ($0.term, $0.date, $0.result, $0.wasNew) }, learned: words.filter { $0.srsLevel > 0 }.map(\.term),
                  saved: Set(words.map(\.term)), due: due, exam: exam,
                  totals: Swift.Dictionary(uniqueKeysWithValues: Self.levels.map { ($0, Dictionary_.entries(level: $0).count) }),
                  info: { Dictionary_.lookup($0).map { ($0.w, $0.lv, $0.pos) } })
    }

    /// 開發者選項的示範資料，和 AdvancedStats 的示範數字對得上
    @MainActor static func demo(_ words: [Word]) -> StudyAnalysis {
        var a = StudyAnalysis(logs: [], learned: [], saved: [], due: 0, exam: nil, totals: [:], info: { _ in nil })
        var f = Forecast(exam: Exam(name: "學測", top: 6, days: 120, need: [2: 6, 3: 12, 4: 20, 5: 29, 6: 38]))
        f.learned = 2109; f.total = 6064; f.recent = 210; f.span = 14
        plan(&f, left: [182, 396, 626, 826, 936, 989])
        a.answers = 620; a.good = 490
        a.byLevel = [("1", 160, 147), ("2", 170, 143), ("3", 180, 122), ("4", 110, 78)].map { Group(level: $0.0, answers: $0.1, good: $0.2, words: 40) }
        a.byPos = [("n.", 280, 238), ("v.", 180, 144), ("adj.", 120, 78), ("adv.", 40, 30)].map { Group(pos: $0.0, answers: $0.1, good: $0.2, words: 30) }
        a.weakest = Group(level: "3", pos: "adj.", answers: 52, good: 30, words: 21, missed: Array(words.map(\.term).sorted().prefix(12)))
        a.forecast = f
        a.advice = advise(f, a.weakest, due: 34, enough: true)
        return a
    }
}

struct AdvancedStatsView: View {
    @Environment(AppSettings.self) private var settings
    @Query private var words: [Word]
    @Query(sort: \ReviewLog.date) private var logs: [ReviewLog]
    @State private var stats: AdvancedStats?
    @State private var analysis: StudyAnalysis?
    @State private var mistakes: [Mistake] = []
    @State private var last = false
    @State private var detail: Word?
    @State private var practice: StudyRequest?

    /// 和主頁「今日學習」同一批到期的單字
    private var due: [Word] { words.filter { ($0.inMyWords || !$0.lists.isEmpty) && $0.isDue } }

    /// 練完、同步進來新紀錄、改了考試設定或換了一天才重算，不是每次重畫都掃一遍
    private var key: String {
        let day = Calendar.current.startOfDay(for: .now).timeIntervalSince1970
        return "\(logs.count)|\(words.count)|\(ProStore.shared.dev(.stats))|\(due.count)|\(day)|\(settings.examOn)|\(settings.examName)|\(settings.examTop)|\(settings.examDate.timeIntervalSince1970)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let stats, let analysis {
                    adviceSection(analysis)
                    forecastSection(analysis.forecast)
                    weakSection(analysis)
                    MistakeSection(mistakes: mistakes, demo: ProStore.shared.dev(.stats)) { practice = StudyRequest(title: "錯因練習", words: $0) }
                    missedSection(stats.missed)
                    SectionBox(header: "學測詞彙涵蓋率", footer: "依大考中心《高中英文參考詞彙表》第 1 至 6 級計算，練習過一次即計入。", verticalPadding: 16) { coverage(stats) }
                    SectionBox(header: "每週報告", verticalPadding: 16) { week(last ? stats.lastWeek : stats.thisWeek, stats) }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .themedBackground(title: "進階分析")
        .navigationTitle("進階分析")
        .task(id: key) {
            stats = AdvancedStats(logs: logs, words: words)
            mistakes = Mistake.pick(logs.map { ($0.term, $0.date, $0.result, $0.wasNew, $0.answer) }, saved: Set(words.map(\.term)))
            analysis = ProStore.shared.dev(.stats) ? .demo(words) : StudyAnalysis(logs: logs, words: words, due: due.count)
        }
        .sheet(item: $detail) { WordDetailSheet(word: $0) }
        .fullScreenCover(item: $practice) { StudyFlow(request: $0) }
    }

    // MARK: 學習建議

    private func adviceSection(_ a: StudyAnalysis) -> some View {
        SectionBox(header: "學習建議") {
            VStack(spacing: 0) {
                ForEach(Array(a.advice.enumerated()), id: \.offset) { i, item in
                    if i > 0 { Divider() }
                    if let action = item.action {
                        Button { start(action, a) } label: {
                            HStack(spacing: 8) {
                                Text(item.text).foregroundStyle(.primary).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                                LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                            }
                            .sectionRow().contentShape(Rectangle())
                        }
                        .buttonStyle(.press)
                    } else {
                        Text(item.text).fixedSize(horizontal: false, vertical: true).sectionRow().frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    private func start(_ action: StudyAnalysis.Action, _ a: StudyAnalysis) {
        let list: [Word]
        switch action {
        case .due: list = due
        case .weak:
            let byTerm = Swift.Dictionary(words.map { ($0.term, $0) }, uniquingKeysWith: { a, _ in a })
            list = (a.weakest?.missed ?? []).compactMap { byTerm[$0] }
        }
        if !list.isEmpty { practice = StudyRequest(title: action == .due ? "待複習" : "弱點練習", words: list) }
    }

    private func actionLabel(_ text: String) -> some View {
        HStack { Text(text).foregroundStyle(Color.themeAccent).multilineTextAlignment(.leading); Spacer(minLength: 0) }
            .sectionRow().contentShape(Rectangle())
    }

    // MARK: 考試進度預估

    @ViewBuilder private func forecastSection(_ forecast: StudyAnalysis.Forecast?) -> some View {
        if let f = forecast {
            SectionBox(header: "考試進度預估", footer: "依近 14 天學習新字的速度計算；最後兩週僅複習，不計入新字。") {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 14) {
                        let n = f.known ? f.predicted : f.learned
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(AdvancedStats.Coverage.percent(n, f.total))%").font(.app(size: 40, .bold)).monospacedDigit()
                            Text(f.known ? "預計考前學過 \(n) / \(f.total) 個單字" : "目前學過 \(n) / \(f.total) 個單字，練習滿 3 天即可預估")
                                .font(.app(.subheadline)).foregroundStyle(.textSecondary).monospacedDigit()
                        }
                        GeometryReader { g in
                            let w = { (n: Int) in f.total == 0 ? 0 : g.size.width * CGFloat(n) / CGFloat(f.total) }
                            ZStack(alignment: .leading) {
                                Color.secondary.opacity(0.18)
                                Color.themeAccent.opacity(0.4).frame(width: w(n))
                                Color.themeAccent.frame(width: w(f.learned))
                            }
                        }
                        .frame(height: 8).clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous)).accessibilityHidden(true)
                        HStack(alignment: .top, spacing: 8) {
                            number("\(f.exam.days) 天", "距\(f.exam.name)")
                            number("\(AdvancedStats.Coverage.percent(f.learned, f.total))%", "目前")
                            number(f.known ? "\(f.pace) 個" : "—", "平均每天")
                            number(f.studyDays == 0 || f.finished ? "—" : f.needed > 100 ? "100+ 個" : "\(f.needed) 個", "學完每天需")
                        }
                    }
                    .padding(.vertical, 12)
                    if f.suggests {
                        Divider()
                        Button { if !ProStore.shared.dev(.stats) { settings.examTop = f.goal } } label: {
                            actionLabel("將考前倒數的目標改為\(StudyAnalysis.range(f.goal))")
                        }
                        .buttonStyle(.press)
                    }
                }
            }
        } else {
            SectionBox(header: "考試進度預估", footer: "設定考試日期後，即可預估考前能學完多少單字。") {
                NavigationLink { DailyPlanSettings() } label: {
                    HStack {
                        Text("設定考試日期").foregroundStyle(Color.themeAccent)
                        Spacer(minLength: 8)
                        LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                    }
                    .sectionRow().contentShape(Rectangle())
                }
                .buttonStyle(.press)
            }
        }
    }

    // MARK: 弱點分析

    private func weakSection(_ a: StudyAnalysis) -> some View {
        SectionBox(header: "弱點分析", footer: "依近 \(StudyAnalysis.weakDays) 天的複習計算，不含第一次學習的新字。") {
            VStack(alignment: .leading, spacing: 0) {
                if !a.hasGroups {
                    Text("再多複習幾次，即可分析弱點。").foregroundStyle(.textSecondary).sectionRow()
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.weakest.map { "最弱：\($0.name)" } ?? "目前沒有明顯的弱點").font(.app(.title3, .bold))
                            Text((a.weakest.map { "答對率 \($0.accuracy)%，" } ?? "") + "整體答對率 \(a.accuracy ?? 0)%")
                                .font(.app(.subheadline)).foregroundStyle(.textSecondary).monospacedDigit()
                        }
                        ForEach([("依級數", a.byLevel), ("依詞性", a.byPos)].filter { !$0.1.isEmpty }, id: \.0) { title, groups in
                            Text(title).font(.app(.footnote, .semibold)).foregroundStyle(.textSecondary)
                            ForEach(groups) { g in
                                VStack(spacing: 6) {
                                    HStack {
                                        Text(g.name).font(.app(.subheadline, .semibold))
                                        Spacer()
                                        Text("答對率 \(g.accuracy)%").font(.app(.footnote, .semibold)).foregroundStyle(.textSecondary).monospacedDigit()
                                    }
                                    ProgressView(value: Double(g.good) / Double(g.answers)).tint(Color.themeAccent)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                    .padding(.vertical, 12)
                    if let w = a.weakest, !w.missed.isEmpty {
                        Divider()
                        Button { start(.weak, a) } label: { actionLabel("練習\(w.name)近期未答對的 \(w.missed.count) 個單字") }.buttonStyle(.press)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: 每週報告

    private func week(_ w: AdvancedStats.Week, _ stats: AdvancedStats) -> some View {
        let top = max(1, w.days.max() ?? 1)
        let end = Calendar.current.date(byAdding: .day, value: 6, to: w.start)!
        let day = Date.FormatStyle().month().day().locale(.zh)
        return VStack(alignment: .leading, spacing: 16) {
            OutlinedSegmentedPicker(selection: $last.animation(.easeOut(duration: 0.25)), options: [(false, "本週"), (true, "上週")])
            Text("\(w.start.formatted(day)) – \(end.formatted(day))").font(.app(.subheadline, .semibold)).foregroundStyle(.textSecondary)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(0..<7, id: \.self) { i in
                    let n = w.days[i]
                    VStack(spacing: 6) {
                        Text("\(n)").font(.app(.caption, .bold)).monospacedDigit().foregroundStyle(n > 0 ? Color.primary : .textTertiary)
                        RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                            .fill(n > 0 ? Color.themeAccent.opacity(n == top ? 1 : 0.55) : Color.secondary.opacity(0.18))
                            .frame(height: 6 + 74 * CGFloat(n) / CGFloat(top))
                        Text(["一", "二", "三", "四", "五", "六", "日"][i]).font(.app(.caption2, .bold)).foregroundStyle(.textSecondary)
                    }
                    .padding(.top, 74 - 74 * CGFloat(n) / CGFloat(top))   // 整欄固定一樣高，切換本週、上週時卡片不會忽高忽低
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("週\(["一", "二", "三", "四", "五", "六", "日"][i])，練了 \(n) 個單字")
                }
            }
            HStack(alignment: .top, spacing: 8) {
                number("\(w.words)", "單字")
                number(w.accuracy.map { "\($0)%" } ?? "—", "答對率")
                number("\(w.new)", "新學")
                number("\(w.active) 天", "有練習")
            }
            // 兩週的說明疊在一起、只顯示一句：高度取比較長的那句
            ZStack(alignment: .topLeading) {
                Text(stats.thisWeek.comparison(partial: true) ?? "本週尚未練習。").opacity(last ? 0 : 1).accessibilityHidden(last)
                Text(stats.lastWeek.comparison(partial: false) ?? "上週沒有練習紀錄。").opacity(last ? 1 : 0).accessibilityHidden(!last)
            }
            .font(.app(.subheadline)).foregroundStyle(.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func number(_ n: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(n).font(.app(.title3, .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.app(.caption, .semibold)).foregroundStyle(.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: 常錯字

    private func missedSection(_ missed: [AdvancedStats.Missed]) -> some View {
        let byTerm = Swift.Dictionary(words.map { ($0.term, $0) }, uniquingKeysWith: { a, _ in a })
        let rows = missed.compactMap { m in byTerm[m.term].map { (m, $0) } }
        return SectionBox(header: "常錯字", footer: "近 \(AdvancedStats.missedDays) 天答「不會」至少 \(AdvancedStats.missedMin) 次的單字。") {
            VStack(spacing: 0) {
                if rows.isEmpty {
                    Text("目前沒有常錯的單字。").foregroundStyle(.textSecondary).sectionRow().frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(rows, id: \.0.id) { m, w in
                    if m != rows.first?.0 { Divider() }
                    Button { detail = w } label: {
                        HStack(spacing: 8) {
                            Text(w.term).font(.app(.headline)).foregroundStyle(.primary).lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
                            Text(w.primaryMeaning).font(.app(.subheadline)).foregroundStyle(.textSecondary).lineLimit(1)
                            Spacer(minLength: 8)
                            Text("錯 \(m.count) 次").font(.app(.subheadline, .semibold)).foregroundStyle(Color.againInk).monospacedDigit().fixedSize()
                            LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                        }
                        .sectionRow().contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                }
                if !rows.isEmpty {
                    Divider()
                    Button { practice = StudyRequest(title: "常錯字", words: rows.map(\.1)) } label: {
                        HStack { Text("練習這 \(rows.count) 個單字").foregroundStyle(Color.themeAccent); Spacer() }
                            .sectionRow().contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                }
            }
        }
    }

    // MARK: 涵蓋率

    private func coverage(_ s: AdvancedStats) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(AdvancedStats.Coverage.percent(s.learned, s.total))%").font(.app(size: 40, .bold)).monospacedDigit()
                Text("學過 \(s.learned) / \(s.total) 個單字").font(.app(.subheadline)).foregroundStyle(.textSecondary).monospacedDigit()
            }
            ForEach(s.coverage) { c in
                VStack(spacing: 6) {
                    HStack {
                        Text(levelLabel(c.level)).font(.app(.subheadline, .semibold))
                        Spacer()
                        Text("\(c.learned) / \(c.total)・\(c.percent)%").font(.app(.footnote, .semibold)).foregroundStyle(.textSecondary).monospacedDigit()
                    }
                    ProgressView(value: c.total == 0 ? 0 : Double(c.learned) / Double(c.total)).tint(Color.themeAccent)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
