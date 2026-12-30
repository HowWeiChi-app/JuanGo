import Foundation
import Security
import SwiftData
#if canImport(FoundationModels)
import FoundationModels
#endif

/// What the AI says about a word the dictionary doesn't have.
struct AIWordInfo: Codable, Hashable {
    var pos: String          // "n." / "v./n." …, may be empty
    var meanings: [String]   // Traditional Chinese (Taiwan)
    var def: String = ""     // short English definition
    var ipa: String = ""
    var source: String? = nil   // who actually answered; nil in results saved before this was recorded
    var real: Bool? = nil       // false: gibberish or a typo, nothing to show or keep

    func entry(for term: String) -> DictEntry {
        DictEntry(w: term.lowercased(), ipa: ipa, pos: pos, zh: meanings, def: def, ex: "", exZh: "", lv: "—")
    }

    /// Models answer loosely ("1. 放棄；戒除。" as one string, "v." for "give up"): bring the answer to the
    /// dictionary's shape, one meaning per item and "phr." for anything of more than one word.
    func normalized(for term: String) -> AIWordInfo {
        var list: [String] = []
        for raw in meanings {
            // 括號裡的補充整段拿掉；省略號先收成一個字，免得被當句點修掉
            var text = raw.replacingOccurrences(of: #"(…|\.{3,})+"#, with: "…", options: .regularExpression)
            while let r = text.range(of: #"[（(][^（）()]*[）)]"#, options: .regularExpression) { text.removeSubrange(r) }
            for part in text.split(whereSeparator: { "；;，,、/／\n".contains($0) }) {
                let m = String(part).replacingOccurrences(of: #"^\s*(\d+[.)、．]|[①-⑩•\-]|(n|v|vt|vi|adj|adv|prep|conj|pron|phr)\.)\s*"#, with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "。.")))
                    .replacingOccurrences(of: "…", with: "...")
                if !m.isEmpty, !list.contains(m) { list.append(m) }
            }
        }
        var out = self
        out.meanings = Array(list.prefix(4))
        if term.trimmingCharacters(in: .whitespaces).contains(" ") { out.pos = "phr." }
        return out
    }
}

/// Translates words that are not in the built-in dictionary (scanned off-list words, typed words, imported files).
/// Off by default (設定 › API); when on:
/// the user's own OpenAI-compatible API (when a key is saved), Apple Intelligence on the device (free, offline) and
/// JuanGo's cloud AI (Pro, opt-in), in the order picked there (`sources`); each one gets what the one before couldn't answer.
/// When off (or neither works) WordConfirmSheet falls back to Apple Translation.
/// Results are cached in Application Support/translations.json so a word is only asked once.
@MainActor @Observable
final class WordTranslator {
    static let shared = WordTranslator()

    enum Provider: String { case api, onDevice, cloud, none }

    /// Asked this launch and answered "not a word"; never saved.
    private(set) var unknown: Set<String> = []
    private(set) var cache: [String: AIWordInfo]
    private(set) var working: Set<String> = []
    private(set) var lastError: String?

    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("translations.json")
    }

    private init() {
        let saved = (try? JSONDecoder().decode([String: AIWordInfo].self, from: Data(contentsOf: Self.fileURL))) ?? [:]
        cache = Dictionary(uniqueKeysWithValues: saved.map { ($0.key, $0.value.normalized(for: $0.key)) })
    }

    var provider: Provider {
        AppSettings.shared.aiTranslate ? sources.first ?? .none : .none
    }

    /// 現在能用的 AI，依使用者選的優先順序；前一個答不出來才換下一個
    var sources: [Provider] {
        guard !ChunkerMode.on else { return [] }   // 錄影模式：不做任何 AI 翻譯
        var list = available
        if let first = Provider(rawValue: AppSettings.shared.aiFirst), let i = list.firstIndex(of: first) {
            list.insert(list.remove(at: i), at: 0)
        }
        return list
    }

    /// 現在能用的 AI，固定順序（設定頁的選項）
    var available: [Provider] {
        var list: [Provider] = []
        if !APIKey.value.isEmpty { list.append(.api) }
        if ExampleStore.onDevice { list.append(.onDevice) }
        if CloudAI.available { list.append(.cloud) }
        return list
    }

    var providerName: String { name(provider) }

    func name(_ p: Provider) -> String {
        switch p {
        case .api: AppSettings.shared.apiModel.isEmpty ? "自訂 API" : AppSettings.shared.apiModel
        case .onDevice: "Apple Intelligence"
        case .cloud: "捲字雲端 AI"
        case .none: AppSettings.shared.aiTranslate ? "Apple 翻譯" : "關閉"
        }
    }

    func cached(_ term: String) -> AIWordInfo? { cache[term.lowercased()] }

    /// One word (the 確認單字 sheet).
    func translate(_ term: String) async -> AIWordInfo? {
        await translate([term])[term.lowercased()]
    }

    /// Several words at once; the API gets up to 25 per request (free tiers allow few requests a minute).
    func translate(_ terms: [String]) async -> [String: AIWordInfo] {
        let keys = Array(Set(terms.map { $0.lowercased() }))
        var out: [String: AIWordInfo] = [:]
        var todo: [String] = []
        for k in keys { if let c = cache[k] { out[k] = c } else if !working.contains(k) { todo.append(k) } }
        guard !todo.isEmpty else { return out }
        working.formUnion(todo)
        defer { working.subtract(todo) }
        lastError = nil

        var got: [String: AIWordInfo] = [:]
        let s = AppSettings.shared
        for source in s.aiTranslate ? sources : [] {
            let left = todo.filter { got[$0] == nil }
            guard !left.isEmpty else { break }
            let name = name(source)
            if source == .onDevice {
                #if canImport(FoundationModels)
                for k in left { if var r = await OnDevice.translate(k) { r.source = name; got[k] = r } }
                #endif
                continue
            }
            for chunk in stride(from: 0, to: left.count, by: 25).map({ Array(left[$0..<min($0 + 25, left.count)]) }) {
                do {
                    let r = source == .api
                        ? try await ChatAPI.translate(chunk, baseURL: s.apiBaseURL, model: s.apiModel, key: APIKey.value)
                        : try await ChatAPI.translate(chunk, baseURL: CloudAI.baseURL, model: CloudAI.model,
                                                      key: try await Cloud.shared.bearer(), cloud: true)
                    got.merge(r.mapValues { var v = $0; v.source = name; return v }) { a, _ in a }
                } catch { lastError = error.localizedDescription; break }
            }
        }
        for (k, raw) in got {
            if raw.real == false { unknown.insert(k); continue }
            let v = raw.normalized(for: k)
            if !v.meanings.isEmpty { cache[k] = v; out[k] = v }
        }
        save()
        return out
    }

    /// Saved words that have no meaning yet (added from a scan or a file before the AI answered):
    /// translate them in the background and fill them in, then let ExampleStore write an example.
    func fill(_ words: [Word], in ctx: ModelContext) {
        let empty = words.filter { $0.meanings.isEmpty }
        guard !empty.isEmpty else { return }
        Task {
            let r = await translate(empty.map(\.term))
            var done: [Word] = []
            for w in empty {
                guard let i = r[w.term.lowercased()], w.meanings.isEmpty else { continue }
                w.meanings = i.meanings
                if w.pos.isEmpty { w.pos = i.pos }
                if w.definition.isEmpty { w.definition = i.def }
                if w.ipa.isEmpty { w.ipa = i.ipa }
                done.append(w)
            }
            try? ctx.save()
            if !done.isEmpty { ExampleStore.shared.backfill(done) }
        }
    }

    private func save() {
        if let d = try? JSONEncoder().encode(cache) { try? d.write(to: Self.fileURL, options: .atomic) }
    }
}

// MARK: - OpenAI-compatible chat API

nonisolated private let instructions = "English→Traditional Chinese (Taiwan) dictionary for students. Never use Simplified Chinese."

nonisolated enum ChatAPI {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func endpoint(_ base: String) -> URL? {
        var b = base.trimmingCharacters(in: .whitespacesAndNewlines)
        while b.hasSuffix("/") { b.removeLast() }
        if !b.hasSuffix("/chat/completions") { b += "/chat/completions" }
        return URL(string: b)
    }

    static func translate(_ words: [String], baseURL: String, model: String, key: String, cloud: Bool = false) async throws -> [String: AIWordInfo] {
        // 雲端 AI：只送單字，提示詞在伺服器，結果大家共用快取
        if cloud { return parse(try await send(["task": "word_info", "words": words], baseURL: baseURL, key: key, cloud: true)) }
        let prompt = """
            Words: \(words.joined(separator: ", "))
            JSON only: {"word": {"pos": "n./v./adj.…", "meanings": ["1–3 short common meanings, no parentheses or explanations"], "def": "short English definition"}}
            """
        return parse(try await complete(prompt, baseURL: baseURL, model: model, key: key, cloud: cloud))
    }

    /// One chat request; returns the reply's text.
    static func complete(_ prompt: String, system: String = instructions, baseURL: String, model: String, key: String, cloud: Bool = false) async throws -> String {
        let body: [String: Any] = [
            "model": model,
            "temperature": 0.2,
            "messages": [["role": "system", "content": system], ["role": "user", "content": prompt]],
        ]
        return try await send(body, baseURL: baseURL, key: key, cloud: cloud)
    }

    static func send(_ body: [String: Any], baseURL: String, key: String, cloud: Bool, timeout: TimeInterval = 40) async throws -> String {
        guard let url = endpoint(baseURL), url.scheme == "https" else { throw Failure(message: "API 網址要用 https://") }
        var req = URLRequest(url: url, timeoutInterval: timeout)
        req.httpMethod = "POST"
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])
                .flatMap { ($0["error"] as? [String: Any])?["message"] as? String }
            if cloud, let msg { await Cloud.shared.noteAIFailure(msg) }
            throw Failure(message: cloud ? (msg ?? "雲端 AI 暫時無法使用（HTTP \(status)）")
                          : status == 401 ? "API key 無效" : status == 429 ? "請求過於頻繁，請稍後再試" : (msg ?? "HTTP \(status)"))
        }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let content = ((root["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any])?["content"] as? String
        else { throw Failure(message: "回應格式錯誤") }
        return content
    }

    /// The model's text → infos; tolerant of ```json fences and of extra text around the object.
    static func parse(_ content: String) -> [String: AIWordInfo] {
        guard let a = content.firstIndex(of: "{"), let b = content.lastIndex(of: "}"),
              let obj = try? JSONSerialization.jsonObject(with: Data(content[a...b].utf8)) as? [String: Any]
        else { return [:] }
        var out: [String: AIWordInfo] = [:]
        for (k, v) in obj {
            guard let d = v as? [String: Any] else { continue }
            let meanings = d["meanings"] as? [String] ?? (d["meanings"] as? String).map { [$0] } ?? []
            out[k.lowercased()] = AIWordInfo(pos: d["pos"] as? String ?? "", meanings: meanings,
                                             def: d["def"] as? String ?? "",
                                             ipa: (d["ipa"] as? String ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/[] ")),
                                             real: d["real"] as? Bool)
        }
        return out
    }
}

// MARK: - Apple Intelligence

#if canImport(FoundationModels)
@Generable
struct GeneratedWordInfo {
    @Guide(description: "false only if this is not a real English word, name or phrase, such as random letters or a made-up word")
    var real: Bool
    @Guide(description: "Part of speech such as n., v., adj., adv.; several joined with /")
    var pos: String
    @Guide(description: "Two or three common meanings in Traditional Chinese (Taiwan). One short meaning per item, no numbering, no punctuation, no English, no parentheses or explanations. Write an omitted part of a phrase as ...", .count(1...3))
    var meanings: [String]
    @Guide(description: "A short English definition")
    var definition: String
}

nonisolated enum OnDevice {
    static func translate(_ word: String) async -> AIWordInfo? {
        let session = LanguageModelSession(instructions: instructions)
        guard let r = try? await session.respond(to: "Word: \(word)", generating: GeneratedWordInfo.self).content else { return nil }
        if !r.real { return AIWordInfo(pos: "", meanings: [], real: false) }
        let meanings = r.meanings.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return meanings.isEmpty ? nil : AIWordInfo(pos: r.pos, meanings: meanings, def: r.definition)
    }
}
#endif

// MARK: - Keychain

/// The user's own API key, kept in the Keychain (never in the source code or UserDefaults).
nonisolated enum APIKey {
    private static let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                               kSecAttrService as String: "JuanGo.api", kSecAttrAccount as String: "apiKey"]

    static var value: String {
        get {
            var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
            var item: CFTypeRef?
            guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let d = item as? Data else { return "" }
            return String(data: d, encoding: .utf8) ?? ""
        }
        set {
            SecItemDelete(query as CFDictionary)
            let v = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !v.isEmpty else { return }
            var q = query; q[kSecValueData as String] = Data(v.utf8)
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(q as CFDictionary, nil)
        }
    }
}
