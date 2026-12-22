import Foundation

/// 同字族：demonstration 排在 demonstrate 下面並縮排，熟練度和複習各自分開。
/// 對照表 families.json 是人工看過的（{延伸字: 原字}），Android 的 word_families.dart 共用同一份；只靠字尾會把 tail 和 tailor 湊在一起。
nonisolated enum WordFamilies {
    private static let root: [String: String] = Bundle.main.url(forResource: "families", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }
        .flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]

    /// 同字族的字移到一起：原字在前，其他縮排在後，位置是這一族最先出現的地方。沒有存原字時，最先出現的那個帶頭
    static func arrange<T>(_ items: [T], term: (T) -> String, root: [String: String] = root) -> [(item: T, sub: Bool)] {
        var order: [String] = [], groups: [String: (head: [T], rest: [T])] = [:]
        for x in items {
            let t = term(x).lowercased(), key = root[t] ?? t
            if groups[key] == nil { order.append(key) }
            if t == key { groups[key, default: ([], [])].head.append(x) } else { groups[key, default: ([], [])].rest.append(x) }
        }
        return order.flatMap { key -> [(item: T, sub: Bool)] in
            let g = groups[key]!
            return g.head.map { ($0, false) } + g.rest.enumerated().map { ($1, $0 > 0 || !g.head.isEmpty) }
        }
    }
}
