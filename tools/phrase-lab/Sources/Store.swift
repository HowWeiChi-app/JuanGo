import CoreML
import Foundation
import Observation

/// 一個片語的位置：第幾句、從第幾個字到第幾個字（不含），字的切法和 PhraseTagger.words 相同
struct Mark: Codable, Hashable { var s: Int; var a: Int; var b: Int; var text: String; var score: Double?
    var ix: [Int]? = nil   // 隔開的片語（look it up）真正的字；相連的是 nil
    func has(_ i: Int) -> Bool { ix?.contains(i) ?? (a <= i && i < b) }
}

/// 一篇文章一個 JSON（Documents/articles），之後用 tools/phrase-lab/讀回數據.sh 從電腦讀回
struct Article: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date.now
    var model = Lab.modelName
    var text: String
    var sentences: [String] = []
    var found: [Mark] = []      // 模型標的，信心 0.3 以上全存
    var wrong: Set<Mark> = []   // 使用者說標錯
    var fixed: Set<Mark> = []   // 頭尾不準、已改選（原本那個）
    var missed: [Mark] = []     // 使用者補的（漏掉的，或改選後的）
    var reviewed = false        // 看完了：沒動的就當作標對

    /// 畫面上顯示的：信心 0.6 以上，而且過得了捲字的過濾
    var shown: [Mark] { found.filter { ($0.score ?? 0) >= 0.6 && !Lab.isPlainAdjunct($0.text) } }
    var good: [Mark] { (shown.filter { !wrong.contains($0) && !fixed.contains($0) } + missed).sorted { ($0.s, $0.a) < ($1.s, $1.a) } }
    var title: String { sentences.first ?? text }

    /// 圈一個片語：和模型標的重疊＝原本頭尾不準；和自己補過的重疊就換成新的
    mutating func add(s: Int, a: Int, b: Int) {
        let hit = { (m: Mark) in m.s == s && (a..<b).contains(where: m.has) }
        if let same = shown.first(where: { $0.s == s && $0.a == a && $0.b == b && $0.ix == nil }) { wrong.remove(same); fixed.remove(same); missed.removeAll(where: hit); return }   // 圈回原本的：等於沒標錯
        for o in shown where hit(o) { wrong.remove(o); fixed.insert(o) }
        missed.removeAll(where: hit)
        missed.append(Mark(s: s, a: a, b: b, text: Lab.text(sentences[s], a, b), score: nil))
    }
    /// 移除自己補的，被它蓋掉的原本標記放回來
    mutating func remove(_ m: Mark) {
        missed.removeAll { $0 == m }
        fixed = fixed.filter { f in !(f.s == m.s && (m.a..<m.b).contains(where: f.has)) || missed.contains { $0.s == f.s && ($0.a..<$0.b).contains(where: f.has) } }
    }
}

enum Lab {
    static let modelName = "v8a-c10"
    /// 從 PDF、掃描或網頁複製的文章，一句話常被硬換行切成好幾段：前一行沒有句尾標點，就和下一行接回去。
    /// 空行、條列（•、1.）、標題（前一行很短，下一行又是大寫開頭）和中文行不接。
    static func joinLines(_ text: String) -> String {
        var out: [String] = []
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if let prev = out.last, let end = prev.last, let first = line.first, !".!?:;。！？：；".contains(prev.last(where: { !"\"”’')）」".contains($0) }) ?? end),
               prev.range(of: "[A-Za-z]", options: .regularExpression) != nil, line.range(of: "^([•●▪*]|[0-9]+[.)]|[(（]?[A-Ea-e][)）])", options: .regularExpression) == nil,
               first.isASCII, first.isLowercase || "-–—,(".contains(first) || prev.split(separator: " ").count >= 7 {
                out[out.count - 1] = prev + (end == "-" && prev.dropLast().last?.isLetter == true && first.isLetter ? "" : " ") + line
            } else { out.append(line) }
        }
        return out.joined(separator: "\n")
    }
    static func sentences(_ raw: String) -> [String] {
        let text = joinLines(raw)
        var out: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { s, _, _, _ in
            if let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty { out.append(s) }
        }
        return out
    }
    /// 顯示用的字：每個字連同後面到下一個字之前的數字、符號，畫面才不會少東西
    static func display(_ s: String) -> [(text: String, gap: Bool)] {   // gap：後面有空白（標點前面就沒有）
        let ws = PhraseTagger.words(s)
        return ws.enumerated().map { i, w in
            let from = i == 0 ? s.startIndex : w.range.lowerBound, to = i + 1 < ws.count ? ws[i + 1].range.lowerBound : s.endIndex
            return (s[from..<to].trimmingCharacters(in: .whitespacesAndNewlines), s[from..<to].last?.isWhitespace == true)
        }
    }
    static func text(_ s: String, _ a: Int, _ b: Int) -> String {
        let ws = PhraseTagger.words(s)
        return String(s[ws[a].range.lowerBound..<ws[b - 1].range.upperBound])
    }

    // 和捲字 DevPhrases.isPlainAdjunct 相同
    private static let preps: Set<String> = ["in", "at", "on", "during", "within", "around", "throughout", "after", "before", "over", "under", "near", "by", "for", "from", "since", "until", "behind", "beside", "along", "across", "inside", "outside", "into", "onto"]
    private static let dets: Set<String> = ["a", "an", "the", "this", "that", "these", "those", "my", "his", "her", "its", "our", "their", "your", "same", "one", "each", "every", "any", "some", "another", "other"]
    private static let keep = Set(["at the same time", "in the end", "on the other hand", "in the meantime", "by the way", "in the long run", "for the first time", "in a way", "at the moment", "in the first place", "in the past", "on the whole",
        "in the near future", "in the short term", "in the long term", "in a word", "in other words", "in a sense", "in a row", "in a hurry", "in a rush", "in any case", "in the dark", "in the way", "in the works", "in the making", "in the lead", "in the spotlight", "in the background", "in the same boat", "in this way", "in a nutshell",
        "on the rise", "on the bright side", "on the contrary", "on the one hand", "on the spot", "on the surface", "on the market", "on the horizon", "on the house", "on the line", "on the lookout", "on the move", "on the go", "on the run", "on the brink", "on the verge", "on the sidelines", "on the payroll", "on a budget", "on a daily basis", "on a regular basis",
        "at a distance", "at a glance", "at a loss", "at any cost", "at any rate", "at the last minute", "at the latest", "at the crack of dawn",
        "for a while", "for a change", "for the better", "for the moment", "for the most part", "for the time being",
        "along the way", "around the clock", "around the corner", "behind the scenes", "by the time", "from a distance", "over the counter", "over the moon", "under the weather", "under the table",
        "now that", "provided that", "given that", "such that", "in order that", "on condition that", "the fact that", "make sure that", "worth it", "all the same", "each other", "one another", "one after another", "one by one"])
        .union(["my", "your", "his", "her", "its", "our", "their"].flatMap { ["on \($0) own", "for \($0) part"] })
    static func isPlainAdjunct(_ text: String) -> Bool {
        let w = text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)
        if keep.contains(w.joined(separator: " ")) { return false }   // 要最先看：now that、one by one 會被下面幾條擋掉
        if let last = w.last, dets.contains(last) || ["my", "your", "him", "them", "me", "us", "it"].contains(last) { return true }
        if w.count == 2, w[1] == "by", w[0].hasSuffix("ed") || w[0].hasSuffix("en") { return true }
        guard w.count >= 3, w.count <= 5, preps.contains(w[0]), dets.contains(w[1]) else { return false }
        if preps.contains(w[w.count - 1]) || ["of", "to", "with", "as"].contains(w[w.count - 1]) { return false }
        return true
    }

    private static let queue = DispatchQueue(label: "phrase-lab", qos: .userInitiated)
    nonisolated(unsafe) private static var tagger: PhraseTagger?
    /// 逐句標記；模型載不起來就回傳 nil
    static func find(_ sentences: [String]) async -> [Mark]? {
        await withCheckedContinuation { cont in
            queue.async {
                if tagger == nil, let m = Bundle.main.url(forResource: "PhraseModel", withExtension: "mlmodelc"), let v = Bundle.main.url(forResource: "phrase-vocab", withExtension: "txt") {
                    tagger = try? PhraseTagger(modelURL: m, vocabURL: v, threshold: 0.3)
                }
                guard let tagger else { cont.resume(returning: nil); return }
                var out: [Mark] = []
                for (i, s) in sentences.enumerated() where s.split(separator: " ").count >= 3 {
                    out += ((try? tagger.spans(in: s)) ?? []).map { Mark(s: i, a: $0.start, b: $0.end, text: $0.text, score: ($0.score * 1000).rounded() / 1000, ix: $0.indices.count == $0.end - $0.start ? nil : $0.indices) }
                }
                cont.resume(returning: out)
            }
        }
    }
}

@MainActor @Observable final class Store {
    static let dir = URL.documentsDirectory.appending(path: "articles")
    private(set) var articles: [Article] = []
    var busy = false
    var problem: String?

    init() {
        try? FileManager.default.createDirectory(at: Self.dir, withIntermediateDirectories: true)
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.dir, includingPropertiesForKeys: nil)) ?? []
        articles = files.filter { $0.pathExtension == "json" }.compactMap { try? Self.decoder.decode(Article.self, from: Data(contentsOf: $0)) }.sorted { $0.date > $1.date }
    }
    private static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()
    private static let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.sortedKeys, .prettyPrinted]; return e }()

    /// 貼上就分析並存檔，回傳新文章的 id；同一篇貼第二次就打開原本那篇
    func add(_ raw: String) async -> UUID? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.range(of: "[A-Za-z]{2,}", options: .regularExpression) != nil else { problem = "剪貼簿裡沒有英文文章。"; return nil }
        if let old = articles.first(where: { $0.text == text }) { return old.id }
        busy = true; defer { busy = false }
        var a = Article(text: text); a.sentences = Lab.sentences(text)
        guard let found = await Lab.find(a.sentences) else { problem = "模型載入失敗。"; return nil }
        a.found = found
        guard save(a) else { return nil }
        articles.insert(a, at: 0)
        return a.id
    }
    /// 切句方式改過之後，還沒看完也沒標過的文章重新分析；標過的不動，免得位置對不上
    func refresh() async {
        for a in articles where !a.reviewed && a.wrong.isEmpty && a.fixed.isEmpty && a.missed.isEmpty {
            var b = a; b.sentences = Lab.sentences(a.text)
            guard b.sentences != a.sentences || a.model != Lab.modelName, let found = await Lab.find(b.sentences), articles.contains(a) else { continue }   // 分析時被改過就不蓋掉
            b.found = found; b.model = Lab.modelName; update(b)
        }
    }
    /// 測試用：分析後只放在記憶體，並示範一個標錯和一個補上的
    func preview(_ text: String) async -> UUID? {
        var a = Article(text: text); a.sentences = Lab.sentences(text)
        let r = await Lab.find(a.sentences); print("SELFTEST", r?.map { "\($0.text)|\($0.score ?? 0)" }.joined(separator: ";") ?? "模型載入失敗")
        a.found = r ?? []; if let x = a.shown.last { a.wrong = [x] }
        articles.insert(a, at: 0); return a.id
    }
    func update(_ a: Article) { if save(a), let i = articles.firstIndex(where: { $0.id == a.id }) { articles[i] = a } }
    func delete(_ a: Article) {
        try? FileManager.default.removeItem(at: Self.dir.appending(path: "\(a.id.uuidString).json"))
        articles.removeAll { $0.id == a.id }
    }
    private func save(_ a: Article) -> Bool {
        do { try Self.encoder.encode(a).write(to: Self.dir.appending(path: "\(a.id.uuidString).json"), options: .atomic); return true }
        catch { problem = "存檔失敗：\(error.localizedDescription)"; return false }
    }
}
