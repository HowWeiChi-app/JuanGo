import SwiftUI
import SwiftData
import AVFoundation
import UserNotifications

// MARK: - SwiftData models

@Model final class Word {
    @Attribute(.unique) var term: String
    var ipa: String
    var pos: String
    var meanings: [String]
    var definition: String
    var example: String
    var exampleZh: String
    var cefr: String
    /// 0 = never studied, 1...5 = mastery level
    var srsLevel: Int
    var dueDate: Date?
    var lastReviewed: Date?
    var addedAt: Date
    var favorite: Bool
    var inMyWords: Bool
    var reviewCount: Int
    /// added from an exam's missed words, so it doesn't count toward the free 1,000
    var fromExam: Bool = false
    /// 對照字選的那個意思（juango_senses.sense_id，例如 record_v）；一般字是 nil
    var senseID: String? = nil
    var lists: [WordList] = []

    init(entry: DictEntry, meanings: [String]? = nil) {
        term = entry.w
        ipa = entry.ipa
        pos = entry.pos
        self.meanings = meanings ?? entry.zh
        definition = entry.def
        example = entry.ex
        exampleZh = entry.exZh
        cefr = entry.lv
        srsLevel = 0
        addedAt = .now
        favorite = false
        inMyWords = true
        reviewCount = 0
        senseID = entry.sense
    }

    var primaryMeaning: String { meanings.first ?? "—" }
    var meaningLine: String { meanings.joined(separator: " · ") }
    /// 還讀得到。同步或登出把字刪掉後，列表可能比 @Query 早一拍重畫；讀已刪除的字會直接崩潰，列要先問這個
    var isLive: Bool { modelContext != nil && !isDeleted }
    var isNew: Bool { srsLevel == 0 }
    var isDue: Bool { !isNew && (dueDate ?? .distantPast) <= .now }
    var isMastered: Bool { srsLevel >= 5 }

    func resetProgress() { srsLevel = 0; dueDate = nil; lastReviewed = nil; reviewCount = 0 }
}

@Model final class WordList {
    var name: String
    var createdAt: Date
    @Relationship(deleteRule: .nullify, inverse: \Word.lists) var words: [Word] = []
    /// the 資料夾 it is filed in; "" for none. A folder exists as long as a list is in it.
    var folder: String = ""
    /// when `folder` was last changed, so a sync keeps the newer choice
    var folderAt: Date?
    init(name: String) { self.name = name; createdAt = .now }
}

@Model final class ReviewLog {
    var term: String
    var date: Date
    /// 0 again, 1 unsure, 2 good
    var result: Int
    var wasNew: Bool
    /// 答錯時選了或拼成哪個英文字，給 AI 錯因分析用。只留在這支手機，不進備份和同步
    var answer: String?
    init(term: String, result: Int, wasNew: Bool, answer: String? = nil) {
        self.term = term; self.result = result; self.wasNew = wasNew; self.answer = answer; date = .now
    }
}

// MARK: - Built-in dictionary

nonisolated struct DictEntry: Codable, Hashable, Identifiable, Sendable {
    var w: String
    var ipa: String
    var pos: String
    var zh: [String]
    var def: String
    var ex: String
    var exZh: String
    /// 另一句例句（tools/examples/claude另一句.py）：換一句優先換成它
    var ex2: String? = nil
    var ex2Zh: String? = nil
    /// 大考中心 level "1"..."6"
    var lv: String
    /// spelling variants / short forms (e.g. phone for telephone)
    var alt: [String]? = nil
    /// word lists the word belongs to besides the 大考 levels: "elem" 國中小 1200, "toeic", "ielts", "toefl"
    var tags: [String]? = nil
    /// up to 3 similar words (tools/similar): shared meanings first, then near neighbours in meaning
    var sim: [String]? = nil
    /// 對照字的意思（juango_senses.sense_id）；nil 表示一般字
    var sense: String? = nil
    var id: String { w }
    /// "v./(n.)" -> ["v.", "n."]
    var posTags: [String] { pos.split(separator: "/").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "() ")) } }

    static func custom(_ term: String, meaning: String) -> DictEntry {
        DictEntry(w: term.lowercased(), ipa: "", pos: "", zh: meaning.isEmpty ? [] : [meaning],
                  def: "", ex: "", exZh: "", lv: "—")
    }
}

nonisolated enum Deck: String, CaseIterable, Identifiable {
    case recommended = "為您精選", basic = "基礎 2000", middle = "進階 4000", advanced = "學測 6000+"
    case elementary = "國中小 1200", toeic = "多益 TOEIC", ielts = "雅思 IELTS", toefl = "托福 TOEFL"
    var id: String { rawValue }
    var subtitle: String {
        switch self {
        case .recommended: "依您的程度推薦"
        case .basic: "大考詞彙第 1–2 級"
        case .middle: "大考詞彙第 3–4 級"
        case .advanced: "大考詞彙第 5–6 級"
        case .elementary: "教育部國中小基本字彙"
        case .toeic: "職場與生活常用字"
        case .ielts: "雅思考試常見字"
        case .toefl: "托福考試常見字"
        }
    }
    var levels: [String] {
        switch self {
        case .recommended: examLevels
        case .basic: ["1", "2"]
        case .middle: ["3", "4"]
        case .advanced: ["5", "6"]
        default: []
        }
    }
    /// the `DictEntry.tags` value of a word-list deck
    var tag: String? {
        switch self {
        case .elementary: "elem"
        case .toeic: "toeic"
        case .ielts: "ielts"
        case .toefl: "toefl"
        default: nil
        }
    }
    func contains(_ e: DictEntry) -> Bool {
        if let tag { return e.tags?.contains(tag) ?? false }
        return levels.contains(e.lv)
    }
    /// 大考 decks, then the school / test-prep word lists
    static var examDecks: [Deck] { [.basic, .middle, .advanced] }
    static var testDecks: [Deck] { [.elementary, .toeic, .ielts, .toefl] }
}

/// 大考中心《高中英文參考詞彙表》levels.
nonisolated let examLevels = ["1", "2", "3", "4", "5", "6"]
func levelLabel(_ lv: String) -> String { examLevels.contains(lv) ? "第\(lv)級" : lv }
/// Words saved before the 7000-word list used CEFR levels.
let cefrToExam = ["A1": "1", "A2": "2", "B1": "3", "B2": "4", "C1": "5", "C2": "6"]

nonisolated enum Dictionary_ {
    static let all: [DictEntry] = {
        guard let url = Bundle.main.url(forResource: "words", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([DictEntry].self, from: data) else { return [] }
        return ContentPatch.downloaded?.apply(to: list) ?? list
    }()
    private static let index: [String: DictEntry] = {
        var m = [String: DictEntry]()
        for e in all { m[e.w.lowercased()] = m[e.w.lowercased()] ?? e }
        for e in all { for a in e.alt ?? [] where m[a.lowercased()] == nil { m[a.lowercased()] = e } }
        return m
    }()
    private static let irregular = ["went": "go", "gone": "go", "was": "be", "were": "be", "been": "be", "is": "be", "are": "be",
        "had": "have", "has": "have", "did": "do", "does": "do", "done": "do", "made": "make", "said": "say", "took": "take",
        "taken": "take", "came": "come", "saw": "see", "seen": "see", "got": "get", "gotten": "get", "gave": "give", "given": "give",
        "knew": "know", "known": "know", "thought": "think", "told": "tell", "found": "find", "left": "leave", "felt": "feel",
        "brought": "bring", "bought": "buy", "began": "begin", "begun": "begin", "kept": "keep", "held": "hold", "wrote": "write",
        "written": "write", "stood": "stand", "heard": "hear", "meant": "mean", "met": "meet", "ran": "run", "paid": "pay",
        "sat": "sit", "spoke": "speak", "spoken": "speak", "led": "lead", "grew": "grow", "grown": "grow", "lost": "lose",
        "fell": "fall", "fallen": "fall", "sent": "send", "built": "build", "understood": "understand", "drew": "draw",
        "broke": "break", "broken": "break", "spent": "spend", "rose": "rise", "drove": "drive", "driven": "drive", "ate": "eat",
        "eaten": "eat", "chose": "choose", "chosen": "choose", "wore": "wear", "worn": "wear", "children": "child", "men": "man",
        "women": "woman", "people": "person", "feet": "foot", "teeth": "tooth", "mice": "mouse", "better": "good", "best": "good",
        "worse": "bad", "worst": "bad", "taught": "teach", "caught": "catch", "fought": "fight", "flew": "fly", "slept": "sleep",
        "threw": "throw", "thrown": "throw", "sold": "sell", "won": "win", "sang": "sing", "swam": "swim", "drank": "drink",
        "lives": "life", "leaves": "leaf", "wives": "wife", "knives": "knife", "halves": "half", "shelves": "shelf", "wolves": "wolf",
        "thieves": "thief", "loaves": "loaf", "geese": "goose", "data": "datum", "criteria": "criterion", "phenomena": "phenomenon",
        "analyses": "analysis", "crises": "crisis", "hid": "hide", "hidden": "hide", "lay": "lie", "lain": "lie", "laid": "lay",
        "rode": "ride", "ridden": "ride", "shook": "shake", "shaken": "shake", "stole": "steal", "stolen": "steal", "struck": "strike",
        "swore": "swear", "sworn": "swear", "tore": "tear", "torn": "tear", "woke": "wake", "woken": "wake", "wove": "weave",
        "bent": "bend", "bled": "bleed", "bred": "breed", "dealt": "deal", "dug": "dig", "fed": "feed", "fled": "flee", "hung": "hang",
        "lent": "lend", "lit": "light", "sought": "seek", "shot": "shoot", "slid": "slide", "spun": "spin", "stuck": "stick",
        "stung": "sting", "swept": "sweep", "swung": "swing", "wept": "weep", "wound": "wind", "arose": "arise", "arisen": "arise",
        "forgot": "forget", "forgotten": "forget", "forgave": "forgive", "forgiven": "forgive", "froze": "freeze", "frozen": "freeze",
        "mistook": "mistake", "mistaken": "mistake", "overcame": "overcome", "withdrew": "withdraw", "withdrawn": "withdraw",
        "became": "become", "goes": "go", "lying": "lie", "drawn": "draw", "aging": "age", "ageing": "age", "using": "use",
        "rang": "ring", "rung": "ring", "sank": "sink", "sunk": "sink", "rebuilt": "rebuild", "swollen": "swell", "blew": "blow",
        "blown": "blow", "woven": "weave", "shown": "show", "crept": "creep", "risen": "rise", "going": "go", "doing": "do",
        "clung": "cling", "misled": "mislead", "forbidden": "forbid", "forbade": "forbid", "beaten": "beat", "bitten": "bite", "dying": "die",
        "burnt": "burn", "knelt": "kneel", "oxen": "ox", "fishermen": "fisherman", "shone": "shine", "flung": "fling", "fully": "full",
        "tying": "tie", "overthrew": "overthrow", "overthrown": "overthrow", "undertook": "undertake", "undertaken": "undertake", "underwent": "undergo", "undergone": "undergo",
        "foresaw": "foresee", "outgrew": "outgrow", "stank": "stink", "shrank": "shrink", "shrunk": "shrink", "sprang": "spring", "sprung": "spring",
        "strode": "stride", "trodden": "tread", "trod": "tread", "wrung": "wring", "spilt": "spill", "spelt": "spell", "learnt": "learn",
        "leapt": "leap", "leant": "lean", "dreamt": "dream", "flown": "fly", "sung": "sing", "swum": "swim", "begot": "beget",
        "scarves": "scarf", "wharves": "wharf", "selves": "self", "hypotheses": "hypothesis", "diagnoses": "diagnosis", "theses": "thesis",
        "oases": "oasis", "fungi": "fungus", "cacti": "cactus", "nuclei": "nucleus", "stimuli": "stimulus", "firemen": "fireman", "policemen": "policeman",
        "businessmen": "businessman", "salesmen": "salesman", "worshipped": "worship", "travelled": "travel", "travelling": "travel", "picnicking": "picnic", "panicked": "panic",
        "mimicked": "mimic", "craftsmen": "craftsman", "grandchildren": "grandchild", "bookshelves": "bookshelf", "passersby": "passerby", "hooves": "hoof"]

    private static let byMeaning: [String: [DictEntry]] = {
        var m: [String: [DictEntry]] = [:]
        for e in all { for z in e.zh { m[z, default: []].append(e) } }
        return m
    }()

    /// 同義字: other list words that share a Chinese meaning, same part of speech first.
    static func synonyms(of term: String, meanings: [String], pos: String, limit: Int = 4) -> [DictEntry] {
        let tags = Set(pos.split(separator: "/").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "() ")) })
        var score: [String: (e: DictEntry, n: Int)] = [:]
        for z in meanings { for e in byMeaning[z] ?? [] where e.w != term { score[e.w, default: (e, 0)].n += 1 } }
        return score.values.sorted { a, b in
            let pa = tags.isDisjoint(with: a.e.posTags) ? 0 : 1, pb = tags.isDisjoint(with: b.e.posTags) ? 0 : 1
            return (pa, a.n, b.e.w) > (pb, b.n, a.e.w)
        }.prefix(limit).map(\.e)
    }

    /// 相似字詞 for a word: the precomputed list, else the words that share a Chinese meaning.
    static func similar(to term: String, meanings: [String], pos: String, limit: Int = 3) -> [DictEntry] {
        let listed = (lookup(term)?.sim ?? []).compactMap(lookup).filter { $0.w.lowercased() != term.lowercased() }
        return Array((listed.isEmpty ? synonyms(of: term, meanings: meanings, pos: pos, limit: limit) : listed).prefix(limit))
    }

    private static let meaningStopChars: Set<Character> = Set("的地得之一不人事物者使於為在了有與和或到著…()（） 、，；")

    /// Picks the Chinese meaning of `candidate` that best matches `meanings` (for synonym/similar chips),
    /// instead of blindly showing `candidate.zh.first` (e.g. `calibre` -> `才幹` for `ability`, not `口徑`).
    static func matchingMeaning(of candidate: DictEntry, for meanings: [String]) -> String {
        guard let first = candidate.zh.first else { return "" }
        guard !meanings.isEmpty else { return first }
        let strip: (String) -> String = {
            $0.replacingOccurrences(of: #"[（(][^）)]*[）)]"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
        }
        let targets = meanings.map(strip).filter { !$0.isEmpty }
        let candidates = candidate.zh.map { (raw: $0, clean: strip($0)) }
        // 1. Exact match (prefer earliest meaning of the viewed word)
        for t in targets {
            if let hit = candidates.first(where: { $0.clean == t }) { return hit.raw }
        }
        // 2. Containment or shared CJK characters
        var bestScore = 0
        var bestText = first
        for c in candidates where !c.clean.isEmpty {
            let cChars = Set(c.clean).subtracting(meaningStopChars)
            var score = 0
            for (ti, t) in targets.enumerated() {
                let s: Int
                if c.clean.count >= 2, t.count >= 2, c.clean.contains(t) || t.contains(c.clean) {
                    s = 100 - ti
                } else {
                    let shared = cChars.intersection(Set(t).subtracting(meaningStopChars)).count
                    s = shared > 0 ? shared * 10 - ti : 0
                }
                if s > score { score = s }
            }
            if score > bestScore {
                bestScore = score
                bestText = c.raw
            }
        }
        return bestText
    }

    /// Every Chinese meaning in the dictionary, to tell a real word from an OCR slip.
    private static let allMeanings: String = all.flatMap(\.zh).joined(separator: "|")

    /// Fixes characters a word-list photo was misread with, against the dictionary's meanings for the
    /// same word: "(明令)蔡止" becomes "(明令)禁止" because 禁止 is one character away and 蔡止 is not a
    /// meaning anywhere in the dictionary. Meanings joined with 、 are split.
    static func repairMisread(_ meanings: [String], term: String) -> [String] {
        guard let e = lookup(term), e.w == term.lowercased() else { return meanings }
        var out: [String] = []
        for raw in meanings {
            let parts = e.zh.contains(raw) ? [raw] : raw.components(separatedBy: "、")
            for p in parts {
                var m = p.trimmingCharacters(in: .whitespaces)
                guard !m.isEmpty else { continue }
                // keep a leading note like (明令) and compare what follows it
                var note = ""
                if let r = m.range(of: #"^[(（][^)）]*[)）]\s*"#, options: .regularExpression) { note = String(m[r]); m = String(m[r.upperBound...]) }
                let core = Array(m)
                if core.count >= 2, !e.zh.contains(m), !allMeanings.contains(m),
                   let fix = e.zh.first(where: { z in
                       let a = Array(z)
                       return a.count == core.count && zip(a, core).filter { $0 != $1 }.count == 1
                   }) {
                    m = fix
                }
                let fixed = note + m
                if !out.contains(fixed) { out.append(fixed) }
            }
        }
        return out
    }

    static func lookup(_ term: String) -> DictEntry? {
        let t = term.lowercased().replacingOccurrences(of: "'", with: "’")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        if let e = index[t] ?? index[t.replacingOccurrences(of: "’", with: "'")] { return e }
        if let base = irregular[t], let e = index[base] { return e }
        if t.hasSuffix("ies"), let e = index[String(t.dropLast(3)) + "y"] { return e }
        if t.hasSuffix("ied"), let e = index[String(t.dropLast(3)) + "y"] { return e }
        // naive lemmatization for plurals / tenses
        for suffix in ["s", "es", "ed", "d", "ing", "ly", "er", "est"] where t.hasSuffix(suffix) && t.count > suffix.count + 2 {
            let stem = String(t.dropLast(suffix.count))
            if let e = index[stem] ?? index[stem + "e"] { return e }
            if let last = stem.last, stem.dropLast().last == last, let e = index[String(stem.dropLast())] { return e } // stopped, running
        }
        // heavily、gently、automatically、easier、busiest：只接受原形是形容詞的，supplier、skier 才不會變成 supply、sky
        for (suffix, cut, end) in [("ly", 1, "e"), ("ily", 3, "y"), ("ally", 4, ""), ("ier", 3, "y"), ("iest", 4, "y")] where t.hasSuffix(suffix) {
            if let e = index[String(t.dropLast(cut)) + end], e.pos.contains("adj") { return e }
        }
        return nil
    }


    /// 每個條目的小寫字頭，建一次：搜尋每打一個字都要比對，不要每次對一萬多個字做 lowercased()
    private static let lowered: [String] = all.map { $0.w.lowercased() }

    static func suggestions(for query: String, limit: Int = 8) -> [DictEntry] {
        let q = query.lowercased().trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        if q.unicodeScalars.contains(where: { $0.value > 0x2E80 }) {
            // 整個字等於的排前面，其次是意思裡含有的；夠 limit 個完全相符就不用再掃
            var exact: [DictEntry] = [], partial: [DictEntry] = []
            for e in all {
                if e.zh.contains(where: { $0 == q || $0 == q + "的" }) {
                    exact.append(e)
                    if exact.count >= limit { break }
                } else if partial.count < limit, e.zh.contains(where: { $0.contains(q) }) {
                    partial.append(e)
                }
            }
            return Array((exact + partial).prefix(limit))
        }
        var prefix: [DictEntry] = [], inner: [DictEntry] = []
        for (i, w) in lowered.enumerated() {
            if w.hasPrefix(q) { prefix.append(all[i]) }
            else if inner.count < limit, w.contains(q) { inner.append(all[i]) }
        }
        prefix.sort { $0.w.count < $1.w.count }
        return Array((prefix + inner).prefix(limit))
    }

    /// entries per level and per deck, built once (filtering 10k entries inside view bodies dropped frames)
    private static let byLevel: [String: [DictEntry]] = Dictionary(grouping: all, by: \.lv)
    static func entries(level: String) -> [DictEntry] { byLevel[level] ?? [] }
    private static let byDeck: [Deck: [DictEntry]] = Dictionary(uniqueKeysWithValues: Deck.allCases.map { d in (d, all.filter(d.contains)) })
    static func entries(deck: Deck) -> [DictEntry] { byDeck[deck] ?? [] }
    /// 首頁和查字要用的先建好，其他的（搜尋、出題）跟著；都在背景做（DictionaryLoad）
    static func load() { _ = (all.count, index.count, byLevel.count, byDeck.count) }
    static func loadRest() { _ = (lowered.count, byPos.count, phrases.count) }
    /// entries grouped by part of speech, for picking quiz distractors
    static let byPos: [String: [DictEntry]] = Dictionary(grouping: all.filter { !$0.zh.isEmpty }, by: \.pos)
    /// The few multi-word entries (ice cream, account for), kept apart so quizzes don't scan all 10k words for them.
    static let phrases: [DictEntry] = all.filter { $0.w.contains(" ") && !$0.zh.isEmpty }
}

// MARK: - Spaced repetition

enum Grade: Int { case again = 0, unsure = 1, good = 2 }

enum SRS {
    /// days until next review after reaching level n (index = level)
    static let intervals: [Double] = [0, 1, 2, 4, 7, 15, 30]

    static func apply(_ grade: Grade, to word: Word, now: Date = .now) {
        switch grade {
        case .good:
            let wasMastered = word.srsLevel >= 5
            word.srsLevel = min(5, word.srsLevel + 1)
            let days = wasMastered ? intervals[6] : intervals[word.srsLevel]
            word.dueDate = day(days, from: now)
        case .unsure:
            word.srsLevel = max(1, word.srsLevel)
            word.dueDate = day(1, from: now)
        case .again:
            word.srsLevel = max(1, word.srsLevel - 1)
            word.dueDate = now.addingTimeInterval(20 * 60)
        }
        word.lastReviewed = now
        word.reviewCount += 1
    }

    /// Reviews come due at the start of their day rather than at the exact time: a word studied at 10 pm
    /// is waiting the next morning instead of only from 10 pm on.
    private static func day(_ days: Double, from now: Date) -> Date {
        Calendar.current.startOfDay(for: now.addingTimeInterval(days * 86_400))
    }
}

// MARK: - Settings

@Observable final class AppSettings {
    static let shared = AppSettings()
    @ObservationIgnored private let d = UserDefaults.standard

    var onboarded: Bool { didSet { d.set(onboarded, forKey: "onboarded") } }
    /// past the opening animation and the sign-in offer (Welcome.swift)
    var welcomed: Bool { didSet { d.set(welcomed, forKey: "welcomed") } }
    var language: String { didSet { d.set(language, forKey: "language") } }
    var level: String { didSet { d.set(level, forKey: "level") } }
    /// 單字程度已經算到哪個學年（8 月 1 日換學年，記西元年）；0＝還沒記過。跟著備份走，兩支手機才不會各升一次
    var levelYear: Int { didSet { d.set(levelYear, forKey: "levelYear") } }

    static func schoolYear(_ now: Date) -> Int {
        // 不用 Calendar.current：手機設成民國曆時年份會不同
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: now)
        return c.month! >= 8 ? c.year! : c.year! - 1
    }

    /// 每年 8 月初單字程度自動提高一級，最高第 6 級。真的有提高才回傳新的程度。Android 的在 settings.dart，兩邊要一起改
    func raiseLevelForNewYear(now: Date = .now) -> String? {
        let year = Self.schoolYear(now), last = levelYear
        guard onboarded, year > last else { return nil }
        levelYear = year
        guard last > 0, let i = examLevels.firstIndex(of: level), i < examLevels.count - 1 else { return nil }
        level = examLevels[min(examLevels.count - 1, i + year - last)]
        return level
    }
    /// Set once all 18 questions of the level test are answered; online battles need it.
    var levelTested: Bool { didSet { d.set(levelTested, forKey: "levelTested") } }
    /// The server asked for the level test again (ranked battles); cleared once the new level is sent.
    var levelRetest: Bool { didSet { d.set(levelRetest, forKey: "levelRetest") } }
    var dailyGoal: Int { didSet { d.set(dailyGoal, forKey: "dailyGoal") } }
    var reminderOn: Bool { didSet { d.set(reminderOn, forKey: "reminderOn"); Reminders.sync(self) } }
    var reminderMinutes: Int { didSet { d.set(reminderMinutes, forKey: "reminderMinutes"); Reminders.sync(self) } }
    var reminderAsked: Bool { didSet { d.set(reminderAsked, forKey: "reminderAsked") } }
    var appearance: Int { didSet { d.set(appearance, forKey: "appearance") } }
    var fontStyle: Int { didSet { d.set(fontStyle, forKey: "fontStyle") } }
    var themeID: String { didSet { d.set(themeID, forKey: "themeID") } }
    var muted: Bool { didSet { d.set(muted, forKey: "muted") } }
    /// 自動唸單字: the one switch Settings and the Explore toolbar both flip (stored as `muted`, inverted)
    var autoSpeak: Bool { get { !muted } set { muted = !newValue } }
    /// 單字詳情也跟著靜音：探索頁關掉喇叭後，打開詳情不會又念出來
    var detailSpeaks: Bool { autoSpeak && detailAutoSpeak }
    var showTranslation: Bool { didSet { d.set(showTranslation, forKey: "showTranslation") } }
    var haptics: Bool { didSet { d.set(haptics, forKey: "haptics") } }
    var speechRate: Double { didSet { d.set(speechRate, forKey: "speechRate") } }
    var exploreTipsDone: Bool { didSet { d.set(exploreTipsDone, forKey: "exploreTipsDone") } }
    var studyRulesSeen: Bool { didSet { d.set(studyRulesSeen, forKey: "studyRulesSeen") } }
    var listShowMeaning: Bool { didSet { d.set(listShowMeaning, forKey: "listShowMeaning") } }
    var detailAutoSpeak: Bool { didSet { d.set(detailAutoSpeak, forKey: "detailAutoSpeak") } }
    var exploreShowIPA: Bool { didSet { d.set(exploreShowIPA, forKey: "exploreShowIPA") } }
    /// translate words the dictionary doesn't know with a language model (off by default: it's slow)
    var aiTranslate: Bool { didSet { d.set(aiTranslate, forKey: "aiTranslate") } }
    /// 同意把單字和例句要求送到第三方 AI（雲端 AI）；預設沒有同意
    var cloudAI: Bool { didSet { d.set(cloudAI, forKey: "cloudAI") } }
    /// 翻譯和例句優先用哪個 AI（WordTranslator.Provider 的名稱；空的＝自訂 API → Apple Intelligence → 雲端 AI）。只記在這支手機
    var aiFirst: String { didSet { d.set(aiFirst, forKey: "aiFirst") } }
    /// any OpenAI-compatible chat API; the key lives in the Keychain (APIKey)
    var apiBaseURL: String { didSet { d.set(apiBaseURL, forKey: "apiBaseURL") } }
    var apiModel: String { didSet { d.set(apiModel, forKey: "apiModel") } }
    /// 考前倒數: while on, the day's new-word goal comes from the exam date (ExamPlan) instead of `dailyGoal`
    var examOn: Bool { didSet { d.set(examOn, forKey: "examOn") } }
    var examName: String { didSet { d.set(examName, forKey: "examName") } }
    var examDate: Date { didSet { d.set(examDate.timeIntervalSince1970, forKey: "examDate") } }
    /// the highest 大考 level to finish before the exam (2, 4 or 6)
    var examTop: Int { didSet { d.set(examTop, forKey: "examTop") } }
    /// today's goal from the countdown, set by the home screen; nil when the countdown is off
    var examGoal: Int?
    /// the new words to learn today
    var goal: Int { examGoal ?? dailyGoal }

    init() {
        // 捲字 Dev 裝到別人手機測閃退（tools/tests/手機閃退測試.sh 以 -crashTest YES 開啟）：跳過初始設定、導覽和更新說明
        if DevPhrases.isDevBuild, d.bool(forKey: "crashTest") {
            for key in ["onboarded", "welcomed", "tourSeen"] { d.set(true, forKey: key) }
            if (d.string(forKey: "whatsNewSeen") ?? "").isEmpty { d.set(WhatsNew.stamp, forKey: "whatsNewSeen") }
        }
        // 字體順序改過一次（FontOrder）：只在第一次啟動時轉換已存的索引；新安裝沒有舊值，不轉換。
        // 讀取的是 App 自己的 plist 網域，不含 -fontStyle 這類啟動參數，截圖參數不會被轉換。
        if !d.bool(forKey: FontOrder.migratedKey) {
            let stored = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["fontStyle"] as? Int
            if let old = stored { d.set(FontOrder.fromOld(old), forKey: "fontStyle") }
            d.set(true, forKey: FontOrder.migratedKey)
        }
        d.register(defaults: ["language": "zh-Hant", "level": "3", "dailyGoal": 10, "reminderMinutes": 20 * 60,
                              "themeID": "phoenix", "fontStyle": 0, "aiTranslate": true, "showTranslation": true, "haptics": true,
                              "speechRate": 0.45, "listShowMeaning": true, "exploreShowIPA": true,
                              "apiBaseURL": "", "apiModel": "",
                              "examName": "學測", "examTop": 6])
        onboarded = d.bool(forKey: "onboarded")
        welcomed = d.bool(forKey: "welcomed")
        language = d.string(forKey: "language")!
        let storedLevel = d.string(forKey: "level")!
        level = cefrToExam[storedLevel] ?? storedLevel
        levelYear = d.integer(forKey: "levelYear")
        levelTested = d.bool(forKey: "levelTested")
        levelRetest = d.bool(forKey: "levelRetest")
        dailyGoal = d.integer(forKey: "dailyGoal")
        // 通知預設開啟（新安裝）。已經用過、沒設定過的人維持關，另外問一次（JuanGoApp 的 askReminders）
        reminderOn = d.object(forKey: "reminderOn") == nil ? !d.bool(forKey: "onboarded") : d.bool(forKey: "reminderOn")
        reminderMinutes = d.integer(forKey: "reminderMinutes")
        reminderAsked = d.bool(forKey: "reminderAsked")
        appearance = d.integer(forKey: "appearance")
        fontStyle = d.integer(forKey: "fontStyle")
        themeID = d.string(forKey: "themeID")!
        muted = d.bool(forKey: "muted")
        showTranslation = d.bool(forKey: "showTranslation")
        haptics = d.bool(forKey: "haptics")
        speechRate = d.double(forKey: "speechRate")
        exploreTipsDone = d.bool(forKey: "exploreTipsDone")
        studyRulesSeen = d.bool(forKey: "studyRulesSeen")
        listShowMeaning = d.bool(forKey: "listShowMeaning")
        detailAutoSpeak = d.bool(forKey: "detailAutoSpeak")
        exploreShowIPA = d.bool(forKey: "exploreShowIPA")
        aiTranslate = d.bool(forKey: "aiTranslate")
        cloudAI = d.bool(forKey: "cloudAI")
        aiFirst = d.string(forKey: "aiFirst") ?? ""
        // the old preset, written by a restored backup: gone unless the user saved a key to use it
        let preset = d.string(forKey: "apiBaseURL")!.contains("agnes-ai.com") && APIKey.value.isEmpty
        apiBaseURL = preset ? "" : d.string(forKey: "apiBaseURL")!
        apiModel = preset ? "" : d.string(forKey: "apiModel")!
        examOn = d.bool(forKey: "examOn")
        examName = d.string(forKey: "examName")!
        let stamp = d.double(forKey: "examDate")
        examDate = stamp > 0 ? Date(timeIntervalSince1970: stamp) : ExamPlan.defaultDate()
        examTop = d.integer(forKey: "examTop")
    }

    var theme: AppTheme {
        if let t = cachedTheme, t.id == themeID { return t }
        let t = AppTheme.all.first { $0.id == themeID } ?? AppTheme.all[0]
        cachedTheme = t
        return t
    }
    @ObservationIgnored private var cachedTheme: AppTheme?
    var colorScheme: ColorScheme? { appearance == 1 ? .light : appearance == 2 ? .dark : nil }
    /// 給可以切換外觀的視窗（設定）用：開著時改回「跟隨系統」，SwiftUI 不會清掉視窗上原本的深淺色，要直接指定系統目前的。
    /// 看螢幕的：切換的當下，場景回報的還是舊的
    var sheetScheme: ColorScheme {
        colorScheme ?? ((UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen.traitCollection.userInterfaceStyle == .dark ? .dark : .light)
    }
    /// nil for 手札: any design here would swap its English face back to the system font (order = AppFont.options)
    var fontDesign: Font.Design? { [.default, nil, .serif, .monospaced, .rounded][min(4, max(0, fontStyle))] }
    var reminderDate: Date {
        get { Calendar.current.date(bySettingHour: reminderMinutes / 60, minute: reminderMinutes % 60, second: 0, of: .now)! }
        set { let c = Calendar.current.dateComponents([.hour, .minute], from: newValue); reminderMinutes = c.hour! * 60 + c.minute! }
    }
    var reminderText: String { String(format: "%d:%02d", reminderMinutes / 60, reminderMinutes % 60) }
}

// MARK: - Exam countdown

/// 考前倒數: spreads the 大考 words not learned yet over the days left, keeping the last two weeks for review.
struct ExamPlan {
    static let reviewDays = 14
    static let names = ["學測", "分科測驗", "會考", "英檢", "多益"]
    let name: String
    let top: Int
    let daysLeft: Int
    /// target words not learned yet (new or not saved)
    let remaining: Int
    /// new words a day: 0 in the review weeks or once every target word is learned
    let perDay: Int
    /// more than 100 a day would be needed to finish, so the day is held at 100
    let capped: Bool
    /// 剛開 App、字典還在背景讀：剩幾天知道，字數還不知道（都是 0），畫面先留白
    let waiting: Bool
    var reviewOnly: Bool { daysLeft <= Self.reviewDays }

    /// nil when the countdown is off or the exam day has passed
    /// `goal`: 改算第 1 至幾級，不給就用設定裡的
    @MainActor init?(settings: AppSettings, words: [Word], newToday: Int, goal: Int? = nil) {
        guard settings.examOn else { return nil }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: settings.examDate)).day ?? -1
        guard days >= 0 else { return nil }
        waiting = !DictionaryLoad.shared.ready
        guard !waiting else {
            name = settings.examName; top = goal ?? settings.examTop; daysLeft = days
            remaining = 0; perDay = 0; capped = false
            return
        }
        let targets = Self.targets(top: goal ?? settings.examTop)
        let learned = words.count { !$0.isNew && targets.contains($0.term) }
        name = settings.examName
        top = goal ?? settings.examTop
        daysLeft = days
        remaining = max(0, targets.count - learned)
        // today's new words are added back, so the number doesn't drop as the day's words are learned
        let studyDays = days - Self.reviewDays
        let needed = studyDays > 0 ? Int((Double(remaining + newToday) / Double(studyDays)).rounded(.up)) : 0
        perDay = min(100, needed)
        capped = needed > 100
    }

    @MainActor private static var cache: (top: Int, terms: Set<String>)?
    @MainActor static func targets(top: Int) -> Set<String> {
        if let c = cache, c.top == top { return c.terms }
        let terms = Set((1...max(1, top)).flatMap { Dictionary_.entries(level: String($0)) }.map { $0.w.lowercased() })
        cache = (top, terms)
        return terms
    }

    /// Target words not saved yet, the easier levels first, shuffled within a level.
    func pool(excluding have: Set<String>) -> [DictEntry] {
        (1...max(1, top)).flatMap { Dictionary_.entries(level: String($0)).filter { !have.contains($0.w.lowercased()) }.shuffled() }
    }

    /// 20 January next, roughly when 學測 is held, until a date is picked
    static func defaultDate() -> Date {
        let cal = Calendar.current
        let now = Date.now
        var c = DateComponents(year: cal.component(.year, from: now), month: 1, day: 20)
        if let d = cal.date(from: c), d > now { return d }
        c.year! += 1
        return cal.date(from: c) ?? now
    }
}

/// Whether the system is blocking our notifications, so the settings pages can say so.
@Observable final class NotificationAccess {
    static let shared = NotificationAccess()
    private(set) var denied = false

    func refresh() async {
        denied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }
}

enum Reminders {
    /// One notification for each of the next two weeks instead of a single repeating one, so today's can be
    /// left out once the day's practice is done: a reminder after you've already studied is just noise.
    /// Re-scheduled every time the app goes to the background, so the two weeks keep rolling forward.
    /// `dueDates`: when the studied words come due, to say how many are waiting that day.
    static func sync(_ s: AppSettings, studiedToday: Bool = false, dueDates: [Date] = []) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["daily"] + (0..<14).map { "day\($0)" })
        guard s.reminderOn, s.onboarded else { return }   // 導覽做完才問系統的通知權限
        let minutes = s.reminderMinutes
        Task {
            let ok = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            await Push.shared.refresh()   // 剛允許的話，公告也要登記
            guard ok else { return }
            let cal = Calendar.current, today = cal.startOfDay(for: .now)
            for d in 0..<14 {
                guard let day = cal.date(byAdding: .day, value: d, to: today),
                      let at = cal.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day) else { continue }
                if d == 0, studiedToday || at <= .now { continue }
                let content = UNMutableNotificationContent()
                content.title = "單字複習提醒"
                let end = cal.date(byAdding: .day, value: 1, to: day) ?? day
                let due = dueDates.count { $0 < end }
                content.body = due > 0 ? "今日有 \(due) 個單字到期，建議撥幾分鐘完成複習，以鞏固記憶。"
                                       : "建議撥幾分鐘複習今日到期的單字，以鞏固記憶。"
                content.sound = .default
                let when = cal.dateComponents([.year, .month, .day, .hour, .minute], from: at)
                try? await center.add(UNNotificationRequest(identifier: "day\(d)", content: content,
                                                            trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
            }
        }
    }
}

// MARK: - Theme

struct AppTheme: Identifiable, Hashable {
    let id: String
    let name: String
    let accentHex: UInt32
    let bgHex: UInt32

    /// 深色模式把強調色往白色提亮的比例：全部主題在頁底與卡面上都要有 4.5:1 的對比
    /// （琥珀本來就夠亮；石墨本色最暗，要提得更多）。
    private var darkLift: CGFloat { id == "amber" ? 0.38 : (id == "graphite" ? 0.55 : 0.46) }
    /// In dark mode the accent is lifted towards white so it stays readable on the dark paper.
    var accent: Color {
        Color(UIColor { t in
            let base = UIColor(Color(hex: accentHex))
            return t.userInterfaceStyle == .dark ? base.mix(with: .white, by: darkLift) : base
        })
    }
    /// Swatch paper colour, only used to preview the theme in the theme picker.
    var swatch: Color { Color(hex: bgHex) }
    /// Page paper: a faint wash of the theme's own hue (light: almost white, dark: deep tinted night).
    var background: Color { Self.tones(for: self).background }
    /// Section surface: the same hue one step deeper than the page, so stacks read as pressed-in
    /// blocks of colour instead of white cards (light and dark both go darker).
    var section: Color { Self.tones(for: self).section }

    /// Built once per theme: a fresh dynamic UIColor on every access made SwiftUI see a "new" colour on each
    /// render and repaint every row background.
    @MainActor private static var toneCache: [String: (background: Color, section: Color)] = [:]
    @MainActor private static func tones(for t: AppTheme) -> (background: Color, section: Color) {
        if let c = toneCache[t.id] { return c }
        let c = (t.tone(light: (0.07, 0.975), dark: (0.30, 0.20)), t.tone(light: (0.13, 0.915), dark: (0.30, 0.135)))
        toneCache[t.id] = c
        return c
    }

    /// A colour with the accent's hue at the given saturation/brightness. Saturation is scaled by
    /// how colourful the accent is, so a grey theme (石墨) stays a neutral grey.
    private func tone(light: (s: CGFloat, b: CGFloat), dark: (s: CGFloat, b: CGFloat)) -> Color {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(Color(hex: accentHex)).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        let k = min(1, s / 0.6)
        return Color(UIColor { t in
            let v = t.userInterfaceStyle == .dark ? dark : light
            return UIColor(hue: h, saturation: v.s * k, brightness: v.b, alpha: 1)
        })
    }

    /// 課文句子標記（螢光筆）：色相取主題色的對面，淺色用淡粉彩、深色用壓暗的同色，7 個主題 × 淺深各一組。
    /// 灰階主題（石墨）沒有色相可轉，固定用暖黃。標記色半透明蓋在紙上，字色（主題色、天藍、紫紅）照樣讀得出來。
    private func markColor(_ t: UITraitCollection, alpha: CGFloat) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(Color(hex: accentHex)).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        let hue = s < 0.2 ? 0.12 : (h + 0.5).truncatingRemainder(dividingBy: 1)
        return t.userInterfaceStyle == .dark
            ? UIColor(hue: hue, saturation: 0.50, brightness: 0.70, alpha: alpha)
            : UIColor(hue: hue, saturation: 0.30, brightness: 1.00, alpha: alpha)
    }
    var markFill: Color { Color(UIColor { self.markColor($0, alpha: $0.userInterfaceStyle == .dark ? 0.30 : 0.55) }) }
    /// 文法卡片的底：一定要不透明（半透明會讓墨線硬陰影從底下透出來，整張卡變黑），
    /// 取這個主題的卡片面，再混入一成多的標記色
    var markCard: Color {
        Color(UIColor { t in
            UIColor(self.section).resolvedColor(with: t).mix(with: self.markColor(t, alpha: 1), by: t.userInterfaceStyle == .dark ? 0.16 : 0.22)
        })
    }

    /// JuanGo's own palette, built around the phoenix-red logo.
    static let all: [AppTheme] = [
        .init(id: "phoenix", name: "鳳凰紅", accentHex: 0xA3162E, bgHex: 0xF8F2EA),
        .init(id: "amber", name: "琥珀", accentHex: 0x8E5010, bgHex: 0xF9F1E3),
        .init(id: "pine", name: "松針", accentHex: 0x2F6B4F, bgHex: 0xF1F3EA),
        .init(id: "ink", name: "墨藍", accentHex: 0x24407A, bgHex: 0xF1F1F0),
        .init(id: "plum", name: "梅子", accentHex: 0x7A2C5C, bgHex: 0xF7EFF0),
        .init(id: "graphite", name: "石墨", accentHex: 0x3B3A38, bgHex: 0xF4F2EE),
        .init(id: "action", name: "天空藍", accentHex: 0x0059B3, bgHex: 0xF5F5F7),
    ]
}

extension UIColor {
    func mix(with other: UIColor, by t: CGFloat) -> UIColor {
        var (r1, g1, b1, a1, r2, g2, b2, a2): (CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0, 0, 0, 0, 0)
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
    /// Section / card surface of the current theme (one step deeper than the page background).
    static var cardFill: Color { AppSettings.shared.theme.section }
    /// 鳳凰紅色系專屬的同款暖黃跳色點綴（其他色系先維持原色）
    static var phoenixPop: Color? {
        AppSettings.shared.theme.id == "phoenix" ? Color(red: 1.0, green: 0.92, blue: 0.55) : nil
    }
    /// 例句文字後方淡淡錯位的字影，7 個主題 × 淺深各一色。
    /// 淺色要跟 section 底色（主題色相的粉彩）錯開色相，同色相疊上去會看不見；深色用比底色亮一階的主題色。
    static var sentenceEcho: Color {
        let pair: (light: UInt32, dark: UInt32) = switch AppSettings.shared.theme.id {
        case "amber": (0x8CC8EE, 0x543010)
        case "pine": (0xFFE27A, 0x1F5A3E)
        case "ink": (0xFFE07A, 0x16264A)
        case "plum": (0xFFE07A, 0x451834)
        case "graphite": (0xFFE07A, 0x504E4A)
        case "action": (0xFFE07A, 0x0A3057)
        default: (0xFFEB8C, 0x5A1420)
        }
        return Color(UIColor { t in
            let dark = t.userInterfaceStyle == .dark
            return UIColor(Color(hex: dark ? pair.dark : pair.light)).withAlphaComponent(dark ? 0.75 : 0.5)
        })
    }
    static let knowGreen = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.17, green: 0.33, blue: 0.25, alpha: 1) : UIColor(red: 0.84, green: 0.92, blue: 0.86, alpha: 1) })
    static let unsureYellow = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.38, green: 0.29, blue: 0.13, alpha: 1) : UIColor(red: 0.98, green: 0.90, blue: 0.74, alpha: 1) })
    /// Label colours for the three grade buttons: dark on the light pastels, light on the dark ones (4.5:1 or better).
    static let knowInk = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.72, green: 0.92, blue: 0.78, alpha: 1) : UIColor(red: 0.10, green: 0.40, blue: 0.22, alpha: 1) })
    static let unsureInk = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.98, green: 0.86, blue: 0.62, alpha: 1) : UIColor(red: 0.50, green: 0.33, blue: 0.02, alpha: 1) })
    static let againInk = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.99, green: 0.78, blue: 0.78, alpha: 1) : UIColor(red: 0.66, green: 0.10, blue: 0.16, alpha: 1) })
    static let againPink = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.40, green: 0.16, blue: 0.18, alpha: 1) : UIColor(red: 0.97, green: 0.85, blue: 0.84, alpha: 1) })

    /// 附中 colours for answer options (the level test, quiz choices): the school's two colours, 紫紅 and
    /// 天藍, with the uniform's 深藍 as ink. Colours only; no emblem or flag. Each ink reads 4.5:1 on its fill.
    static let hsnuMagenta = dyn(light: 0x9C1D5B, dark: 0xF4A3C8)
    static let hsnuMagentaFill = dyn(light: 0xF8E1EB, dark: 0x4A1A33)
    static let hsnuSky = dyn(light: 0x0D659F, dark: 0x9DD4F7)
    static let hsnuSkyFill = dyn(light: 0xDDEFFB, dark: 0x173F5B)
    static let hsnuNavy = dyn(light: 0x1E3460, dark: 0xC9D6EE)
    /// 墨線描邊與硬邊位移陰影（淺色為深墨黑、深色模式改為柔和微亮外框＋深黑陰影，不刺眼）
    static let inkOutline = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor.white.withAlphaComponent(0.24) : UIColor.black.withAlphaComponent(0.82) })
    static let inkShadow = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor.black.withAlphaComponent(0.72) : UIColor.black.withAlphaComponent(0.82) })
    private static func dyn(light: UInt32, dark: UInt32) -> Color {
        func ui(_ h: UInt32) -> UIColor { UIColor(red: CGFloat((h >> 16) & 0xFF) / 255, green: CGFloat((h >> 8) & 0xFF) / 255, blue: CGFloat(h & 0xFF) / 255, alpha: 1) }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
    }
}

/// DESIGN.md radius grammar: compact utility 8, the rare pearl button 11, cards and tiles 18; actions are pills.
enum Radius {
    static let sm: CGFloat = 8
    static let md: CGFloat = 11
    /// every card-sized surface: the corners of iOS 26's list sections
    static let section: CGFloat = 26
}

struct CardBackground: ViewModifier {
    var padding: CGFloat = 18
    var radius: CGFloat = Radius.section
    var fill: Color? = nil
    func body(content: Content) -> some View {
        content.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .outlinedHardShadow(radius: radius, fill: fill ?? Color.cardFill)
    }
}

private struct HardShadowBox: ViewModifier {
    let radius: CGFloat, fill: Color, border: Color?, lineWidth: CGFloat
    @Environment(\.cardPressed) private var pressed

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .environment(\.cardPressed, false)   // 只壓最外層這張，裡面的小卡不跟著動
            .opacity(pressed ? 0.72 : 1)
            .background(fill)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(border ?? .inkOutline, lineWidth: lineWidth)
                    .allowsHitTesting(false)
            }
            .offset(x: pressed ? 1.5 : 0, y: pressed ? 2 : 0)
            .background {
                shape.fill(Color.inkShadow).offset(x: 1.5, y: 2)
            }
            .padding(.trailing, 1.5)
            .padding(.bottom, 2)
            .containerShape(shape)   // nested ConcentricRectangle shapes follow this card's corners
    }
}

extension View {
    /// 套用墨線外框＋實心硬邊位移陰影到任意圓角卡片（依圓角邊緣裁切內容，不額外加內容 padding）
    func outlinedHardShadow(radius: CGFloat = Radius.section, fill: Color = .cardFill,
                            border: Color? = nil, lineWidth: CGFloat = 1.5) -> some View {
        modifier(HardShadowBox(radius: radius, fill: fill, border: border, lineWidth: lineWidth))
    }

    /// 同 outlinedHardShadow，但形狀自訂（例如 ConcentricRectangle：貼著螢幕底部的卡片，下方圓角跟螢幕同心）。
    /// ConcentricRectangle 不是 InsettableShape，外框用「描兩倍寬再裁回形狀內」代替 strokeBorder。
    func outlinedHardShadow<S: Shape>(_ shape: S, fill: Color = .cardFill,
                                      border: Color? = nil, lineWidth: CGFloat = 1.5) -> some View {
        self
            .background(fill)
            .clipShape(shape)
            .overlay {
                shape.stroke(border ?? .inkOutline, lineWidth: lineWidth * 2)
                    .clipShape(shape)
                    .allowsHitTesting(false)
            }
            .background {
                shape.fill(Color.inkShadow).offset(x: 1.5, y: 2)
            }
            .padding(.trailing, 1.5)
            .padding(.bottom, 2)
    }

    func card(padding: CGFloat = 18, radius: CGFloat = Radius.section, fill: Color? = nil) -> some View {
        modifier(CardBackground(padding: padding, radius: radius, fill: fill))
    }

    /// 區塊卡片內的標準列高（對齊「貼上單字清單」含膠囊按鈕的列高）
    func sectionRow() -> some View {
        padding(.vertical, 8)
            .frame(minHeight: 48)
            .labelStyle(SectionLabelStyle())
    }
}

/// 區塊列裡的 icon＋文字：icon 一律佔同樣寬度，各列的文字才會從同一條線開始（SF Symbol 本身寬度不一）
struct SectionLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 14) {
            configuration.icon.frame(width: 24)
            configuration.title
        }
    }
}

/// 統一的區塊卡片（可帶標題與腳註），供主頁、新增、我的、字庫共用
struct SectionBox<Content: View>: View {
    var header: String? = nil
    var footer: String? = nil
    var fill: Color? = nil
    var verticalPadding: CGFloat = 4
    var horizontalPadding: CGFloat = 16
    /// 新手導覽介紹到的卡片（Tour.swift）
    var tour: String? = nil
    @ViewBuilder let content: () -> Content

    /// 標題與腳註的左右縮排：和卡片內文（預設 16）對齊，不再各差 2pt
    private var labelInset: CGFloat { max(horizontalPadding, 16) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let header {
                Text(header)
                    .font(.app(.subheadline, .semibold))
                    .foregroundStyle(.textSecondary)
                    .padding(.horizontal, labelInset)
            }
            content()
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, verticalPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .outlinedHardShadow(radius: Radius.section, fill: fill ?? Color.cardFill)
                .tourSpot(tour)
            if let footer {
                Text(footer)
                    .font(.app(.footnote))
                    .foregroundStyle(.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)   // 說明長就換行，不要被擠成一行加「…」
                    .padding(.horizontal, labelInset)
            }
        }
    }
}

/// 一次只開一列：開始拖某一列就把其他已展開的收起來（和系統清單的滑動操作一樣）
@MainActor @Observable final class SwipeRowHub {
    static let shared = SwipeRowHub()
    var openID: UUID?
}

/// 左滑刪除列的手勢。用 UIKit 的：往右滑（沒展開時）和上下滑一開始就放手，系統的右滑返回和捲動才接得到。
/// SwiftUI 的 DragGesture 不能只收單一方向，往右滑也會先搶下來，從頁面中間右滑返回就沒反應。
private struct RowSwipe: UIGestureRecognizerRepresentable {
    var enabled: Bool
    var revealed: Bool
    /// 狀態、左右移動的距離、放開時的速度（往左是負的）
    let onChange: (UIGestureRecognizer.State, CGFloat, CGFloat) -> Void

    final class Gate: NSObject, UIGestureRecognizerDelegate {
        var enabled = true, revealed = false
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard enabled, let v = (g as? UIPanGestureRecognizer)?.velocity(in: g.view?.window) else { return false }
            return abs(v.x) > abs(v.y) * 1.3 && (revealed || v.x < 0)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Gate { Gate() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let g = UIPanGestureRecognizer()
        g.maximumNumberOfTouches = 1
        g.delegate = context.coordinator
        updateUIGestureRecognizer(g, context: context)
        return g
    }

    func updateUIGestureRecognizer(_ g: UIPanGestureRecognizer, context: Context) {
        context.coordinator.enabled = enabled
        context.coordinator.revealed = revealed
    }

    func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) {
        onChange(g.state, g.translation(in: g.view?.window).x, g.velocity(in: g.view?.window).x)
    }
}

extension View {
    /// ScrollView 裡有 `SwipeToDeleteRow` 就要掛這個，iOS 27 的系統左滑才會有作用
    @ViewBuilder func systemSwipeContainer() -> some View {
        if #available(iOS 27, *) { swipeActionsContainer() } else { self }
    }
}

/// ScrollView 清單裡的左滑刪除列。iOS 27 起用系統的滑動動作（滑到底直接刪）；
/// iOS 26 的系統滑動只在 List 裡有效，沿用自己畫的那一套。
struct SwipeToDeleteRow<Content: View>: View {
    var enabled: Bool = true
    var edgeInset: CGFloat = 0
    var onTap: (() -> Void)? = nil
    var onDelete: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var offsetX: CGFloat = 0
    @State private var revealed = false
    @State private var dragging = false
    @State private var tapped = false
    @State private var rowID = UUID()

    private let revealWidth: CGFloat = 72

    var body: some View {
        if #available(iOS 27, *) { system } else { drawn }
    }

    private var label: some View {
        PressHold(isPressed: tapped) { lit in content().opacity(lit ? 0.72 : 1) }
            .padding(.horizontal, edgeInset)
            .background(Color.cardFill)
            .contentShape(Rectangle())
    }

    private func tap() {
        guard let onTap else { return }
        tapped = true
        Task { @MainActor in try? await Task.sleep(for: .milliseconds(50)); tapped = false }
        onTap()
    }

    @available(iOS 27, *)
    private var system: some View {
        label
            .onTapGesture { tap() }
            .swipeActions {
                if enabled {
                    // 不用 role: .destructive：有些頁面會先問過才刪，那樣列會先消失又跑回來
                    Button { onDelete() } label: { Label("刪除", systemImage: "trash") }.tint(Color.themeAccent)
                }
            }
    }

    private var drawn: some View {
        ZStack(alignment: .trailing) {
            if offsetX < -4 {
                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        offsetX = 0
                        revealed = false
                    }
                    onDelete()
                } label: {
                    LIcon("trash")
                        .font(.app(.subheadline, .bold))
                        .foregroundStyle(Color.onAccent)
                        .frame(width: 58)
                        .frame(maxHeight: .infinity)
                        .outlinedHardShadow(radius: 18, fill: .themeAccent)
                }
                .buttonStyle(.pressCard)
                .padding(.vertical, 4)
                .padding(.trailing, 8)
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
                .accessibilityLabel("刪除")
            }

            label
                // 手勢要在位移之前：放在位移之後，點擊範圍還是原位整列的寬度，會蓋住露出來的垃圾桶
                .gesture(RowSwipe(enabled: enabled, revealed: revealed) { state, dx, speed in
                    switch state {
                    case .began, .changed:
                        if !dragging { dragging = true; SwipeRowHub.shared.openID = rowID }
                        offsetX = min(0, max(-revealWidth - 14, (revealed ? -revealWidth : 0) + dx))
                    case .ended, .cancelled, .failed:
                        guard dragging else { return }
                        let shouldOpen = state == .ended && speed < 300 && (offsetX < -revealWidth * 0.45 || speed < -500)
                        withAnimation(.snappy(duration: 0.22)) {
                            revealed = shouldOpen
                            offsetX = shouldOpen ? -revealWidth : 0
                        }
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(160))
                            dragging = false
                        }
                    default: break
                    }
                })
                .onTapGesture {
                    guard !dragging else { return }
                    if revealed {
                        withAnimation(.snappy(duration: 0.22)) {
                            revealed = false
                            offsetX = 0
                        }
                    } else {
                        tap()
                    }
                }
                .offset(x: offsetX)
        }
        .clipped()
        .onChange(of: SwipeRowHub.shared.openID) { _, now in
            if now != rowID, offsetX != 0 {
                withAnimation(.snappy(duration: 0.22)) { offsetX = 0; revealed = false }
            }
        }
        .onChange(of: enabled) { _, now in
            if !now, offsetX != 0 {
                withAnimation(.snappy(duration: 0.2)) { offsetX = 0; revealed = false }
            }
        }
    }
}

/// 所有按下反饋共用的手感：系統的 isPressed 一到就亮（0.05 秒），放開後至少停留 0.12 秒再回復，按下時輕震。
/// 不加任何手勢（加了會讓按鈕要長按才動作），只看系統的 isPressed。
struct PressHold<Content: View>: View {
    let isPressed: Bool
    @ViewBuilder let content: (_ lit: Bool) -> Content

    @State private var held = false
    @State private var since = Date.distantPast

    var body: some View {
        let lit = isPressed || held
        content(lit)
            .animation(.snappy(duration: isPressed ? 0.05 : 0.12), value: lit)
            // 按下的瞬間輕震一下（設定裡關掉「震動回饋」就不震）
            .sensoryFeedback(trigger: isPressed) { _, now in
                now && AppSettings.shared.haptics ? .impact(weight: .light) : nil
            }
            .onChange(of: isPressed) { _, now in
                if now {
                    since = .now
                    held = true
                } else if held {
                    let began = since
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(max(0, 0.12 - Date.now.timeIntervalSince(began))))
                        if since == began { held = false }
                    }
                }
            }
    }
}

/// 沒有自己外框的按鈕（清單列、圖示、文字）按下時變淡；`card` 給標籤本身是墨線卡片的按鈕，整張壓進硬陰影。
/// 全 App 用這個代替 `.plain`、`.borderless`：系統的樣式輕點時幾乎看不出來。
struct PressStyle: ButtonStyle {
    var card = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        PressHold(isPressed: configuration.isPressed) { lit in
            configuration.label
                .environment(\.cardPressed, card && lit)
                .opacity(!enabled ? 0.4 : lit && !card ? 0.72 : 1)
        }
    }
}

/// 停用的墨線按鈕整顆變淡（含陰影），和 Android 的 InkPress 同值
private struct DimWhenDisabled: ViewModifier {
    @Environment(\.isEnabled) private var enabled
    func body(content: Content) -> some View { content.opacity(enabled ? 1 : 0.4) }
}

extension View {
    func dimWhenDisabled() -> some View { modifier(DimWhenDisabled()) }
}

extension ButtonStyle where Self == PressStyle {
    static var press: PressStyle { PressStyle() }
    static var pressCard: PressStyle { PressStyle(card: true) }
}

extension EnvironmentValues {
    /// 外層的 `.pressCard` 按鈕正被按著：outlinedHardShadow 看到就壓下去
    @Entry var cardPressed = false
}

/// 用點擊手勢（不是 Button）的地方，點下去也有同一種變淡反饋
struct TapFlash: ViewModifier {
    let action: () -> Void
    @State private var pressed = false
    func body(content: Content) -> some View {
        PressHold(isPressed: pressed) { lit in content.opacity(lit ? 0.72 : 1) }
            .onTapGesture {
                pressed = true
                Task { @MainActor in try? await Task.sleep(for: .milliseconds(50)); pressed = false }
                action()
            }
    }
}

/// 共用的按壓下沉容器：按下時壓進硬陰影
struct OutlinedPressBox<Content: View>: View {
    let isPressed: Bool
    let fill: Color
    var border: Color? = nil
    var lineWidth: CGFloat = 1.5
    var corner: CGFloat = Radius.section
    var shadowOffset = CGSize(width: 1.5, height: 2)
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        PressHold(isPressed: isPressed) { lit in
            content()
                .opacity(lit ? 0.72 : 1)
                .background(fill)
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(border ?? .inkOutline, lineWidth: lineWidth)
                        .allowsHitTesting(false)
                }
                .offset(x: lit ? shadowOffset.width : 0, y: lit ? shadowOffset.height : 0)
                .background {
                    shape.fill(Color.inkShadow).offset(x: shadowOffset.width, y: shadowOffset.height)
                }
                .padding(.trailing, shadowOffset.width)
                .padding(.bottom, shadowOffset.height)
                .contentShape(shape)
        }
    }
}

/// 墨線硬陰影分段選擇器（同分頁列手感：支援點擊與 1:1 連續拖曳跟隨、按下膨脹與像素級反白遮罩）

/// 墨線硬陰影分段選擇器（同分頁列手感：支援點擊與 1:1 連續拖曳跟隨、按下膨脹與像素級反白遮罩）
struct OutlinedSegmentedPicker<Selection: Hashable>: View {
    @Binding var selection: Selection
    let options: [(value: Selection, label: String)]
    var height: CGFloat = 40

    @State private var dragX: CGFloat?
    @State private var pressing = false

    var body: some View {
        let shape = Capsule()

        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let count = max(1, options.count)
            let pad: CGFloat = 3
            let innerW = max(1, w - pad * 2)
            let slotW = innerW / CGFloat(count)
            let minX = pad + slotW / 2
            let maxX = w - pad - slotW / 2
            let selectedIdx = options.firstIndex(where: { $0.value == selection }) ?? 0
            let restX = pad + (CGFloat(selectedIdx) + 0.5) * slotW
            let pillX = min(max(dragX ?? restX, minX), maxX)
            let pillH = max(1, h - pad * 2)
            let pillScale: CGFloat = pressing ? 1.08 : 1.0

            let labelsRow = HStack(spacing: 0) {
                ForEach(options.indices, id: \.self) { i in
                    Text(options[i].label)
                        .font(.app(.subheadline, .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(options[i].label)
                        .accessibilityAddTraits(options[i].value == selection ? [.isButton, .isSelected] : .isButton)
                }
            }
            .padding(pad)

            ZStack {
                labelsRow.foregroundStyle(.primary)

                Capsule()
                    .fill(Color.themeAccent.opacity(pressing ? 0.8 : 0.94))
                    .frame(width: slotW, height: pillH)
                    .scaleEffect(pillScale)
                    .position(x: pillX, y: h / 2)

                labelsRow
                    .foregroundStyle(Color.onAccent)
                    .mask(alignment: .center) {
                        Capsule()
                            .frame(width: slotW, height: pillH)
                            .scaleEffect(pillScale)
                            .position(x: pillX, y: h / 2)
                    }
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.76, blendDuration: 0), value: selection)
            .animation(.spring(response: 0.22, dampingFraction: 0.68, blendDuration: 0), value: pressing)
            .contentShape(Capsule())
            .onTapGesture { location in
                let clamped = min(max(location.x, minX), maxX)
                let idx = min(count - 1, max(0, Int((clamped - pad) / slotW)))
                if options.indices.contains(idx) {
                    selection = options[idx].value
                }
            }
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { value in
                        guard abs(value.translation.width) >= abs(value.translation.height) || pressing else { return }
                        if !pressing { pressing = true }
                        dragX = value.location.x
                    }
                    .onEnded { value in
                        guard pressing else { return }
                        let rawX = dragX ?? value.location.x
                        let clamped = min(max(rawX, minX), maxX)
                        let idx = min(count - 1, max(0, Int((clamped - pad) / slotW)))
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.74, blendDuration: 0)) {
                            dragX = nil
                            pressing = false
                        }
                        if options.indices.contains(idx) {
                            selection = options[idx].value
                        }
                    },
                including: .all
            )
        }
        .frame(height: height)
        .background(Color.cardFill)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(Color.inkOutline, lineWidth: 1.5).allowsHitTesting(false)
        }
        .background {
            shape.fill(Color.inkShadow).offset(x: 1.5, y: 2)
        }
        .padding(.trailing, 1.5)
        .padding(.bottom, 2)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// JuanGo's buttons are native iOS 26 buttons, not hand-drawn shapes (DESIGN.md: the pill is the action signal).
/// - `glass: true` or a `fill`: Liquid Glass prominent button tinted with that colour (the main action, the answer buttons).
/// - otherwise: a plain Liquid Glass button for secondary actions.
/// Buttons up to 56 pt tall are pills; taller ones are 26 pt tiles (`Radius.section`).
struct PillButtonStyle: ButtonStyle {
    var fill: Color? = nil
    var foreground: Color? = nil
    var height: CGFloat = 50
    var glass = false

    func makeBody(configuration: Configuration) -> some View {
        let h = max(44, height)
        let isProminent = glass || fill != nil
        let bg = isProminent ? (fill ?? .themeAccent) : Color.cardFill
        let fg: AnyShapeStyle = foreground.map(AnyShapeStyle.init)
            ?? AnyShapeStyle(isProminent ? Color.onAccent : Color.themeAccent)
        let corner: CGFloat = h > 56 ? Radius.section : h / 2

        OutlinedPressBox(isPressed: configuration.isPressed, fill: bg, corner: corner) {
            configuration.label
                .font(.app(.headline))
                .lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(fg)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: h)
        }
        .dimWhenDisabled()
    }
}

/// 行內／精巧膠囊按鈕：保留墨線外框、硬邊位移陰影與 ownbar 同款下沉回彈，寬度隨內容收合
struct CompactPillButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        OutlinedPressBox(isPressed: configuration.isPressed, fill: prominent ? Color.themeAccent : Color.cardFill, corner: 100) {
            configuration.label
                .font(.app(.subheadline, .semibold))
                .lineLimit(1)
                .foregroundStyle(prominent ? Color.onAccent : Color.themeAccent)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(minHeight: 36)
        }
        .dimWhenDisabled()
    }
}

/// 自由外型按鈕樣式（例如單字索引膠囊、相似字詞膠囊），讓自繪標籤也共用 ownbar 下沉回彈
struct OutlinedCardButtonStyle: ButtonStyle {
    var fill: Color = .cardFill
    var corner: CGFloat = 20
    var shadowOffset = CGSize(width: 1.5, height: 2)

    func makeBody(configuration: Configuration) -> some View {
        OutlinedPressBox(isPressed: configuration.isPressed, fill: fill, corner: corner, shadowOffset: shadowOffset) {
            configuration.label
        }
    }
}

// MARK: - Speech

@MainActor enum Speech {
    private static var synth = AVSpeechSynthesizer()
    private static var voice: AVSpeechSynthesisVoice?
    /// Latest request while the voice is still loading (only the newest one is spoken).
    private static var pending: (text: String, rate: Double?, ipa: String?)?

    /// Dictionary shorthand read out as words: "harm to sth" → "harm to something" (the voice spelled out S-T-H).
    static func spoken(_ text: String) -> String {
        let words: [(String, String)] = [("sb's", "somebody's"), ("sth's", "something's"), ("sb", "somebody"), ("sth", "something"),
                                         ("smb", "somebody"), ("smth", "something"), ("etc", "et cetera"),
                                         ("e.g", "for example"), ("i.e", "that is")]
        // In a dictionary phrase "/" means or (sb/sth, good at/in); the voice said "slash". Sentences keep theirs (km/h).
        var t = text.split(separator: " ").count <= 6 && text.rangeOfCharacter(from: .decimalDigits) == nil
            ? text.replacingOccurrences(of: #"(?<=\w)\s*/\s*(?=\w)"#, with: " or ", options: .regularExpression) : text
        t = t
            .replacingOccurrences(of: #"\s*(~|…|\.{3})\s*"#, with: " ", options: .regularExpression)     // be ~ of, be … of: a gap, not "tilde"
        for (short, long) in words {
            t = t.replacingOccurrences(of: "\\b" + NSRegularExpression.escapedPattern(for: short) + "\\b\\.?",
                                       with: long, options: [.regularExpression, .caseInsensitive])
        }
        return t
    }

    /// `ipa`（不含斜線）指定讀音：對照字的重音要照資料庫，不讓語音引擎自己猜
    static func say(_ text: String, rate: Double? = nil, ipa: String? = nil) {
        guard !text.isEmpty else { return }
        guard voice != nil else {
            // Looking up a voice the first time can block on the main thread forever
            // (seen when 探索 speaks its first card during launch), so load it in the background.
            let loading = pending != nil
            pending = (text, rate, ipa)
            if !loading {
                Task.detached(priority: .userInitiated) {
                    // the audio session is set up once here, not on the main thread before every word
                    try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
                    let v = AVSpeechSynthesisVoice(language: "en-US")
                    await MainActor.run {
                        voice = v ?? AVSpeechSynthesisVoice()
                        if let p = pending { pending = nil; say(p.text, rate: p.rate, ipa: p.ipa) }
                    }
                }
            }
            return
        }
        synth.stopSpeaking(at: .immediate)
        // 帶音標念時系統引擎偶爾會卡住不出聲（對照字時有時無），每次換一個新的
        if ipa?.isEmpty == false { synth = AVSpeechSynthesizer() }
        let u: AVSpeechUtterance
        if let ipa, !ipa.isEmpty {
            let s = NSMutableAttributedString(string: spoken(text))
            s.addAttribute(NSAttributedString.Key(rawValue: AVSpeechSynthesisIPANotationAttribute), value: ipa,
                           range: NSRange(location: 0, length: s.length))
            u = AVSpeechUtterance(attributedString: s)
        } else {
            u = AVSpeechUtterance(string: spoken(text))
        }
        u.voice = voice
        u.rate = Float(rate ?? AppSettings.shared.speechRate)
        synth.speak(u)
    }
}

// MARK: - Library helpers

enum Library {
    /// 這幾個字裡已經存過的（小寫字頭）：一次查詢，不要一列查一次
    static func savedTerms(_ terms: [String], in ctx: ModelContext) -> Set<String> {
        let lowered = Array(Set(terms.map { $0.lowercased() }))
        guard !lowered.isEmpty else { return [] }
        let fd = FetchDescriptor<Word>(predicate: #Predicate { lowered.contains($0.term) })
        return Set(((try? ctx.fetch(fd)) ?? []).map(\.term))
    }

    static func word(_ term: String, in ctx: ModelContext) -> Word? {
        let t = term.lowercased()
        var fd = FetchDescriptor<Word>(predicate: #Predicate { $0.term == t })
        fd.fetchLimit = 1
        return try? ctx.fetch(fd).first
    }

    /// Saves a word. Returns nil when the free 1,000-word limit stops it (the limit's alert then shows,
    /// unless `QuotaGate.shared.quiet`); words from `fromExam` don't count and always go in.
    @MainActor @discardableResult
    static func add(_ entry: DictEntry, meanings: [String]? = nil, to list: WordList? = nil, myWords: Bool = true,
                    fromExam: Bool = false, in ctx: ModelContext) -> Word? {
        let entry = ExampleStore.shared.filled(entry)
        let existing = word(entry.w, in: ctx)
        if !fromExam, WordQuota.takesPlace(entry, existing: existing, myWords: myWords, list: list),
           !WordQuota.hasRoom(in: ctx) {
            QuotaGate.shared.stopped()
            return nil
        }
        let w: Word
        if let existing {
            w = existing
            if let meanings, !meanings.isEmpty { w.meanings = meanings }
            // 同拼字只能留一個意思（inMyWords 用拼字唯一）：後存的意思取代前一個
            if let s = entry.sense { w.senseID = s }
            if myWords { file(w, in: nil) }
            if let list { file(w, in: list) }
        } else {
            w = Word(entry: entry, meanings: meanings)
            w.inMyWords = myWords
            w.fromExam = fromExam
            ctx.insert(w)
            if let list { w.lists.append(list) }
        }
        try? ctx.save()
        return w
    }

    // Everything that adds to or takes from the saved words goes through here, so a sync can do the same on the
    // other devices (`SyncRecords`).

    /// Puts a word on a list; nil is 我的單字. The caller saves.
    @MainActor static func file(_ w: Word, in list: WordList?) {
        if let list {
            guard !w.lists.contains(where: { $0.persistentModelID == list.persistentModelID }) else { return }
            w.lists.append(list)
            SyncRecords.mark("in", on: true, term: w.term, list: list.name)
        } else if !w.inMyWords {
            w.inMyWords = true
            SyncRecords.mark("my", on: true, term: w.term)
        }
    }

    /// Takes a word off a list; nil is 我的單字. The caller saves.
    @MainActor static func unfile(_ w: Word, from list: WordList?) {
        if let list {
            guard w.lists.contains(where: { $0.persistentModelID == list.persistentModelID }) else { return }
            w.lists.removeAll { $0.persistentModelID == list.persistentModelID }
            SyncRecords.mark("in", on: false, term: w.term, list: list.name, after: w.addedAt)
        } else if w.inMyWords {
            w.inMyWords = false
            SyncRecords.mark("my", on: false, term: w.term, after: w.addedAt)
        }
    }

    @MainActor static func setFavorite(_ w: Word, _ value: Bool, in ctx: ModelContext) {
        guard w.favorite != value else { return }
        w.favorite = value
        SyncRecords.mark("fav", on: value, term: w.term, after: w.addedAt)
        try? ctx.save()
    }

    @MainActor static func remove(_ w: Word, in ctx: ModelContext) { remove([w], in: ctx) }

    @MainActor static func remove(_ words: [Word], in ctx: ModelContext) {
        SyncRecords.deleted(words)
        words.forEach(ctx.delete)
        try? ctx.save()
    }

    /// Deletes lists; their words stay saved.
    @MainActor static func remove(_ lists: [WordList], in ctx: ModelContext) {
        for l in lists {
            Folders.shared.create(l.folder)   // 刪掉最後一個清單，資料夾還在
            SyncRecords.mark("list", on: false, list: l.name, after: l.createdAt)
            ctx.delete(l)
        }
        try? ctx.save()
    }

    @MainActor static func resetProgress(in ctx: ModelContext) {
        for w in (try? ctx.fetch(FetchDescriptor<Word>())) ?? [] { w.resetProgress() }
        try? ctx.delete(model: ReviewLog.self)
        try? ctx.save()
        MistakeAnalyzer.shared.clear()
        SyncRecords.mark("progress", on: false)
    }

    /// 清除所有單字與紀錄: after a sync the cloud and the other devices lose them too.
    @MainActor static func wipe(in ctx: ModelContext) {
        SyncRecords.deleted((try? ctx.fetch(FetchDescriptor<Word>())) ?? [])
        for l in (try? ctx.fetch(FetchDescriptor<WordList>())) ?? [] {
            SyncRecords.mark("list", on: false, list: l.name, after: l.createdAt)
        }
        Folders.shared.removeAll()
        SyncRecords.mark("progress", on: false)
        deleteEverything(in: ctx)
    }

    /// Removes every word, list and record without noting it (signing out).
    @MainActor static func deleteEverything(in ctx: ModelContext) {
        try? ctx.delete(model: ReviewLog.self)
        MistakeAnalyzer.shared.clear(consent: true)
        // one at a time: a batch delete of words or lists fails as soon as any word is on a list
        for w in (try? ctx.fetch(FetchDescriptor<Word>())) ?? [] { ctx.delete(w) }
        for l in (try? ctx.fetch(FetchDescriptor<WordList>())) ?? [] { ctx.delete(l) }
        try? ctx.save()
    }
}

// MARK: - Stats

/// Everything the home and profile screens show, worked out in one pass when it's made (the old computed
/// properties re-scanned every log and word on each access, several times per frame).
struct Stats {
    let logCount: Int
    let wordCount: Int
    let activeDays: Set<Date>
    let streak: Int
    let newToday: Int
    let studiedToday: Int
    let learnedTotal: Int
    let masteredTotal: Int
    let dueCount: Int
    let distribution: [Int]
    let favorites: Int
    let habits: Habits
    private let perDay: [Date: Int]

    init(logs: [ReviewLog], words: [Word]) {
        self.init(LogTally.of(logs), logCount: logs.count, words: words)
    }

    /// 練完一輪用的：紀錄只從資料庫讀上次算過之後新增的，不把幾萬筆全部拿出來
    @MainActor init(_ ctx: ModelContext) {
        let count = (try? ctx.fetchCount(FetchDescriptor<ReviewLog>())) ?? 0
        let words = (try? ctx.fetch(FetchDescriptor<Word>())) ?? []
        if let last = LogTally.memo?.last {
            let fresh = (try? ctx.fetch(FetchDescriptor<ReviewLog>(predicate: #Predicate { $0.date > last }, sortBy: [SortDescriptor(\.date)]))) ?? []
            if let t = LogTally.adding(fresh, total: count) { self.init(t, logCount: count, words: words); return }
        }
        self.init(logs: (try? ctx.fetch(FetchDescriptor<ReviewLog>(sortBy: [SortDescriptor(\.date)]))) ?? [], words: words)
    }

    private init(_ tally: LogTally, logCount: Int, words: [Word]) {
        self.logCount = logCount
        wordCount = words.count
        let day = tally.part
        activeDays = day.activeDays; perDay = day.perDay; newToday = day.newToday
        studiedToday = day.studiedToday; streak = day.streak; habits = day.habits

        var learned = 0, mastered = 0, due = 0, liked = 0
        var dist = [Int](repeating: 0, count: 6)
        // SwiftData 的屬性每讀一次都有成本，一個字只讀一次
        let now = Date.now
        for w in words {
            let level = w.srsLevel
            if level > 0 { learned += 1 }
            if level >= 5 { mastered += 1 }
            if w.favorite { liked += 1 }
            if level != 0, (w.dueDate ?? .distantPast) <= now { due += 1 }
            if (0...5).contains(level) { dist[level] += 1 }
        }
        learnedTotal = learned; masteredTotal = mastered; dueCount = due; distribution = dist; favorites = liked
    }

    func count(on day: Date) -> Int { perDay[Calendar.current.startOfDay(for: day)] ?? 0 }
}

/// 每天練過的字，從練習紀錄一筆一筆加出來。紀錄只會往後加，所以上次的結果留著，之後只加新的幾筆；
/// 筆數對不上（同步帶進舊紀錄、復原、重設進度）或換了一天就全部重算。
struct LogTally {
    struct Part { var activeDays: Set<Date>; var perDay: [Date: Int]; var newToday: Int; var studiedToday: Int; var streak: Int; var habits: Habits }

    private(set) var count = 0
    private(set) var last: Date?
    private var first: Date?
    private let today: Date
    private let cal = Calendar.current
    private var termsByDay: [Date: Set<String>] = [:]
    private var newTerms: Set<String> = []
    private var night = Set<Date>(), early = Set<Date>(), missed = Set<Date>()
    private(set) var part = Part(activeDays: [], perDay: [:], newToday: 0, studiedToday: 0, streak: 0, habits: Habits())

    nonisolated(unsafe) private(set) static var memo: LogTally?

    private init() { today = Calendar.current.startOfDay(for: .now) }

    /// `logs` 依日期排好，新到舊或舊到新都可以
    static func of(_ logs: [ReviewLog]) -> LogTally {
        let a = logs.first?.date, b = logs.last?.date
        let newestFirst = (a ?? .distantPast) > (b ?? .distantPast)
        let oldest = newestFirst ? b : a
        if Thread.isMainThread, let m = memo, let last = m.last, m.first == oldest {
            let fresh = newestFirst ? Array(logs.prefix { $0.date > last }) : Array(logs.reversed().prefix { $0.date > last })
            if let t = adding(fresh, total: logs.count) { return t }
        }
        var t = LogTally()
        for l in logs { t.add(l) }
        t.finish()
        if Thread.isMainThread { memo = t }
        return t
    }

    /// 上次的結果加上新的幾筆；對不上回傳 nil
    static func adding(_ fresh: [ReviewLog], total: Int) -> LogTally? {
        guard Thread.isMainThread, var t = memo, t.count + fresh.count == total, t.today == Calendar.current.startOfDay(for: .now) else { return nil }
        if fresh.isEmpty { return t }
        memo = nil   // 只留一份，加的時候才不用整個複製
        for l in fresh { t.add(l) }
        t.finish()
        memo = t
        return t
    }

    private mutating func add(_ l: ReviewLog) {
        let date = l.date, term = l.term, day = cal.startOfDay(for: date), hour = cal.component(.hour, from: date)
        count += 1
        first = min(first ?? date, date); last = max(last ?? date, date)
        termsByDay[day, default: []].insert(term)
        if day == today && l.wasNew { newTerms.insert(term) }
        // 過了午夜還在練，算前一天晚上
        if hour >= 22 { night.insert(day) } else if hour < 4 { night.insert(cal.date(byAdding: .day, value: -1, to: day)!) }
        if (5..<8).contains(hour) { early.insert(day) }
        if l.result != 2 { missed.insert(day) }
    }

    private mutating func finish() {
        let active = Set(termsByDay.keys)
        var day = today
        if !active.contains(day) { day = cal.date(byAdding: .day, value: -1, to: day)! }
        var n = 0
        while active.contains(day) { n += 1; day = cal.date(byAdding: .day, value: -1, to: day)! }
        let perDay = termsByDay.mapValues(\.count)
        part = Part(activeDays: active, perDay: perDay, newToday: newTerms.count, studiedToday: termsByDay[today]?.count ?? 0,
                    streak: n, habits: Habits(perDay: perDay, night: night.count, early: early.count, missed: missed, calendar: cal))
    }
}

extension Sequence {
    /// 先把排序鍵取出來再排：SwiftData 的屬性每讀一次都有成本，在比較時讀會讀上好幾倍
    func sorted<K>(on key: (Element) -> K, by less: (K, K) -> Bool) -> [Element] {
        map { ($0, key($0)) }.sorted { less($0.1, $1.1) }.map(\.0)
    }
}

extension ShapeStyle where Self == Color {
    /// The current theme's accent. `Color.accentColor` only reflects the asset catalog
    /// colour inside presented screens, so views read the theme directly instead.
    static var themeAccent: Color { AppSettings.shared.theme.accent }
    /// 次要文字：系統的 secondaryLabel 在淺色卡面上只有約 3:1（測試者回報對比不足），淺色加深到 4.5:1 以上；深色本來就夠，沿用系統值。
    static var textSecondary: Color { Color(UIColor { $0.userInterfaceStyle == .dark ? .secondaryLabel : UIColor(red: 0x56 / 255, green: 0x56 / 255, blue: 0x5B / 255, alpha: 1) }) }
    /// 第三級文字（箭頭、佔位等）：淺色至少 3:1，深色略提亮。
    static var textTertiary: Color { Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 235 / 255, green: 235 / 255, blue: 245 / 255, alpha: 0.46) : UIColor(red: 0x72 / 255, green: 0x72 / 255, blue: 0x7A / 255, alpha: 1) }) }
    /// Text on an accent fill: white on the deep light-mode accent, near-black on the pastel dark-mode one.
    static var onAccent: Color { Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.08, alpha: 1) : .white }) }
}

extension Locale {
    /// The UI is Traditional Chinese regardless of the device language, so dates follow it too.
    static let zh = Locale(identifier: "zh-Hant-TW")
}

extension WordList {
    /// 我的單字 and 喜歡 are built-in lists; a folder with the same name showed up twice on 主頁
    /// (importing a shared 我的單字 made one).
    static let builtInNames: Set<String> = ["我的單字", "喜歡"]

    /// A name a new list can take: not empty, not a built-in list's name, not one already used.
    static func isNewName(_ name: String, in ctx: ModelContext) -> Bool {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, !builtInNames.contains(n) else { return false }
        return ((try? ctx.fetch(FetchDescriptor<WordList>())) ?? []).allSatisfy { $0.name != n }
    }

    /// A sync matches lists by name, so a rename is noted as the old list gone and the new one there.
    @MainActor func rename(to new: String, in ctx: ModelContext) {
        let n = new.trimmingCharacters(in: .whitespaces)
        guard Self.isNewName(n, in: ctx) else { return }
        SyncRecords.mark("list", on: false, list: name, after: createdAt)
        SyncRecords.mark("list", on: true, list: n, after: createdAt)
        name = n
        try? ctx.save()
        SyncRecords.reconcile(ctx)
    }

    func file(inFolder f: String) {
        guard f != folder else { return }
        folder = f; folderAt = .now
    }
}
