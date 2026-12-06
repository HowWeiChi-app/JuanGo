import Foundation

/// 備用例句：每個字多備一句（跟原本不同），給字庫戰爭的挖空題輪流用，也給「換一句」優先拿來換。
/// 現在就用雲端 AI（API）寫，沒有雲端才用裝置上的 Apple；沒有備用句時，換一句照舊走雲端 AI 或 Apple。
@MainActor
final class WWSentences {
    static let shared = WWSentences()
    private var map: [String: [ExampleStore.Example]]
    private var busy: Set<String> = []
    private static var file: URL { URL.applicationSupportDirectory.appending(path: "wordwar_sentences.json") }

    private init() {
        map = (try? JSONDecoder().decode([String: [ExampleStore.Example]].self, from: Data(contentsOf: Self.file))) ?? [:]
    }

    /// 字典內建的另一句（只有主要詞義才有）
    private func bundled(_ key: String) -> ExampleStore.Example? {
        guard let d = Dictionary_.lookup(key), d.w == key, let en = d.ex2, !en.isEmpty else { return nil }
        return ExampleStore.Example(en: en, zh: d.ex2Zh ?? "")
    }

    func sentences(_ key: String) -> [ExampleStore.Example] { (bundled(key).map { [$0] } ?? []) + (map[key] ?? []) }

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
        guard (map[key]?.count ?? 0) < 1, bundled(key) == nil, !busy.contains(key), CloudAI.available else { return }
        busy.insert(key); defer { busy.remove(key) }
        let known = (map[key] ?? []).map(\.en) + [base]
        guard let r = await ExampleStore.shared.alternate(for: e, avoid: base, device: false), !known.contains(r.en),
              r.en.split(separator: " ").count >= 8 else { return }
        map[key, default: []].append(r)
        save()
    }
}
