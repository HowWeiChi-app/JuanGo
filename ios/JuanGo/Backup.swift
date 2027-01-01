import SwiftUI
import SwiftData
import UniformTypeIdentifiers

// MARK: - File format

/// A JuanGo file: either a full backup (words with progress, lists, review history, settings)
/// or one shared word list (words only, no one's progress). Plain JSON so it survives LINE / AirDrop / 檔案.
nonisolated struct BackupFile: Codable, Sendable {
    enum Kind: String, Codable { case backup, list }

    var app = "JuanGo"
    /// 1: every word written out in full. 2: backups leave out what the built-in dictionary already has.
    var format = 1
    var kind: Kind
    var exportedAt = Date()
    var words: [WordRecord]
    var lists: [ListRecord]
    var logs: [LogRecord]? = nil
    var settings: [String: SettingValue]? = nil
    /// deleted words, so a sync deletes them on the other devices too instead of bringing them back
    var removed: [RemovedRecord]? = nil
    /// favorites, list memberships, lists and progress that were taken away (or put back later), for the same reason
    var changes: [ChangeRecord]? = nil

    struct WordRecord: Codable {
        var term, ipa, pos: String
        var meanings: [String]
        var definition, example, exampleZh, cefr: String
        // progress (backups only)
        var srsLevel: Int? = nil
        var dueDate: Date? = nil
        var lastReviewed: Date? = nil
        var addedAt: Date? = nil
        var favorite: Bool? = nil
        var inMyWords: Bool? = nil
        var reviewCount: Int? = nil
        var fromExam: Bool? = nil
        /// 對照字選的意思（舊版備份沒有）
        var senseID: String? = nil

        private enum CodingKeys: String, CodingKey {
            case term, ipa, pos, meanings, definition, example, exampleZh, cefr
            case srsLevel, dueDate, lastReviewed, addedAt, favorite, inMyWords, reviewCount, fromExam, senseID
        }

        /// The built-in entry with exactly this spelling, whose text a backup leaves out.
        private static func dictionary(_ term: String) -> DictEntry? {
            Dictionary_.lookup(term).flatMap { $0.w == term ? $0 : nil }
        }

        /// Backup records (they carry progress) skip what the dictionary already has and the usual values,
        /// which takes most of the size; shared lists keep everything so any version can read them.
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            let compact = addedAt != nil
            let d = compact ? Self.dictionary(term) : nil
            try c.encode(term, forKey: .term)
            if d?.ipa != ipa { try c.encode(ipa, forKey: .ipa) }
            if d?.pos != pos { try c.encode(pos, forKey: .pos) }
            if d?.zh != meanings { try c.encode(meanings, forKey: .meanings) }
            if d?.def != definition { try c.encode(definition, forKey: .definition) }
            if d?.ex != example { try c.encode(example, forKey: .example) }
            if d?.exZh != exampleZh { try c.encode(exampleZh, forKey: .exampleZh) }
            if d?.lv != cefr { try c.encode(cefr, forKey: .cefr) }
            try c.encodeIfPresent(srsLevel, forKey: .srsLevel)
            try c.encodeIfPresent(dueDate, forKey: .dueDate)
            try c.encodeIfPresent(lastReviewed, forKey: .lastReviewed)
            try c.encodeIfPresent(addedAt, forKey: .addedAt)
            try c.encodeIfPresent(reviewCount, forKey: .reviewCount)
            if !compact || favorite == true { try c.encodeIfPresent(favorite, forKey: .favorite) }
            if !compact || inMyWords == false { try c.encodeIfPresent(inMyWords, forKey: .inMyWords) }
            if fromExam == true { try c.encode(true, forKey: .fromExam) }
            try c.encodeIfPresent(senseID, forKey: .senseID)
        }
    }
    struct ListRecord: Codable {
        var name: String
        var createdAt: Date? = nil
        var terms: [String]
        var folder: String? = nil
        var folderAt: Date? = nil
    }
    struct RemovedRecord: Codable {
        var term: String
        var at: Date
    }
    struct ChangeRecord: Codable {
        /// fav, my, in (a word in a list), list (the list itself) or progress (a progress reset)
        var kind: String
        var term: String? = nil
        var list: String? = nil
        /// false: taken away; true: put back after that
        var on: Bool
        var at: Date
    }
    struct LogRecord: Codable {
        var term: String
        var date: Date
        var result: Int
        var wasNew: Bool
    }
    enum SettingValue: Codable, Equatable {
        case bool(Bool), int(Int), double(Double), string(String)
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let v = try? c.decode(Bool.self) { self = .bool(v) }
            else if let v = try? c.decode(Int.self) { self = .int(v) }
            else if let v = try? c.decode(Double.self) { self = .double(v) }
            else { self = .string(try c.decode(String.self)) }
        }
        func encode(to encoder: Encoder) throws {
            var c = encoder.singleValueContainer()
            switch self {
            case .bool(let v): try c.encode(v)
            case .int(let v): try c.encode(v)
            case .double(let v): try c.encode(v)
            case .string(let v): try c.encode(v)
            }
        }
        var bool: Bool? { if case .bool(let v) = self { v } else { nil } }
        var int: Int? { if case .int(let v) = self { v } else { nil } }
        var double: Double? { switch self { case .double(let v): v; case .int(let v): Double(v); default: nil } }
        var string: String? { if case .string(let v) = self { v } else { nil } }
    }

    var summary: String {
        var parts = ["\(words.count) 個單字"]
        if !lists.isEmpty { parts.append("\(lists.count) 個清單") }
        if let logs, !logs.isEmpty { parts.append("\(logs.count) 筆複習紀錄") }
        return parts.joined(separator: "、")
    }
    var title: String {
        switch kind {
        case .backup: "JuanGo 備份（\(exportedAt.formatted(date: .abbreviated, time: .shortened))）"
        case .list: "單字清單「\(lists.first?.name ?? "未命名")」"
        }
    }
}

// Decoding lives in an extension so the struct keeps its memberwise initializer.
nonisolated extension BackupFile.WordRecord {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        term = try c.decode(String.self, forKey: .term)
        // format 2 backups leave out text that matches the built-in dictionary
        let d = Self.dictionary(term)
        ipa = try c.decodeIfPresent(String.self, forKey: .ipa) ?? d?.ipa ?? ""
        pos = try c.decodeIfPresent(String.self, forKey: .pos) ?? d?.pos ?? ""
        meanings = try c.decodeIfPresent([String].self, forKey: .meanings) ?? d?.zh ?? []
        definition = try c.decodeIfPresent(String.self, forKey: .definition) ?? d?.def ?? ""
        example = try c.decodeIfPresent(String.self, forKey: .example) ?? d?.ex ?? ""
        exampleZh = try c.decodeIfPresent(String.self, forKey: .exampleZh) ?? d?.exZh ?? ""
        cefr = try c.decodeIfPresent(String.self, forKey: .cefr) ?? d?.lv ?? ""
        srsLevel = try c.decodeIfPresent(Int.self, forKey: .srsLevel)
        dueDate = try c.decodeIfPresent(Date.self, forKey: .dueDate)
        lastReviewed = try c.decodeIfPresent(Date.self, forKey: .lastReviewed)
        addedAt = try c.decodeIfPresent(Date.self, forKey: .addedAt)
        reviewCount = try c.decodeIfPresent(Int.self, forKey: .reviewCount)
        favorite = try c.decodeIfPresent(Bool.self, forKey: .favorite)
        inMyWords = try c.decodeIfPresent(Bool.self, forKey: .inMyWords)
        fromExam = try c.decodeIfPresent(Bool.self, forKey: .fromExam)
        senseID = try c.decodeIfPresent(String.self, forKey: .senseID)
        if addedAt != nil {   // a backup record: the usual values are left out
            favorite = favorite ?? false
            inMyWords = inMyWords ?? true
        }
    }
}

// MARK: - Export / restore

@MainActor
enum Backup {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    /// Everything on this device.
    static func full(_ ctx: ModelContext) -> BackupFile {
        SyncRecords.reconcile(ctx)
        let words = (try? ctx.fetch(FetchDescriptor<Word>(sortBy: [SortDescriptor(\.addedAt)]))) ?? []
        let lists = (try? ctx.fetch(FetchDescriptor<WordList>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        let logs = (try? ctx.fetch(FetchDescriptor<ReviewLog>(sortBy: [SortDescriptor(\.date)]))) ?? []
        return file(words: words.map { record($0, progress: true) }, lists: lists.map { record($0) }, logs: logs.map { record($0) },
                    settings: AppSettings.shared.backupValues, removed: SyncRecords.removed, changes: SyncRecords.changes)
    }

    private static func file(words: [BackupFile.WordRecord], lists: [BackupFile.ListRecord], logs: [BackupFile.LogRecord],
                             settings: [String: BackupFile.SettingValue], removed: [String: Date],
                             changes: [BackupFile.ChangeRecord]) -> BackupFile {
        BackupFile(format: 2, kind: .backup, words: words, lists: lists, logs: logs, settings: settings,
                   removed: removed.isEmpty ? nil : removed.map { .init(term: $0.key, at: $0.value) }.sorted { $0.at < $1.at },
                   changes: changes.isEmpty ? nil : changes)
    }

    private static func record(_ l: WordList) -> BackupFile.ListRecord {
        .init(name: l.name, createdAt: l.createdAt, terms: l.words.map(\.term), folder: l.folderAt == nil ? nil : l.folder, folderAt: l.folderAt)
    }

    private static func record(_ l: ReviewLog) -> BackupFile.LogRecord {
        .init(term: l.term, date: l.date, result: l.result, wasNew: l.wasNew)
    }

    /// One list to give to someone else: the words and their meanings, without progress.
    static func list(name: String, words: [Word]) -> BackupFile {
        BackupFile(kind: .list, words: words.map { record($0, progress: false) },
                   lists: [.init(name: name, terms: words.map(\.term))])
    }

    private static func record(_ w: Word, progress: Bool) -> BackupFile.WordRecord {
        var r = BackupFile.WordRecord(term: w.term, ipa: w.ipa, pos: w.pos, meanings: w.meanings, definition: w.definition,
                                      example: w.example, exampleZh: w.exampleZh, cefr: w.cefr)
        r.senseID = w.senseID
        if progress {
            r.srsLevel = w.srsLevel; r.dueDate = w.dueDate; r.lastReviewed = w.lastReviewed; r.addedAt = w.addedAt
            r.favorite = w.favorite; r.inMyWords = w.inMyWords; r.reviewCount = w.reviewCount
            if w.fromExam { r.fromExam = true }
        }
        return r
    }

    private static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return e
    }

    /// Writes the file to a temporary folder (for the share sheet) and returns its URL.
    static func write(_ f: BackupFile) throws -> URL {
        let day = f.exportedAt.formatted(.iso8601.year().month().day())
        let base: String
        switch f.kind {
        case .backup: base = "JuanGo 備份 \(day)"
        case .list: base = "\(f.lists.first?.name ?? "清單") - JuanGo 清單"
        }
        let safe = base.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|")).joined(separator: "-")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("share", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(safe + ".json")
        try encoder.encode(f).write(to: url, options: .atomic)
        return url
    }

    static func read(_ url: URL) throws -> BackupFile {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        guard let f = try? d.decode(BackupFile.self, from: data), f.app == "JuanGo" else {
            throw Failure(message: "此檔案並非 JuanGo 的備份或清單檔")
        }
        guard f.format <= 2 else { throw Failure(message: "此檔案由較新版本的 JuanGo 建立，請先更新 App") }
        return f
    }

    /// Merges a file into this device. Words already saved keep whichever progress was reviewed more recently.
    /// Importing a file never deletes anything; the cloud backup goes through `merge`.
    /// `only`: the terms of a shared list that fit under the free word limit (nil: all of them).
    @discardableResult
    static func restore(_ f: BackupFile, into ctx: ModelContext, settings: Bool = true, only: Set<String>? = nil) -> String {
        let n = (try? take(f, into: ctx, settings: settings, only: only, as: .file)) ?? Tally()
        var parts = [n.text]
        if f.kind == .list, let name = f.lists.first?.name { parts.append("加入清單「\(name)」") }
        return parts.joined(separator: "，")
    }

    struct Tally {
        var added = 0, updated = 0, logs = 0
        var text: String {
            var parts = ["新增 \(added) 個單字"]
            if updated > 0 { parts.append("更新 \(updated) 個單字的進度") }
            if logs > 0 { parts.append("還原 \(logs) 筆複習紀錄") }
            return parts.joined(separator: "，")
        }
    }

    /// The saved words with these spellings, without reading the whole collection.
    static func saved(_ terms: some Sequence<String>, in ctx: ModelContext) throws -> [String: Word] {
        let all = Array(Set(terms))
        var out: [String: Word] = [:]
        for i in stride(from: 0, to: all.count, by: 400) {
            let part = Array(all[i..<min(i + 400, all.count)])
            for w in try ctx.fetch(FetchDescriptor<Word>(predicate: #Predicate { part.contains($0.term) })) { out[w.term] = w }
        }
        return out
    }

    private enum Source {
        /// picked by the user: what it brings back stays
        case file
        /// part of the cloud backup that no deletion is about
        case plain
        /// the part of the cloud backup with what was taken away on any device, taken away here too
        case records
    }

    private static func take(_ f: BackupFile, into ctx: ModelContext, settings: Bool, only: Set<String>?, as source: Source) throws -> Tally {
        // everything that can fail is read first: records of deleted words kept without deleting the words would
        // look like words that were put back
        let named = f.words.map(\.term) + f.lists.flatMap(\.terms)
        var existing = try saved(source == .records ? named + (f.removed ?? []).map(\.term) + SyncRecords.removed.keys : named, in: ctx)
        let logKey = { (t: String, d: Date) in "\(t)|\(Int(d.timeIntervalSince1970))" }
        var have: Set<String> = []
        if let first = f.logs?.map(\.date).min() {
            // only records from the same time on can be the same ones
            let from = Date(timeIntervalSince1970: first.timeIntervalSince1970.rounded(.down) - 1)
            have = Set(try ctx.fetch(FetchDescriptor<ReviewLog>(predicate: #Predicate { $0.date >= from })).map { logKey($0.term, $0.date) })
        }
        if source == .records { SyncRecords.merge(f) }
        var added = 0, updated = 0, filled = false

        // words another device deleted: delete them here too, and don't take them back
        let gone = source == .file ? [:] : SyncRecords.removed
        if source == .records {
            for (t, at) in gone { if let w = existing[t], SyncRecords.notAfter(w.addedAt, at) { ctx.delete(w); existing[t] = nil } }
        }

        for r in f.words where !r.term.isEmpty && only?.contains(r.term) != false {
            if let at = gone[r.term], existing[r.term] == nil, SyncRecords.notAfter(r.addedAt ?? .distantPast, at) { continue }
            let w: Word
            if let e = existing[r.term] {
                w = e
                if e.meanings.isEmpty && !r.meanings.isEmpty || e.example.isEmpty && !r.example.isEmpty { filled = true }
                if e.meanings.isEmpty { e.meanings = r.meanings }
                if e.pos.isEmpty { e.pos = r.pos }
                if e.definition.isEmpty { e.definition = r.definition }
                if e.example.isEmpty { e.example = r.example; e.exampleZh = r.exampleZh }
                if e.ipa.isEmpty { e.ipa = r.ipa }
                if f.kind == .backup, (r.lastReviewed ?? .distantPast) > (e.lastReviewed ?? .distantPast) {
                    applyProgress(r, to: e); updated += 1
                }
                // only when it changes: writing the same value still marks the word as edited and redraws every list
                if r.favorite == true, !e.favorite { e.favorite = true }
                if f.kind == .backup, r.fromExam == true, !e.fromExam { e.fromExam = true }
                if r.inMyWords == true || f.kind == .list, !e.inMyWords { e.inMyWords = true }
            } else {
                w = Word(entry: DictEntry(w: r.term, ipa: r.ipa, pos: r.pos, zh: r.meanings, def: r.definition,
                                          ex: r.example, exZh: r.exampleZh, lv: r.cefr, sense: r.senseID))
                if f.kind == .backup {
                    applyProgress(r, to: w)
                    if let d = r.addedAt { w.addedAt = d }
                    w.favorite = r.favorite ?? false
                    w.inMyWords = r.inMyWords ?? true
                    w.fromExam = r.fromExam ?? false
                }
                ctx.insert(w)
                existing[r.term] = w
                added += 1
            }
        }
        if added > 0 || filled { LaunchRepair.wordsCameIn() }

        var lists: [String: WordList] = [:]
        for l in (try? ctx.fetch(FetchDescriptor<WordList>())) ?? [] { lists[l.name] = l }
        for r in f.lists {
            if WordList.builtInNames.contains(r.name) {   // the built-in list, not a folder with the same name
                for t in r.terms { if let w = existing[t] { if r.name == "喜歡" { if !w.favorite { w.favorite = true } } else if !w.inMyWords { w.inMyWords = true } } }
                continue
            }
            let l: WordList
            if let e = lists[r.name] { l = e } else {
                l = WordList(name: r.name)
                if let d = r.createdAt { l.createdAt = d }
                ctx.insert(l); lists[r.name] = l
            }
            if let at = r.folderAt, at > (l.folderAt ?? .distantPast) { l.folder = r.folder ?? ""; l.folderAt = at }
            for t in r.terms where only?.contains(t) != false {
                guard let w = existing[t], !w.lists.contains(where: { $0.persistentModelID == l.persistentModelID }) else { continue }
                w.lists.append(l)
            }
        }

        var logCount = 0
        if let logs = f.logs, !logs.isEmpty {
            let reset = source == .file ? nil : SyncRecords.progressReset
            for r in logs where !have.contains(logKey(r.term, r.date)) {
                // records from before a progress reset stay gone
                if let reset, SyncRecords.notAfter(r.date, reset) { continue }
                let log = ReviewLog(term: r.term, result: r.result, wasNew: r.wasNew)
                log.date = r.date
                ctx.insert(log); have.insert(logKey(r.term, r.date)); logCount += 1
            }
        }

        if f.kind == .backup, settings, let s = f.settings { AppSettings.shared.apply(backup: s) }
        if ctx.hasChanges { try? ctx.save() }
        if source == .records {
            SyncRecords.apply(ctx)
        } else if source == .file {
            // a file the user imported: what it brought back must survive the next sync
            if f.kind == .backup, let reset = SyncRecords.progressReset,
               (f.logs ?? []).contains(where: { SyncRecords.notAfter($0.date, reset) }) {
                SyncRecords.mark("progress", on: true)
            }
            if f.kind == .backup { for c in f.changes ?? [] where c.kind == "folder" && c.on { Folders.shared.create(c.list ?? "") } }
            SyncRecords.reconcile(ctx)
        }

        return Tally(added: added, updated: updated, logs: logCount)
    }

    private static func applyProgress(_ r: BackupFile.WordRecord, to w: Word) {
        if let v = r.srsLevel { w.srsLevel = v }
        w.dueDate = r.dueDate
        w.lastReviewed = r.lastReviewed
        if let v = r.reviewCount { w.reviewCount = v }
    }
}

// MARK: - Sync without stopping the screen

/// The cloud sync does the same as `Backup.full` and `Backup.restore`, spread out: the word store is read a few
/// milliseconds at a time, files are compared and turned into JSON off the main thread, and only what differs is written.
extension Backup {
    /// Lets the screen draw after every 5 ms of work, however slow the phone is.
    private struct Pace {
        private var began = ContinuousClock.now
        mutating func rest() async {
            guard ContinuousClock.now - began > .milliseconds(5) else { return }
            try? await Task.sleep(for: .milliseconds(4))
            began = .now
        }
    }

    /// Reads models a few at a time. By identifier, so one that is deleted meanwhile is left out instead of read.
    /// Throws when a read fails: taking that for "no words" would upload an empty backup.
    private static func read<M: PersistentModel, R>(_ sort: [SortDescriptor<M>], by size: Int, in ctx: ModelContext, pace: inout Pace,
                                                    _ page: ([PersistentIdentifier]) -> FetchDescriptor<M>, _ record: (M) -> R) async throws -> [R] {
        var all = FetchDescriptor<M>(sortBy: sort)
        all.includePendingChanges = false   // sorting them by identifier isn't supported; `settle` has saved them
        let ids = try ctx.fetchIdentifiers(all)
        var out: [R] = []
        out.reserveCapacity(ids.count)
        for i in stride(from: 0, to: ids.count, by: size) {
            var d = page(Array(ids[i..<min(i + size, ids.count)]))
            d.sortBy = sort
            out += try ctx.fetch(d).map(record)
            await pace.rest()
        }
        return out
    }

    /// Call right before `snapshot`: what it changes belongs to the snapshot.
    static func settle(_ ctx: ModelContext) throws {
        SyncRecords.reconcile(ctx)
        if ctx.hasChanges { try ctx.save() }
    }

    /// The same file as `full`.
    static func snapshot(_ ctx: ModelContext) async throws -> BackupFile {
        let removed = SyncRecords.removed, changes = SyncRecords.changes, settings = AppSettings.shared.backupValues
        var pace = Pace()
        let lists = try await read([SortDescriptor(\WordList.createdAt)], by: 1, in: ctx, pace: &pace, { ids in
            FetchDescriptor(predicate: #Predicate { ids.contains($0.persistentModelID) })
        }, { record($0) })
        let words = try await read([SortDescriptor(\Word.addedAt)], by: 40, in: ctx, pace: &pace, { ids in
            FetchDescriptor(predicate: #Predicate { ids.contains($0.persistentModelID) })
        }, { record($0, progress: true) })
        let logs = try await read([SortDescriptor(\ReviewLog.date)], by: 150, in: ctx, pace: &pace, { ids in
            FetchDescriptor(predicate: #Predicate { ids.contains($0.persistentModelID) })
        }, { record($0) })
        return file(words: words, lists: lists, logs: logs, settings: settings, removed: removed, changes: changes)
    }

    /// Merges the cloud backup: what was deleted somewhere else is deleted here too. `check` throws when the merge
    /// must stop (signed out).
    static func merge(_ remote: BackupFile, into ctx: ModelContext, settings: Bool, check: () throws -> Void) async throws -> String {
        try settle(ctx)
        let local = try await snapshot(ctx)
        let news = await Task.detached(priority: .userInitiated) { remote.news(for: local) }.value
        try check()
        var n = Tally()
        for (i, part) in news.parts(words: 200, logs: 400, about: local).enumerated() {
            if i > 0 { try? await Task.sleep(for: .milliseconds(8)) }
            try check()
            let t = try take(part.file, into: ctx, settings: settings && part.records, only: nil, as: part.records ? .records : .plain)
            n.added += t.added; n.updated += t.updated; n.logs += t.logs
        }
        return n.text
    }
}

nonisolated extension BackupFile {
    /// What of this backup would change the phone `local` was read from. It may keep too much, never too little:
    /// `Backup.take` looks at the phone again.
    func news(for local: BackupFile) -> BackupFile {
        var out = self
        // a deleted word can be taken away here and brought back by its newer record, so those are always looked at
        let removedTerms = Set(((removed ?? []) + (local.removed ?? [])).map(\.term))
        let mine = Dictionary(local.words.map { ($0.term, $0) }, uniquingKeysWith: { a, _ in a })
        out.words = words.filter { r in
            guard !removedTerms.contains(r.term), let e = mine[r.term] else { return true }
            return (e.meanings.isEmpty && !r.meanings.isEmpty) || (e.pos.isEmpty && !r.pos.isEmpty)
                || (e.definition.isEmpty && !r.definition.isEmpty) || (e.ipa.isEmpty && !r.ipa.isEmpty)
                || (e.example.isEmpty && !(r.example.isEmpty && r.exampleZh == e.exampleZh))
                || (r.lastReviewed ?? .distantPast) > (e.lastReviewed ?? .distantPast)
                || (r.favorite == true && e.favorite != true) || (r.fromExam == true && e.fromExam != true)
                || (r.inMyWords == true && e.inMyWords != true)
        }
        let known = Set(words.map(\.term)).union(mine.keys)
        // two lists with the same name: only what both have counts as being there
        var have: [String: Set<String>] = [:], filed: [String: Date] = [:]
        for l in local.lists {
            have[l.name] = have[l.name].map { $0.intersection(l.terms) } ?? Set(l.terms)
            filed[l.name] = min(filed[l.name] ?? .distantFuture, l.folderAt ?? .distantPast)
        }
        out.lists = lists.compactMap { r in
            var l = r
            if r.name == "喜歡" {
                l.terms = r.terms.filter { removedTerms.contains($0) || (mine[$0]?.favorite != true && known.contains($0)) }
                return l.terms.isEmpty ? nil : l
            }
            if r.name == "我的單字" {
                l.terms = r.terms.filter { removedTerms.contains($0) || (mine[$0]?.inMyWords != true && known.contains($0)) }
                return l.terms.isEmpty ? nil : l
            }
            guard let there = have[r.name] else { return r }
            l.terms = r.terms.filter { removedTerms.contains($0) || (!there.contains($0) && known.contains($0)) }
            return l.terms.isEmpty && (r.folderAt ?? .distantPast) <= (filed[r.name] ?? .distantPast) ? nil : l
        }
        if let logs {
            let key = { (l: LogRecord) in "\(l.term)|\(Int(l.date.timeIntervalSince1970))" }
            let seen = Set((local.logs ?? []).map(key))
            out.logs = logs.filter { !seen.contains(key($0)) }
        }
        return out
    }

    /// Cut into files that are quick to take in one by one. What a deletion is about stays in one piece with the
    /// records and the lists: taking those apart brought deleted lists back. Review records come last, when a reset
    /// of all progress is known.
    func parts(words size: Int, logs logSize: Int, about local: BackupFile) -> [(file: BackupFile, records: Bool)] {
        let touched = Set(((removed ?? []) + (local.removed ?? [])).map(\.term)
            + ((changes ?? []) + (local.changes ?? [])).compactMap(\.term))
        let easy = words.filter { !touched.contains($0.term) }
        var bare = self
        bare.words = []; bare.lists = []; bare.logs = nil; bare.removed = nil; bare.changes = nil
        var out: [(file: BackupFile, records: Bool)] = []
        for i in stride(from: 0, to: easy.count, by: size) {
            var p = bare; p.words = Array(easy[i..<min(i + size, easy.count)]); out.append((p, false))
        }
        var main = self
        main.words = words.filter { touched.contains($0.term) }; main.logs = nil
        out.append((main, true))
        let logs = logs ?? []
        for i in stride(from: 0, to: logs.count, by: logSize) {
            var p = bare; p.logs = Array(logs[i..<min(i + logSize, logs.count)]); out.append((p, false))
        }
        return out
    }
}

// MARK: - Settings in backups

extension AppSettings {
    var backupValues: [String: BackupFile.SettingValue] {
        ["level": .string(level), "levelYear": .int(levelYear), "dailyGoal": .int(dailyGoal), "reminderOn": .bool(reminderOn),
         "reminderMinutes": .int(reminderMinutes), "appearance": .int(appearance), "fontStyle": .int(fontStyle),
         "fontStyleOrder": .int(FontOrder.version),
         "themeID": .string(themeID), "muted": .bool(muted), "showTranslation": .bool(showTranslation),
         "haptics": .bool(haptics), "speechRate": .double(speechRate), "listShowMeaning": .bool(listShowMeaning),
         "detailAutoSpeak": .bool(detailAutoSpeak), "exploreShowIPA": .bool(exploreShowIPA),
         "aiTranslate": .bool(aiTranslate), "apiBaseURL": .string(apiBaseURL), "apiModel": .string(apiModel),
         "examOn": .bool(examOn), "examName": .string(examName), "examDate": .double(examDate.timeIntervalSince1970),
         "examTop": .int(examTop), "levelTested": .bool(levelTested), "language": .string(language),
         "exploreTipsDone": .bool(exploreTipsDone), "studyRulesSeen": .bool(studyRulesSeen),
         "practiceLimit": .int(UserDefaults.standard.object(forKey: "practiceLimit") as? Int ?? 20)]
    }

    func apply(backup s: [String: BackupFile.SettingValue]) {
        if let v = s["level"]?.string { level = v }
        if let v = s["levelYear"]?.int, v > 0 { levelYear = v }
        if let v = s["dailyGoal"]?.int { dailyGoal = v }
        if let v = s["examOn"]?.bool { examOn = v }
        if let v = s["examName"]?.string { examName = v }
        if let v = s["examDate"]?.double, v > 0 { examDate = Date(timeIntervalSince1970: v) }
        if let v = s["examTop"]?.int { examTop = v }
        if let v = s["reminderMinutes"]?.int { reminderMinutes = v }
        if let v = s["reminderOn"]?.bool { reminderOn = v }
        if let v = s["appearance"]?.int { appearance = v }
        // a backup (or cloud copy) without the marker was written before the 字體 order changed: convert its index
        if let v = s["fontStyle"]?.int { fontStyle = s["fontStyleOrder"]?.int == FontOrder.version ? v : FontOrder.fromOld(v) }
        if let v = s["themeID"]?.string { themeID = v }
        if let v = s["muted"]?.bool { muted = v }
        if let v = s["showTranslation"]?.bool { showTranslation = v }
        if let v = s["haptics"]?.bool { haptics = v }
        if let v = s["speechRate"]?.double { speechRate = v }
        if let v = s["listShowMeaning"]?.bool { listShowMeaning = v }
        if let v = s["detailAutoSpeak"]?.bool { detailAutoSpeak = v }
        if let v = s["exploreShowIPA"]?.bool { exploreShowIPA = v }
        if let v = s["aiTranslate"]?.bool { aiTranslate = v }
        if let v = s["apiBaseURL"]?.string { apiBaseURL = v }
        if let v = s["apiModel"]?.string { apiModel = v }
        // a test done on any phone counts; a backup from before the test never undoes it here
        if s["levelTested"]?.bool == true { levelTested = true }
        if let v = s["language"]?.string { language = v }
        if s["exploreTipsDone"]?.bool == true { exploreTipsDone = true }
        if s["studyRulesSeen"]?.bool == true { studyRulesSeen = true }
        if let v = s["practiceLimit"]?.int { UserDefaults.standard.set(v, forKey: "practiceLimit") }
    }

    /// After signing out: every setting the account carries goes back to a new install's (onboarding stays done).
    func resetAccount() {
        // the same values as the defaults registered in AppSettings.init
        language = "zh-Hant"; level = "3"; levelYear = 0; levelTested = false; levelRetest = false
        dailyGoal = 10; reminderMinutes = 20 * 60
        appearance = 0; fontStyle = 0; themeID = "phoenix"; muted = false
        showTranslation = true; haptics = true; speechRate = 0.45
        exploreTipsDone = false; studyRulesSeen = false; listShowMeaning = true
        detailAutoSpeak = false; exploreShowIPA = true; aiTranslate = true; aiFirst = ""
        apiBaseURL = ""; apiModel = ""
        examOn = false; examName = "學測"; examDate = ExamPlan.defaultDate(); examTop = 6
        for k in ["practiceLimit", "practiceManual", "practiceListening", "practiceTypes"] { UserDefaults.standard.removeObject(forKey: k) }
    }
}

/// What was deleted or taken off a list and when, kept on this device and carried in backups (`removed`, `changes`),
/// so a sync does the same on the other devices instead of bringing it back.
@MainActor
enum SyncRecords {
    /// tests use their own
    static var defaults = UserDefaults.standard
    /// deleted words: term → when
    private static let removedKey = "quota.removed"
    /// "kind\nlist\nterm" → when, negative when it was taken away and positive when it was put back
    private static let changesKey = "sync.changes"
    private static let ownerKey = "sync.owner"

    /// Backups keep whole seconds, so records and comparisons do too.
    private static func seconds(_ d: Date) -> Double { d.timeIntervalSince1970.rounded(.down) }
    static func notAfter(_ a: Date, _ b: Date) -> Bool { seconds(a) <= seconds(b) }

    private static func table(_ key: String) -> [String: Double] { (defaults.dictionary(forKey: key) as? [String: Double]) ?? [:] }
    private static func key(_ kind: String, _ term: String, _ list: String) -> String { "\(kind)\n\(list)\n\(term)" }

    static var removed: [String: Date] { table(removedKey).mapValues { Date(timeIntervalSince1970: $0) } }

    static var changes: [BackupFile.ChangeRecord] {
        table(changesKey).compactMap { k, v in
            let p = k.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            guard p.count == 3 else { return nil }
            return .init(kind: p[0], term: p[2].isEmpty ? nil : p[2], list: p[1].isEmpty ? nil : p[1],
                         on: v > 0, at: Date(timeIntervalSince1970: abs(v)))
        }.sorted { $0.at < $1.at }
    }

    /// When all progress was last reset, if that still stands.
    static var progressReset: Date? {
        table(changesKey)[key("progress", "", "")].flatMap { $0 < 0 ? Date(timeIntervalSince1970: -$0) : nil }
    }

    /// Call before deleting the words. A record is never older than what it deletes, even with a slow clock.
    static func deleted(_ words: [Word]) {
        guard !words.isEmpty else { return }
        var d = table(removedKey)
        for w in words { d[w.term] = max(seconds(ServerClock.now()), seconds(w.addedAt)) }
        defaults.set(d, forKey: removedKey)
    }

    /// A change made on this device; `after` is when the word or list it is about was created.
    static func mark(_ kind: String, on: Bool, term: String = "", list: String = "", after: Date? = nil) {
        var d = table(changesKey)
        let k = key(kind, term, list)
        var at = max(seconds(ServerClock.now()), after.map(seconds) ?? 0)
        // newer than the record it replaces, so two changes within a second keep their order
        if let had = d[k] { at = max(at, abs(had) + 1) }
        d[k] = on ? at : -at
        defaults.set(d, forKey: changesKey)
    }

    /// Takes in another backup's records; the newer one wins, and within a second putting back wins.
    static func merge(_ f: BackupFile) {
        if let records = f.removed, !records.isEmpty {
            var d = table(removedKey)
            for r in records { d[r.term] = max(d[r.term] ?? 0, seconds(r.at)) }
            defaults.set(d, forKey: removedKey)
        }
        if let records = f.changes, !records.isEmpty {
            var d = table(changesKey)
            for c in records {
                let k = key(c.kind, c.term ?? "", c.list ?? ""), at = seconds(c.at)
                if let had = d[k], !(at > abs(had) || (at == abs(had) && c.on)) { continue }
                d[k] = c.on ? at : -at
            }
            defaults.set(d, forKey: changesKey)
            Folders.shared.reload()
        }
    }

    /// Anything recorded as gone that is on this device anyway was put back since: this device wins.
    static func reconcile(_ ctx: ModelContext) {
        let gone = removed, changed = changes.filter { !$0.on }
        guard !gone.isEmpty || !changed.isEmpty else { return }
        let words = (try? Backup.saved(Array(gone.keys) + changed.compactMap(\.term), in: ctx)) ?? [:]
        let lists = (try? ctx.fetch(FetchDescriptor<WordList>())) ?? []
        for (t, at) in gone { if let w = words[t], notAfter(w.addedAt, at) { w.addedAt = at.addingTimeInterval(1) } }
        for c in changed {
            let w = c.term.flatMap { words[$0] }
            let back = switch c.kind {
            case "fav": w?.favorite == true
            case "my": w?.inMyWords == true
            case "in": w?.lists.contains { $0.name == c.list } == true
            case "list": lists.contains { $0.name == c.list }
            default: false
            }
            if back { mark(c.kind, on: true, term: c.term ?? "", list: c.list ?? "") }
        }
        if ctx.hasChanges { try? ctx.save() }
    }

    /// Takes away what the records say was taken away. Words and lists created after a record are left alone.
    /// (Deleted words are handled by `Backup.restore`.)
    static func apply(_ ctx: ModelContext) {
        let changed = changes.filter { !$0.on }
        guard !changed.isEmpty else { return }
        let words = (try? Backup.saved(changed.compactMap(\.term), in: ctx)) ?? [:]
        var lists = (try? ctx.fetch(FetchDescriptor<WordList>())) ?? []
        for c in changed {
            switch c.kind {
            case "list":
                for l in lists where l.name == c.list && notAfter(l.createdAt, c.at) {
                    for w in l.words { w.lists.removeAll { $0.persistentModelID == l.persistentModelID } }
                    ctx.delete(l)
                }
                lists.removeAll { $0.name == c.list && notAfter($0.createdAt, c.at) }
            case "progress":
                let after = Date(timeIntervalSince1970: seconds(c.at) + 1)
                for log in (try? ctx.fetch(FetchDescriptor<ReviewLog>(predicate: #Predicate { $0.date < after }))) ?? [] { ctx.delete(log) }
                if let r = MistakeAnalyzer.shared.report, notAfter(r.date, c.at) { MistakeAnalyzer.shared.clear() }
                let old = #Predicate<Word> { w in if let d = w.lastReviewed { d < after } else { false } }
                for w in (try? ctx.fetch(FetchDescriptor<Word>(predicate: old))) ?? [] { w.resetProgress() }
            default:
                guard let w = c.term.flatMap({ words[$0] }), notAfter(w.addedAt, c.at) else { continue }
                if c.kind == "fav", w.favorite { w.favorite = false }
                if c.kind == "my", w.inMyWords { w.inMyWords = false }
                if c.kind == "in", w.lists.contains(where: { $0.name == c.list }) { w.lists.removeAll { $0.name == c.list } }
            }
        }
        if ctx.hasChanges { try? ctx.save() }
    }

    /// Call on sign-in. Records of another account (or made before ever signing in) are dropped;
    /// true when they belonged to another account.
    @discardableResult
    static func attach(_ owner: String) -> Bool {
        let old = defaults.string(forKey: ownerKey)
        guard old != owner else { return false }
        clear()
        defaults.set(owner, forKey: ownerKey)
        return old != nil
    }

    /// After a successful sync: the records belong to this account.
    static func claim(_ owner: String) { defaults.set(owner, forKey: ownerKey) }

    static func clear() {
        for k in [removedKey, changesKey, ownerKey] { defaults.removeObject(forKey: k) }
        Folders.shared.reload()
    }
}

// MARK: - UI helpers

/// Shows the system share sheet (AirDrop, LINE, 儲存到「檔案」…) for a file, on top of whatever is on screen —
/// presenting it from UIKit avoids clashing with SwiftUI sheets, file importers and dialogs on the same view.
@MainActor
func presentShareSheet(_ url: URL) {
    guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive })
            ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
          var top = scene.keyWindow?.rootViewController else { return }
    while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
    let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
    vc.popoverPresentationController?.sourceView = top.view
    vc.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
    top.present(vc, animated: true)
}

extension View {
    /// Asks before merging a picked JuanGo file into this device, then reports what happened.
    func backupImport(_ file: Binding<BackupFile?>, ctx: ModelContext, done: @escaping (String) -> Void) -> some View {
        modifier(BackupImportConfirm(file: file, ctx: ctx, done: done))
    }
}

private struct BackupImportConfirm: ViewModifier {
    @Binding var file: BackupFile?
    let ctx: ModelContext
    let done: (String) -> Void

    /// For a shared list that doesn't all fit under the free word limit, the terms that do; nil when it all fits.
    private func fitting(_ f: BackupFile) -> Set<String>? {
        guard f.kind == .list else { return nil }
        let entries = f.words.map { DictEntry(w: $0.term, ipa: "", pos: "", zh: [], def: "", ex: "", exZh: "", lv: $0.cefr) }
        let ok = WordQuota.admitted(entries, in: ctx)
        return ok.count < entries.count ? Set(ok.map(\.w)) : nil
    }

    func body(content: Content) -> some View {
        content.appAlert(file?.title ?? "", isPresented: Binding(get: { file != nil }, set: { if !$0 { file = nil } }),
                                   presenting: file) { f in
            let fits = fitting(f)
            Button(f.kind == .backup ? "合併還原" : fits.map { "加入前 \($0.count) 個" } ?? "加入清單") {
                if let fits, fits.isEmpty { QuotaGate.shared.stopped() } else { done(Backup.restore(f, into: ctx, only: fits)) }
                file = nil
            }
            Button("取消", role: .cancel) { file = nil }
        } message: { f in
            if f.kind == .backup {
                Text("\(f.summary)。將與此裝置上的資料合併，不會刪除任何資料；相同單字保留最近一次複習的進度，設定將改用備份內容。")
            } else if let fits = fitting(f) {
                Text("\(f.summary)。僅能加入前 \(fits.count) 個，\(WordQuota.fullMessage)。")
            } else {
                Text("\(f.summary)。將加入「我的單字」與同名清單，您原有的進度不受影響。")
            }
        }
    }
}

#if DEBUG
extension Backup {
    /// `SIMCTL_CHILD_JUANGO_BACKUP_SELFTEST=1`: round-trips a backup and a shared list through files,
    /// using in-memory stores only (the app's own data is not touched), prints the result and exits.
    static func selfTest() {
        func store() -> ModelContext {
            let c = try! ModelContainer(for: Word.self, WordList.self, ReviewLog.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
            return ModelContext(c)
        }
        let a = store()
        let entries = Array(Dictionary_.all.prefix(5))
        for e in entries { Library.add(e, in: a) }
        let words = try! a.fetch(FetchDescriptor<Word>(sortBy: [SortDescriptor(\.term)]))
        words[0].srsLevel = 3; words[0].reviewCount = 7; words[0].lastReviewed = .now; words[0].favorite = true
        let l = WordList(name: "測試/清單"); a.insert(l); l.file(inFolder: "測試夾"); words[1].lists.append(l); words[2].lists.append(l)
        a.insert(ReviewLog(term: words[0].term, result: 2, wasNew: true))
        try! a.save()

        let url = try! write(full(a))
        let f = try! read(url)
        let b = store()
        let r1 = restore(f, into: b)
        let r2 = restore(f, into: b)   // second time: nothing new
        let bw = try! b.fetch(FetchDescriptor<Word>(sortBy: [SortDescriptor(\.term)]))
        let bl = try! b.fetch(FetchDescriptor<WordList>())
        let logs = try! b.fetchCount(FetchDescriptor<ReviewLog>())
        let w0 = bw.first { $0.term == words[0].term }!
        print("SELFTEST file:", url.lastPathComponent)
        print("SELFTEST restore1:", r1, "| restore2:", r2)
        print("SELFTEST words", bw.count, "lists", bl.map { "\($0.folder)/\($0.name)=\($0.words.count)" }, "logs", logs,
              "w0 level", w0.srsLevel, "reviews", w0.reviewCount, "fav", w0.favorite)

        let lu = try! write(list(name: l.name, words: l.words))
        let lf = try! read(lu)
        let c = store()
        print("SELFTEST list file:", lu.lastPathComponent, "|", restore(lf, into: c),
              "| progress kept out:", (try! c.fetch(FetchDescriptor<Word>())).allSatisfy { $0.srsLevel == 0 })
        exit(0)
    }
}
#endif
