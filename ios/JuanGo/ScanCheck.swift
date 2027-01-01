import Foundation

/// 掃描或投稿的單字裡可疑的地方。只提醒，不自動改：課本可能真的教別的用法，由使用者決定
nonisolated struct ScanIssue: Hashable {
    enum Kind { case spelling, pos }
    var kind: Kind
    /// 建議的拼字或詞性
    var suggestion: String
}

/// 單字表看錯字的檢查。規則和 Android 的 scan_check.dart 一樣，兩邊都用 tools/tests/單字檢查案例.json 測。
nonisolated enum ScanCheck {
    private static let mainTags: Set<String> = ["n.", "v.", "adj.", "adv."]

    /// 先看拼字，拼字沒問題再看詞性。isWord：字典沒有、但系統認得的字（iPhone 的拼字檢查），不當成看錯
    static func issue(_ g: GlossaryEntry, isWord: (String) -> Bool = { _ in false }) -> ScanIssue? {
        if let s = spelling(g.term, meanings: g.meanings, readings: g.otherTerms, isWord: isWord) { return ScanIssue(kind: .spelling, suggestion: s) }
        if let p = pos(g.term, g.pos, meanings: g.meanings, readings: g.otherPos) { return ScanIssue(kind: .pos, suggestion: p) }
        return nil
    }

    /// 加入或送出前的提醒：列出前幾個還沒確認的字
    static func summary(_ terms: [String]) -> String {
        "拼字或詞性可能有誤：" + terms.prefix(5).joined(separator: "、") + (terms.count > 5 ? "⋯" : "")
    }

    /// 值得用英文辨識器再讀一次的字：有可疑的地方，或字典沒有
    static func doubtful(_ g: GlossaryEntry, isWord: (String) -> Bool = { _ in false }) -> Bool {
        issue(g, isWord: isWord) != nil || !g.term.split(separator: " ").allSatisfy { Dictionary_.lookup(String($0)) != nil || isWord(String($0)) }
    }

    /// 檢查時會問 isWord 的字：字典沒有的詞條和裡面的每個字。系統的拼字檢查只能在主執行緒跑，先問好再到背景檢查
    static func unknownWords(_ list: [GlossaryEntry]) -> Set<String> {
        var out = Set<String>()
        for g in list {
            let lower = g.term.lowercased()
            out.insert(lower)
            for w in lower.split(separator: " ") + g.term.split(separator: " ") { out.insert(String(w)) }
        }
        return out.filter { Dictionary_.lookup($0) == nil }
    }

    // MARK: 拼字

    /// 字典沒有的字：英文辨識器的讀法字典有就用它，否則是只差一個字母的字。分不出是哪一個就不猜
    static func spelling(_ term: String, meanings: [String], readings: [String] = [], isWord: (String) -> Bool = { _ in false }) -> String? {
        let t = term.lowercased()
        func known(_ w: String) -> Bool { Dictionary_.lookup(w) != nil || isWord(w) }
        guard !known(t) else { return nil }
        var words = t.split(separator: " ").map(String.init)
        guard let bad = words.firstIndex(where: { !known($0) && isPlain($0) && $0.count >= 4 }) else { return nil }
        for r in readings.map({ $0.lowercased() }) where r != t {
            let parts = r.split(separator: " ").map(String.init)
            if parts.count == words.count, parts.allSatisfy({ Dictionary_.lookup($0) != nil }), GlossaryParser.distance(t, r) <= 2 { return r }
        }
        guard let fixed = nearest(words[bad], meanings: words.count == 1 ? meanings : []) else { return nil }
        words[bad] = fixed
        return words.joined(separator: " ")
    }

    /// 只差一個字母的字典字：中文意思和頁面對得上的優先；都對不上時，要只有一個、而且字夠長才算
    private static func nearest(_ word: String, meanings: [String]) -> String? {
        let w = Array(word.utf8)
        let near = (w.count - 1...w.count + 1).flatMap { byLength[$0] ?? [] }.filter { withinOneEdit($0.letters, w) }.map(\.entry)
        let same = near.filter { e in meanings.contains { m in e.zh.contains { sameMeaning(m, $0) } } }
        if !same.isEmpty { return same.count == 1 ? same[0].w.lowercased() : nil }
        return near.count == 1 && w.count >= 5 ? near[0].w.lowercased() : nil
    }

    private static let byLength: [Int: [(letters: [UInt8], entry: DictEntry)]] =
        Dictionary(grouping: Dictionary_.all.filter { !$0.zh.isEmpty && isPlain($0.w.lowercased()) }.map { (Array($0.w.lowercased().utf8), $0) },
                   by: { $0.0.count })

    private static func isPlain(_ w: String) -> Bool { !w.isEmpty && w.utf8.allSatisfy { (97...122).contains($0) } }

    /// 「著名的」和「著名」、「有名的；著名的」算同一個意思
    private static func sameMeaning(_ a: String, _ b: String) -> Bool {
        func core(_ s: String) -> String { let t = s.trimmingCharacters(in: .whitespaces); return t.count > 1 && "的地".contains(t.last!) ? String(t.dropLast()) : t }
        let x = core(a), y = core(b)
        return x == y || (min(x.count, y.count) >= 2 && (x.contains(y) || y.contains(x)))
    }

    /// 換、多、少一個字母
    static func withinOneEdit(_ x: [UInt8], _ y: [UInt8]) -> Bool {
        guard abs(x.count - y.count) <= 1 else { return false }
        var i = 0, j = 0, edits = 0
        while i < x.count, j < y.count {
            if x[i] == y[j] { i += 1; j += 1; continue }
            edits += 1
            if edits > 1 { return false }
            if x.count >= y.count { i += 1 }
            if y.count >= x.count { j += 1 }
        }
        return edits + (x.count - i) + (y.count - j) <= 1
    }

    // MARK: 詞性

    /// 頁面的詞性和字典完全對不上時，回傳建議的詞性。只比名詞、動詞、形容詞、副詞；有一個對得上就不提醒
    static func pos(_ term: String, _ pos: String, meanings: [String], readings: [String] = []) -> String? {
        let t = term.lowercased(), page = tags(pos)
        guard !t.contains(" "), !page.isEmpty, page.allSatisfy(mainTags.contains) else { return nil }
        let saysAdj = !meanings.isEmpty && meanings.allSatisfy { $0.hasSuffix("的") }
        let saysAdv = !meanings.isEmpty && meanings.allSatisfy { $0.hasSuffix("地") }
        // 字典沒有：只剩中文可以判斷，「…的」標成副詞才提醒
        guard let e = Dictionary_.lookup(t) else { return page == ["adv."] && saysAdj ? "adj." : nil }
        guard let ok = allowed(t, e, saysAdj: saysAdj), Set(ok).isDisjoint(with: page) else { return nil }
        for r in readings.map({ tags($0) }) where !r.isEmpty && r.allSatisfy(ok.contains) { return r.joined(separator: "/") }
        if saysAdj, ok.contains("adj.") { return "adj." }
        if saysAdv, ok.contains("adv.") { return "adv." }
        // adj. 和 adv. 印出來很像，最常互相看錯
        if page == ["adv."], ok.contains("adj.") { return "adj." }
        if page == ["adj."], ok.contains("adv.") { return "adv." }
        return ok.joined(separator: "/")
    }

    /// 這個字可以是哪些詞性；nil 是沒辦法判斷。變化形（penetrating）查到的是原形（penetrate v.），能當的詞性比原形多
    private static func allowed(_ t: String, _ e: DictEntry, saysAdj: Bool) -> [String]? {
        let own = tags(e.pos)
        guard !own.isEmpty, own.allSatisfy(mainTags.contains) else { return nil }
        if e.w.lowercased() == t || (e.alt ?? []).contains(where: { $0.lowercased() == t }) { return own }
        if t.hasSuffix("ly") { return saysAdj ? ["adv.", "adj."] : ["adv."] }
        if t.hasSuffix("er") || t.hasSuffix("est") { return nil }
        if t.hasSuffix("s") { return own }
        if own.contains("v.") { return ["v.", "adj.", "n."] }
        return own.contains("adj.") ? ["adj.", "adv.", "n."] : own
    }

    static func tags(_ pos: String) -> [String] {
        var out: [String] = []
        for p in pos.lowercased().components(separatedBy: CharacterSet.letters.inverted) {
            if let t = GlossaryParser.posMap[p], !out.contains(t) { out.append(t) }
        }
        return out
    }
}
