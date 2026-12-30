import CoreML
import Foundation
import QuartzCore

/// 在句子裡找出片語（不看清單）。模型是 MiniLM 微調的逐字標記器（B/I/O），
/// 分詞、解碼規則和 tools/phrase-model/train_bert.py 完全一致，用 tools/phrase-model/swift/main.swift 對照 Python 的答案。
final class PhraseTagger {
    /// start..<end 是整段範圍，indices 是片語真正的字：隔開的片語（look it up）中間的字不算，text 也只接片語的字（look up）
    struct Span: Equatable { let start: Int; let end: Int; let indices: [Int]; let score: Double; let text: String }

    static let maxLen = 96
    let model: MLModel
    let vocab: [String: Int32]
    let threshold: Double

    init(modelURL: URL, vocabURL: URL, threshold: Double = 0.6) throws {
        let cfg = MLModelConfiguration(); cfg.computeUnits = .cpuAndNeuralEngine
        model = try MLModel(contentsOf: modelURL, configuration: cfg)
        var v = [String: Int32](); var i: Int32 = 0
        for line in try String(contentsOf: vocabURL, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false) { v[String(line)] = i; i += 1 }
        vocab = v; self.threshold = threshold
    }

    // MARK: 切字：和 Python 的 WORD 正規式一樣（字母、撇號，或單一標點）
    nonisolated private static let wordRegex = try! NSRegularExpression(pattern: "(?:[\\p{L}\\p{M}]|['\u{2019}])+|[,;:.!?]")
    nonisolated static func words(_ s: String) -> [(text: String, range: Range<String.Index>)] {
        let ns = s as NSString
        return wordRegex.matches(in: s, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            Range(m.range, in: s).map { (String(s[$0]), $0) }
        }
    }

    // MARK: BERT（uncased）：小寫、去重音、標點拆開，再 WordPiece
    private static func isPunct(_ c: Unicode.Scalar) -> Bool {
        let v = c.value
        if (33...47).contains(v) || (58...64).contains(v) || (91...96).contains(v) || (123...126).contains(v) { return true }
        switch c.properties.generalCategory {
        case .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation, .initialPunctuation, .finalPunctuation, .otherPunctuation: return true
        default: return false
        }
    }
    private func pieces(of word: String) -> [Int32] {
        let folded = word.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars.filter { $0.properties.generalCategory != .nonspacingMark }
        var parts: [String] = [], cur = ""
        for c in folded {
            if Self.isPunct(c) { if !cur.isEmpty { parts.append(cur); cur = "" }; parts.append(String(c)) } else { cur.unicodeScalars.append(c) }
        }
        if !cur.isEmpty { parts.append(cur) }
        var out: [Int32] = []
        for p in parts {
            let chars = Array(p)
            if chars.count > 100 { out.append(vocab["[UNK]"]!); continue }
            var start = 0, sub: [Int32] = [], bad = false
            while start < chars.count {
                var end = chars.count, found: Int32?
                while start < end {
                    let piece = (start > 0 ? "##" : "") + String(chars[start..<end])
                    if let id = vocab[piece] { found = id; break }
                    end -= 1
                }
                guard let id = found else { bad = true; break }
                sub.append(id); start = end
            }
            out += bad ? [vocab["[UNK]"]!] : sub
        }
        return out
    }

    // MARK: 標記
    func spans(in sentence: String) throws -> [Span] {
        let ws = Self.words(sentence)
        guard ws.count >= 2 else { return [] }
        var ids: [Int32] = [vocab["[CLS]"]!], firstOf: [Int] = []   // firstOf[word] = 該字第一個子詞的位置
        for w in ws {
            let p = pieces(of: w.text)
            if ids.count + p.count >= Self.maxLen - 1 || p.isEmpty { firstOf.append(-1); continue }
            firstOf.append(ids.count); ids += p
        }
        ids.append(vocab["[SEP]"]!)
        let n = ids.count
        let idArr = try MLMultiArray(shape: [1, NSNumber(value: Self.maxLen)], dataType: .int32)
        let maskArr = try MLMultiArray(shape: [1, NSNumber(value: Self.maxLen)], dataType: .int32)
        for i in 0..<Self.maxLen { idArr[i] = NSNumber(value: i < n ? ids[i] : 0); maskArr[i] = NSNumber(value: i < n ? 1 : 0) }
        let out = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["ids": idArr, "mask": maskArr]))
        let logits = out.featureValue(for: "logits")!.multiArrayValue!
        let stride = logits.strides.map { $0.intValue }   // 輸出有補位（每列 32 格），要照 strides 讀
        func at(_ pos: Int, _ c: Int) -> Double {
            let off = pos * stride[1] + c * stride[2]
            switch logits.dataType {
            case .float16: return Double(logits.dataPointer.assumingMemoryBound(to: Float16.self)[off])
            case .float32: return Double(logits.dataPointer.assumingMemoryBound(to: Float32.self)[off])
            default: return logits[off].doubleValue
            }
        }
        func prob(_ pos: Int) -> [Double] {
            let l = (0..<3).map { at(pos, $0) }
            let m = l.max()!; let e = l.map { exp($0 - m) }; let s = e.reduce(0, +); return e.map { $0 / s }
        }
        let wp: [[Double]] = firstOf.map { $0 < 0 ? [1, 0, 0] : prob($0) }
        return Self.decode(wp, words: ws.map(\.text)).filter { $0.score >= threshold }.map { ix, score in
            // 相連的字照原文取（保留連字號），隔開的各段用空白接起來
            var parts: [ClosedRange<Int>] = []
            for i in ix { if let last = parts.last, last.upperBound + 1 == i { parts[parts.count - 1] = last.lowerBound...i } else { parts.append(i...i) } }
            let text = parts.map { String(sentence[ws[$0.lowerBound].range.lowerBound..<ws[$0.upperBound].range.upperBound]) }.joined(separator: " ")
            return Span(start: ix[0], end: ix[ix.count - 1] + 1, indices: ix, score: score, text: text)
        }
    }

    /// B 後面連續的 I 是一個片語；B 後面一個 I 都沒有時，往後最多跳過 8 個字找落單的 I（look it up），遇到標點或另一個 B 就停。
    /// 和 dist/phrase-model/v2/sep_eval.py 的 gapdec=1 相同
    private static func decode(_ wp: [[Double]], words: [String]) -> [(indices: [Int], score: Double)] {
        func isB(_ i: Int) -> Bool { wp[i][1] > max(wp[i][0], wp[i][2]) * 0.5 && wp[i][1] > 0.1 }
        func isI(_ i: Int) -> Bool { wp[i][2] > wp[i][0] }
        var result: [(indices: [Int], score: Double)] = [], k = 0
        while k < wp.count {
            guard isB(k) else { k += 1; continue }
            var e = k + 1
            while e < wp.count, isI(e) { e += 1 }
            var ix = Array(k..<e)
            if ix.count == 1 {
                var g = e
                while g < wp.count, g - e <= 8, !",;:.!?".contains(words[g]), !isI(g), !isB(g) { g += 1 }
                if g < wp.count, g - e <= 8, isI(g), !",;:.!?".contains(words[g]) { while g < wp.count, isI(g) { ix.append(g); g += 1 } }
            }
            if ix.count >= 2 { result.append((ix, (wp[k][1] + ix.dropFirst().map { wp[$0][2] }.reduce(0, +)) / Double(ix.count))) }
            k = e
        }
        return result
    }
}

// MARK: - Chunker (Beta)：用模型找出文章裡的片語（不看清單）。設定 › AI 功能開啟後才下載模型
import CloudKit
import SwiftUI

enum DevPhrases {
    /// Dev 版（bundle id 以 .dev 結尾）：錄影模式、單字詳情頁那排帶信心值的標記只在這裡出現
    nonisolated static var isDevBuild: Bool { Bundle.main.bundleIdentifier?.hasSuffix(".dev") == true }
    /// 文章找片語：設定開了而且模型已下載
    static var enabled: Bool { ChunkerModel.shared.on && ChunkerModel.shared.ready }
    /// 模型剛下載好或被刪掉：下次標記時重新載入
    static func reset() { queue.async { tagger = nil; failed = false } }

    private static let queue = DispatchQueue(label: "juango.phrase-tagger", qos: .userInitiated)
    nonisolated(unsafe) private static var tagger: PhraseTagger?
    nonisolated(unsafe) private static var failed = false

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

    /// 「介系詞＋限定詞＋名詞」這種普通的時間地點片語（in a statement、around the same time）不算要背的片語；
    /// 結尾是介系詞的（at the end of、in the face of）和固定說法（keep：at the same time、on the rise）除外。
    static func isPlainAdjunct(_ text: String) -> Bool {
        let w = text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)
        if keep.contains(w.joined(separator: " ")) { return false }   // 要最先看：now that、one by one 會被下面幾條擋掉
        // 片語不會停在限定詞或代名詞上（changing my、rejected their）
        if let last = w.last, dets.contains(last) || ["my", "your", "him", "them", "me", "us", "it"].contains(last) { return true }
        // 被動語態「過去分詞＋by」（frustrated by、criticized by）不算要背的片語
        if w.count == 2, w[1] == "by", w[0].hasSuffix("ed") || w[0].hasSuffix("en") { return true }
        guard w.count >= 3, w.count <= 5, preps.contains(w[0]), dets.contains(w[1]) else { return false }
        if preps.contains(w[w.count - 1]) || ["of", "to", "with", "as"].contains(w[w.count - 1]) { return false }
        return true
    }

    /// 搜尋和課文頁用：信心 0.75 以上（跟文章頁一樣）
    static func confident(in sentence: String) async -> [PhraseTagger.Span] {
        await spans(in: sentence).filter { $0.score >= 0.75 }
    }

    /// 小寫、只留字母和撇號，用來把模型找到的片語對回畫面上的字
    nonisolated static func bare(_ w: some StringProtocol) -> String {
        String(w.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").filter { $0.isLetter || $0 == "'" })
    }

    /// 模型找到的片語是畫面上的哪幾個字。模型的斷字和畫面不同（標點、連字號），用「第幾個字母」對照；
    /// 字母對不起來才改用文字找
    nonisolated static func positions(of span: PhraseTagger.Span, sentence: String, in words: [String]) -> [Int] {
        let tokens = PhraseTagger.words(sentence).map { $0.text.filter(\.isLetter) }, shown = words.map { $0.filter(\.isLetter) }
        guard tokens.joined() == shown.joined() else { return positions(of: span.text, in: words) }
        let owner = shown.enumerated().flatMap { i, w in Array(repeating: i, count: w.count) }
        var starts = [0]
        for t in tokens { starts.append(starts[starts.count - 1] + t.count) }
        return Set(span.indices.flatMap { owner[starts[$0]..<starts[$0 + 1]] }).sorted()
    }

    /// 片語在這串字裡的位置（連續相同的字）；找不到就是空的
    nonisolated static func positions(of phrase: String, in words: [String]) -> [Int] {
        let want = phrase.split(whereSeparator: \.isWhitespace).map(bare).filter { !$0.isEmpty }
        let have = words.map(bare)
        guard !want.isEmpty, want.count <= have.count else { return [] }
        for i in 0...(have.count - want.count) where Array(have[i..<(i + want.count)]) == want { return Array(i..<(i + want.count)) }
        return []
    }

    /// 載入模型和標記都在背景佇列，不卡主執行緒。
    static func spans(in sentence: String) async -> [PhraseTagger.Span] {
        await withCheckedContinuation { cont in
            queue.async {
                if tagger == nil, !failed {
                    if ChunkerModel.installed, let v = Bundle.main.url(forResource: "phrase-vocab", withExtension: "txt") {
                        tagger = try? PhraseTagger(modelURL: ChunkerModel.compiledURL, vocabURL: v)
                    }
                    failed = tagger == nil
                }
                cont.resume(returning: ((try? tagger?.spans(in: sentence)) ?? []).filter { !isPlainAdjunct($0.text) })
            }
        }
    }
}

extension DevPhrases {
    struct Found: Identifiable { let term: String; let count: Int; let score: Double; var id: String { term } }

    /// 整篇文章切句後逐句標記，同一個片語合併、依出現次數和信心排序。
    /// onUpdate：每分析完一句就回報目前的結果（主執行緒），畫面可以一個一個長出片語。
    static func found(in text: String, limit: Int = 60, onUpdate: (@MainActor ([Found]) -> Void)? = nil, onMeaning: (@MainActor (String) -> Void)? = nil) async -> [Found] {
        if ChunkerMode.on, text == ChunkerMode.article, !ChunkerMode.timing {   // 錄影模式：寫死的時間表，不載入模型
            return await ChunkerMode.replay(onUpdate: onUpdate, onMeaning: onMeaning)
        }
        var sentences: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { s, _, _, _ in
            if let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), s.split(separator: " ").count >= 3 { sentences.append(s) }
        }
        func result(_ agg: [String: (n: Int, sum: Double)]) -> [Found] {
            agg.map { Found(term: $0.key, count: $0.value.n, score: $0.value.sum / Double($0.value.n)) }
                .filter { $0.score >= (ChunkerMode.on ? 0.7 : 0.75) }   // 錄影模式門檻較低
                .sorted { ($0.count, $0.score) > ($1.count, $1.score) }.prefix(limit).map { $0 }
        }
        var agg: [String: (n: Int, sum: Double)] = [:]
        let t0 = CACurrentMediaTime()
        for (i, s) in sentences.prefix(400).enumerated() {
            let t1 = CACurrentMediaTime()
            let spans = await spans(in: s)
            if ChunkerMode.timing {   // 量時間：每個片語辨識出來的時刻（從開始分析算起）和這句推論花的時間
                let now = (CACurrentMediaTime() - t0) * 1000, cost = (CACurrentMediaTime() - t1) * 1000
                print(String(format: "PHRASETIME sentence=%d t=%.0f infer=%.0f", i, now, cost), spans.map { "\($0.text.lowercased())|\(String(format: "%.3f", $0.score))" }.joined(separator: ";"))
            }
            for sp in spans {
                let key = sp.text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
                    .split(whereSeparator: \.isWhitespace).joined(separator: " ")
                agg[key, default: (0, 0)].n += 1; agg[key, default: (0, 0)].sum += sp.score
            }
            if let onUpdate { let r = result(agg); await MainActor.run { onUpdate(r) } }
        }
        return result(agg)
    }
}

struct DevPhraseRow: View {
    let sentence: String
    @State private var spans: [PhraseTagger.Span]?

    var body: some View {
        if DevPhrases.isDevBuild, ChunkerModel.shared.ready {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(ChunkerModel.shared.name)（Dev）").font(.app(.caption, .bold)).foregroundStyle(.textSecondary)
                if let spans {
                    if spans.isEmpty { Text("沒有").font(.app(.footnote)).foregroundStyle(.textSecondary) }
                    else {
                        Text(spans.map { "\($0.text)（\(Int($0.score * 100))%）" }.joined(separator: "　"))
                            .font(.app(.footnote, .semibold)).foregroundStyle(Color.themeAccent)
                    }
                } else { ProgressView().controlSize(.small) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .task(id: sentence) { spans = await DevPhrases.spans(in: sentence) }
        }
    }
}

/// Chunker 模型的下載與刪除。模型不放進 App（約 22 MB），放在 CloudKit 公開資料庫（tools/phrase-model/upload_model.py）：
/// record type ContentPatch，一個檔案一筆（chunker-manifest、chunker-model、chunker-weights），下載後在手機上編譯成 .mlmodelc。
/// 開關只記在這支手機（不跟帳號同步），換手機登入不會出現「開著卻沒有模型」。
@Observable final class ChunkerModel {
    static let shared = ChunkerModel()
    static let size: Int64 = 22_700_000
    private static let files = [("chunker-manifest", "Manifest.json"),
                                ("chunker-model", "Data/com.apple.CoreML/model.mlmodel"),
                                ("chunker-weights", "Data/com.apple.CoreML/weights/weight.bin")]
    nonisolated static var compiledURL: URL { URL.applicationSupportDirectory.appending(path: "PhraseModel.mlmodelc") }
    nonisolated static var installed: Bool { FileManager.default.fileExists(atPath: compiledURL.path) }

    private(set) var on = UserDefaults.standard.bool(forKey: "chunkerOn")
    /// 模型在手機上（畫面跟著更新；installed 是直接看檔案）
    private(set) var ready = ChunkerModel.installed
    /// 下載中（0～1）；nil 是沒有在下載
    private(set) var progress: Double?
    private(set) var failure: String?
    /// 雲端有比手機上新的模型。只提示，按了「更新」才下載
    private(set) var hasUpdate = false
    private(set) var latest = 0
    /// 手機上模型的版本。1.1.0 (15) 以前沒有記，那時雲端只有第 1 版
    private var version = UserDefaults.standard.object(forKey: "chunkerVersion") as? Int ?? 1 {
        didSet { UserDefaults.standard.set(version, forKey: "chunkerVersion") }
    }
    /// 顯示名稱跟著手機上的模型走，換模型不用改 App。雲端版本 1、2 是 1.0、2.0；之後用兩位數，21 是 2.1、30 是 3.0。還沒下載不寫版本
    var name: String {
        guard ready else { return "Chunker (Beta)" }
        return "Chunker \(version < 10 ? "\(version).0" : "\(version / 10).\(version % 10)") (Beta)"
    }

    /// 只讀雲端的版本號，不下載模型；讀不到就下次再看
    func checkUpdate() async {
        guard on, Self.installed, progress == nil else { return }
        let id = CKRecord.ID(recordName: "chunker-manifest")
        let found = try? await CKContainer(identifier: "iCloud.me.howweichi.juango").publicCloudDatabase.records(for: [id], desiredKeys: ["version"])
        guard case .success(let r)? = found?[id], let version = r["version"] as? Int else { return }
        latest = version
        hasUpdate = on && Self.installed && version > self.version
    }

    func set(_ value: Bool) {
        on = value
        UserDefaults.standard.set(value, forKey: "chunkerOn")
        if value { Task { await download() } } else if progress == nil { remove() }
    }

    /// 開著但模型不在（下載到一半被關掉 App）：打開設定頁或文章頁時補下載
    func ensure() { if on, !Self.installed { Task { await download() } } }

    private func remove() {
        try? FileManager.default.removeItem(at: Self.compiledURL)
        ready = false
        hasUpdate = false
        failure = nil
        DevPhrases.reset()
    }

    /// 更新時舊模型留到新的編譯好才換掉，失敗照樣能用
    func download() async {
        guard !Self.installed || hasUpdate, progress == nil else { return }
        progress = 0; failure = nil
        let tmp = FileManager.default.temporaryDirectory.appending(path: "PhraseModel-\(UUID().uuidString).mlpackage")
        defer { try? FileManager.default.removeItem(at: tmp) }
        do {
            let records = try await fetch()
            // 三個檔案要是同一版；剛好遇到雲端在換就當作失敗，讓使用者重試
            let versions = Set(records.values.map { $0["version"] as? Int ?? 1 })
            guard versions.count == 1, let version = versions.first else { throw CocoaError(.fileReadCorruptFile) }
            for (name, path) in Self.files {
                guard let src = (records[name]?["data"] as? CKAsset)?.fileURL else { throw CocoaError(.fileNoSuchFile) }
                let dest = tmp.appending(path: path)
                try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: src, to: dest)
            }
            let compiled = try await MLModel.compileModel(at: tmp)
            try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            if Self.installed { _ = try FileManager.default.replaceItemAt(Self.compiledURL, withItemAt: compiled) }
            else { try FileManager.default.moveItem(at: compiled, to: Self.compiledURL) }
            self.version = version
            hasUpdate = false
            ready = true
            progress = nil
            DevPhrases.reset()
            if !on { remove() }   // 下載中被關掉
        } catch {
            progress = nil
            failure = Self.installed ? "更新失敗" : "下載失敗"
            if !on { remove() }
            DevLog.add("app", "chunker download: \(error.localizedDescription)")
        }
    }

    private final class Box: @unchecked Sendable { var records: [String: CKRecord] = [:] }

    /// 三筆一起抓；進度看權重檔（佔了幾乎全部大小）
    private func fetch() async throws -> [String: CKRecord] {
        let db = CKContainer(identifier: "iCloud.me.howweichi.juango").publicCloudDatabase
        let box = Box()
        return try await withCheckedThrowingContinuation { cont in
            let op = CKFetchRecordsOperation(recordIDs: Self.files.map { CKRecord.ID(recordName: $0.0) })
            op.qualityOfService = .userInitiated
            op.perRecordProgressBlock = { id, p in
                guard id.recordName == "chunker-weights" else { return }
                Task { @MainActor in if self.progress != nil { self.progress = p } }
            }
            op.perRecordResultBlock = { id, result in
                if case .success(let r) = result { box.records[id.recordName] = r }
            }
            op.fetchRecordsResultBlock = { result in
                switch result {
                case .success: cont.resume(returning: box.records)
                case .failure(let e): cont.resume(throwing: e)
                }
            }
            db.add(op)
        }
    }
}

/// 有新版模型時的一列，用在設定頁；打開 App 時另外會跳提醒（Updates.swift）。下載中顯示進度，失敗可以重試
struct ChunkerStatusRow: View {
    private var chunker: ChunkerModel { .shared }
    var body: some View {
        if let p = chunker.progress {
            ProgressView(value: p) { Text("下載中 \(Int(p * 100))%").font(.app(.footnote)) }.sectionRow()
        } else if chunker.on, chunker.failure != nil || chunker.hasUpdate {
            Button { Task { await chunker.download() } } label: {
                HStack {
                    Text(chunker.failure ?? "有新版模型（約 \(ChunkerModel.size.formatted(.byteCount(style: .file)))）").foregroundStyle(.textSecondary)
                    Spacer()
                    Text(chunker.failure == nil ? "更新" : "重試").foregroundStyle(Color.themeAccent)
                }
                .font(.app(.footnote)).sectionRow().contentShape(Rectangle())
            }
            .buttonStyle(.press)
        }
    }
    static var visible: Bool { let c = ChunkerModel.shared; return c.progress != nil || (c.on && (c.failure != nil || c.hasUpdate)) }
}
