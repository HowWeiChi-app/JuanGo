import SwiftUI
import SwiftData

// 進階統計（捲字 Pro）：每週報告、常錯字、學測詞彙涵蓋率。Android 的在 advanced_stats.dart，算法和文字兩邊要一樣。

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
    ///   - learnedTerms: 學過（答對過一次）的單字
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

struct AdvancedStatsView: View {
    @Query private var words: [Word]
    @Query(sort: \ReviewLog.date) private var logs: [ReviewLog]
    @State private var stats: AdvancedStats?
    @State private var last = false
    @State private var detail: Word?
    @State private var practice: StudyRequest?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let stats {
                    SectionBox(header: "每週報告", verticalPadding: 16) { week(last ? stats.lastWeek : stats.thisWeek) }
                    missedSection(stats.missed)
                    SectionBox(header: "學測詞彙涵蓋率", footer: "依大考中心《高中英文參考詞彙表》第 1 至 6 級計算，答對過一次即計入。", verticalPadding: 16) { coverage(stats) }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .themedBackground(title: "進階統計")
        .navigationTitle("進階統計")
        // 練完、同步進來新紀錄才重算，不是每次重畫都掃一遍
        .task(id: "\(logs.count)|\(words.count)|\(ProStore.shared.dev(.stats))") { stats = AdvancedStats(logs: logs, words: words) }
        .sheet(item: $detail) { WordDetailSheet(word: $0) }
        .fullScreenCover(item: $practice) { StudyFlow(request: $0) }
    }

    // MARK: 每週報告

    private func week(_ w: AdvancedStats.Week) -> some View {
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
            if let c = w.comparison(partial: !last) {
                Text(c).font(.app(.subheadline)).foregroundStyle(.textSecondary)
            } else {
                Text(last ? "上週沒有練習紀錄。" : "本週尚未練習。").font(.app(.subheadline)).foregroundStyle(.textSecondary)
            }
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
