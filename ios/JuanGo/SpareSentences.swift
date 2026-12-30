import Foundation

/// 備用例句：每個字多備一句（跟原本不同），「換一句」優先拿來換。
/// 只在雲端 AI 排第一時才用雲端先備好；沒有備用句時，換一句照設定的順序請雲端 AI 或 Apple 寫。
@MainActor
final class SpareSentences {
    static let shared = SpareSentences()
    private var map: [String: [ExampleStore.Example]]
    private var busy: Set<String> = []
    /// 檔名沿用舊的，已經備好的句子才不會不見
    private static var file: URL { URL.applicationSupportDirectory.appending(path: "wordwar_sentences.json") }

    private init() {
        map = (try? JSONDecoder().decode([String: [ExampleStore.Example]].self, from: Data(contentsOf: Self.file))) ?? [:]
    }

    /// 字典內建的另一句（只有主要詞義才有）
    private func bundled(_ key: String) -> ExampleStore.Example? {
        guard let d = Dictionary_.lookup(key), d.w == key, let en = d.ex2, !en.isEmpty else { return nil }
        return ExampleStore.Example(en: en, zh: d.ex2Zh ?? "")
    }

    /// 換一句用：拿走一句跟目前不同的備用句
    func take(_ key: String, notEqual current: String) -> ExampleStore.Example? {
        if let b = bundled(key), b.en != current { return b }
        guard let k = map[key]?.firstIndex(where: { $0.en != current }) else { return nil }
        let r = map[key]!.remove(at: k)
        save()
        return r
    }

    private func save() { if let d = try? JSONEncoder().encode(map) { try? d.write(to: Self.file, options: .atomic) } }

    /// 背景寫一句備用的（跟 base 不同）
    func prefetch(_ e: DictEntry, key: String, base: String) async {
        // 字典已經內建另一句的字不用再寫；其餘只在背景用雲端補，不在手機上跑裝置模型（會發燙）
        guard (map[key]?.count ?? 0) < 1, bundled(key) == nil, !busy.contains(key), ExampleStore.cloudFirst else { return }
        busy.insert(key); defer { busy.remove(key) }
        let known = (map[key] ?? []).map(\.en) + [base]
        guard let r = await ExampleStore.shared.alternate(for: e, avoid: base), !known.contains(r.en),
              r.en.split(separator: " ").count >= 8 else { return }
        map[key, default: []].append(r)
        save()
    }
}
