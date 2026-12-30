// 課本單字：學生投稿自己課本的單字，審核通過後大家都能搜尋和加入（supabase/49_課本投稿.sql）。
// 只送出單字、詞性、中文，不含課文和照片。和 Android 版 android/lib/book_words.dart 相同。

import SwiftData
import SwiftUI

/// 投稿時可以選的課本，伺服器上可以隨時增加（juango_book_catalog）
struct BookCatalog: Decodable, Identifiable, Hashable {
    var id: Int
    var publisher: String, book: String
    var lessons = 9
}

struct BookSubmission: Decodable, Identifiable, Hashable {
    var id: Int
    var publisher = "", book: String, lesson: String
    var word_count = 0
    var status: String? = nil
    var note: String? = nil
    var catalog_id: Int? = nil
    /// 這份是哪一課的修訂：通過後取代那一課
    var replaces: Int? = nil
    /// 加入字庫時的清單名稱
    var listName: String { "\(book) \(lesson)" }
    var statusText: String {
        switch status {
        case "pending": replaces == nil ? "審核中" : "修訂審核中"
        case "rejected": replaces == nil ? "未通過" : "修訂未通過"
        default: "已公開"
        }
    }
}

/// 同一本課本已公開的課次，順序照伺服器給的（出版社、書名、第幾課）
struct BookGroup: Identifiable, Hashable {
    var publisher: String, book: String
    var lessons: [BookSubmission] = []
    var id: String { "\(publisher)\n\(book)" }

    static func of(_ all: [BookSubmission]) -> [BookGroup] {
        var groups: [BookGroup] = []
        for b in all {
            let i = groups.firstIndex { $0.publisher == b.publisher && $0.book == b.book } ?? { groups.append(BookGroup(publisher: b.publisher, book: b.book)); return groups.count - 1 }()
            groups[i].lessons.append(b)
        }
        return groups
    }
}

/// 沒有 Pro 時，列上的小鎖頭
struct ProLock: View {
    var body: some View {
        Label("Pro", pulso: "lock.fill").labelStyle(.titleAndIcon).font(.app(.caption, .semibold)).foregroundStyle(.textSecondary)
    }
}

enum BookWords {
    static let minWords = 5, maxWords = 300

    /// 免費版能存幾課（和課文書架一樣試用 1 課）。搜尋、瀏覽、投稿不限；自己投稿的不計算
    static let freeLessons = 1
    private static var saved: [Int] {
        get { UserDefaults.standard.array(forKey: "bookWordsSaved") as? [Int] ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "bookWordsSaved") }
    }
    /// 投稿時當場加入的單字放在這個清單，例如「課本單字 12-22」
    static var quickList: String {
        let d = Calendar(identifier: .gregorian).dateComponents([.month, .day], from: .now)
        return "課本單字 \(d.month!)-\(d.day!)"
    }
    @MainActor static func canSave(_ id: Int) -> Bool { ProStore.shared.has(.bookWords) || saved.contains(id) || saved.count < freeLessons }
    static func markSaved(_ id: Int) { if !saved.contains(id) { saved.append(id) } }

    @MainActor private static func rpc(_ name: String, _ args: [String: Any] = [:], auth: Bool = true) async throws -> Data {
        try await Cloud.shared.rpc(name, args, auth: auth, timeout: 15)
    }
    private static let demo = [BookSubmission(id: 1, publisher: "龍騰文化", book: "高中英文 3", lesson: "L2", word_count: 24, catalog_id: 3)]
    private static let demoMine = [BookSubmission(id: 2, publisher: "龍騰文化", book: "高中英文 3", lesson: "L4", word_count: 18, status: "rejected", note: "第 3 個字的中文有誤", catalog_id: 3)]

    @MainActor static func search(_ q: String) async throws -> [BookSubmission] {
        if Social.demo(.bookWords) { return demo.filter { q.isEmpty || $0.listName.contains(q) } }
        return try JSONDecoder().decode([BookSubmission].self, from: await rpc("book_search", ["p_query": q], auth: Cloud.shared.signedIn))
    }
    @MainActor static func mine() async throws -> [BookSubmission] {
        if Social.demo(.mySubmissions) { return demoMine }
        return try JSONDecoder().decode([BookSubmission].self, from: await rpc("book_submissions_mine"))
    }
    @MainActor static func words(_ id: Int) async throws -> [SharedWord] {
        if Social.demo(.bookWords) || Social.demo(.mySubmissions) { return [SharedWord(w: "harbor", pos: "n.", zh: ["港口"]), SharedWord(w: "fragrance", pos: "n.", zh: ["香氣"])] }
        return try JSONDecoder().decode([SharedWord].self, from: await rpc("book_words", ["p_id": id], auth: Cloud.shared.signedIn))
    }
    @MainActor static func remove(_ id: Int) async throws { _ = try await rpc("book_submission_remove", ["p_id": id]) }
    @MainActor static func catalog() async throws -> [BookCatalog] {
        if Social.demo(.bookWords) || Social.demo(.mySubmissions) { return (1...5).map { BookCatalog(id: $0, publisher: "龍騰文化", book: "高中英文 \($0)") } }
        return try JSONDecoder().decode([BookCatalog].self, from: await rpc("book_catalog", auth: Cloud.shared.signedIn))
    }
    /// 新的投稿，或改了再送（draft.editing）。沒從列表選課本時用打的書名
    @MainActor static func save(_ d: BookDraft) async throws {
        let c = d.manual ? nil : d.chosen
        _ = try await rpc("book_save", [
            "p_id": d.editing?.id as Any? ?? NSNull(), "p_catalog": c?.id as Any? ?? NSNull(),
            "p_publisher": c?.publisher ?? d.publisher.trimmed, "p_book": c?.book ?? d.book.trimmed, "p_lesson": d.lessonText,
            "p_words": d.words.filter { d.picked.contains($0.w) }.map(\.json),
        ])
        if let c { lastCatalog = c.id }
    }
    /// 上次投稿選的課本，下次先帶
    static var lastCatalog: Int? {
        get { UserDefaults.standard.object(forKey: "bookWordsCatalog") as? Int }
        set { UserDefaults.standard.set(newValue, forKey: "bookWordsCatalog") }
    }

    static let wordKinds: [WordReport.Kind] = [
        .init(id: "spelling", label: "拼字錯誤"), .init(id: "pos", label: "詞性錯誤"), .init(id: "meaning", label: "中文意思錯誤"), .init(id: "other", label: "其他"),
    ]
    static let lessonKinds: [WordReport.Kind] = [
        .init(id: "book", label: "書名或課次錯誤"), .init(id: "missing", label: "缺少單字"), .init(id: "other", label: "其他"),
    ]
    /// 回報已公開的一課；word 沒有就是整課
    @MainActor static func report(_ id: Int, word: String?, kind: String, note: String) async throws {
        _ = try await rpc("book_report", [
            "p_client_id": UUID().uuidString, "p_id": id, "p_word": word as Any? ?? NSNull(), "p_kind": kind, "p_note": note.trimmed,
            "p_app_version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "", "p_platform": "ios", "p_device": WordReport.device,
        ], auth: Cloud.shared.signedIn)
    }

    /// 投稿可以選的詞性
    static let posOptions = ["", "n.", "v.", "n./v.", "adj.", "adv.", "prep.", "conj.", "pron.", "phr."]
    static func validTerm(_ w: String) -> Bool { w.count <= 60 && w.wholeMatch(of: /[a-z][a-z .'\/()\-]*/) != nil }

    /// 「L9」「Lesson 9」「第 9 課」是第幾課；有標題或看不出來就沒有
    static func lessonNo(_ s: String) -> Int? {
        s.lowercased().wholeMatch(of: /\s*(?:lesson|unit|l|u|第)?\s*\.?\s*([0-9]{1,2})\s*課?\s*/).flatMap { Int($0.1) }
    }
}

private extension String { var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) } }

/// 要投稿的一課
struct BookDraft: Identifiable {
    let id = UUID()
    var publisher = "", book = "", lesson = ""
    var words: [SharedWord]
    var picked: Set<String>
    /// 可疑的字（ScanCheck），等使用者確認；確認過就拿掉
    private(set) var issues: [String: ScanIssue] = [:]
    var unconfirmed: [SharedWord] { words.filter { issues[$0.w] != nil } }
    /// 改了再送的那一份；新的投稿沒有
    var editing: BookSubmission?
    /// 從列表選的課本；列表上沒有就自己填（manual）
    var chosen: BookCatalog?
    var manual = false
    /// 選了第幾課；otherLesson 是不照課次編號的（例如複習單元）
    var number: Int?
    var otherLesson = false
    var lessonText: String { manual || otherLesson ? lesson.trimmed : number.map { "L\($0)" } ?? "" }

    /// 列表載入後帶入課本和課次
    mutating func fill(from list: [BookCatalog]) {
        // 新的投稿先帶上次選的課本；從課文書架來的書名不一定是同一本，讓使用者自己選
        let id = editing.map(\.catalog_id) ?? (book.isEmpty ? BookWords.lastCatalog : nil)
        chosen = list.first { $0.id == id }
        manual = list.isEmpty || (editing != nil && chosen == nil)
        if let n = BookWords.lessonNo(lesson), (1...(chosen?.lessons ?? 99)).contains(n) { number = n } else { otherLesson = !lesson.trimmed.isEmpty }
    }

    /// 「•••」改回「…」，再找出可疑的字
    @MainActor private mutating func check() {
        for i in words.indices { words[i].zh = words[i].zh.map(GlossaryParser.ellipsis) }
        for w in words { issues[w.w] = Self.issue(w) }
    }
    @MainActor private static func issue(_ w: SharedWord) -> ScanIssue? {
        ScanCheck.issue(GlossaryEntry(term: w.w, pos: w.pos, meanings: w.zh), isWord: { OCRFixer.spelledRight($0) })
    }
    /// 照建議改。只改這次投稿，不動使用者自己的單字
    @MainActor mutating func accept(_ w: SharedWord) {
        guard let issue = issues.removeValue(forKey: w.w), let i = words.firstIndex(where: { $0.w == w.w }) else { return }
        guard issue.kind == .spelling else { words[i].pos = issue.suggestion; return }
        let on = picked.remove(w.w) != nil
        if on { picked.insert(issue.suggestion) }
        // 投稿裡本來就有這個字：留原本那筆
        guard !words.contains(where: { $0.w == issue.suggestion }) else { words.remove(at: i); return }
        words[i].w = issue.suggestion
        issues[issue.suggestion] = Self.issue(words[i])
    }
    mutating func keep(_ w: SharedWord) { issues[w.w] = nil }
    /// 用鉛筆改一個字，或新增一個（old 是 nil）。只改這次投稿，不動自己字庫裡的
    @MainActor mutating func change(_ old: SharedWord?, to new: SharedWord) {
        if let old, let i = words.firstIndex(where: { $0.w == old.w }) {
            words[i] = new
            if picked.remove(old.w) != nil { picked.insert(new.w) }
            // 只改中文：確認過的不再問一次
            if (old.w, old.pos) == (new.w, new.pos) { return }
            issues[old.w] = nil
        } else {
            words.insert(new, at: 0)
            picked.insert(new.w)
        }
        issues[new.w] = Self.issue(new)
    }

    /// 改了再送
    @MainActor init(editing b: BookSubmission, words: [SharedWord]) {
        self.init(words: words)
        editing = b
        (publisher, book, lesson) = (b.publisher, b.book, b.lesson)
    }

    /// 自己的清單：附中文的字都先選起來
    @MainActor init(words: [SharedWord]) {
        self.words = words.filter { !$0.zh.isEmpty }
        picked = Set(self.words.prefix(BookWords.maxWords).map(\.w))
        check()
    }

    /// 課文書架的一課：課本單字表列的先勾選，字典配的由使用者自己勾
    @MainActor init(lesson id: UUID) {
        let shelf = Shelf.shared, l = shelf.lesson(id)
        let all = shelf.lessonWords(id).filter { !($0.meanings ?? $0.entry.zh).isEmpty }
        words = all.map { SharedWord(w: $0.entry.w, pos: $0.entry.pos, zh: $0.meanings ?? $0.entry.zh) }
        picked = Set(all.filter { $0.meanings != nil }.map(\.entry.w))
        lesson = l?.title ?? ""
        book = l.flatMap { shelf.book($0.bookID) }?.title ?? ""
        check()
    }
}

// MARK: 搜尋和我的投稿

struct BookWordsView: View {
    @Environment(\.modelContext) private var ctx
    @State private var query = ""
    @State private var found: [BookSubmission]?
    @State private var mine: [BookSubmission] = []
    @State private var failed: String?
    @State private var notice: String?
    @State private var picking = false
    @State private var draft: BookDraft?
    @State private var opened: BookSubmission?
    @State private var removing: BookSubmission?
    @State private var group: BookGroup?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SearchRow(text: $query, prompt: "搜尋書名、出版社或課次", inList: false)
                SectionBox(footer: "只會送出單字、詞性和中文意思，不含課文與照片。審核通過後公開給所有使用者。") {
                    ActionRow(title: "投稿課本單字", icon: "plus.circle.fill") {
                        if Cloud.shared.signedIn { picking = true } else { notice = "投稿前請先至「設定 › 帳號」登入。" }
                    }
                    .font(.app(.headline))
                }
                if !mine.isEmpty {
                    SectionBox(header: "我的投稿", footer: mine.contains { $0.status != "approved" } ? "向左滑可收回尚未公開的投稿。" : nil, horizontalPadding: 0) {
                        VStack(spacing: 0) {
                            ForEach(Array(mine.enumerated()), id: \.element.id) { i, b in
                                if i > 0 { Divider().padding(.horizontal, 16) }
                                SwipeToDeleteRow(enabled: b.status != "approved", edgeInset: 16, onTap: { opened = b }, onDelete: { removing = b }) { row(b, mine: true) }
                            }
                        }
                    }
                }
                // 沒有搜尋時照出版社、書名分組；搜尋時直接列出符合的課次
                if failed == nil, query.trimmed.isEmpty, let found, !found.isEmpty {
                    let groups = BookGroup.of(found)
                    let names = groups.map(\.publisher).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
                    ForEach(Array(names.enumerated()), id: \.element) { i, name in
                        let title = name.isEmpty ? "其他" : name
                        SectionBox(header: i == 0 ? "已公開的課本・\(title)" : title) {
                            VStack(spacing: 0) {
                                let books = groups.filter { $0.publisher == name }
                                ForEach(books) { g in
                                    if g != books.first { Divider() }
                                    Button { group = g } label: { bookRow(g.book, "\(g.lessons.count) 課") }.buttonStyle(.press)
                                }
                            }
                        }
                    }
                } else {
                    SectionBox(header: "已公開的課本") {
                        VStack(spacing: 0) {
                            if let found, !found.isEmpty {
                                ForEach(Array(found.enumerated()), id: \.element.id) { i, b in
                                    if i > 0 { Divider() }
                                    Button { opened = b } label: { row(b) }.buttonStyle(.press)
                                }
                            } else if found != nil || failed != nil {
                                Text(failed ?? (query.isEmpty ? "目前沒有公開的課本單字。" : "找不到符合的課本單字。"))
                                    .foregroundStyle(.textSecondary).sectionRow().frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 16)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .systemSwipeContainer()
        .font(.app(.body))
        .scrollDismissesKeyboard(.immediately)
        .themedBackground(title: "課本單字 (Beta)")
        .navigationTitle("課本單字 (Beta)")
        .task(id: query) {
            if found != nil { try? await Task.sleep(for: .milliseconds(350)) }
            if !Task.isCancelled { await search() }
        }
        .task { await loadMine() }
        .navigationDestination(item: $opened) { page($0) }
        .navigationDestination(item: $group) { g in BookLessonsView(group: g) { page($0) } }
        .sheet(isPresented: $picking, onDismiss: { OwnWordsSheet.dropEmpty(BookWords.quickList, in: ctx) }) {
            OwnWordsSheet(title: "選擇要投稿的單字", quickList: BookWords.quickList) { _, w in
                let d = BookDraft(words: w)
                if d.words.count < BookWords.minWords { notice = "至少需要 \(BookWords.minWords) 個附中文意思的單字。" } else { draft = d }
            }
        }
        .fullScreenCover(item: $draft, onDismiss: { Task { await loadMine() } }) { BookSubmitView(draft: $0) }
        .appAlert("收回「\(removing?.book ?? "")・\(removing?.lesson ?? "")」？", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { b in
            Button("收回", role: .destructive) {
                Task { do { try await BookWords.remove(b.id) } catch { notice = BattleModel.clean(error) }; await loadMine() }
            }
            Button("取消", role: .cancel) {}
        } message: { b in Text(b.replaces == nil ? "收回後可以重新投稿。" : "已公開的內容不受影響。") }
        .appAlert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) { Button("好") {} }
    }

    private func search() async {
        do { let r = try await BookWords.search(query.trimmed); if !Task.isCancelled { found = r; failed = nil } }
        catch { if !Task.isCancelled { failed = BattleModel.clean(error) } }
    }

    /// 改了再送之後兩份清單都重新載入
    private func page(_ b: BookSubmission) -> some View {
        BookSubmissionView(book: b, mine: mine.contains { $0.id == b.id }, revision: mine.first { $0.replaces == b.id }) {
            Task { await loadMine(); await search() }
        }
    }

    private func loadMine() async {
        guard Cloud.shared.signedIn || Social.demo(.mySubmissions) else { return }
        if let m = try? await BookWords.mine() { mine = m }
    }

    private func row(_ b: BookSubmission, mine: Bool = false) -> some View {
        bookRow("\(b.book)・\(b.lesson)", ([b.publisher, "\(b.word_count) 個字"] + (mine ? [b.statusText, b.note ?? ""] : [])).filter { !$0.isEmpty }.joined(separator: "・"))
    }

    private func bookRow(_ title: String, _ sub: String) -> some View {
        HStack {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(.primary)
                    Text(sub)
                        .font(.app(.footnote)).foregroundStyle(.textSecondary)
                }
            } icon: { LIcon("book").foregroundStyle(Color.themeAccent) }
            Spacer()
            LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
        }
        .sectionRow().contentShape(Rectangle())
    }
}

/// 一本課本已公開的課次
private struct BookLessonsView<Page: View>: View {
    let group: BookGroup
    @ViewBuilder let page: (BookSubmission) -> Page
    @State private var opened: BookSubmission?

    var body: some View {
        ScrollView {
            SectionBox(header: group.publisher.isEmpty ? nil : group.publisher) {
                VStack(spacing: 0) {
                    ForEach(group.lessons) { b in
                        if b != group.lessons.first { Divider() }
                        Button { opened = b } label: {
                            HStack {
                                Text(b.lesson).foregroundStyle(.primary)
                                Spacer()
                                Text("\(b.word_count) 個字").foregroundStyle(.textSecondary)
                                LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                            }
                            .sectionRow().contentShape(Rectangle())
                        }
                        .buttonStyle(.press)
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .font(.app(.body))
        .themedBackground(title: group.book)
        .navigationTitle(group.book)
        .navigationDestination(item: $opened) { page($0) }
    }
}

// MARK: 一課的單字

struct BookSubmissionView: View {
    let book: BookSubmission
    /// 自己投稿的：不算免費版的課數
    let mine: Bool
    /// 已公開的這一課有還沒通過的修訂：編輯時從修訂接著改
    var revision: BookSubmission? = nil
    var changed: () -> Void = {}
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var draft: BookDraft?
    @State private var opening = false
    @State private var resent = false
    @State private var reporting: BookReportSheet.Target?
    @State private var words: [SharedWord]?
    @State private var failed: String?
    @State private var notice: String?
    @State private var file: BackupFile?
    @State private var lookup: LookupTerm?
    @State private var paywall = false

    var body: some View {
        let canSave = mine || BookWords.canSave(book.id)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if mine { own }
                if let words {
                    if !words.isEmpty {
                        SectionBox(footer: canSave ? "由使用者投稿，內容僅供參考。將加入「我的單字」與同名清單。" : "免費版可存 \(BookWords.freeLessons) 課，升級 Pro 即不限課數。") {
                            ActionRow(title: "存到我的字庫（\(words.count) 個）", icon: canSave ? "plus.circle" : "lock.fill") {
                                if canSave { file = SharedWord.file(book.listName, words) } else { paywall = true }
                            }
                        }
                    }
                    SectionBox(header: [book.book, book.publisher].filter { !$0.isEmpty }.joined(separator: "・")) {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(words.enumerated()), id: \.element.id) { i, w in
                                if i > 0 { Divider() }
                                HStack(spacing: 4) {
                                    Button { lookup = LookupTerm(term: w.w) } label: { SharedWordRow(word: w).sectionRow() }.buttonStyle(.press)
                                    if !mine { RowIconButton(icon: "exclamationmark.bubble", label: "回報「\(w.w)」") { reporting = .init(word: w.w) } }
                                }
                            }
                        }
                    }
                    if !mine {
                        SectionBox(footer: "單字有誤，請點選該單字右側的回報圖示。") {
                            ActionRow(title: "回報這一課", icon: "exclamationmark.bubble") { reporting = .init(word: nil) }
                        }
                    }
                } else {
                    SectionBox {
                        if let failed { Text(failed).foregroundStyle(.textSecondary).sectionRow().frame(maxWidth: .infinity, alignment: .leading) }
                        else { ProgressView().frame(maxWidth: .infinity).padding(.vertical, 16) }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .font(.app(.body))
        .themedBackground(title: book.lesson)
        .navigationTitle(book.lesson)
        .task { do { words = try await BookWords.words(book.id) } catch { failed = BattleModel.clean(error) } }
        .sheet(item: $lookup) { WordConfirmSheet(term: $0.term) }
        .sheet(item: $reporting) { BookReportSheet(book: book, target: $0) }
        .fullScreenCover(item: $draft, onDismiss: { if resent { changed(); dismiss() } }) { BookSubmitView(draft: $0) { resent = true } }
        .backupImport($file, ctx: ctx) { if !mine { BookWords.markSaved(book.id) }; notice = $0 }
        .sheet(isPresented: $paywall) { ProPaywall() }
        .appAlert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) { Button("好") {} }
    }
}

private extension BookSubmissionView {
    /// 自己投稿的：審核結果，改了再送
    var own: some View {
        let b = revision ?? book
        return SectionBox(header: "我的投稿", footer: book.status == "approved" ? "重新審核通過前，其他使用者看到的仍是目前的內容。" : book.replaces != nil ? "通過後將取代已公開的內容。" : nil) {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(b.statusText).foregroundStyle(.primary)
                    if let note = b.note, !note.isEmpty { Text(note).font(.app(.footnote)).foregroundStyle(.textSecondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading).sectionRow()
                Divider()
                ActionRow(title: opening ? "載入中…" : "編輯並重新送審", icon: "pencil") { edit(b) }.disabled(opening)
            }
        }
    }

    func edit(_ b: BookSubmission) {
        opening = true
        Task {
            defer { opening = false }
            do { draft = BookDraft(editing: b, words: try await BookWords.words(b.id)) } catch { notice = BattleModel.clean(error) }
        }
    }
}

/// 單字列右邊的小圖示按鈕
private struct RowIconButton: View {
    let icon: String, label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) { LIcon(icon).foregroundStyle(.textSecondary).frame(width: 40, height: 44).contentShape(Rectangle()) }
            .buttonStyle(.press).accessibilityLabel(label)
    }
}

// MARK: 回報

struct BookReportSheet: View {
    /// word 沒有就是回報整課
    struct Target: Identifiable { let word: String?; var id: String { word ?? "" } }
    let book: BookSubmission
    let target: Target
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ownBar") private var ownBar = true
    @State private var kind: WordReport.Kind?
    @State private var note = ""
    @State private var sending = false
    @State private var sent = false
    @State private var failed: String?

    /// 缺字、其他要寫清楚才知道怎麼改
    private var needsNote: Bool { kind?.id == "missing" || kind?.id == "other" }
    private var ready: Bool { kind != nil && !sending && !(needsNote && note.trimmed.isEmpty) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SectionBox(header: "「\(target.word ?? book.listName)」的問題類型") {
                        VStack(spacing: 0) {
                            let kinds = target.word == nil ? BookWords.lessonKinds : BookWords.wordKinds
                            ForEach(kinds) { k in
                                if k != kinds.first { Divider() }
                                Button { kind = k } label: {
                                    HStack {
                                        Text(k.label).foregroundStyle(.primary)
                                        Spacer()
                                        if kind == k { LIcon("checkmark").foregroundStyle(Color.themeAccent) }
                                    }
                                    .sectionRow().contentShape(Rectangle())
                                }
                                .buttonStyle(.press)
                            }
                        }
                    }
                    SectionBox(footer: "將附上課本名稱與 App 版本。\(note.count) / \(WordReport.noteLimit)") {
                        TextField(needsNote ? "請說明問題" : "補充說明，選填", text: $note, axis: .vertical)
                            .lineLimit(2...5)
                            .onChange(of: note) { if note.count > WordReport.noteLimit { note = String(note.prefix(WordReport.noteLimit)) } }
                            .sectionRow()
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
            }
            .font(.app(.body))
            .themedBackground()
            .navigationTitle("回報問題")
            .navigationBarTitleDisplayMode(.inline)
            .ownLeadingButton(icon: "xmark", label: "取消") { dismiss() }
            .ownBarItems(ready ? [OwnBarButton(title: "送出", icon: "checkmark") { send() }] : [], back: false)
            .toolbar {
                if !ownBar {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("送出") { send() }.disabled(!ready) }
                }
            }
            .appAlert("已送出，感謝您的回報", isPresented: $sent) { Button("好") { dismiss() } }
            .appAlert("無法送出", isPresented: Binding(get: { failed != nil }, set: { if !$0 { failed = nil } })) { Button("好") {} } message: { Text(failed ?? "") }
        }
    }

    private func send() {
        guard ready, let kind else { return }
        sending = true
        Task {
            defer { sending = false }
            do { try await BookWords.report(book.id, word: target.word, kind: kind.id, note: note); sent = true } catch { failed = BattleModel.clean(error) }
        }
    }
}

// MARK: 投稿

struct BookSubmitView: View {
    @State var draft: BookDraft
    var onSent: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ownBar") private var ownBar = true
    @State private var sending = false
    @State private var sent = false
    @State private var failed: String?
    /// 課本列表；還在載入時是 nil，載入失敗是空的（改用打字）
    @State private var catalog: [BookCatalog]?
    @State private var publisher: String?
    @State private var editingWord: WordEdit?
    @State private var asking = false

    private struct WordEdit: Identifiable { let word: SharedWord?; var id: String { word?.w ?? "" } }

    private var title: String { draft.editing == nil ? "投稿課本單字" : "編輯投稿" }
    /// 勾選了、但還沒確認的字
    private var unconfirmed: [String] { draft.unconfirmed.map(\.w).filter(draft.picked.contains) }
    private var ready: Bool {
        !sending && catalog != nil && (draft.manual ? !draft.book.trimmed.isEmpty : draft.chosen != nil) && !draft.lessonText.isEmpty
            && (BookWords.minWords...BookWords.maxWords).contains(draft.picked.count)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let note = draft.editing?.note, !note.isEmpty {
                        SectionBox(header: "未通過原因") { Text(note).frame(maxWidth: .infinity, alignment: .leading).sectionRow() }
                    }
                    SectionBox(header: "課本", footer: !draft.manual ? nil : catalog?.isEmpty == true ? "目前無法載入課本列表，請直接填寫。" : "不在列表上的課本將由人工審核，所需時間較長。") {
                        if let catalog { place(catalog) } else { ProgressView().frame(maxWidth: .infinity).padding(.vertical, 16) }
                    }
                    SectionBox(footer: "只會送出單字、詞性和中文意思，不含課文與照片。請先確認內容正確，審核通過後公開給所有使用者。") {
                        Button { trySend() } label: { Text(sending ? "送出中…" : "送出 \(draft.picked.count) 個單字") }
                            .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
                            .disabled(!ready).padding(.vertical, 8)
                    }
                    let unsure = draft.unconfirmed
                    if !unsure.isEmpty {
                        SectionBox(header: "請確認（\(unsure.count)）", footer: "拼字或詞性可能有誤，請對照課本。課本確實這樣寫，請選「保留」。") {
                            VStack(spacing: 0) {
                                ForEach(Array(unsure.enumerated()), id: \.element) { i, w in
                                    if i > 0 { Divider() }
                                    VStack(alignment: .leading, spacing: 0) {
                                        wordRow(w)
                                        if let issue = draft.issues[w.w] {
                                            ScanIssueActions(issue: issue) { withAnimation { draft.accept(w) } } keep: { withAnimation { draft.keep(w) } }.padding(.bottom, 12)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    SectionBox(header: "單字（\(BookWords.minWords)–\(BookWords.maxWords) 個）") {
                        LazyVStack(spacing: 0) {
                            let all = draft.picked.count == draft.words.count
                            ActionRow(title: all ? "取消全選" : "全選", icon: "checklist") { draft.picked = all ? [] : Set(draft.words.map(\.w)) }
                            Divider()
                            ActionRow(title: "新增單字", icon: "plus.circle") { editingWord = WordEdit(word: nil) }
                            ForEach(draft.words.filter { draft.issues[$0.w] == nil }) { w in
                                Divider()
                                wordRow(w)
                            }
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
            }
            .font(.app(.body))
            .scrollDismissesKeyboard(.immediately)
            .themedBackground(title: title)
            .navigationTitle(title)
            .task {
                guard catalog == nil else { return }
                let list = (try? await BookWords.catalog()) ?? []
                draft.fill(from: list)
                publisher = draft.chosen?.publisher
                catalog = list
            }
            .sheet(item: $editingWord) { e in
                BookWordEditSheet(word: e.word, taken: Set(draft.words.map { $0.w.lowercased() }).subtracting([e.word?.w.lowercased() ?? ""])) { draft.change(e.word, to: $0) }
            }
            .ownLeadingButton(icon: "xmark", label: "取消") { dismiss() }
            .ownBarItems(ready ? [OwnBarButton(title: "送出", icon: "checkmark") { trySend() }] : [], back: false)
            .toolbar {
                if !ownBar {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("送出") { trySend() }.disabled(!ready) }
                }
            }
            .appAlert("\(unconfirmed.count) 個單字尚未確認", isPresented: $asking) {
                Button("仍要送出") { send() }
                Button("返回檢查") {}
            } message: { Text(ScanCheck.summary(unconfirmed)) }
            .appAlert(draft.editing == nil ? "已送出投稿" : "已重新送審", isPresented: $sent) { Button("好") { onSent(); dismiss() } } message: {
                Text(draft.editing.map { $0.status == "approved" || $0.replaces != nil } == true ? "審核通過後將取代已公開的內容。" : "審核通過後將公開。可於「新增 › 課本單字」查看進度。")
            }
            .appAlert("無法送出", isPresented: Binding(get: { failed != nil }, set: { if !$0 { failed = nil } })) { Button("好") {} } message: { Text(failed ?? "") }
        }
    }

    @ViewBuilder private func place(_ list: [BookCatalog]) -> some View {
        VStack(spacing: 0) {
            if draft.manual {
                TextField("出版社", text: limited(\.publisher, 20)).sectionRow()
                Divider()
                TextField("書名，例如「高中英文 3」", text: limited(\.book, 40)).sectionRow()
                Divider()
                TextField("課次，例如「L2」", text: limited(\.lesson, 40)).sectionRow()
                if !list.isEmpty {
                    Divider()
                    ActionRow(title: "從列表選擇課本", icon: "checklist") { draft.manual = false }
                }
            } else {
                let names = list.map(\.publisher).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
                AppMenuPicker(title: "出版社", placeholder: "請選擇", selection: Binding(get: { publisher }, set: { if publisher != $0 { draft.chosen = nil }; publisher = $0 }),
                              options: names.map { ($0, Optional($0)) }).sectionRow()
                if let publisher {
                    Divider()
                    let books = list.filter { $0.publisher == publisher }
                    AppMenuPicker(title: "書名", placeholder: "請選擇", selection: Binding(get: { draft.chosen }, set: { draft.chosen = $0; if (draft.number ?? 0) > ($0?.lessons ?? 0) { draft.number = nil } }),
                                  options: books.map { ($0.book, Optional($0)) }).sectionRow()
                }
                if let c = draft.chosen {
                    Divider()
                    // 0 是「其他」
                    AppMenuPicker(title: "課次", placeholder: "請選擇",
                                  selection: Binding(get: { draft.otherLesson ? 0 : draft.number }, set: { draft.otherLesson = $0 == 0; if $0 != 0 { draft.number = $0 } }),
                                  options: (1...max(1, c.lessons)).map { ("L\($0)", Optional($0)) } + [("其他", 0)]).sectionRow()
                    if draft.otherLesson {
                        Divider()
                        TextField("單元名稱，例如「Review 1」", text: limited(\.lesson, 40)).sectionRow()
                    }
                }
                Divider()
                ActionRow(title: "找不到我的課本", icon: "pencil") {
                    if draft.lesson.trimmed.isEmpty, let n = draft.number { draft.lesson = "L\(n)" }
                    draft.manual = true
                }
            }
        }
    }

    /// 一個單字：點一下勾選或取消，右邊的鉛筆修改
    private func wordRow(_ w: SharedWord) -> some View {
        let on = draft.picked.contains(w.w)
        func toggle() { if on { draft.picked.remove(w.w) } else { draft.picked.insert(w.w) } }
        return HStack(spacing: 4) {
            Button(action: toggle) { SharedWordRow(word: w).sectionRow() }.buttonStyle(.press)
            RowIconButton(icon: "pencil", label: "編輯「\(w.w)」") { editingWord = WordEdit(word: w) }
            Button(action: toggle) {
                LIcon(on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? AnyShapeStyle(Color.themeAccent) : AnyShapeStyle(.textSecondary))
                    .frame(width: 32, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.press).accessibilityHidden(true)
        }
    }

    private func limited(_ key: WritableKeyPath<BookDraft, String>, _ max: Int) -> Binding<String> {
        Binding(get: { draft[keyPath: key] }, set: { draft[keyPath: key] = String($0.prefix(max)) })
    }

    private func trySend() { if unconfirmed.isEmpty { send() } else { asking = true } }

    private func send() {
        guard ready else { return }
        sending = true
        Task {
            defer { sending = false }
            do { try await BookWords.save(draft); sent = true }
            catch { failed = BattleModel.clean(error) }
        }
    }
}

/// 改投稿裡的一個單字，或新增一個
struct BookWordEditSheet: View {
    /// 這次投稿已經有的其他單字
    let taken: Set<String>
    let adding: Bool
    let done: (SharedWord) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ownBar") private var ownBar = true
    @State private var term: String
    @State private var pos: String
    @State private var zh: String

    init(word: SharedWord?, taken: Set<String>, done: @escaping (SharedWord) -> Void) {
        self.taken = taken
        self.done = done
        adding = word == nil
        _term = State(initialValue: word?.w ?? "")
        _pos = State(initialValue: word?.pos ?? "n.")
        _zh = State(initialValue: word?.zh.joined(separator: "；") ?? "")
    }

    private var w: String { term.trimmed.lowercased().replacingOccurrences(of: "’", with: "'") }
    private var meanings: [String] { zh.components(separatedBy: CharacterSet(charactersIn: "；;\n")).map(\.trimmed).filter { !$0.isEmpty } }
    private var problem: String? {
        w.isEmpty ? nil : taken.contains(w) ? "此單字已在這次投稿中。" : BookWords.validTerm(w) ? nil : "單字只能使用英文字母。"
    }
    private var ready: Bool { !w.isEmpty && problem == nil && !meanings.isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SectionBox(header: "單字", footer: problem) {
                        VStack(spacing: 0) {
                            TextField("英文單字或片語", text: $term).textInputAutocapitalization(.never).autocorrectionDisabled().sectionRow()
                            Divider()
                            AppMenuPicker(title: "詞性", selection: $pos,
                                          options: (BookWords.posOptions + (BookWords.posOptions.contains(pos) ? [] : [pos])).map { ($0.isEmpty ? "未標示" : $0, $0) }).sectionRow()
                        }
                    }
                    SectionBox(header: "中文意思", footer: "多個意思請以「；」分隔。") {
                        TextField("例如「港口；避風港」", text: $zh, axis: .vertical).lineLimit(2...4)
                            .onChange(of: zh) { if zh.count > 200 { zh = String(zh.prefix(200)) } }
                            .sectionRow()
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
            }
            .font(.app(.body))
            .themedBackground()
            .navigationTitle(adding ? "新增單字" : "編輯單字")
            .navigationBarTitleDisplayMode(.inline)
            .ownLeadingButton(icon: "xmark", label: "取消") { dismiss() }
            .ownBarItems(ready ? [OwnBarButton(title: "完成", icon: "checkmark") { finish() }] : [], back: false)
            .toolbar {
                if !ownBar {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("完成") { finish() }.disabled(!ready) }
                }
            }
        }
    }

    private func finish() { done(SharedWord(w: w, pos: pos, zh: meanings)); dismiss() }
}
