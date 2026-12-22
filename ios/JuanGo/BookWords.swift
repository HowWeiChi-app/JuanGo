// 課本單字：學生投稿自己課本的單字，審核通過後大家都能搜尋和加入（supabase/49_課本投稿.sql）。
// 只送出單字、詞性、中文，不含課文和照片。和 Android 版 android/lib/book_words.dart 相同。

import SwiftData
import SwiftUI

struct BookSubmission: Decodable, Identifiable, Hashable {
    var id: Int
    var publisher = "", book: String, lesson: String
    var word_count = 0
    var status: String? = nil
    var note: String? = nil
    /// 加入字庫時的清單名稱
    var listName: String { "\(book) \(lesson)" }
    var statusText: String { switch status { case "pending": "審核中"; case "rejected": "未通過"; default: "已公開" } }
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
    private static let demo = [BookSubmission(id: 1, publisher: "龍騰", book: "高中英文 第三冊", lesson: "第 2 課", word_count: 24)]
    private static let demoMine = [BookSubmission(id: 2, book: "高中英文 第三冊", lesson: "第 4 課", word_count: 18, status: "rejected", note: "第 3 個字的中文有誤")]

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
    @MainActor static func submit(_ d: BookDraft, words: [SharedWord]) async throws {
        func t(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces) }
        _ = try await rpc("book_submit", ["p_publisher": t(d.publisher), "p_book": t(d.book), "p_lesson": t(d.lesson), "p_words": words.map(\.json)])
    }
}

/// 要投稿的一課
struct BookDraft: Identifiable {
    let id = UUID()
    var publisher = "", book = "", lesson = ""
    var words: [SharedWord]
    var picked: Set<String>

    /// 自己的清單：附中文的字都先選起來
    init(words: [SharedWord]) {
        self.words = words.filter { !$0.zh.isEmpty }
        picked = Set(self.words.prefix(BookWords.maxWords).map(\.w))
    }

    /// 課文書架的一課：課本單字表列的先勾選，字典配的由使用者自己勾
    @MainActor init(lesson id: UUID) {
        let shelf = Shelf.shared, l = shelf.lesson(id)
        let all = shelf.lessonWords(id).filter { !($0.meanings ?? $0.entry.zh).isEmpty }
        words = all.map { SharedWord(w: $0.entry.w, pos: $0.entry.pos, zh: $0.meanings ?? $0.entry.zh) }
        picked = Set(all.filter { $0.meanings != nil }.map(\.entry.w))
        lesson = l?.title ?? ""
        book = l.flatMap { shelf.book($0.bookID) }?.title ?? ""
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
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .font(.app(.body))
        .scrollDismissesKeyboard(.immediately)
        .themedBackground(title: "課本單字 (Beta)")
        .navigationTitle("課本單字 (Beta)")
        .toolbarVisibility(.hidden, for: .tabBar)   // 課本專區裡的每一頁都不顯示分頁列
        .task(id: query) {
            if found != nil { try? await Task.sleep(for: .milliseconds(350)) }
            guard !Task.isCancelled else { return }
            do { let r = try await BookWords.search(query.trimmingCharacters(in: .whitespaces)); if !Task.isCancelled { found = r; failed = nil } }
            catch { if !Task.isCancelled { failed = BattleModel.clean(error) } }
        }
        .task { await loadMine() }
        .navigationDestination(item: $opened) { b in BookSubmissionView(book: b, mine: mine.contains { $0.id == b.id }) }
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
        } message: { _ in Text("收回後可以重新投稿。") }
        .appAlert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) { Button("好") {} }
    }

    private func loadMine() async {
        guard Cloud.shared.signedIn || Social.demo(.mySubmissions) else { return }
        if let m = try? await BookWords.mine() { mine = m }
    }

    private func row(_ b: BookSubmission, mine: Bool = false) -> some View {
        HStack {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(b.book)・\(b.lesson)").foregroundStyle(.primary)
                    Text(([b.publisher, "\(b.word_count) 個字"] + (mine ? [b.statusText, b.note ?? ""] : [])).filter { !$0.isEmpty }.joined(separator: "・"))
                        .font(.app(.footnote)).foregroundStyle(.textSecondary)
                }
            } icon: { LIcon("book").foregroundStyle(Color.themeAccent) }
            Spacer()
            LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
        }
        .sectionRow().contentShape(Rectangle())
    }
}

// MARK: 一課的單字

struct BookSubmissionView: View {
    let book: BookSubmission
    /// 自己投稿的：不算免費版的課數
    let mine: Bool
    @Environment(\.modelContext) private var ctx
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
                                Button { lookup = LookupTerm(term: w.w) } label: { SharedWordRow(word: w).sectionRow() }.buttonStyle(.press)
                            }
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
        .toolbarVisibility(.hidden, for: .tabBar)   // 課本專區裡的每一頁都不顯示分頁列
        .task { do { words = try await BookWords.words(book.id) } catch { failed = BattleModel.clean(error) } }
        .sheet(item: $lookup) { WordConfirmSheet(term: $0.term) }
        .backupImport($file, ctx: ctx) { if !mine { BookWords.markSaved(book.id) }; notice = $0 }
        .sheet(isPresented: $paywall) { ProPaywall() }
        .appAlert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) { Button("好") {} }
    }
}

// MARK: 投稿

struct BookSubmitView: View {
    @State var draft: BookDraft
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ownBar") private var ownBar = true
    @State private var sending = false
    @State private var sent = false
    @State private var failed: String?

    private var ready: Bool {
        !sending && !draft.book.trimmingCharacters(in: .whitespaces).isEmpty && !draft.lesson.trimmingCharacters(in: .whitespaces).isEmpty
            && (BookWords.minWords...BookWords.maxWords).contains(draft.picked.count)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SectionBox(header: "課本") {
                        VStack(spacing: 0) {
                            TextField("書名，例如「高中英文 第三冊」", text: limited(\.book, 40)).sectionRow()
                            Divider()
                            TextField("課次，例如「第 2 課」", text: limited(\.lesson, 40)).sectionRow()
                            Divider()
                            TextField("出版社，選填", text: limited(\.publisher, 20)).sectionRow()
                        }
                    }
                    SectionBox(footer: "只會送出單字、詞性和中文意思，不含課文與照片。請先確認內容正確，審核通過後公開給所有使用者。") {
                        Button { send() } label: { Text(sending ? "送出中…" : "送出 \(draft.picked.count) 個單字") }
                            .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
                            .disabled(!ready).padding(.vertical, 8)
                    }
                    SectionBox(header: "單字（\(BookWords.minWords)–\(BookWords.maxWords) 個）") {
                        LazyVStack(spacing: 0) {
                            let all = draft.picked.count == draft.words.count
                            ActionRow(title: all ? "取消全選" : "全選", icon: "checklist") { draft.picked = all ? [] : Set(draft.words.map(\.w)) }
                            ForEach(draft.words) { w in
                                Divider()
                                let on = draft.picked.contains(w.w)
                                Button { if on { draft.picked.remove(w.w) } else { draft.picked.insert(w.w) } } label: {
                                    HStack {
                                        SharedWordRow(word: w)
                                        LIcon(on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? AnyShapeStyle(Color.themeAccent) : AnyShapeStyle(.textSecondary))
                                    }
                                    .sectionRow().contentShape(Rectangle())
                                }
                                .buttonStyle(.press)
                            }
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
            }
            .font(.app(.body))
            .scrollDismissesKeyboard(.immediately)
            .themedBackground(title: "投稿課本單字")
            .navigationTitle("投稿課本單字")
            .ownLeadingButton(icon: "xmark", label: "取消") { dismiss() }
            .ownBarItems(ready ? [OwnBarButton(title: "送出", icon: "checkmark") { send() }] : [], back: false)
            .toolbar {
                if !ownBar {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("送出") { send() }.disabled(!ready) }
                }
            }
            .appAlert("已送出投稿", isPresented: $sent) { Button("好") { dismiss() } } message: { Text("審核通過後將公開。可於「新增 › 課本單字」查看進度。") }
            .appAlert("無法送出", isPresented: Binding(get: { failed != nil }, set: { if !$0 { failed = nil } })) { Button("好") {} } message: { Text(failed ?? "") }
        }
    }

    private func limited(_ key: WritableKeyPath<BookDraft, String>, _ max: Int) -> Binding<String> {
        Binding(get: { draft[keyPath: key] }, set: { draft[keyPath: key] = String($0.prefix(max)) })
    }

    private func send() {
        guard ready else { return }
        sending = true
        Task {
            defer { sending = false }
            do { try await BookWords.submit(draft, words: draft.words.filter { draft.picked.contains($0.w) }); sent = true }
            catch { failed = BattleModel.clean(error) }
        }
    }
}
