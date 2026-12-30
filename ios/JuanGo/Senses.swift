import SwiftUI

extension Dictionary_ {
    /// 拼字只差一個字母的內建字（查不到時給「你是不是要找」）
    static func nearSpelling(_ term: String) -> String? {
        let t = term.lowercased()
        guard t.count >= 3, t.allSatisfy({ $0.isLetter }) else { return nil }
        return all.first { e in
            let w = e.w.lowercased()
            return w != t && abs(w.count - t.count) <= 1 && withinOneEdit(w, t)
        }?.w
    }

    private static func withinOneEdit(_ a: String, _ b: String) -> Bool {
        let x = Array(a), y = Array(b)
        var i = 0, j = 0, edits = 0
        while i < x.count, j < y.count {
            if x[i] == y[j] { i += 1; j += 1; continue }
            edits += 1
            if edits > 1 { return false }
            if x.count > y.count { i += 1 } else if x.count < y.count { j += 1 } else { i += 1; j += 1 }
        }
        edits += (x.count - i) + (y.count - j)
        return edits <= 1
    }
}

// MARK: - 對照字與片語的資料（supabase 39、40、42、43、47）
// juango_senses（對照字 entry_type=word、片語 entry_type=phrase）、juango_phrases（含成分、變化形）。
// 內容表公開可讀；App 存在本機檔案，離線也能查，每 6 小時或啟動時再向伺服器要新的。

/// 一個意思。對照字的同一拼字有兩筆（例：record_n、record_v），靠 senseId 分辨，不能只用拼字。
struct Sense: Codable, Hashable, Identifiable {
    var senseId: String
    var entryType: String? = nil
    var entryKey: String? = nil
    var pos: String? = nil
    var ipaUs: String? = nil
    var stressSyllable: Int? = nil
    /// "stress"：重音不同；"vowel"：母音不同
    var contrastType: String? = nil
    var meaningZh: String
    var exampleEn: String? = nil
    var exampleZh: String? = nil
    var id: String { senseId }

    /// IPA 給語音引擎用：去掉斜線和音節點，例如 /ˈrek.ɔːrd/ → ˈrekɔːrd
    var speechIPA: String? {
        guard let ipaUs, !ipaUs.isEmpty else { return nil }
        let t = ipaUs.filter { !"/. ".contains($0) }
        return t.isEmpty ? nil : t
    }
}

/// 片語：成分（角色）、意思和變化形（take it off 這種分離形也在裡面）
struct PhraseEntry: Codable, Hashable, Identifiable {
    struct Component: Codable, Hashable { var text: String; var role: String }
    struct Form: Codable, Hashable { var formKey: String; var kind: String? = nil }

    var phraseKey: String
    var phrase: String
    var type: String
    var separable: Bool? = nil
    var level: Int? = nil
    var noteZh: String? = nil
    var components: [Component]? = nil
    var senses: [Sense]? = nil
    var forms: [Form]? = nil
    var id: String { phraseKey }

    var typeLabel: String {
        switch type {
        case "phrasal_verb": return "片語動詞"
        case "verb_preposition": return "動詞＋介系詞"
        case "adjective_preposition": return "形容詞＋介系詞"
        case "collocation": return "搭配詞"
        case "prepositional_phrase": return "介系詞片語"
        case "fixed_expression": return "固定用法"
        default: return "片語"
        }
    }

    /// 分離形的例子：find out → find it out（代名詞放中間）
    var separatedExample: String? {
        forms?.first { $0.kind == "separated_pronoun" }?.formKey
    }
}

/// 一段句子裡找到的片語
struct PhraseMatch: Identifiable {
    let phrase: PhraseEntry
    let matched: String
    var id: String { phrase.phraseKey + "@" + matched }
}

@MainActor @Observable
final class SenseStore {
    static let shared = SenseStore()

    /// phrase_key → 片語（App 內建的＋伺服器的，同一個 key 以伺服器為準）
    private(set) var phraseByKey: [String: PhraseEntry] = [:]
    /// 伺服器給的片語，只有這些會存進本機檔案
    private var remote: [String: PhraseEntry] = [:]
    /// 隨 App 附的片語（phrases.json，一個一行）。不存檔，所以新版刪掉哪一個，它就真的消失
    private static let bundled: [PhraseEntry] = {
        guard let url = Bundle.main.url(forResource: "phrases", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([PhraseEntry].self, from: data)) ?? []
    }()
    /// 小寫拼字 → 這個拼字的所有意思（只有對照字會有兩筆以上）
    private(set) var wordSenses: [String: [Sense]] = [:]
    /// 小寫變化形 → phrase_key（最長匹配用）
    private(set) var formIndex: [String: String] = [:]
    /// 上次成功同步的時間（給 phrases_since 當 cursor）
    private var syncedAt: Date?
    private var syncing = false

    private struct Snapshot: Codable {
        var syncedAt: Date?
        var phrases: [PhraseEntry]
        var words: [Sense]
    }

    private static let file: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("senses.json")
    }()

    private static let ttl: TimeInterval = 6 * 3600

    private init() {
        guard let data = try? Data(contentsOf: Self.file),
              let snap = try? JSONDecoder().decode(Snapshot.self, from: data) else {
            index(phrases: [], words: [])
            return
        }
        syncedAt = snap.syncedAt
        index(phrases: snap.phrases, words: snap.words)
    }

    // MARK: 查詢

    /// 這個拼字的意思（不分大小寫）；只有一筆也回傳，呼叫端自己判斷是不是對照字
    func senses(for term: String) -> [Sense] { wordSenses[term.lowercased()] ?? [] }

    /// 對照字：同拼字有兩個以上意思
    func isContrast(_ term: String) -> Bool { senses(for: term).count >= 2 }

    /// 含有這個單字的片語（成分文字相同，或變化形開頭）
    func phrases(containing term: String) -> [PhraseEntry] {
        let t = term.lowercased()
        guard !t.isEmpty else { return [] }
        return phraseByKey.values
            .filter { p in (p.components ?? []).contains { $0.text.lowercased() == t } }
            .sorted { ($0.level ?? 9, $0.phrase) < ($1.level ?? 9, $1.phrase) }
    }

    /// 查詢字完全等於片語或變化形（take it off → take off）
    func phrase(matching query: String) -> PhraseEntry? {
        let q = Self.normalize(query)
        if let key = formIndex[q] { return phraseByKey[key] }
        return nil
    }

    /// 課本印的片語對應到的內建片語：「run out (of)」「look forward to sth」也找得到
    func phrase(like term: String) -> PhraseMatch? {
        let plain = term.replacingOccurrences(of: #"\([^)]*\)"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        for t in [term, plain] { if let p = phrase(matching: t) { return PhraseMatch(phrase: p, matched: t) } }
        return matches(in: plain).first
    }

    /// 整句裡找片語：最長的優先，不重疊
    func matches(in sentence: String) -> [PhraseMatch] {
        let tokens = Self.tokens(sentence)
        var out: [PhraseMatch] = []
        var i = 0
        while i < tokens.count {
            var hit = false
            for len in stride(from: min(6, tokens.count - i), through: 2, by: -1) {
                let joined = tokens[i..<(i + len)].joined(separator: " ")
                if let key = formIndex[joined], let p = phraseByKey[key] {
                    out.append(PhraseMatch(phrase: p, matched: tokens[i..<(i + len)].joined(separator: " ")))
                    i += len
                    hit = true
                    break
                }
            }
            if !hit { i += 1 }
        }
        return out
    }

    /// 中文查詢：列出意思含有這段文字的所有意思（每筆帶拼字）
    func senses(meaningContaining query: String, limit: Int = 12) -> [(term: String, sense: Sense)] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        var out: [(String, Sense)] = []
        for (key, list) in wordSenses.sorted(by: { $0.key < $1.key }) {
            for s in list where s.meaningZh.contains(q) { out.append((key, s)) }
            if out.count >= limit { break }
        }
        return Array(out.prefix(limit))
    }

    /// 所有意思（干擾項用）
    var allWordSenses: [Sense] { wordSenses.values.flatMap { $0 } }

    /// 練習用：所有對照字的拼字
    var contrastTerms: [String] { wordSenses.filter { $0.value.count >= 2 }.keys.sorted() }

    static func normalize(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "’", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
    }

    static func tokens(_ s: String) -> [String] {
        s.lowercased().replacingOccurrences(of: "’", with: "'")
            .components(separatedBy: CharacterSet.letters.union(CharacterSet(charactersIn: "'")).inverted)
            .filter { !$0.isEmpty }
    }

    // MARK: 同步

    /// 啟動與超過 6 小時時向伺服器要新資料；失敗就沿用本機的
    func refreshIfNeeded() {
        if let syncedAt, Date.now.timeIntervalSince(syncedAt) < Self.ttl, !remote.isEmpty { return }
        Task { await sync() }
    }

    func sync() async {
        guard !syncing else { return }
        syncing = true
        defer { syncing = false }
        do {
            let since = syncedAt.map { ISO8601DateFormatter().string(from: $0) } ?? "1970-01-01T00:00:00Z"
            // 片語與對照字是公開內容：用公開金鑰抓，未登入的使用者也拿得到（以前要求登入，未登入永遠是空的）
            let pData = try await Cloud.shared.rpc("phrases_since", ["p_since": since], auth: false, timeout: 15)
            let newPhrases = try Self.decoder.decode([PhraseEntry].self, from: pData)
            let wData = try await Cloud.shared.sendRaw(Self.restURL("juango_senses", [
                URLQueryItem(name: "select", value: "sense_id,entry_type,entry_key,pos,ipa_us,stress_syllable,contrast_type,meaning_zh,example_en,example_zh"),
                URLQueryItem(name: "entry_type", value: "eq.word"),
                URLQueryItem(name: "deleted_at", value: "is.null"),
                URLQueryItem(name: "limit", value: "5000"),
            ]), method: "GET", auth: false, timeout: 15)
            let words = try Self.decoder.decode([Sense].self, from: wData)

            // 增量的片語併進舊的；對照字每次整批取回（只有一百多列）
            var all = remote
            for p in newPhrases { all[p.phraseKey] = p }
            index(phrases: Array(all.values), words: words)
            syncedAt = .now
            save()
        } catch {
            // 離線或伺服器忙：下次再試
        }
    }

    private func index(phrases list: [PhraseEntry], words: [Sense]) {
        remote = Dictionary(list.map { ($0.phraseKey, $0) }, uniquingKeysWith: { _, b in b })
        let extra = Self.bundled.filter { remote[$0.phraseKey] == nil }
        phraseByKey = remote.merging(extra.map { ($0.phraseKey, $0) }) { server, _ in server }
        wordSenses = Dictionary(grouping: words) { ($0.entryKey ?? "").lowercased() }
            .mapValues { $0.sorted { $0.senseId < $1.senseId } }
        var forms: [String: String] = [:]
        for p in extra + list {   // 伺服器的排後面，變化形撞到時以它為準
            forms[Self.normalize(p.phrase)] = p.phraseKey
            for f in p.forms ?? [] { forms[Self.normalize(f.formKey)] = p.phraseKey }
        }
        formIndex = forms
    }

    private func save() {
        let snap = Snapshot(syncedAt: syncedAt, phrases: Array(remote.values),
                            words: wordSenses.values.flatMap { $0 })
        if let data = try? JSONEncoder().encode(snap) { try? data.write(to: Self.file, options: .atomic) }
    }

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    private static func restURL(_ table: String, _ query: [URLQueryItem]) -> URL {
        var c = URLComponents(url: CloudConfig.url.appendingPathComponent("rest/v1/" + table), resolvingAgainstBaseURL: false)!
        c.queryItems = query
        return c.url!
    }
}
