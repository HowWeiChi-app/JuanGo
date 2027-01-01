import SwiftUI
import SwiftData
import Vision
import NaturalLanguage
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - OCR with word boxes

nonisolated struct ScanToken: Identifiable {
    let id: Int
    let text: String
    /// normalized, top-left origin
    let rect: CGRect
    let entry: DictEntry?
    /// Part of speech this occurrence has in its sentence ("v.", "n." …), from NaturalLanguage.
    var context: String? = nil
    /// occurrences of the same word share one selection key
    var key: String { entry?.w ?? text.lowercased() }

    /// The part of speech this occurrence counts as. The dictionary lists every part of speech a word
    /// can have ("pressure" is n./v.), so the word is classified by how this sentence uses it.
    /// - the sentence's use, when the dictionary allows it ("Parents pressure…" → v.)
    /// - a verb-like use of a modal (must, will) → aux.
    /// - the sentence's use contradicts the dictionary → [] (unclear, so no part-of-speech filter picks it)
    /// - no sentence information (a lone heading word) → the dictionary's list
    var usedAs: [String] {
        guard let tags = entry?.posTags, !tags.isEmpty else { return [] }
        guard let context else { return tags }
        if context == "v.", tags.contains("aux.") { return ["aux."] }
        return tags.contains(context) ? [context] : []
    }
}

/// 照片上的一個片語。內建片語表有的，或單字統整頁印的；跨行時每行一個框
struct ScanPhrase {
    /// 選取和加入時用的寫法（片語表的原形，或頁面上印的樣子）
    let term: String
    let rects: [CGRect]
    var meaning = ""
}

struct ScanResult: Identifiable {
    let id = UUID()
    let image: UIImage
    let tokens: [ScanToken]
    var phrases: [ScanPhrase] = []
    /// Filled when the photo is a word list (單字統整): the part of speech and meanings printed on it.
    var glossary: [GlossaryEntry] = []
}

/// The one Vision text-recognition setup, shared by the word scanner and the textbook shelf (課文書架).
nonisolated enum TextRecognition {
    static func request(languages: [String]) -> VNRecognizeTextRequest {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.recognitionLanguages = languages
        req.usesLanguageCorrection = true
        return req
    }
}

enum PhotoScanner {
    /// Redraws the photo upright (so Vision boxes map straight onto it) and caps its size.
    nonisolated static func upright(_ image: UIImage, maxSide: CGFloat = 2400) -> UIImage {
        let s = image.size
        let scale = min(1, maxSide / max(s.width, s.height))
        let size = CGSize(width: (s.width * scale).rounded(), height: (s.height * scale).rounded())
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1
        return UIGraphicsImageRenderer(size: size, format: fmt).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }

    /// 放正、辨識、整理都在背景做，轉圈圈和關相機的動畫才不會停住。
    /// 只有系統的拼字檢查（UITextChecker 規定）和比對片語在主執行緒，都很快。
    static func scan(_ raw: UIImage) async -> ScanResult? {
        guard let page = await Task.detached(priority: .userInitiated, operation: { await read(raw) }).value else { return nil }
        var glossary = page.glossary
        if !glossary.isEmpty {
            let list = glossary
            let known = Set(ScanCheck.unknownWords(list).filter { OCRFixer.spelledRight($0) })
            glossary = await Task.detached(priority: .userInitiated) {
                // 單字表上有可疑的字，才用英文辨識器再讀一次來比對
                guard let cg = page.image.cgImage, list.contains(where: { ScanCheck.doubtful($0, isWord: known.contains) }) else { return list }
                let others = await latinReadings(cg).map { GlossaryParser.rows(from: GlossaryParser.secondReading(page.lines, latin: $0)) }
                return clean(GlossaryParser.parse(rows: page.rows, others: others))
            }.value
        }
        return ScanResult(image: page.image, tokens: page.tokens, phrases: phrases(in: page.printed, listed: glossary), glossary: glossary)
    }

    nonisolated private struct Reading: @unchecked Sendable {
        let image: UIImage, printed: [Printed], tokens: [ScanToken], lines: [(text: String, box: CGRect)], rows: [String], glossary: [GlossaryEntry]
    }

    nonisolated private static func read(_ raw: UIImage) async -> Reading? {
        let image = upright(raw)
        guard let cg = image.cgImage else { return nil }
        let (printed, text, lines) = await recognizeWords(cg)
        let words = printed.filter { $0.text.count >= 2 }
        let used = partsOfSpeech(in: text, at: words.map(\.loc))
        let tokens = words.enumerated().map { i, w in
            ScanToken(id: i, text: w.text, rect: w.rect, entry: Dictionary_.lookup(w.text), context: used[i])
        }
        let rows = GlossaryParser.rows(from: lines)
        return Reading(image: image, printed: printed, tokens: tokens, lines: lines, rows: rows, glossary: clean(GlossaryParser.parse(rows: rows)))
    }

    nonisolated private static func clean(_ list: [GlossaryEntry]) -> [GlossaryEntry] {
        list.map { g in
            var g = g
            g.term = GlossaryParser.cleanTerm(g.term)
            g.otherTerms = g.otherTerms.map { GlossaryParser.cleanTerm($0) }
            return g
        }
    }

    /// 只認英文再讀一次，每行最多三種讀法。中文辨識器（recognizeWords）每行只給一種，沒有候選字可以比
    nonisolated private static func latinReadings(_ cg: CGImage) async -> [[(text: String, box: CGRect)]] {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let req = TextRecognition.request(languages: ["en-US"])
                try? VNImageRequestHandler(cgImage: cg, orientation: .up).perform([req])
                let found = (req.results ?? []).map { (box: $0.boundingBox, texts: $0.topCandidates(3).map(\.string)) }.filter { !$0.texts.isEmpty }
                cont.resume(returning: found.isEmpty ? [] : (0..<3).map { k in found.map { ($0.texts[min(k, $0.texts.count - 1)], $0.box) } })
            }
        }
    }

    /// 辨識出的一個英文字：位置、在全文的哪裡、第幾行，後面是不是有標點（片語不能跨過去）
    nonisolated struct Printed { var text: String; let rect: CGRect; let loc: Int; let line: Int; var stop: Bool }

    /// 照片上的片語。先找單字統整頁印的（listed），再對內建片語表；和課文書架同一套規則
    static func phrases(in printed: [Printed], listed: [GlossaryEntry]) -> [ScanPhrase] {
        let words = printed.map { DevPhrases.bare($0.text) }
        var taken = Set<Int>()
        var out: [(at: Int, phrase: ScanPhrase)] = []
        func add(_ start: Int, _ length: Int, _ term: String, _ meaning: String) {
            var rects: [(line: Int, rect: CGRect)] = []
            for w in printed[start..<(start + length)] {
                if let i = rects.firstIndex(where: { $0.line == w.line }) { rects[i].rect = rects[i].rect.union(w.rect) } else { rects.append((w.line, w.rect)) }
            }
            taken.formUnion(start..<(start + length))
            out.append((start, ScanPhrase(term: term, rects: rects.map(\.rect), meaning: meaning)))
        }
        for g in listed {
            let parts = g.term.matches(of: /[A-Za-z]+(?:['’][A-Za-z]+)*/).map { DevPhrases.bare($0.output) }
            guard parts.count >= 2, words.count >= parts.count else { continue }
            if let i = (0...(words.count - parts.count)).first(where: { i in parts.indices.allSatisfy { words[i + $0] == parts[$0] && !taken.contains(i + $0) } }) {
                add(i, parts.count, g.term, g.meanings.joined(separator: "・"))
            }
        }
        // 單字表一列一個詞，不會跨列
        let stops = Set(printed.indices.filter { i in
            printed[i].stop || (!listed.isEmpty && i + 1 < printed.count && printed[i + 1].line != printed[i].line)
        })
        for m in LessonScan.matchPhrases(words, stops: stops) where taken.isDisjoint(with: m.start..<(m.start + m.length)) {
            add(m.start, m.length, m.match.phrase.phrase, m.match.phrase.senses?.first?.meaningZh ?? "")
        }
        return out.sorted { $0.at < $1.at }.map(\.phrase)
    }

    /// Tags each word (given by its UTF-16 offset in `text`) with the part of speech it has in its sentence.
    nonisolated static func partsOfSpeech(in text: String, at locs: [Int]) -> [String?] {
        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = text
        tagger.setLanguage(.english, range: text.startIndex..<text.endIndex)
        let map: [NLTag: String] = [.noun: "n.", .verb: "v.", .adjective: "adj.", .adverb: "adv.",
                                    .preposition: "prep.", .conjunction: "conj.", .pronoun: "pron."]
        return locs.map { loc in
            let i = String.Index(utf16Offset: min(loc, text.utf16.count - 1), in: text)
            return tagger.tag(at: i, unit: .word, scheme: .lexicalClass).0.flatMap { map[$0] }
        }
    }

    /// Words with their boxes, plus the recognised text joined into running prose (lines joined by spaces,
    /// so a sentence that wraps stays one sentence) and each word's UTF-16 offset in it, for tagging.
    nonisolated private static func recognizeWords(_ cg: CGImage) async -> ([Printed], String, [(text: String, box: CGRect)]) {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                // Chinese too: word lists print 中文意思 next to each word, and an English-only
                // recogniser turns those characters into junk "words" (FA, EA…).
                let req = TextRecognition.request(languages: ["zh-Hant", "en-US"])
                try? VNImageRequestHandler(cgImage: cg, orientation: .up).perform([req])
                let ink = InkMap(cg)
                // lines cut off at the photo's edge and text printed on pictures (map labels, speech bubbles) aren't offered
                let results = (req.results ?? []).filter { $0.topCandidates(1).first != nil }
                let boxes = results.map { o in
                    PageReader.Line(words: [TBWord(t: o.topCandidates(1)[0].string)],
                                    box: CGRect(x: o.boundingBox.minX, y: 1 - o.boundingBox.maxY, width: o.boundingBox.width, height: o.boundingBox.height))
                }
                let keep = PageCleaner.regions(boxes, picture: PictureMap(cg), mode: .list).keep
                var out: [Printed] = []
                var full = ""
                var lines: [(text: String, box: CGRect)] = []
                var hyphenated: Int?          // index of a word broken across lines ("trans-")
                for (k, obs) in results.enumerated() where keep[k] {
                    guard let cand = obs.topCandidates(1).first else { continue }
                    let s = cand.string
                    lines.append((s, obs.boundingBox))
                    let base = full.utf16.count
                    full += s + " "
                    let matches = s.matches(of: /[A-Za-z]+(?:['’][A-Za-z]+)*/)
                    for (n, m) in matches.enumerated() {
                        guard let box = (try? cand.boundingBox(for: m.range))?.boundingBox else { continue }
                        var rect = CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
                        rect = ink?.trim(rect) ?? rect
                        var word = String(s[m.range])
                        if n == 0, let h = hyphenated {        // second half of "trans- / portation"
                            word = out[h].text + word
                            out[h].text = word
                            out[h].stop = false
                            hyphenated = nil
                        }
                        // 到下一個英文字之前有標點、中文或數字，片語就不會跨過去
                        let next = n + 1 < matches.count ? matches[n + 1].range.lowerBound : s.endIndex
                        let stop = s[m.range.upperBound..<next].contains { !$0.isWhitespace && !"'’-‐".contains($0) }
                        out.append(Printed(text: word, rect: rect, loc: base + NSRange(m.range, in: s).location, line: k, stop: stop))
                        if n == matches.count - 1 {
                            let rest = s[m.range.upperBound...].trimmingCharacters(in: .whitespaces)
                            hyphenated = (rest == "-" || rest == "‐") ? out.count - 1 : nil
                        }
                    }
                }
                cont.resume(returning: (out, full, lines))
            }
        }
    }
}

/// Grayscale copy of the photo, used to shrink Vision's word boxes (which include the
/// surrounding spaces) down to the actual ink so neighbouring boxes no longer overlap.
nonisolated struct InkMap {
    let w: Int, h: Int
    let px: [UInt8]

    init?(_ cg: CGImage) {
        let W = cg.width, H = cg.height
        var buf = [UInt8](repeating: 0, count: W * H)
        let ok = buf.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
            return true
        }
        guard ok else { return nil }
        w = W; h = H; px = buf
    }

    /// `r` is normalized with a top-left origin.
    func trim(_ r: CGRect) -> CGRect {
        let x0 = max(0, Int(r.minX * CGFloat(w))), x1 = min(w - 1, Int(r.maxX * CGFloat(w)))
        let y0 = max(0, Int(r.minY * CGFloat(h))), y1 = min(h - 1, Int(r.maxY * CGFloat(h)))
        guard x1 - x0 > 4, y1 - y0 > 4 else { return r }
        var hist = [Int](repeating: 0, count: 256)
        for y in stride(from: y0, through: y1, by: 2) { for x in stride(from: x0, through: x1, by: 2) { hist[Int(px[y * w + x])] += 1 } }
        let total = hist.reduce(0, +)
        func percentile(_ p: Double) -> Int {
            var acc = 0
            for (v, c) in hist.enumerated() { acc += c; if Double(acc) >= Double(total) * p { return v } }
            return 255
        }
        let dark = percentile(0.05), paper = percentile(0.7)
        guard paper - dark > 45 else { return r }        // too little contrast to judge
        let thr = UInt8(dark + (paper - dark) / 2)
        // ignore the outer rows so letters from the lines above/below don't count
        let iy0 = y0 + (y1 - y0) / 6, iy1 = y1 - (y1 - y0) / 6
        func hasInk(_ x: Int) -> Bool {
            var n = 0
            for y in iy0...iy1 where px[y * w + x] < thr { n += 1; if n >= 2 { return true } }
            return false
        }
        var l = x0, rr = x1
        while l < rr, !hasInk(l) { l += 1 }
        while rr > l, !hasInk(rr) { rr -= 1 }
        guard rr - l > 2 else { return r }
        let pad = max(1, (y1 - y0) / 12)
        l = max(x0, l - pad); rr = min(x1, rr + pad)
        return CGRect(x: CGFloat(l) / CGFloat(w), y: r.minY, width: CGFloat(rr - l) / CGFloat(w), height: r.height)
    }
}

/// A pinch that also reports where the two fingers are, so the photo can follow them.
struct TwoFingerZoom: UIGestureRecognizerRepresentable {
    var onChange: (UIGestureRecognizer.State, CGPoint, CGFloat) -> Void

    final class Together: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Together { Together() }

    func makeUIGestureRecognizer(context: Context) -> UIPinchGestureRecognizer {
        let g = UIPinchGestureRecognizer()
        g.delegate = context.coordinator
        return g
    }

    func handleUIGestureRecognizerAction(_ g: UIPinchGestureRecognizer, context: Context) {
        // with one finger lifted the middle point jumps to the other one
        if g.state == .changed && g.numberOfTouches < 2 { return }
        onChange(g.state, context.converter.localLocation, g.scale)
    }
}

// MARK: - Filter + instructions

struct ScanFilter: Equatable {
    var minLevel = 1
    var maxLevel = 6
    var pos: Set<String> = []
    var onlyNew = true
    var includeOffList = false

    func accepts(_ t: ScanToken, saved: Set<String>) -> Bool {
        if OCRCandidates.stopwords.contains(t.key) { return false }
        guard let e = t.entry else { return includeOffList && t.text.count >= 3 && !OCRCandidates.stopwords.contains(t.key) && !(onlyNew && saved.contains(t.key)) }
        // words from the 國中小 / test-prep lists carry no 大考 level: they count as "課外字"
        if let lv = Int(e.lv) {
            // not a range: between picking a level and the other one following, the lowest can be above the highest
            guard lv >= minLevel, lv <= maxLevel else { return false }
        } else if !includeOffList { return false }
        if !pos.isEmpty && pos.isDisjoint(with: t.usedAs) { return false }
        if onlyNew && saved.contains(e.w) { return false }
        return true
    }

    var summary: String {
        var parts = [minLevel == maxLevel ? "第\(minLevel)級" : "第\(minLevel)–\(maxLevel)級"]
        if !pos.isEmpty { parts.append(pos.sorted().compactMap { ScanFilter.posNames[$0] }.joined(separator: "/")) }
        if onlyNew { parts.append("未加入") }
        if includeOffList { parts.append("含課外字") }
        return parts.joined(separator: "・")
    }

    static let posNames = ["n.": "名詞", "v.": "動詞", "adj.": "形容詞", "adv.": "副詞", "prep.": "介系詞", "conj.": "連接詞", "pron.": "代名詞", "aux.": "助動詞"]
}

/// What an instruction asks for: a new filter, and whether to select / clear.
struct ScanCommand {
    enum Action { case selectMatches, clear, selectAll, keepSelection, phrases }
    var filter: ScanFilter
    var action: Action
    var words: [String] = []
}

enum InstructionParser {
    private static let digits: [Character: Int] = ["1": 1, "2": 2, "3": 3, "4": 4, "5": 5, "6": 6,
                                                   "一": 1, "二": 2, "兩": 2, "三": 3, "四": 4, "五": 5, "六": 6]

    /// Rule-based understanding of short Chinese / English instructions. Returns nil when nothing was understood.
    static func parse(_ raw: String, current: ScanFilter, tokens: [ScanToken]) -> ScanCommand? {
        let s = raw.lowercased().replacingOccurrences(of: " ", with: "")
        var f = current
        var understood = false
        var action = ScanCommand.Action.selectMatches

        if ["清除", "全不選", "取消全部", "取消選取", "clear", "none"].contains(where: s.contains) { return ScanCommand(filter: f, action: .clear) }

        if s.contains("片語") || s.contains("phrase") { return ScanCommand(filter: f, action: .phrases) }

        // levels: 3-5級 / 3到5級 / 4級以上 / 第5級 / 3級以下
        let chars = Array(s)
        var nums: [(Int, Int)] = []   // (value, index)
        for (i, c) in chars.enumerated() { if let n = digits[c] { nums.append((n, i)) } }
        if s.contains("級") || s.contains("level") || s.contains("lv") {
            if nums.count >= 2 {
                f.minLevel = min(nums[0].0, nums[1].0); f.maxLevel = max(nums[0].0, nums[1].0); understood = true
            } else if let n = nums.first?.0 {
                let tail = String(chars[min(chars.count, nums[0].1 + 1)...])
                if tail.contains("以上") || tail.contains("+") || tail.contains("up") { f.minLevel = n; f.maxLevel = 6 }
                else if tail.contains("以下") || tail.contains("以內") { f.minLevel = 1; f.maxLevel = n }
                else { f.minLevel = n; f.maxLevel = n }
                understood = true
            }
        }
        if ["難", "進階", "高級", "hard", "difficult"].contains(where: s.contains) { f.minLevel = 5; f.maxLevel = 6; understood = true }
        if ["簡單", "基礎", "國中", "easy", "basic"].contains(where: s.contains) { f.minLevel = 1; f.maxLevel = 2; understood = true }
        if ["中等", "中級", "高中"].contains(where: s.contains) && !understood { f.minLevel = 3; f.maxLevel = 4; understood = true }
        if ["所有等級", "不限等級", "全部等級", "7000", "6000", "學測"].contains(where: s.contains) { f.minLevel = 1; f.maxLevel = 6; understood = true }

        // parts of speech
        let posWords: [(String, String)] = [("名詞", "n."), ("noun", "n."), ("動詞", "v."), ("verb", "v."), ("形容詞", "adj."), ("adjective", "adj."),
                                             ("副詞", "adv."), ("adverb", "adv."), ("介系詞", "prep."), ("介詞", "prep."), ("連接詞", "conj."), ("代名詞", "pron.")]
        let pos = Set(posWords.filter {
            s.contains($0.0) && !($0.0 == "名詞" && s.contains("代名詞")) && !($0.0 == "verb" && s.contains("adverb"))
        }.map(\.1))
        if !pos.isEmpty { f.pos = pos; understood = true }
        if ["所有詞性", "不限詞性"].contains(where: s.contains) { f.pos = []; understood = true }

        // saved / new
        if ["包含已加入", "包括已加入", "含已加入", "已經加入的也", "不管有沒有加入"].contains(where: s.contains) { f.onlyNew = false; understood = true }
        else if ["沒學過", "還沒加入", "未加入", "沒加入", "新的", "不會", "生字", "new"].contains(where: s.contains) { f.onlyNew = true; understood = true }

        // words outside the 7000 list
        if ["課外", "不在字典", "字典外", "其他字", "所有字", "全部的字", "everyword"].contains(where: s.contains) { f.includeOffList = true; understood = true }
        if ["只要字典", "只要7000", "只要學測", "字典裡"].contains(where: s.contains) { f.includeOffList = false; understood = true }

        if ["全部", "全選", "都選", "所有", "all"].contains(where: s.contains) && !understood { action = .selectAll; understood = true }

        // explicit words from the photo: "選 abandon 和 rescue"
        let present = Set(tokens.map { $0.text.lowercased() })
        let named = raw.lowercased().split { !$0.isLetter || !$0.isASCII }.map(String.init)
            .filter { $0.count >= 2 && present.contains($0) && !["all", "new", "verb", "noun", "level", "lv", "easy", "hard", "basic"].contains($0) }
        if !named.isEmpty && !understood {
            return ScanCommand(filter: current, action: .keepSelection, words: named)
        }
        return understood ? ScanCommand(filter: f, action: action) : nil
    }
}

#if canImport(FoundationModels)
@Generable
struct LLMScanInstruction {
    @Guide(description: "Lowest 大考 vocabulary level (1 = easiest, 6 = hardest) the user wants")
    var minLevel: Int
    @Guide(description: "Highest level (1-6) the user wants; 6 if no upper limit")
    var maxLevel: Int
    @Guide(description: "Parts of speech wanted, using only n. v. adj. adv. prep. conj. pron.; empty for any")
    var partsOfSpeech: [String]
    @Guide(description: "true unless the user also wants words already in their word book")
    var onlyNotSaved: Bool
    @Guide(description: "true if the user wants words that are not in the 7000-word list too")
    var includeOffList: Bool
    @Guide(description: "Specific English words from the photo the user named, lowercase; usually empty")
    var words: [String]
}

enum LLMInstruction {
    static var isAvailable: Bool { SystemLanguageModel.default.isAvailable }

    static func interpret(_ text: String, words: [String]) async -> ScanCommand? {
        guard isAvailable else { return nil }
        let session = LanguageModelSession(instructions: """
            You turn a Taiwanese high-school student's instruction (usually Traditional Chinese) into filters for picking \
            English vocabulary words from a scanned page. Levels come from Taiwan's 7000-word list: 1-2 basic, 3-4 intermediate, 5-6 advanced.
            """)
        let prompt = "Instruction: \(text)\nWords on the page: \(words.prefix(150).joined(separator: ", "))"
        guard let r = try? await session.respond(to: prompt, generating: LLMScanInstruction.self).content else { return nil }
        var f = ScanFilter()
        f.minLevel = max(1, min(6, r.minLevel)); f.maxLevel = max(f.minLevel, min(6, r.maxLevel))
        f.pos = Set(r.partsOfSpeech.filter { ScanFilter.posNames[$0] != nil })
        f.onlyNew = r.onlyNotSaved
        f.includeOffList = r.includeOffList
        let named = r.words.map { $0.lowercased() }.filter { w in words.contains(w) }
        return ScanCommand(filter: f, action: named.isEmpty ? .selectMatches : .keepSelection, words: named)
    }
}
#endif

// MARK: - Scan screen

struct ScanView: View {
    let result: ScanResult
    /// 存到哪個清單（nil 是我的單字），在這一頁還可以換
    @State var destination: WordList?
    var onDone: (Int) -> Void

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ownBar") private var ownBar = true
    @Environment(AppSettings.self) private var settings
    @Query private var library: [Word]

    @State private var filter = ScanFilter()
    @State private var selected: [String] = []          // keys, in the order picked
    @State private var lasso: [CGPoint] = []
    @State private var zoom: CGFloat = 1
    @State private var baseZoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var basePan: CGSize = .zero
    /// where a two-finger gesture started, from the middle of the viewport
    @State private var pinchStart: CGSize = .zero
    @State private var pinching = false
    @State private var pinchCount = 0
    @State private var instruction = ""
    @State private var thinking = false
    @State private var feedback: String?
    @State private var showList = false
    @State private var partial: Int?
    /// 同拼字、頁面沒有解釋的對照字：要使用者自己選意思
    @State private var senseTerms: [String] = []
    @State private var pendingAdded = 0
    @FocusState private var typing: Bool

    /// Kept, not computed: it's asked for every word on the photo on every redraw, and walking the whole word
    /// book each time froze the screen.
    @State private var saved: Set<String> = []
    private func refreshSaved() { saved = Set(library.filter(\.inMyWords).map(\.term)) }
    private var matches: [ScanToken] { result.tokens.filter { filter.accepts($0, saved: saved) } }
    private var matchKeys: [String] { unique(matches.map { renamed[$0.key] ?? $0.key }) }
    /// Word-list photos: what the page itself says about each word, keyed by the word exactly as printed
    /// (so "approximately" stays approximately instead of becoming the dictionary's "approximate").
    @State private var pageEntries: [String: GlossaryEntry] = [:]
    private func readPageEntries() -> [String: GlossaryEntry] {
        Dictionary(result.glossary.map { ($0.term, repaired($0)) }, uniquingKeysWith: { a, _ in a })
    }
    private var pageKeys: [String] { result.glossary.map(\.term) }
    /// The dictionary entry spelled exactly like `term`, if any.
    private func exactEntry(_ term: String) -> DictEntry? { Dictionary_.lookup(term).flatMap { $0.w == term ? $0 : nil } }
    /// OCR tends to drop a line-final 的 ("有能力的" → "有能力"); put it back when the dictionary has that meaning.
    private func repaired(_ g: GlossaryEntry) -> GlossaryEntry {
        guard let e = exactEntry(g.term) else { return g }
        var g = g
        g.meanings = Dictionary_.repairMisread(g.meanings.map { m in e.zh.contains(m + "的") ? m + "的" : m }, term: g.term)
        return g
    }
    /// 可疑的字（ScanCheck），等使用者確認；確認過就拿掉
    @State private var issues: [String: ScanIssue] = [:]
    /// 使用者改過拼字的：照片上讀到的 → 改成的，點照片上的字才對得到
    @State private var renamed: [String: String] = [:]
    @State private var askIssues = false
    private var unconfirmed: [String] { selected.filter { issues[$0] != nil } }
    private func checkIssue(_ key: String) { issues[key] = pageEntries[key].flatMap { ScanCheck.issue($0, isWord: { OCRFixer.spelledRight($0) }) } }
    /// 照建議改
    private func accept(_ key: String) {
        guard let issue = issues.removeValue(forKey: key), var g = pageEntries[key] else { return }
        guard issue.kind == .spelling else { g.pos = issue.suggestion; pageEntries[key] = g; return }
        let new = issue.suggestion
        pageEntries[key] = nil
        for (old, now) in renamed where now == key { renamed[old] = new }
        renamed[key] = new
        g.term = new
        g.otherTerms = []
        // 頁面上本來就有這個字：留原本那筆
        if pageEntries[new] == nil { pageEntries[new] = repaired(g); checkIssue(new) }
        if let i = selected.firstIndex(of: key) { if selected.contains(new) { selected.remove(at: i) } else { selected[i] = new } }
    }
    private var phrases: [ScanPhrase] {
        renamed.isEmpty ? result.phrases : result.phrases.map { ph in renamed[ph.term].map { ScanPhrase(term: $0, rects: ph.rects, meaning: ph.meaning) } ?? ph }
    }
    private func phrase(_ key: String) -> ScanPhrase? { pageEntries[key] == nil ? phrases.first { $0.term == key } : nil }
    /// 頁面沒有解釋的片語：片語表的意思
    private func phraseEntry(_ key: String) -> DictEntry? { phrase(key).map { exactEntry(key) ?? .custom(key, meaning: $0.meaning) } }
    private var freshPhrases: [String] { unique(phrases.map(\.term).filter { !(filter.onlyNew && saved.contains($0)) }) }
    private func unique(_ a: [String]) -> [String] { var s = Set<String>(); return a.filter { s.insert($0).inserted } }

    var body: some View {
        NavigationStack {
            // the controls float over the bottom, and a zoomed photo carries on underneath them
            photo
                .safeAreaInset(edge: .bottom, spacing: 8) { controls }
                // down to the screen's own edge, so the panel's gap is the same below as at the sides
                .ignoresSafeArea(.container, edges: .bottom)
            // 主題背景（紙質磨砂底紋），和其他頁面一樣
            .themedBackground(insetsScrollContent: false)
            .navigationTitle("圈選單字")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !ownBar {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("加入 \(selected.count) 個") { tryAdd() }.disabled(selected.isEmpty).bold()
                    }
                }
            }
            // 左上角：48×48 墨線硬陰影圓鈕；右上角：自製 ownbar 膠囊寫「加入 N 個」（選了字才出現）
            .ownLeadingButton(icon: "xmark", label: "關閉") { dismiss() }
            .ownBarItems(selected.isEmpty ? [] : [OwnBarButton(title: "加入 \(selected.count) 個", icon: "checkmark", showsTitle: true) { tryAdd() }], back: false)
            .sheet(isPresented: $showList) { selectionList }
            .sheet(isPresented: Binding(get: { !senseTerms.isEmpty }, set: { if !$0 { senseTerms = [] } })) {
                SenseChoiceSheet(terms: senseTerms) { chosen in finishSenses(chosen) }
            }
            .quotaPartial($partial) { addSelected() }
            .appAlert("\(unconfirmed.count) 個單字尚未確認", isPresented: $askIssues) {
                Button("仍要加入") { add() }
                Button("查看") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showList = true } }
            } message: { Text(ScanCheck.summary(unconfirmed)) }
            .onChange(of: library.count) { refreshSaved() }
            .onAppear {
                refreshSaved()
                pageEntries = readPageEntries()
                pageEntries.keys.forEach(checkIssue)
                // level-1 words (have, are, change…) are known by everyone in 高中; start from 2 or the user's level
                filter.minLevel = max(2, Int(settings.level) ?? 2)
                #if DEBUG   // simulator testing: SIMCTL_CHILD_JUANGO_SCAN_POS=v. (and JUANGO_SCAN_LIST=1 to open the list)
                let env = ProcessInfo.processInfo.environment
                if let p = env["JUANGO_SCAN_POS"] { filter.minLevel = 1; filter.pos = [p]; selected = matchKeys; showList = env["JUANGO_SCAN_LIST"] != nil; return }
                #endif
                // A word list: take every word on it, with the page's own part of speech and meaning.
                if !result.glossary.isEmpty {
                    selected = pageKeys
                    flash("單字統整頁：帶入 \(pageKeys.count) 個字的詞性與中文")
                    Task { try? await Task.sleep(for: .milliseconds(900)); showList = true }
                }
            }
        }
    }

    // MARK: photo with word boxes

    private var photo: some View {
        GeometryReader { geo in
            let fit = fitted(result.image.size, in: geo.size)
            ZStack(alignment: .topLeading) {
                Image(uiImage: result.image).resizable().frame(width: fit.width, height: fit.height)
                Canvas { g, _ in
                    let sel = Set(selected), cand = Set(matches.map(\.id))
                    // 片語：沒選的畫底線，和課文書架一樣
                    let magenta = TBStyle.color("phrase")
                    for ph in phrases {
                        for b in ph.rects {
                            let r = rect(b, fit)
                            if sel.contains(ph.term) {
                                let shape = Path(roundedRect: r.insetBy(dx: -2, dy: -2), cornerRadius: 4 / zoom)
                                g.fill(shape, with: .color(magenta.opacity(0.35)))
                                g.stroke(shape, with: .color(magenta), lineWidth: 2 / zoom)
                            } else {
                                var line = Path(); line.move(to: CGPoint(x: r.minX, y: r.maxY + 2 / zoom)); line.addLine(to: CGPoint(x: r.maxX, y: r.maxY + 2 / zoom))
                                g.stroke(line, with: .color(magenta), style: StrokeStyle(lineWidth: 2 / zoom, lineCap: .round))
                            }
                        }
                    }
                    for t in result.tokens {
                        let r = rect(t, fit).insetBy(dx: -1, dy: -1)
                        let shape = Path(roundedRect: r, cornerRadius: 3 / zoom)
                        // With a part-of-speech filter on, only the occurrences used that way are filled;
                        // the same word used another way ("booked" while picking nouns) just gets an outline.
                        let usedThatWay = filter.pos.isEmpty || !filter.pos.isDisjoint(with: t.usedAs)
                        let picked = sel.contains(t.key) || sel.contains(t.text.lowercased()) || renamed[t.text.lowercased()].map(sel.contains) == true
                        if picked && usedThatWay {
                            g.fill(shape, with: .color(settings.theme.accent.opacity(0.45)))
                            g.stroke(shape, with: .color(settings.theme.accent), lineWidth: 2 / zoom)
                        } else if picked {
                            g.stroke(shape, with: .color(settings.theme.accent.opacity(0.6)), lineWidth: 1.2 / zoom)
                        } else if cand.contains(t.id) {
                            g.stroke(shape, with: .color(.orange.opacity(0.95)),
                                     style: StrokeStyle(lineWidth: 1.5 / zoom, dash: [4 / zoom, 3 / zoom]))
                        }
                    }
                    if lasso.count > 1 {
                        var p = Path(); p.addLines(lasso)
                        g.stroke(p, with: .color(settings.theme.accent), style: StrokeStyle(lineWidth: 3 / zoom, lineCap: .round, lineJoin: .round))
                        p.closeSubpath()
                        g.fill(p, with: .color(settings.theme.accent.opacity(0.12)))
                    }
                }
                .frame(width: fit.width, height: fit.height)
            }
            .frame(width: fit.width, height: fit.height)
            .clipShape(.rect(cornerRadius: 26, style: .continuous))
            // 匯入的圖片加墨線外框＋硬陰影（線寬除以 zoom，放大時不會變粗）
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(Color.inkOutline, lineWidth: 1.5 / zoom)
                    .allowsHitTesting(false)
            }
            .background {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Color.inkShadow).offset(x: 1.5 / zoom, y: 2 / zoom)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { v in
                    typing = false
                    guard !pinching else { lasso = []; return }
                    if lasso.isEmpty || hypot(v.location.x - (lasso.last?.x ?? 0), v.location.y - (lasso.last?.y ?? 0)) > 3 { lasso.append(v.location) }
                }
                .onEnded { v in
                    guard !pinching else { lasso = []; return }
                    // a closed loop ends where it started, so measure the path, not the translation
                    let travelled = zip(lasso, lasso.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
                    if travelled < 12 { tap(at: v.location, fit) } else { circle(fit) }
                    lasso = []
                })
            .scaleEffect(zoom)
            .offset(pan)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
            .onAppear { viewport = geo.size; fitSize = fit }
            .onChange(of: geo.size) { _, s in viewport = s; fitSize = fitted(result.image.size, in: s) }
        }
        .contentShape(Rectangle())
        // two fingers zoom about the spot they started on, and carry it along as they move
        .gesture(TwoFingerZoom { state, point, scale in
            let at = CGSize(width: point.x - viewport.width / 2, height: point.y - viewport.height / 2)
            switch state {
            case .began:
                pinching = true; pinchCount += 1; lasso = []
                baseZoom = zoom; basePan = pan; pinchStart = at
            case .changed:
                zoom = min(5, max(1, baseZoom * scale))
                let k = zoom / baseZoom
                pan = clampPan(CGSize(width: at.width - (pinchStart.width - basePan.width) * k,
                                      height: at.height - (pinchStart.height - basePan.height) * k))
            default:
                if zoom < 1.05 { withAnimation(.snappy) { zoom = 1; pan = .zero } }
                baseZoom = zoom; basePan = pan
                let this = pinchCount   // a new pinch inside the pause keeps its own lock
                Task { try? await Task.sleep(for: .milliseconds(150)); if this == pinchCount { pinching = false } }
            }
        })
        .overlay(alignment: .bottomTrailing) { zoomControls }
        .overlay(alignment: .top) {
            if let feedback {
                Text(feedback).font(.app(.subheadline, .semibold)).foregroundStyle(.primary)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .outlinedHardShadow(radius: 20)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    @State private var viewport: CGSize = .zero
    @State private var fitSize: CGSize = .zero

    /// keep the zoomed photo covering the viewport
    private func clampPan(_ p: CGSize) -> CGSize {
        let mx = max(0, (fitSize.width * zoom - viewport.width) / 2), my = max(0, (fitSize.height * zoom - viewport.height) / 2)
        return CGSize(width: min(mx, max(-mx, p.width)), height: min(my, max(-my, p.height)))
    }

    @ViewBuilder private var zoomControls: some View {
        if zoom > 1 {
            SearchCircleButton(icon: "arrow.down.right.and.arrow.up.left", label: "還原縮放") {
                withAnimation(.snappy) { zoom = 1; baseZoom = 1; pan = .zero; basePan = .zero }
            }
            .padding(10)
        }
    }

    private func fitted(_ img: CGSize, in box: CGSize) -> CGSize {
        let s = min(box.width / img.width, box.height / img.height)
        return CGSize(width: img.width * s, height: img.height * s)
    }
    private func rect(_ t: ScanToken, _ fit: CGSize) -> CGRect { rect(t.rect, fit) }
    private func rect(_ r: CGRect, _ fit: CGSize) -> CGRect {
        CGRect(x: r.minX * fit.width, y: r.minY * fit.height, width: r.width * fit.width, height: r.height * fit.height)
    }

    private func tap(at p: CGPoint, _ fit: CGSize) {
        let word = result.tokens.map { (token: $0, far: dist(p, rect($0, fit))) }.filter { $0.far < 14 / zoom }.min { $0.far < $1.far }
        let ph = phrases.map { ph in (phrase: ph, far: ph.rects.map { dist(p, rect($0, fit)) }.min() ?? .infinity) }
            .filter { $0.far < 14 / zoom }.min { $0.far < $1.far }
        // 旁邊的單字比較近就選單字；點在片語上才選片語
        if let ph, ph.far <= word?.far ?? .infinity {
            tapPhrase(ph.phrase.term, word: word.flatMap { $0.far <= ph.far ? selectionKey($0.token) : nil })
        } else if let word { toggle(selectionKey(word.token)) }
    }
    /// 點到片語裡的字：先選片語，再點一次改選那個單字，再點一次取消
    private func tapPhrase(_ term: String, word: String?) {
        if selected.contains(term) {
            toggle(term)
            guard let word else { return flash("已取消「\(term)」") }
            if !selected.contains(word) { selected.append(word) }
            flash("改選單字「\(word)」")
        } else if let word, selected.contains(word) {
            toggle(word)
            flash("已取消「\(word)」")
        } else {
            toggle(term)
            flash("已選片語「\(term)」" + (word.map { "，再點一次改選「\($0)」" } ?? ""))
        }
    }
    /// 單字統整頁上選的是頁面印的字，點照片時要對到同一個鍵，才不會同一個字選兩次
    private func selectionKey(_ t: ScanToken) -> String {
        let read = t.text.lowercased(), printed = renamed[read] ?? read
        return pageEntries[printed] != nil ? printed : t.key
    }
    private func dist(_ p: CGPoint, _ r: CGRect) -> CGFloat {
        let dx = max(r.minX - p.x, 0, p.x - r.maxX), dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return hypot(dx, dy)
    }
    private func circle(_ fit: CGSize) {
        guard lasso.count > 2 else { return }
        var path = Path(); path.addLines(lasso); path.closeSubpath()
        let inside = result.tokens.filter { t in
            let r = rect(t, fit); return path.contains(CGPoint(x: r.midX, y: r.midY))
        }
        let phrases = self.phrases.filter { ph in ph.rects.allSatisfy { let r = rect($0, fit); return path.contains(CGPoint(x: r.midX, y: r.midY)) } }
        func inPhrase(_ t: ScanToken) -> Bool { phrases.contains { $0.rects.contains { $0.contains(CGPoint(x: t.rect.midX, y: t.rect.midY)) } } }
        // Prefer dictionary words when the circle catches whole sentences. 整個片語都圈到就選片語，不拆開
        let keys = unique(phrases.map(\.term) + inside.filter { !inPhrase($0) }.filter { $0.entry != nil && !OCRCandidates.stopwords.contains($0.key) || inside.count <= 2 }.map(selectionKey))
        guard !keys.isEmpty else { return }
        let new = keys.filter { !selected.contains($0) }
        if new.isEmpty {
            selected.removeAll { keys.contains($0) }
            flash("取消選取 \(keys.count) 個")
        } else {
            selected += new
            flash(phrases.isEmpty ? "圈到 \(new.count) 個字" : "圈到 \(new.count) 個（含片語）")
        }
        if settings.haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    }
    private func toggle(_ key: String) {
        if let i = selected.firstIndex(of: key) { selected.remove(at: i) } else { selected.append(key) }
        if settings.haptics { UISelectionFeedbackGenerator().selectionChanged() }
    }
    private func flash(_ text: String) {
        withAnimation { feedback = text }
        Task { try? await Task.sleep(for: .seconds(1.4)); withAnimation { if feedback == text { feedback = nil } } }
    }

    // MARK: instruction + filter controls

    private let examples = ["片語", "第4級以上", "只要動詞", "難的字", "包含已加入", "全部選取", "清除"]

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                LIcon("wand.and.stars").foregroundStyle(.tint)
                TextField("輸入要尋找的單字條件，例如「第5級以上的動詞」", text: $instruction)
                    .focused($typing)
                    .submitLabel(.go)
                    .onSubmit(run)
                if thinking { ProgressView() } else if !instruction.isEmpty {
                    Button("執行", action: run).buttonStyle(.press).foregroundStyle(Color.themeAccent).bold()
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(Capsule().fill(Color.primary.opacity(0.09)))

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    filterMenu
                    ForEach(examples, id: \.self) { ex in
                        Button { instruction = ex; run() } label: {
                            Text(ex).font(.app(.footnote, .semibold))
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(Capsule().fill(Color.primary.opacity(0.09)))
                        }
                        .buttonStyle(.press).foregroundStyle(Color.themeAccent)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .clipShape(Capsule())

            // 選到的字加入哪個清單
            DestinationRow(list: $destination)

            HStack {
                Button { showList = true } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(selected.isEmpty ? "點按單字、片語或畫圈選取" : "已選 \(selected.count) 個").font(.app(.headline))
                        Text(selected.isEmpty ? "黃色虛線框：符合「\(filter.summary)」的 \(matchKeys.count) 個字"
                             : selected.prefix(6).joined(separator: ", ") + (selected.count > 6 ? "…" : ""))
                            .font(.app(.caption)).foregroundStyle(.textSecondary).lineLimit(1)
                    }
                }.buttonStyle(.press)
                Spacer()
                Button(selected.isEmpty ? "選取黃框" : "看清單") {
                    if selected.isEmpty { selected = matchKeys; flash("已選取 \(matchKeys.count) 個字") } else { showList = true }
                }
                .buttonStyle(CompactPillButtonStyle(prominent: true))
                .disabled(selected.isEmpty && matchKeys.isEmpty)
            }
        }
        .padding([.horizontal, .top], 18)
        .padding(.bottom, 22)
        // corners that follow the screen's, the same distance from every edge
        // 淺色卡片＋墨線外框＋硬陰影，照片背景維持深色
        .outlinedHardShadow(ConcentricRectangle(corners: .concentric(minimum: 24), isUniform: true), fill: .cardFill)
        .padding([.horizontal, .bottom], 8)
        .frame(maxWidth: 640)
    }

    private var filterMenu: some View {
        AppPopMenu {
            ForEach([("最低等級", $filter.minLevel), ("最高等級", $filter.maxLevel)], id: \.0) { title, level in
                AppMenuHeader(title)
                OutlinedSegmentedPicker(selection: level, options: (1...6).map { ($0, "\($0)") }, height: 34)
                    .padding(.horizontal, 16).padding(.vertical, 4)
            }
            AppMenuHeader("詞性")
            ForEach(["n.", "v.", "adj.", "adv."], id: \.self) { p in
                AppMenuRow(title: ScanFilter.posNames[p]!, on: filter.pos.contains(p), closes: false) {
                    if filter.pos.contains(p) { filter.pos.remove(p) } else { filter.pos.insert(p) }
                }
            }
            Divider()
            Group {
                Toggle("僅尋找尚未加入的單字", isOn: $filter.onlyNew)
                Toggle("包含 7000 單以外的單字", isOn: $filter.includeOffList)
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
        } label: {
            Label(filter.summary, pulso: "line.3.horizontal.decrease.circle.fill")
                .font(.app(.footnote, .semibold))
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(Capsule().fill(Color.themeAccent.opacity(0.25)))
        }
        .buttonStyle(.press)
        .onChange(of: filter.minLevel) { _, v in if filter.maxLevel < v { filter.maxLevel = v } }
        .onChange(of: filter.maxLevel) { _, v in if filter.minLevel > v { filter.minLevel = v } }
    }

    private func run() {
        let text = instruction.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        typing = false
        if let cmd = InstructionParser.parse(text, current: filter, tokens: result.tokens) {
            apply(cmd); instruction = ""; return
        }
        #if canImport(FoundationModels)
        if LLMInstruction.isAvailable {
            thinking = true
            Task {
                let cmd = await LLMInstruction.interpret(text, words: unique(result.tokens.map { $0.text.lowercased() }))
                thinking = false
                if let cmd { apply(cmd); instruction = "" } else { flash("無法理解此指令，請換一種說法") }
            }
            return
        }
        #endif
        flash("無法理解，可嘗試「第4級以上」「名詞」「還沒加入的」")
    }

    private func apply(_ cmd: ScanCommand) {
        withAnimation {
            switch cmd.action {
            case .clear:
                selected = []; flash("已清除選取")
            case .selectAll:
                filter.includeOffList = true
                selected = unique(result.tokens.filter { filter.accepts($0, saved: saved) }.map(\.key) + freshPhrases); flash("已選取 \(selected.count) 個字")
            case .phrases:
                let keys = freshPhrases
                selected = unique(selected + keys)
                flash(!keys.isEmpty ? "已選取 \(keys.count) 個片語" : phrases.isEmpty ? "照片上沒有找到片語" : "照片上的片語都已加入")
            case .keepSelection:
                let keys = unique(result.tokens.filter { cmd.words.contains($0.text.lowercased()) }.map(\.key))
                selected = unique(selected + keys); flash("已選取 \(keys.joined(separator: ", "))")
            case .selectMatches:
                filter = cmd.filter
                selected = matchKeys
                flash(selected.isEmpty ? "沒有符合「\(filter.summary)」的單字" : "找到 \(selected.count) 個：\(filter.summary)")
            }
        }
    }

    // MARK: list + save

    /// How the photo's text uses a word, e.g. "課文中當動詞"; several uses are listed, unknown ones left out.
    private func usage(of key: String) -> String {
        let uses = unique(result.tokens.filter { $0.key == key && $0.usedAs.count == 1 }.compactMap { ScanFilter.posNames[$0.usedAs[0]] })
        return uses.isEmpty ? "" : "課文中當" + uses.joined(separator: "、")
    }

    private var selectionList: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    let unsure = unconfirmed
                    if !unsure.isEmpty {
                        SectionBox(header: "請確認（\(unsure.count)）", footer: "可能是照片辨識錯誤，請對照課本。課本確實這樣寫，請選「保留」。", horizontalPadding: 0) {
                            VStack(spacing: 0) {
                                ForEach(Array(unsure.enumerated()), id: \.element) { i, key in
                                    if i > 0 { Divider().padding(.horizontal, 16) }
                                    selectionRow(key)
                                }
                            }
                        }
                    }
                    let sure = selected.filter { issues[$0] == nil }
                    if !sure.isEmpty || unsure.isEmpty {
                        SectionBox(footer: result.glossary.isEmpty ? nil : "偵測到單字統整頁，詞性與中文意思將依頁面內容加入。",
                                   horizontalPadding: 0) {
                            VStack(spacing: 0) {
                                if selected.isEmpty {
                                    Text("尚未選取任何單字").foregroundStyle(.textSecondary).sectionRow().padding(.horizontal, 16)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                ForEach(Array(sure.enumerated()), id: \.element) { i, key in
                                    if i > 0 { Divider().padding(.horizontal, 16) }
                                    selectionRow(key)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
            }
            .systemSwipeContainer()
            .themedBackground()
            .task(id: unknownKeys) { if !unknownKeys.isEmpty { _ = await translator.translate(unknownKeys) } }
            .navigationTitle("已選 \(selected.count) 個")
            .navigationBarTitleDisplayMode(.inline)
            // 左上角：墨線硬陰影圓鈕；右上角：自製 ownbar 膠囊「加入」（選了字才出現）。關掉 ownBar 時才用系統按鈕
            .ownLeadingButton(icon: "chevron.left", label: "返回") { showList = false }
            .ownBarItems(selected.isEmpty ? [] : [OwnBarButton(title: "加入", icon: "checkmark", showsTitle: true) { addFromList() }], back: false)
            .toolbar {
                if !ownBar {
                    ToolbarItem(placement: .cancellationAction) { Button("返回", pulso: "chevron.left") { showList = false } }
                    ToolbarItem(placement: .confirmationAction) { Button("加入") { addFromList() }.disabled(selected.isEmpty) }
                }
            }
        }
        .presentationDetents([.medium, .large]).calmSheet()
    }

    @ViewBuilder private func selectionRow(_ key: String) -> some View {
        let e = pageEntries[key] != nil ? exactEntry(key) : phraseEntry(key) ?? Dictionary_.lookup(key)
        SwipeToDeleteRow(edgeInset: 16, onDelete: { selected.removeAll { $0 == key } }) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(key).font(.app(.headline))
                            if let g = pageEntries[key] {
                                if !g.pos.isEmpty { Text(g.pos).font(.app(.caption, .semibold)).foregroundStyle(.tint) }
                            } else {
                                let used = phrase(key) != nil ? "片語" : usage(of: key)
                                if !used.isEmpty {
                                    Text(used).font(.app(.caption, .semibold)).foregroundStyle(.tint)
                                }
                            }
                        }
                        if let g = pageEntries[key] {
                            Text(g.meanings.joined(separator: "・")).font(.app(.subheadline)).foregroundStyle(.textSecondary).lineLimit(1)
                        } else {
                            if let e, !e.zh.isEmpty {
                                Text(e.zh.joined(separator: "・")).font(.app(.subheadline)).foregroundStyle(.textSecondary).lineLimit(1)
                            } else if let ai = translator.cached(key) {
                                Text((ai.pos.isEmpty ? "" : ai.pos + " ") + ai.meanings.joined(separator: "・") + "（AI）")
                                    .font(.app(.subheadline)).foregroundStyle(.textSecondary).lineLimit(1)
                            } else if translator.working.contains(key) {
                                Text("AI 翻譯中…").font(.app(.subheadline)).foregroundStyle(.textSecondary)
                            } else {
                                Text(translator.provider == .none ? "字典未收錄，加入後可自行填寫意思" : "字典未收錄，加入時以 AI 翻譯")
                                    .font(.app(.subheadline)).foregroundStyle(.textSecondary).lineLimit(1)
                            }
                        }
                    }
                    Spacer()
                    if let e, e.lv != "—" { Text(levelLabel(e.lv)).font(.app(.caption, .bold)).foregroundStyle(.textSecondary) }
                    if saved.contains(key) { LIcon("checkmark.circle.fill").foregroundStyle(Color.knowInk).accessibilityLabel("已收藏") }
                }
                if let issue = issues[key] {
                    ScanIssueActions(issue: issue) { withAnimation { accept(key) } } keep: { withAnimation { issues[key] = nil } }
                }
            }
            .sectionRow()
        }
    }

    private func addFromList() {
        showList = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { tryAdd() }   // after the list sheet is gone
    }

    private var translator: WordTranslator { .shared }
    /// picked words that neither the page nor the dictionary explains
    private var unknownKeys: [String] { selected.filter { pageEntries[$0] == nil && (phraseEntry($0)?.zh.isEmpty ?? true) && Dictionary_.lookup($0) == nil } }

    private func tryAdd() { if unconfirmed.isEmpty { add() } else { askIssues = true } }

    private func add() {
        let entries = selected.map { exactEntry($0) ?? phraseEntry($0) ?? Dictionary_.lookup($0) ?? .custom($0, meaning: "") }
        partial = WordQuota.batch(entries, list: destination, in: ctx) { addSelected() }
    }

    private func addSelected() {
        var added = 0
        var untranslated: [Word] = []
        var ambiguous: [String] = []
        for key in selected {
            // 同拼字的對照字、頁面沒有解釋：不猜，等使用者選
            if pageEntries[key] == nil, SenseStore.shared.isContrast(key) { ambiguous.append(key); continue }
            if let g = pageEntries[key] {
                // the page's own part of speech and meanings win over the dictionary's
                var e = exactEntry(key) ?? .custom(g.term, meaning: "")
                if !g.pos.isEmpty { e.pos = g.pos }
                // The dictionary's English definition and example describe the dictionary's sense; when the
                // page teaches another one (book v. 預訂, not 書), drop them so they don't contradict it.
                // (the definition and example belong to the dictionary's first sense)
                let first = e.zh.first ?? ""
                let sameSense = first.isEmpty || g.meanings.contains { first.contains($0) || $0.contains(first) }
                if !sameSense { e.def = ""; e.ex = ""; e.exZh = "" }
                e.zh = g.meanings
                guard let w = Library.add(e, meanings: g.meanings, to: destination, in: ctx) else { continue }
                added += 1
                if !g.pos.isEmpty { w.pos = g.pos }
                if !sameSense { w.definition = ""; w.example = ""; w.exampleZh = ""; ExampleStore.shared.backfill([w]) }
            } else if let e = phraseEntry(key), !e.zh.isEmpty { if Library.add(e, to: destination, in: ctx) != nil { added += 1 } }
            else if let e = Dictionary_.lookup(key) { if Library.add(e, to: destination, in: ctx) != nil { added += 1 } }
            else if let ai = translator.cached(key) { if Library.add(ai.entry(for: key), to: destination, in: ctx) != nil { added += 1 } }
            else if let w = Library.add(.custom(key, meaning: ""), to: destination, in: ctx) { untranslated.append(w); added += 1 }
        }
        try? ctx.save()
        translator.fill(untranslated, in: ctx)
        if !ambiguous.isEmpty {
            // 先把其他的字加進去，對照字等選完再加；這一次不關閉畫面
            pendingAdded = added
            senseTerms = ambiguous
            return
        }
        onDone(added)
        dismiss()
    }

    /// 使用者選好對照字的意思後加入
    private func finishSenses(_ chosen: [String: Sense]) {
        var added = pendingAdded
        for term in senseTerms {
            guard let s = chosen[term], Library.add(s.dictEntry(term: term), to: destination, in: ctx) != nil else { continue }
            added += 1
        }
        try? ctx.save()
        senseTerms = []
        onDone(added)
        dismiss()
    }
}

/// 可疑的字下面那一列：建議改成什麼，由使用者決定要改還是保留。掃描的清單和投稿頁共用
struct ScanIssueActions: View {
    let issue: ScanIssue
    let accept: () -> Void
    let keep: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(issue.kind == .spelling ? "是不是「\(issue.suggestion)」？" : "詞性是不是 \(issue.suggestion)？")
                .font(.app(.subheadline)).foregroundStyle(.primary)
            HStack(spacing: 10) {
                Button("改成 \(issue.suggestion)", action: accept).buttonStyle(CompactPillButtonStyle(prominent: true))
                Button("保留", action: keep).buttonStyle(CompactPillButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
