import CoreML
import Foundation
import QuartzCore

/// 在句子裡找出片語（不看清單）。模型是 MiniLM 微調的逐字標記器（B/I/O），
/// 分詞、解碼規則和 tools/phrase-model/train_bert.py 完全一致，用 tools/phrase-model/swift/main.swift 對照 Python 的答案。
final class PhraseTagger {
    struct Span: Equatable { let start: Int; let end: Int; let score: Double; let text: String }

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
    private static let wordRegex = try! NSRegularExpression(pattern: "(?:[\\p{L}\\p{M}]|['\u{2019}])+|[,;:.!?]")
    static func words(_ s: String) -> [(text: String, range: Range<String.Index>)] {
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
        var result: [Span] = [], k = 0
        while k < wp.count {
            if wp[k][1] > max(wp[k][0], wp[k][2]) * 0.5 && wp[k][1] > 0.1 {
                var e = k + 1
                while e < wp.count && wp[e][2] > wp[e][0] { e += 1 }
                if e - k >= 2 {
                    let score = (wp[k][1] + (k + 1 ..< e).map { wp[$0][2] }.reduce(0, +)) / Double(e - k)
                    if score >= threshold { result.append(Span(start: k, end: e, score: score, text: String(sentence[ws[k].range.lowerBound..<ws[e - 1].range.upperBound]))) }
                }
                k = e
            } else { k += 1 }
        }
        return result
    }
}

