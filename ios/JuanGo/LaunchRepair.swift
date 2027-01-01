import Foundation
import SwiftData
import Translation

/// 字典一開 App 就在背景讀。`static let` 讀到一半時主執行緒去碰會停下來等，所以首頁先看 `ready`。
@MainActor @Observable
final class DictionaryLoad {
    static let shared = DictionaryLoad()
    private(set) var ready = false
    @ObservationIgnored private var task: Task<Void, Never>?

    func start() {
        guard task == nil else { return }
        // 直接在背景開始。寫在下面那個 Task 裡的話，要等主執行緒畫完第一個畫面才會開工
        let load = Task.detached(priority: .userInitiated) {
            Task.detached(priority: .userInitiated) { _ = ContentPatch.downloaded }   // 有下載過修正檔時，和字典同時解
            LaunchClock.time("字典") { Dictionary_.load() }
            LaunchClock.time("考古題") { _ = ExamStore.all }
        }
        task = Task {
            await load.value
            ready = true
            LaunchClock.mark("字典可用")
            Task.detached(priority: .utility) { Dictionary_.loadRest() }
        }
    }

    func wait() async {
        start()
        await task?.value
    }
}

/// 已存單字的修整：舊等級換成大考級數、掃描留下的雜訊、字典修正檔、沒用到該字的例句。
/// 以前每次開 App 都把所有單字檢查好幾遍；現在更新過（App、修正檔、規則）或同步、還原帶進單字時才全部檢查，
/// 平常只看上次之後新加的字。
@MainActor enum LaunchRepair {
    /// 改了下面的規則就加 1，所有人會重新檢查一次
    private static let version = 1
    private static let stampKey = "launchRepair.stamp", sinceKey = "launchRepair.since"
    private static let broughtKey = "launchRepair.brought", checkedKey = "launchRepair.checked"
    private static let missingKey = "launchRepair.missing", misreadKey = "wordRepair.misread"

    /// 同步或還原帶進單字時呼叫：可能是舊版存的，下次開 App 要全部檢查
    static func wordsCameIn() {
        let d = UserDefaults.standard
        d.set(d.integer(forKey: broughtKey) + 1, forKey: broughtKey)
    }

    static func run(_ ctx: ModelContext) async {
        let d = UserDefaults.standard, info = Bundle.main.infoDictionary
        guard ((try? ctx.fetchCount(FetchDescriptor<Word>())) ?? 0) > 0 else { return }   // 空的不記，登入後帶進來的字才會檢查到
        let onDevice = ExampleStore.onDevice
        let stamp = "\(version)|\(info?["CFBundleShortVersionString"] ?? "")|\(info?["CFBundleVersion"] ?? "")|\(ContentPatch.currentVersion)|\(onDevice)"
        let full = d.string(forKey: stampKey) != stamp || d.integer(forKey: broughtKey) != d.integer(forKey: checkedKey)
        let fixes = full ? await Task.detached(priority: .userInitiated) { ContentPatch.newest()?.fixes }.value : nil
        let misread = d.integer(forKey: misreadKey) < 1

        let brought = d.integer(forKey: broughtKey), now = Date.now
        let since = d.object(forKey: sinceKey) as? Date ?? .distantPast
        let listed = LaunchClock.time("列出單字") {
            (try? ctx.fetch(full ? FetchDescriptor<Word>() : FetchDescriptor<Word>(predicate: #Predicate { $0.addedAt > since })))?.map(\.term)
        }
        guard let terms = listed else { return }
        // 一批一批做，中間讓畫面動。每批重新從資料庫拿：讓出去的時候，同步可能已經把字刪了
        var waiting = Set(d.stringArray(forKey: missingKey) ?? []), renamed: Set<String> = []
        var pairs: [(term: String, example: String)] = []
        for i in stride(from: 0, to: terms.count, by: 10) {
            if i > 0 { try? await Task.sleep(for: .milliseconds(4)) }
            if Task.isCancelled { return }
            guard let batch = (try? Backup.saved(terms[i..<min(i + 10, terms.count)], in: ctx))?.values else { return }
            for w in batch {
                fix(w, patch: fixes, misread: misread, renamed: &renamed, in: ctx)
                if w.meanings.isEmpty { waiting.insert(w.term) }
                if !w.example.isEmpty { pairs.append((w.term, w.example)) }
            }
            do { if ctx.hasChanges { try ctx.save() } } catch { return }   // 沒存成功就不記，下次再來
        }
        LaunchClock.mark(full ? "檢查完全部 \(terms.count) 字" : "檢查完新的 \(terms.count) 字")
        if full { d.set(1, forKey: misreadKey) }
        if let reset = fixes?.reset { ContentPatch.didReset(reset) }

        if onDevice {
            // 抄出來到背景比對例句
            let found = pairs
            let wrong = await Task.detached(priority: .userInitiated) { found.filter { !WordMatch.found($0.term, in: $0.example) } }.value
            let saved = (try? Backup.saved(wrong.map(\.term), in: ctx)) ?? [:]
            for p in wrong { if let w = saved[p.term], w.example == p.example { w.example = ""; w.exampleZh = "" } }
            do { if ctx.hasChanges { try ctx.save() } } catch { return }
        }
        d.set(stamp, forKey: stampKey); d.set(brought, forKey: checkedKey); d.set(now, forKey: sinceKey)

        // 沒有中文意思的字：補得到就補，補不到記著下次再試
        let missing = ((try? Backup.saved(waiting, in: ctx)) ?? [:]).values.filter { $0.meanings.isEmpty }
        d.set(missing.map(\.term), forKey: missingKey)
        if !missing.isEmpty { await fillMeanings(missing, in: ctx) }
    }

    /// 修好一個字，不存檔。例句有沒有用到該字另外檢查
    static func fix(_ w: Word, patch: ContentPatch.Fixes?, misread: Bool, renamed: inout Set<String>, in ctx: ModelContext) {
        // Words saved before v1.1 carry CEFR levels; move them onto the 大考 1–6 scale.
        if cefrToExam[w.cefr] != nil || w.cefr == "—" {
            if let lv = Dictionary_.lookup(w.term)?.lv ?? cefrToExam[w.cefr], lv != w.cefr { w.cefr = lv }
        }
        if misread {
            let fixed = Dictionary_.repairMisread(w.meanings, term: w.term)
            if fixed != w.meanings && !fixed.isEmpty { w.meanings = fixed }
        }
        tidy(w, renamed: &renamed, in: ctx)
        if let patch { ContentPatch.update(w, with: patch) }
        guard !w.example.isEmpty else { return }
        let zh = ExampleStore.cleanZh(w.exampleZh)
        if zh != w.exampleZh { w.exampleZh = zh }
        if GlossaryParser.cleanTerm(w.term) != w.term { w.example = ""; w.exampleZh = "" }
    }

    /// Word-list scans used to save OCR leftovers: level marks and legends in the meanings ("藝術形式 *5"),
    /// half-width 、, cut-off brackets, and phonetics glued onto the word ("accuracy takjoresi"). Clean those up.
    private static func tidy(_ w: Word, renamed: inout Set<String>, in ctx: ModelContext) {
        let meanings = w.meanings   // a colon between two meanings ("重要性:意義") is a separator, like ；
            .flatMap { $0.components(separatedBy: CharacterSet(charactersIn: ":：")) }
            .map { GlossaryParser.tidy($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let deduped = meanings.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        if deduped != w.meanings { w.meanings = deduped }
        // the dictionary's phonetics were cleaned up (^ɔd → ɡɔd, ' → ˈ, Cyrillic ә → ə): copies saved
        // in the old notation take the new one
        if w.ipa.contains(where: { "'ә^\\є".contains($0) }), let e = Dictionary_.lookup(w.term),
           e.w.lowercased() == w.term.lowercased(), !e.ipa.isEmpty, e.ipa != w.ipa {
            w.ipa = e.ipa
        }
        let old = w.term, fixed = GlossaryParser.cleanTerm(old)
        guard fixed != old, !renamed.contains(fixed),
              ((try? ctx.fetchCount(FetchDescriptor<Word>(predicate: #Predicate { $0.term == fixed }))) ?? 1) == 0 else { return }
        renamed.insert(fixed)
        w.term = fixed
        for log in (try? ctx.fetch(FetchDescriptor<ReviewLog>(predicate: #Predicate { $0.term == old }))) ?? [] { log.term = fixed }
        if let e = Dictionary_.lookup(fixed) {
            if w.meanings.isEmpty { w.meanings = e.zh }
            if w.ipa.isEmpty { w.ipa = e.ipa }
            if w.pos.isEmpty { w.pos = e.pos }
        }
    }

    /// Words saved with no meaning at all get one, from the AI translator when it's on, otherwise from
    /// Apple Translation when its English→Chinese files are already on the device (no download prompt).
    private static func fillMeanings(_ missing: [Word], in ctx: ModelContext) async {
        if WordTranslator.shared.provider != .none { WordTranslator.shared.fill(missing, in: ctx); return }
        let terms = missing.map(\.term)
        let from = Locale.Language(identifier: "en"), to = Locale.Language(identifier: "zh-Hant")
        guard await LanguageAvailability().status(from: from, to: to) == .installed else { return }
        // Apple Translation without .translationTask (its remote sheet crashes iOS 27.2.1): installed languages only, no UI
        let session = TranslationSession(installedSource: from, target: to)
        let requests = terms.map { TranslationSession.Request(sourceText: $0, clientIdentifier: $0) }
        guard let replies = try? await session.translations(from: requests) else { return }
        let words = (try? Backup.saved(terms, in: ctx)) ?? [:]
        var done: [Word] = []
        for r in replies {
            let m = r.targetText.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "。.")))
            guard !m.isEmpty, m.lowercased() != r.sourceText.lowercased(),
                  let w = r.clientIdentifier.flatMap({ words[$0] }), w.meanings.isEmpty else { continue }
            w.meanings = [m]
            done.append(w)
        }
        try? ctx.save()
        if !done.isEmpty { ExampleStore.shared.backfill(done) }
    }
}
