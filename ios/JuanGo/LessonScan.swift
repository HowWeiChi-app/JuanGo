import Foundation

/// 沒拍單字表的課也能在句子上標註：重點單字看大考等級、片語對內建的片語表、文法比對常見句型。
/// 只在畫面上算，不寫進頁面資料；拍了單字表就以課本列的為準。
/// 句型和 Android 共用 grammar_patterns.json（android/lib/lesson_scan.dart 是同一套規則）。
enum LessonScan {
    /// 先關閉：等之後訓練的模型好了再開（使用者 2026-12-22 決定）。關閉時只標課本單字表列的生字、片語和文法。
    /// 只有開發者選項能打開來測；Android 的開關在 lesson_scan.dart，兩邊要一起改
    static var markWords: Bool { ProStore.shared.dev(.markWords) }
    static var markPhrases: Bool { ProStore.shared.dev(.markPhrases) }
    static var markGrammar: Bool { ProStore.shared.dev(.markGrammar) }

    struct Pattern: Decodable { let title: String; let note: String; let re: String }

    static let patterns: [(grammar: TBGrammar, regex: NSRegularExpression)] = {
        guard let url = Bundle.main.url(forResource: "grammar_patterns", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([Pattern].self, from: data) else { return [] }
        return list.compactMap { p in
            (try? NSRegularExpression(pattern: p.re, options: .caseInsensitive)).map { (TBGrammar(title: p.title, note: p.note), $0) }
        }
    }()

    /// 用到常見句型的句子
    static func grammar(_ page: TBPage) -> [TBMark] {
        guard markGrammar else { return [] }
        var out: [TBMark] = []
        for (p, para) in page.content.paragraphs.enumerated() where para.style != "title" {
            for s in para.sentences.indices {
                let text = page.sentence(p: p, s: s).replacingOccurrences(of: "\u{2019}", with: "'")
                let ns = text as NSString
                for g in patterns {
                    guard let m = g.regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { continue }
                    let why = (1..<m.numberOfRanges).map { m.range(at: $0) }.filter { $0.location != NSNotFound }
                        .map { ns.substring(with: $0) }.joined(separator: " … ")
                    out.append(TBMark(p: p, s: s, g: g.grammar.title, why: why))
                }
            }
        }
        return out
    }

    private static let be: Set<String> = ["be", "is", "am", "are", "was", "were", "been", "being"]

    /// 一串字裡的內建片語：最長的優先，不重疊，不跨過 stops 裡的字（後面有逗號、句號）。
    /// 課文和拍照掃描（ScanView.swift）共用；words 要先用 DevPhrases.bare 處理過
    static func matchPhrases(_ words: [String], stops: Set<Int> = []) -> [(start: Int, length: Int, match: PhraseMatch)] {
        var out: [(start: Int, length: Int, match: PhraseMatch)] = []
        var i = 0
        while i < words.count {
            var step = 1
            for len in stride(from: min(6, words.count - i), through: 2, by: -1) {
                let part = words[i..<(i + len)]
                guard !part.contains(""), !(i..<(i + len - 1)).contains(where: stops.contains),
                      let hit = SenseStore.shared.phrase(matching: part.joined(separator: " ")),
                      !misread(hit.phraseKey, words, i, len) else { continue }
                out.append((i, len, PhraseMatch(phrase: hit, matched: part.joined(separator: " "))))
                step = len
                break
            }
            i += step
        }
        return out
    }

    /// 內建片語在這頁的位置
    static func phrases(_ page: TBPage) -> [TBPos: PhraseMatch] {
        guard markPhrases else { return [:] }
        var out: [TBPos: PhraseMatch] = [:]
        for (p, para) in page.content.paragraphs.enumerated() {
            for s in para.sentences.indices { out.merge(phrases(in: page, p: p, s: s)) { a, _ in a } }
        }
        return out
    }

    /// 一句裡的內建片語。使用者點到那個字才查，不算自動標註，所以不看 markPhrases
    static func phrases(in page: TBPage, p: Int, s: Int) -> [TBPos: PhraseMatch] {
        let sen = page.content.paragraphs[p].sentences[s]
        let words = sen.words.indices.map { DevPhrases.bare(page.shown(TBPos(p: p, s: s, w: $0))) }
        let stops = Set(sen.words.indices.filter { ",;:.!?".contains(sen.words[$0].t.last ?? " ") })
        var out: [TBPos: PhraseMatch] = [:]
        for m in matchPhrases(words, stops: stops) {
            for w in m.start..<(m.start + m.length) { out[TBPos(p: p, s: s, w: w)] = m.match }
        }
        return out
    }

    /// "is used to slash costs" 是「被用來」，不是 be used to（習慣於）也不是 used to（過去曾經）
    private static func misread(_ key: String, _ words: [String], _ i: Int, _ len: Int) -> Bool {
        if key == "used to" { return i > 0 && be.contains(words[i - 1]) }
        guard key == "be used to", i + len < words.count else { return false }
        let next = words[i + len]
        return !next.hasSuffix("ing") && Dictionary_.lookup(next)?.pos.contains("v") == true
    }

    static func isKey(_ e: DictEntry) -> Bool {
        (Int(e.lv) ?? 0) >= 4 || (["雅思", "托福"].contains(e.lv) && e.w != "might")
    }

    /// 重點單字：大考 4 級以上，和大考字表外的雅思、托福字；課文某處句中大寫的當人名地名，不算
    static func words(_ page: TBPage, names: Set<String>) -> [TBPos: String] {
        var out: [TBPos: String] = [:]
        for (pos, _) in page.content.allWords {
            let core = page.shown(pos)
            guard core.count >= 3, !names.contains(core.lowercased()), let e = Dictionary_.lookup(core), isKey(e) else { continue }
            out[pos] = "key"
        }
        return out
    }

    /// 句中大寫的字（"Lily"）；標題每個字都大寫，不看標題
    static func names(_ pages: [TBPage]) -> Set<String> {
        var out = Set<String>()
        for p in pages {
            for (pos, _) in p.content.allWords where pos.w > 0 && p.content.paragraphs[pos.p].style != "title" {
                let core = p.shown(pos)
                if core.first?.isUppercase == true { out.insert(core.lowercased()) }
            }
        }
        return out
    }
}

/// 一頁課文畫面上的所有標註
struct LessonMarks {
    var kinds: [TBPos: String] = [:]
    var phrase = Set<TBPos>()
    var grammar: [TBMark] = []
    /// 文法是用常見句型找的（課本沒有列，或列的在課文裡一句都沒找到）
    var scanned = false
}

/// 課文裡的一個片語：課本單字表列的，或內建片語表有的
struct LessonPhrase: Identifiable {
    let term: String
    var listed: TBEntry?
    var match: PhraseMatch?
    var sentence: String?
    /// 點到的那個字，可以改看單字
    var tapped: WordTap?
    var id: String { term }

    var meanings: [String] {
        if let zh = listed?.zh, !zh.isEmpty { return zh }
        return (match?.phrase.senses ?? []).map(\.meaningZh)
    }
}

extension LessonPhrase {
    /// 單字表上的片語（課本印的詞性和意思）
    @MainActor init(listed e: TBEntry, sentence: String? = nil) {
        self.init(term: e.t, listed: e, match: SenseStore.shared.phrase(like: e.t), sentence: sentence ?? e.ex)
    }

    @MainActor init(_ w: LessonWord) {
        self.init(term: w.entry.w, listed: w.meanings.map { TBEntry(t: w.entry.w, pos: w.entry.pos.isEmpty ? nil : w.entry.pos, zh: $0, kind: "phrase") },
                  match: SenseStore.shared.phrase(like: w.entry.w), sentence: w.example)
    }
}

extension Shelf {
    /// 這個字屬於哪個片語，課本列的優先
    func phrase(at pos: TBPos, in page: TBPage) -> LessonPhrase? {
        guard page.content.word(pos) != nil else { return nil }
        let sentence = page.sentence(p: pos.p, s: pos.s)
        if let e = index(page.lessonID).marks(page).entries[pos] { return LessonPhrase(listed: e, sentence: sentence) }
        return LessonScan.phrases(in: page, p: pos.p, s: pos.s)[pos].map { LessonPhrase(term: $0.phrase.phrase, match: $0, sentence: sentence) }
    }

    /// 課本單字表列的優先；沒有的那一類才用內建資料標
    func lessonMarks(_ page: TBPage) -> LessonMarks {
        let ps = pages(in: page.lessonID)
        let key = ps.map { "\($0.id)\($0.updatedAt.timeIntervalSince1970)" }.joined() + "\(SenseStore.shared.formIndex.count)"
        if let c = marksCache[page.id], c.key == key { return c.marks }
        let idx = index(page.lessonID), listed = idx.marks(page)
        var out = LessonMarks(kinds: listed.kinds, phrase: listed.phrase, grammar: page.content.marks ?? [])
        if !page.content.isVocab {
            if LessonScan.markWords, idx.entries.isEmpty { out.kinds = LessonScan.words(page, names: LessonScan.names(ps.filter { !$0.content.isVocab })) }
            if LessonScan.markPhrases, !idx.entries.contains(where: { $0.t.contains(" ") }) { out.phrase = Set(LessonScan.phrases(page).keys) }
            if LessonScan.markGrammar, !ps.contains(where: { !($0.content.marks ?? []).isEmpty }) {
                out.grammar = LessonScan.grammar(page)
                out.scanned = true
            }
        }
        marksCache[page.id] = (key, out)
        return out
    }

    /// 這課的文法重點：課本列的，加上課文裡找到的常見句型
    func grammarPoints(_ lesson: UUID) -> [TBGrammar] {
        var out = index(lesson).grammar
        for p in pages(in: lesson) where !p.content.isVocab {
            let marks = lessonMarks(p)
            guard marks.scanned else { continue }
            for m in marks.grammar where !out.contains(where: { $0.title == m.g }) {
                if let g = LessonScan.patterns.first(where: { $0.grammar.title == m.g }) { out.append(g.grammar) }
            }
        }
        return out
    }
}
