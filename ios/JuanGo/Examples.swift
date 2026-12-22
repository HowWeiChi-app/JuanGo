import Foundation
import SwiftData
/// Finds a word in a sentence, allowing simple inflections: use → using, study → studied, run → running,
/// and for phrases an inflected first word: look forward to → looking forward to.
enum WordMatch {
    /// A literal piece of the pattern where a straight and a curly apostrophe match each other (o'clock, o’clock).
    nonisolated static func lit(_ s: String) -> String {
        NSRegularExpression.escapedPattern(for: s.replacingOccurrences(of: "’", with: "'")).replacingOccurrences(of: "'", with: "['’]")
    }
    nonisolated static func pattern(for term: String) -> String? {
        let parts = term.lowercased().split(separator: " ").map(String.init)
        guard let first = parts.first else { return nil }
        // the word itself plus any ending (uses, used, running); dropped -e and y → i only before a real suffix,
        // so "use" matches "using" but not "us"
        var forms = [lit(first) + "\\w*"]
        if first.count >= 3, first.hasSuffix("e") {
            forms.append(lit(String(first.dropLast())) + "(?:ing|ion|ions|able)\\b")
        }
        if first.count >= 3, first.hasSuffix("y") {
            forms.append(lit(String(first.dropLast())) + "i(?:ed|es|er|est|ly|ness|ful)\\b")
        }
        // common irregular verbs, which phrases start with most (kept the fire alive, took it into account)
        let irregular: [String: [String]] = [
            "keep": ["kept"], "take": ["took", "taken"], "make": ["made"], "give": ["gave", "given"],
            "get": ["got", "gotten"], "come": ["came"], "go": ["went", "gone"], "bring": ["brought"],
            "think": ["thought"], "find": ["found"], "hold": ["held"], "run": ["ran"], "see": ["saw", "seen"],
            "tell": ["told"], "say": ["said"], "leave": ["left"], "feel": ["felt"], "stand": ["stood"],
            "fall": ["fell", "fallen"], "break": ["broke", "broken"], "catch": ["caught"], "buy": ["bought"],
            "teach": ["taught"], "lose": ["lost"], "pay": ["paid"], "lay": ["laid"], "lead": ["led"],
            "send": ["sent"], "spend": ["spent"], "build": ["built"], "write": ["wrote", "written"],
            "speak": ["spoke", "spoken"], "drive": ["drove", "driven"], "rise": ["rose", "risen"],
            "grow": ["grew", "grown"], "know": ["knew", "known"], "throw": ["threw", "thrown"],
            "show": ["showed", "shown"], "wear": ["wore", "worn"], "tear": ["tore", "torn"],
            "choose": ["chose", "chosen"], "begin": ["began", "begun"], "drink": ["drank", "drunk"],
            "sing": ["sang", "sung"], "swim": ["swam", "swum"], "fly": ["flew", "flown"], "draw": ["drew", "drawn"],
            "eat": ["ate", "eaten"], "forget": ["forgot", "forgotten"], "hide": ["hid", "hidden"],
            "ride": ["rode", "ridden"], "shake": ["shook", "shaken"], "steal": ["stole", "stolen"],
            "wake": ["woke", "woken"], "sell": ["sold"], "seek": ["sought"], "fight": ["fought"],
            "sleep": ["slept"], "meet": ["met"], "sit": ["sat"], "win": ["won"], "hang": ["hung"],
            "dig": ["dug"], "stick": ["stuck"], "strike": ["struck"], "lend": ["lent"], "bend": ["bent"],
            "feed": ["fed"], "hear": ["heard"], "mean": ["meant"], "deal": ["dealt"], "light": ["lit"],
        ]
        if let past = irregular[first] { forms += past.map { NSRegularExpression.escapedPattern(for: $0) + "\\b" } }
        // "be aware of" is written "is / was / were aware of" in a sentence
        if first == "be" { forms = ["be", "is", "am", "are", "was", "were", "been", "being", "'s", "'re", "'m"] }
        let head = "(?:" + forms.joined(separator: "|") + ")"
        let rest = parts.dropFirst().map {
            placeholders.contains($0) ? "((?:\\s+[\\w'’-]+){1,3}?)" : "\\s+" + lit($0)
        }.joined()
        return "\\b" + head + rest + (parts.count > 1 ? "\\w*" : "")
    }

    // sth / sb stand for any few words: "harm to sth" matches "harm to the environment"
    nonisolated static let placeholders: Set<String> = ["sth", "sth.", "sb", "sb.", "sb's", "someone", "something", "one's", "oneself", "somebody",
                                                           "…", "...", "~", "sb/sth", "sth/sb"]   // keep … alive is keep sth alive

    /// What a match of `pattern(for:)` is replaced with in a cloze: the word's own words become one blank each
    /// run, and what stood for sth / sb stays, so "keep the project alive" reads "____ the project ____"
    /// instead of the whole phrase vanishing into one blank.
    nonisolated static func clozeTemplate(for term: String) -> String {
        var out = "", group = 0, lastWasBlank = false
        for part in term.lowercased().split(separator: " ").map(String.init) {
            if placeholders.contains(part) && !out.isEmpty {
                group += 1; out += "$\(group)"; lastWasBlank = false
            } else if !lastWasBlank {
                out += out.isEmpty ? "____" : " ____"; lastWasBlank = true
            }
        }
        return out
    }

    /// The word's own words grouped by the blanks a cloze leaves: "keep sth alive" → ["keep", "alive"],
    /// "take sth into account" → ["take", "into account"], "harm to sth" → ["harm to"], "prevent" → ["prevent"].
    nonisolated static func blankParts(for term: String) -> [String] {
        var parts: [[String]] = [[]]
        for (i, w) in term.split(separator: " ").map(String.init).enumerated() {
            if i > 0 && placeholders.contains(w.lowercased()) {
                if !parts[parts.count - 1].isEmpty { parts.append([]) }
            } else {
                parts[parts.count - 1].append(w)
            }
        }
        return parts.filter { !$0.isEmpty }.map { $0.joined(separator: " ") }
    }

    nonisolated static func found(_ term: String, in sentence: String) -> Bool {
        guard let p = pattern(for: term) else { return false }
        return sentence.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil
    }
}

#if canImport(FoundationModels)
import FoundationModels
#endif

/// How hard a sentence should be, by the word's level (supabase/functions/ai/handler.ts has the same table).
enum ExampleLevel {
    nonisolated static func difficulty(_ level: String) -> String {
        switch level {
        case "1", "2", "國中小": "Write 6 to 10 words, one simple clause, using only very common words."
        case "3", "4", "", "—": "Write 10 to 14 words, never more than 16, in the style of Taiwan's GSAT (學測) English exam, with just enough context to show the meaning."
        case "多益": "Write 10 to 16 words, never more than 18, set in a workplace or business situation, with context that shows the meaning."
        default: "Write 14 to 22 words (never more than 22) in the formal style of a Taiwan university entrance exam vocabulary question: the context should let a reader infer the target word."
        }
    }
}

/// Example sentences for the words that have none. Every word in the built-in dictionary ships with two, so this is
/// only for words the dictionary doesn't have and words saved with another meaning than the dictionary's.
/// JuanGo writes one the first time a word needs it and keeps it in Application Support/examples.json.
@MainActor @Observable
final class ExampleStore {
    static let shared = ExampleStore()

    struct Example: Codable, Hashable { var en: String; var zh: String }

    private(set) var cache: [String: Example]
    /// The sentence being written right now, as far as the model has got (shown on the card while it streams in).
    private(set) var partial: [String: Example] = [:]
    /// How soon a sentence is needed: the card on screen, the next few cards, or saved words filled in quietly.
    enum Priority: Int, Comparable {
        case now, soon, background
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }
    private var queue: [(e: DictEntry, key: String, priority: Priority)] = []
    private var inFlight: String?
    private var failed: Set<String> = []

    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("examples.json")
    }

    private init() {
        let saved = (try? JSONDecoder().decode([String: Example].self, from: Data(contentsOf: Self.fileURL))) ?? [:]
        // Sentences cached under the old, looser check may not use the word at all ("famed": "She gained fame…");
        // drop those so they're written again.
        cache = saved.filter { key, ex in
            let term = String(key.split(separator: "|").first ?? "")
            return WordMatch.found(term, in: ex.en) && GlossaryParser.cleanTerm(term) == term
        }
    }

    /// Apple Intelligence on this device (free, offline, no limit).
    static var onDevice: Bool {
        #if DEBUG
        // 模擬器測雲端 AI 用：SIMCTL_CHILD_JUANGO_CLOUDAI=1
        if ProcessInfo.processInfo.environment["JUANGO_CLOUDAI"] != nil { return false }
        #endif
        #if canImport(FoundationModels)
        if case .available = SystemLanguageModel.default.availability { return true }
        #endif
        return false
    }

    /// Sentences can be written: on the device, or for Pro by JuanGo's cloud AI (Claude) when it's turned on.
    /// The cloud only writes the sentences the student is looking at, never the background filling of saved
    /// words (whatever comes first in 設定), so the quota isn't spent behind their back.
    static var isAvailable: Bool { onDevice || CloudAI.available }

    /// 例句先請雲端寫：手機沒有 Apple Intelligence，或使用者把雲端 AI 排在前面
    static var cloudFirst: Bool {
        CloudAI.available && WordTranslator.shared.sources.first { $0 != .api } == .cloud
    }

    /// The entry's own example, or a generated one if we have it.
    func example(for e: DictEntry) -> Example? {
        if !e.ex.isEmpty { return Example(en: e.ex, zh: e.exZh) }
        return cache[e.w]
    }

    /// Cache key for a word taught with these meanings: the word itself for the dictionary's main sense,
    /// "book|預訂" when a word list teaches another sense (so "book v. 預訂" never gets "I read a new book").
    static func key(term: String, meanings: [String]) -> String {
        guard let first = meanings.first, let d = Dictionary_.lookup(term), d.w == term, let main = d.zh.first else { return term }
        let same = meanings.contains { main.contains($0) || $0.contains(main) }
        return same ? term : "\(term)|\(first)"
    }

    /// Fills `ex`/`exZh` from the cache so new `Word`s get the example too.
    func filled(_ e: DictEntry) -> DictEntry {
        guard e.ex.isEmpty, let c = cache[Self.key(term: e.w, meanings: e.zh)] else { return e }
        var e = e; e.ex = c.en; e.exZh = c.zh; return e
    }

    func partial(for w: Word) -> Example? { partial[Self.key(term: w.term, meanings: w.meanings)] }
    func partial(for e: DictEntry) -> Example? { partial[e.w] }

    func isGenerating(_ e: DictEntry) -> Bool { inFlight == e.w || queue.contains { $0.key == e.w } }
    func isGenerating(_ w: Word) -> Bool {
        guard w.example.isEmpty else { return false }
        let key = Self.key(term: w.term, meanings: w.meanings)
        return inFlight == key || queue.contains { $0.key == key }
    }

    /// Practice calls this for the card on screen and the next few: the first one jumps the queue, the rest follow it,
    /// so a sentence is usually written before its card comes up. Words that already have one are skipped.
    func prepare(_ words: [Word]) {
        for w in words.reversed() where w.example.isEmpty {
            let key = Self.key(term: w.term, meanings: w.meanings)
            if let c = cache[key] { w.example = c.en; w.exampleZh = c.zh; continue }
            if let b = Self.bundled(for: w, key: key) { w.example = b.en; w.exampleZh = b.zh; continue }
            request(Self.entry(for: w), urgent: true, key: key)
        }
        warmUp()
    }

    /// The sentence that ships with the dictionary, when the word is taught in the dictionary's own sense.
    private static func bundled(for w: Word, key: String) -> Example? {
        guard key == w.term, let d = Dictionary_.lookup(w.term), d.w == w.term, !d.ex.isEmpty else { return nil }
        return Example(en: d.ex, zh: d.exZh)
    }

    /// What to write a saved word's sentence from: the word itself, in its own part of speech and meanings.
    /// (Taking the dictionary entry instead went wrong two ways: a lookup of "exhausted" or "famed" lands on
    /// "exhaust" / "fame", whose sentence then never reached the saved word; and an entry that already has an
    /// example was skipped, though the word had dropped it for teaching another sense.)
    static func entry(for w: Word) -> DictEntry {
        let d = Dictionary_.lookup(w.term).flatMap { $0.w == w.term ? $0 : nil }
        return DictEntry(w: w.term, ipa: w.ipa, pos: w.pos.isEmpty ? d?.pos ?? "" : w.pos,
                         zh: w.meanings.isEmpty ? d?.zh ?? [] : w.meanings,
                         def: w.definition.isEmpty ? d?.def ?? "" : w.definition, ex: "", exZh: "", lv: w.cefr)
    }

    /// Queue a word. The card on screen goes first, then the next few cards, then background filling — so the
    /// launch-time backfill of saved words (up to 40 of them) no longer holds up the cards about to be swiped to.
    func request(_ e: DictEntry, urgent: Bool = false, priority: Priority? = nil, key: String? = nil) {
        let key = key ?? e.w
        // a scanned word with phonetics still glued on ("accuracy takjoresi") gets no sentence: the model
        // would dutifully write the junk into it
        guard GlossaryParser.cleanTerm(e.w) == e.w else { return }
        guard e.ex.isEmpty, cache[key] == nil, !failed.contains(key), Self.isAvailable, inFlight != key else { return }
        var p = priority ?? (urgent ? .now : .soon)
        if p == .background && !Self.onDevice { return }
        if let old = queue.first(where: { $0.key == key }) { p = min(p, old.priority) }   // never pushed back
        queue.removeAll { $0.key == key }
        // newest first within the same priority, so the latest card on screen is served first
        let at = p == .background ? queue.count : (queue.firstIndex { $0.priority >= p } ?? queue.count)
        queue.insert((e, key, p), at: at)
        if queue.count > 40 { queue.removeLast(queue.count - 40) }
        pump()
    }

    /// Words whose sentence is being rewritten on request (換一句): the new one replaces the old when it's ready,
    /// and the old one stays if the model can't write one.
    private(set) var replacing: Set<String> = []
    /// the sentence being replaced, which the new one must differ from
    private var avoid: [String: String] = [:]
    func isReplacing(_ w: Word) -> Bool { replacing.contains(Self.key(term: w.term, meanings: w.meanings)) }

    /// 換一句: write a new sentence for a saved word.
    func rewrite(_ w: Word) {
        let key = Self.key(term: w.term, meanings: w.meanings)
        // 先用事先備好的另一句；沒有再請雲端 AI 或 Apple 寫
        if let alt = SpareSentences.shared.take(key, notEqual: w.example) {
            w.example = alt.en; w.exampleZh = alt.zh
            cache[key] = alt; save()
            try? w.modelContext?.save()
            Task { await SpareSentences.shared.prefetch(Self.entry(for: w), key: key, base: alt.en) }
            return
        }
        guard Self.isAvailable, !replacing.contains(key) else { return }
        replacing.insert(key)
        avoid[key] = w.example
        cache[key] = nil; failed.remove(key)
        request(Self.entry(for: w), urgent: true, key: key)
        if !queue.contains(where: { $0.key == key }) && inFlight != key { replacing.remove(key) }   // refused (e.g. a junk term)
    }

    /// 換一句用的另一句（雲端 AI 寫），不動存起來的例句。
    /// 句子要含這個字，而且中文翻譯要有這個字的某個中文意思，意思對不上就不用。
    func alternate(for e: DictEntry, avoid: String) async -> Example? {
        guard let r = await Self.cloudExample(e, avoid: avoid), r.en != avoid, WordMatch.found(e.w, in: r.en), !r.zh.isEmpty else { return nil }
        let ok = e.zh.contains { m in
            let k = String(m.filter { !"的地得之（）() ~".contains($0) }.prefix(2))
            return !k.isEmpty && r.zh.contains(k)
        }
        return ok ? r : nil
    }

    /// Give saved words without an example one (runs quietly in the background, a few at a time).
    func backfill(_ words: [Word]) {
        for w in words where w.example.isEmpty {
            let key = Self.key(term: w.term, meanings: w.meanings)
            if let c = cache[key] { w.example = c.en; w.exampleZh = c.zh; continue }
            if let b = Self.bundled(for: w, key: key) { w.example = b.en; w.exampleZh = b.zh; continue }
            request(Self.entry(for: w), priority: .background, key: key)
        }
        try? words.first?.modelContext?.save()
    }

    #if canImport(FoundationModels)
    /// A session made and pre-loaded ahead of time, so the next sentence doesn't wait for the model to load.
    @ObservationIgnored private var warm: LanguageModelSession?
    #endif
    /// Also called at launch: a cold model took several seconds longer to start the first sentence.
    func warmUp() {
        #if canImport(FoundationModels)
        guard Self.onDevice, warm == nil else { return }
        let s = Self.makeSession()
        s.prewarm()
        warm = s
        #endif
    }

    private func pump() {
        guard inFlight == nil, !queue.isEmpty else { return }
        let (e, key, priority) = queue.removeFirst()
        inFlight = key
        let old = avoid.removeValue(forKey: key) ?? ""
        // The cloud writes it when there's no Apple Intelligence or the user put the cloud first; the device takes
        // over when it can't. Background filling always stays on the device.
        let background = priority == .background
        if !Self.onDevice || (Self.cloudFirst && !background) {
            Task {
                var r = await Self.cloudExample(e, avoid: old)
                if r?.en == old { r = nil }
                #if canImport(FoundationModels)
                if r == nil, Self.onDevice { r = await Self.generate(e, avoid: old, session: Self.makeSession()) { _ in } }
                #endif
                inFlight = nil
                if let r {
                    cache[key] = r
                    save()
                    applyToSavedWord(e.w, key, r, now: priority != .background)
                } else {
                    failed.insert(key)
                }
                replacing.remove(key)
                pump()
            }
            return
        }
        #if canImport(FoundationModels)
        let session = warm ?? Self.makeSession()
        warm = nil
        #endif
        Task {
            #if canImport(FoundationModels)
            var r = await Self.generate(e, avoid: old, session: session) { p in
                Task { @MainActor in if ExampleStore.shared.inFlight == key { ExampleStore.shared.partial[key] = p } }
            }
            warmUp()   // always keep one ready: the next card's sentence then starts without loading anything
            if r == nil, !background { r = await Self.cloudExample(e, avoid: old) }
            if !old.isEmpty, r?.en == old { r = nil }
            #else
            let r: Example? = nil
            #endif
            inFlight = nil
            partial[key] = nil
            if let r {
                cache[key] = r
                save()
                applyToSavedWord(e.w, key, r, now: priority != .background)
            } else {
                failed.insert(key)
            }
            replacing.remove(key)
            pump()
        }
    }

    /// Words saved before their example existed pick it up here.
    var container: ModelContainer?

    /// One sentence from JuanGo's cloud AI; nil when it can't (not signed in, quota used up, offline…).
    private static func cloudExample(_ e: DictEntry, avoid: String) async -> Example? {
        guard CloudAI.available, let token = try? await Cloud.shared.bearer() else { return nil }
        var body: [String: Any] = ["task": "example", "word": e.w, "pos": e.pos,
                                   "meaning": e.zh.prefix(3).joined(separator: "、"), "def": e.def, "level": e.lv]
        if !avoid.isEmpty { body["avoid"] = avoid }
        guard let text = try? await ChatAPI.send(body, baseURL: CloudAI.baseURL, key: token, cloud: true),
              let a = text.firstIndex(of: "{"), let b = text.lastIndex(of: "}"),
              let o = try? JSONSerialization.jsonObject(with: Data(text[a...b].utf8)) as? [String: Any],
              let en = (o["en"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              let zh = (o["zh"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !en.isEmpty, !zh.isEmpty, WordMatch.found(e.w, in: en)
        else { return nil }
        return Example(en: en, zh: zh)
    }
    /// Background sentences wait here and go into the words a batch at a time. Saving each one (every 1–7 s
    /// during backfill) made every tab with a live word query redraw each time, the home screen behind an open
    /// round included.
    @ObservationIgnored private var pendingApply: [(term: String, key: String, ex: Example)] = []
    @ObservationIgnored private var applyTask: Task<Void, Never>?
    /// Set while a round is open, so background sentences don't redraw the screens behind it.
    @ObservationIgnored var holdBackground = false

    private func applyToSavedWord(_ term: String, _ key: String, _ r: Example, now: Bool) {
        guard now else {
            pendingApply.append((term, key, r))
            if applyTask == nil {
                applyTask = Task { try? await Task.sleep(for: .seconds(10)); applyTask = nil; flushApply() }
            }
            return
        }
        // a sentence somebody is waiting for (the card on screen) goes in right away
        guard let ctx = container?.mainContext else { return }
        var fd = FetchDescriptor<Word>(predicate: #Predicate { $0.term == term }); fd.fetchLimit = 1
        if let w = try? ctx.fetch(fd).first, w.example.isEmpty || replacing.contains(key), Self.key(term: w.term, meanings: w.meanings) == key {
            w.example = r.en; w.exampleZh = r.zh
            try? ctx.save()
        }
    }

    private func flushApply() {
        guard !pendingApply.isEmpty, let ctx = container?.mainContext else { return }
        if holdBackground {   // try again after the round
            applyTask = Task { try? await Task.sleep(for: .seconds(10)); applyTask = nil; flushApply() }
            return
        }
        let batch = pendingApply; pendingApply = []
        let terms = Set(batch.map(\.term))
        let words = (try? ctx.fetch(FetchDescriptor<Word>(predicate: #Predicate { terms.contains($0.term) }))) ?? []
        let byTerm = Dictionary(words.map { ($0.term, $0) }, uniquingKeysWith: { a, _ in a })
        var changed = false
        for (term, key, r) in batch {
            if let w = byTerm[term], w.example.isEmpty, Self.key(term: w.term, meanings: w.meanings) == key {
                w.example = r.en; w.exampleZh = r.zh; changed = true
            }
        }
        if changed { try? ctx.save() }
    }

    /// The cache file is written a few seconds after the last new sentence, off the main thread,
    /// instead of encoding and rewriting the whole file after every sentence.
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    private func save() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            let snapshot = cache, url = Self.fileURL
            await Task.detached(priority: .utility) {
                if let d = try? JSONEncoder().encode(snapshot) { try? d.write(to: url, options: .atomic) }
            }.value
        }
    }

    #if canImport(FoundationModels)
    nonisolated private static func makeSession() -> LanguageModelSession {
        LanguageModelSession(instructions: """
            You write example sentences for Taiwanese high-school students learning English vocabulary. \
            Each sentence is natural, uses the target word in the given meaning, and follows the difficulty asked for. Write about the world itself, never about words, meanings, context or exams. \
            The translation is fluent Traditional Chinese as used in Taiwan (never Simplified).
            """)
    }

    nonisolated private static func generate(_ e: DictEntry, avoid: String, session: LanguageModelSession,
                                             onPartial: @escaping @Sendable (Example) -> Void) async -> Example? {
        let prompt = "Word: \(e.w)\nPart of speech: \(e.pos)\nMeaning: \(e.zh.prefix(3).joined(separator: "、"))\(e.def.isEmpty ? "" : " (\(e.def))")"
            // without this the model often reaches for a relative ("recovering" for recovery), which fails the check below
            + "\nUse the word \"\(e.w)\" itself in the sentence (an ending like -s, -ed or -ing is fine, a different word of the same family is not)."
            + "\n" + ExampleLevel.difficulty(e.lv)
            + (avoid.isEmpty ? "" : "\nWrite a clearly different sentence, with a different situation, from this one: \"\(avoid)\"")
        for attempt in 0..<2 {
            // greedy and capped: a short sentence comes back noticeably faster; the retry samples for a different one
            // never greedy when replacing: it would write the same sentence again
            let options = attempt == 0 && avoid.isEmpty ? GenerationOptions(sampling: .greedy, maximumResponseTokens: 200)
                                                        : GenerationOptions(maximumResponseTokens: 200)
            let s = attempt == 0 ? session : makeSession()
            // streamed, so the card can show the sentence word by word instead of a spinner for several seconds
            let stream = s.streamResponse(to: prompt, generating: GeneratedExample.self, options: options)
            var en = "", zh = ""
            do {
                for try await snap in stream {
                    en = snap.content.sentence ?? en
                    zh = snap.content.translation ?? zh
                    if !en.isEmpty { onPartial(Example(en: en, zh: cleanZh(zh))) }
                }
            } catch LanguageModelSession.GenerationError.guardrailViolation {
                break   // retrying the same way is refused again; go straight to the plain-text fallback
            } catch { continue }
            en = en.trimmingCharacters(in: .whitespacesAndNewlines)
            zh = cleanZh(zh)
            // The sentence must really use this word, not a relative of it ("machines" for "machinery"),
            // so it can also be blanked out for a cloze question.
            guard WordMatch.found(e.w, in: en), !zh.isEmpty, zh.count <= 80, en.split(separator: " ").count <= 28, en != avoid else { continue }
            return Example(en: en, zh: zh)
        }
        let r = await plainFallback(e, prompt: prompt)
        return r?.en == avoid ? nil : r
    }

    /// Some harmless words (ban, immigration) trip the default safety filter every time, so they never got an
    /// example. Asked for two plain lines under the setting meant for transforming text, they come back fine.
    nonisolated private static func plainFallback(_ e: DictEntry, prompt: String) async -> Example? {
        let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
        guard model.isAvailable else { return nil }
        let s = LanguageModelSession(model: model, instructions: """
            You write example sentences for Taiwanese high-school students learning English vocabulary. \
            Reply with exactly two lines: a natural English sentence that uses the target \
            word in the given meaning at the difficulty asked for, then its fluent Traditional Chinese (Taiwan) translation. Nothing else.
            """)
        guard let text = try? await s.respond(to: prompt, options: GenerationOptions(maximumResponseTokens: 200)).content
        else { return nil }
        let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let han = #"\p{Han}"#
        guard let en = lines.first(where: { $0.range(of: han, options: .regularExpression) == nil }),
              let zhLine = lines.first(where: { $0.range(of: han, options: .regularExpression) != nil }),
              WordMatch.found(e.w, in: en), en.split(separator: " ").count <= 28 else { return nil }
        let zh = cleanZh(zhLine)
        return zh.isEmpty || zh.count > 80 ? nil : Example(en: en, zh: zh)
    }

    /// Greedy decoding sometimes runs on past the translation ("…革命。」}  }  }  }"); keep the sentence only.
    nonisolated static func cleanZh(_ z: String) -> String {
        var t = z
        if let i = t.firstIndex(where: { "{}".contains($0) }) { t = String(t[..<i]) }
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasSuffix("」"), !t.contains("「") { t.removeLast() }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    #endif
}

#if canImport(FoundationModels)
@Generable
struct GeneratedExample {
    @Guide(description: "One natural English example sentence that uses the target word")
    var sentence: String
    @Guide(description: "The sentence translated into Traditional Chinese (Taiwan)")
    var translation: String
}
#endif
