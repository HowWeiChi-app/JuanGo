import Foundation

// 進階分析（捲字 Pro）的算法：學習建議、考試進度預估、弱點。全部用手機裡的作答紀錄算，不問 AI。
// Android 的在 study_analysis.dart，算法和文字兩邊要一樣。

struct StudyAnalysis {
    /// 要準備的考試：範圍是大考第 1 至 top 級。`need`：目標是第 1 至 n 級時每天要幾個新字，
    /// 由考前倒數（ExamPlan）算好傳進來，兩個畫面的數字才會一樣；超過 100 個的記 101
    struct Exam: Equatable { var name: String, top: Int, days: Int, need: [Int: Int] }

    /// 照近 14 天學新字的速度，考前學得完多少
    struct Forecast {
        var exam: Exam
        var learned = 0, total = 0
        /// 近 14 天（剛開始用的人從第一次練習算起）新學會幾個字、一共幾天；不到 3 天不預估
        var recent = 0, span = 0
        /// 考前學得完的範圍（第 1 至幾級）和每天幾個新字，都學不完是 0；`from` 是還沒學完的最低一級
        var from = 1, goal = 0, perDay = 0

        /// 能學新字的天數：最後兩週只複習，和考前倒數（ExamPlan）一樣
        var studyDays: Int { max(0, exam.days - StudyAnalysis.reviewDays) }
        var known: Bool { span >= StudyAnalysis.minSpan }
        var predicted: Int { min(total, learned + (span == 0 ? 0 : recent * studyDays / span)) }
        /// 每天新學幾個；有學但不到 1 個算 1
        var pace: Int { recent == 0 || span == 0 ? 0 : max(1, Int((Double(recent) / Double(span)).rounded())) }
        /// 全部學完每天要幾個；超過 100 個是 101
        var needed: Int { exam.need[exam.top] ?? 0 }
        /// 每天學到上限 100 個也學不完
        var tooLate: Bool { needed > 100 }
        /// 值得改成比較小的目標：時間不夠，或照近期速度跟不上
        var suggests: Bool { goal > 0 && goal < exam.top && (known || tooLate) }
        var finished: Bool { learned >= total }
    }

    /// 一類單字的複習結果
    struct Group: Identifiable, Equatable {
        var level: String?, pos: String?
        var answers = 0, good = 0
        /// 練過幾個不同的字
        var words = 0
        /// 錯越多越前面，最多 20 個
        var missed: [String] = []
        var id: String { name }
        var name: String { (level.map { "第\($0)級" } ?? "") + (pos.flatMap { StudyAnalysis.posNames[$0] } ?? "") }
        var accuracy: Int { StudyAnalysis.percent(good, answers) }
    }

    enum Action: Equatable { case due, weak }
    struct Advice: Equatable { var text: String; var action: Action? = nil }

    static let reviewDays = 14, paceDays = 14, minSpan = 3
    /// 弱點看近 60 天的複習；一類至少 10 次作答、5 個字才列；比整體低 5% 以上、多錯 3 題以上才算弱
    static let weakDays = 60, minAnswers = 10, minWords = 5, weakGap = 5, minExtra = 3.0, practiceMax = 20, dueMany = 30
    static let levels = ["1", "2", "3", "4", "5", "6"]
    static let posOrder = ["n.", "v.", "adj.", "adv."]
    static let posNames = ["n.": "名詞", "v.": "動詞", "adj.": "形容詞", "adv.": "副詞"]

    /// 沒開考前倒數、考試日期已過時是 nil
    var forecast: Forecast?
    var answers = 0, good = 0
    var byLevel: [Group] = [], byPos: [Group] = []
    var weakest: Group?
    var advice: [Advice] = []
    /// 有任何一類的資料夠多，可以談弱點
    var hasGroups: Bool { !byLevel.isEmpty || !byPos.isEmpty }
    var accuracy: Int? { answers == 0 ? nil : Self.percent(good, answers) }

    static func percent(_ n: Int, _ of: Int) -> Int { of == 0 ? 0 : Int((Double(n) * 100 / Double(of)).rounded()) }
    static func range(_ top: Int) -> String { "第 1 至 \(top) 級" }

    typealias Log = (term: String, date: Date, result: Int, wasNew: Bool)
    typealias Info = (word: String, level: String, pos: String)

    /// - Parameters:
    ///   - learned: 學過（練過一次）的單字
    ///   - totals: 第 1 至 6 級各有幾個字
    ///   - info: 查單字的原形、級數和詞性；字典裡沒有就回 nil
    init(logs: [Log], learned: [String], saved: Set<String>, due: Int, exam: Exam?, totals: [String: Int],
         info find: (String) -> Info?, now: Date = .now, calendar cal: Calendar = .current) {
        let today = cal.startOfDay(for: now)
        func ago(_ n: Int) -> Date { cal.date(byAdding: .day, value: -n, to: today)! }

        var seen: [String: Info?] = [:]
        func info(_ t: String) -> Info? {
            if let i = seen[t] { return i }
            let i = find(t); seen[t] = .some(i); return i
        }

        forecast = exam.map { exam in
            let inRange = Set(Self.levels.prefix(max(1, exam.top)))
            var known: [String: Set<String>] = [:]
            for t in learned { if let i = info(t), inRange.contains(i.level) { known[i.level, default: []].insert(i.word) } }
            var f = Forecast(exam: exam)
            f.total = inRange.reduce(0) { $0 + (totals[$1] ?? 0) }
            f.learned = known.values.reduce(0) { $0 + $1.count }
            if let first = logs.map(\.date).min(), first <= now {
                f.span = min(Self.paceDays, (cal.dateComponents([.day], from: cal.startOfDay(for: first), to: today).day ?? 0) + 1)
            }
            var fresh = Set<String>()
            for l in logs where l.wasNew && l.date >= ago(Self.paceDays - 1) && l.date <= now {
                if let i = info(l.term), known[i.level]?.contains(i.word) == true { fresh.insert(i.word) }
            }
            f.recent = fresh.count
            Self.plan(&f, left: Self.levels.prefix(max(1, exam.top)).map { (totals[$0] ?? 0) - (known[$0]?.count ?? 0) })
            return f
        }

        // 弱點：第一次學的新字答不出來是正常的，不算
        struct Tally { var answers = 0, good = 0; var words = Set<String>(); var missed: [String: (n: Int, last: Date)] = [:] }
        var tally: [String: Tally] = [:]
        for l in logs where !l.wasNew && l.date >= ago(Self.weakDays - 1) && l.date <= now {
            guard let i = info(l.term) else { continue }
            answers += 1
            if l.result == 2 { good += 1 }
            let level = Self.levels.contains(i.level) ? i.level : ""
            let main = i.pos.split(separator: "/").first.map(String.init) ?? "", pos = Self.posNames[main] == nil ? "" : main
            for key in Set(["\(level)|", "|\(pos)", "\(level)|\(pos)"]) {
                var t = tally[key] ?? Tally()
                t.answers += 1; t.words.insert(i.word)
                if l.result == 2 { t.good += 1 }
                else if saved.contains(l.term) { let m = t.missed[l.term]; t.missed[l.term] = ((m?.n ?? 0) + 1, max(m?.last ?? .distantPast, l.date)) }
                tally[key] = t
            }
        }
        func group(_ level: String?, _ pos: String?) -> Group? {
            guard let t = tally["\(level ?? "")|\(pos ?? "")"], t.answers >= Self.minAnswers, t.words.count >= Self.minWords else { return nil }
            let missed = t.missed.sorted { a, b in
                a.value.n != b.value.n ? a.value.n > b.value.n : a.value.last != b.value.last ? a.value.last > b.value.last : a.key < b.key
            }
            return Group(level: level, pos: pos, answers: t.answers, good: t.good, words: t.words.count, missed: missed.prefix(Self.practiceMax).map(\.key))
        }
        byLevel = Self.levels.compactMap { group($0, nil) }
        byPos = Self.posOrder.compactMap { group(nil, $0) }
        // 比整體多錯最多題的那一類；先看「級數＋詞性」，資料不夠細才看單一級數或詞性
        let overall = answers == 0 ? 0 : Double(good) / Double(answers)
        func worst(_ groups: [Group]) -> Group? {
            var best: (Group, Double)?
            for g in groups where !g.missed.isEmpty && Self.percent(good, answers) - g.accuracy >= Self.weakGap {
                let extra = overall * Double(g.answers) - Double(g.good)
                if extra >= Self.minExtra - 1e-9, extra > (best?.1 ?? 0) + 1e-9 { best = (g, extra) }
            }
            return best?.0
        }
        weakest = worst(Self.levels.flatMap { l in Self.posOrder.compactMap { group(l, $0) } }) ?? worst(byLevel + byPos)
        advice = Self.advise(forecast, weakest, due: due, enough: hasGroups)
    }

    /// 考前學得完的範圍：每天的新字不超過平常的 1.5 倍（至少 20、最多 100 個）
    static func plan(_ f: inout Forecast, left: [Int]) {
        guard let first = left.firstIndex(where: { $0 > 0 }) else { return }
        f.from = first + 1
        guard f.studyDays > 0 else { return }
        let limit = min(100, max(20, f.span == 0 ? 0 : (f.recent * 3 + f.span * 2 - 1) / (f.span * 2)))
        // 考前倒數的目標最少是第 1 至 2 級；已經學完的範圍不必再當目標
        for top in stride(from: left.count, to: max(1, first), by: -1) {
            if let n = f.exam.need[top], n <= limit { f.goal = top; f.perDay = n; return }
        }
    }

    static func advise(_ f: Forecast?, _ weak: Group?, due: Int, enough: Bool) -> [Advice] {
        if let f, f.exam.days == 0 { return [Advice(text: "今天就是\(f.exam.name)，請放鬆心情。")] }
        var list: [Advice] = []
        if let f, f.studyDays == 0 {
            let left = "距\(f.exam.name)還有 \(f.exam.days) 天，"
            list.append(due > 0 ? Advice(text: left + "請先複習到期的 \(due) 個單字，暫停學習新字。", action: .due)
                                : Advice(text: left + "請以複習為主，暫停學習新字。"))
        } else if due >= dueMany {
            list.append(Advice(text: "有 \(due) 個單字待複習，請先複習，再學習新字。", action: .due))
        }
        if let weak {
            list.append(Advice(text: "「\(weak.name)」是目前最弱的部分，請練習近期未答對的 \(weak.missed.count) 個單字。", action: .weak))
        }
        if let f, f.studyDays > 0, !f.finished {
            let all = range(f.exam.top), goal = "建議改以\(range(f.goal))為目標，每天新學 \(f.perDay) 個單字。"
            let text = if f.goal == f.exam.top || (!f.known && !f.tooLate) { "每天新學 \(f.needed) 個單字，即可在考前兩週學完\(all)。" }
                else if f.tooLate { "剩餘時間不足以學完\(all)，" + (f.goal > 0 ? goal : "請從第 \(f.from) 級開始學習。") }
                else if f.goal > 0 { "依近期速度難以學完\(all)，" + goal }
                else { "每天需新學 \(f.needed) 個單字才能學完\(all)，請從第 \(f.from) 級開始學習。" }
            list.append(Advice(text: text))
        }
        if list.isEmpty { list.append(Advice(text: enough ? "目前沒有明顯的弱點，請維持每天練習。" : "再多複習幾次，即可分析弱點。")) }
        return list
    }
}
