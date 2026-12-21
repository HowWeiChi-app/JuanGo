import SwiftUI
import SwiftData
import PhotosUI
import Vision
import UniformTypeIdentifiers

struct ImportTab: View {
    @Environment(\.modelContext) private var ctx
    @Query(filter: #Predicate<Word> { $0.inMyWords }, sort: \Word.addedAt, order: .reverse) private var recent: [Word]
    @Query(sort: \WordList.createdAt) private var lists: [WordList]

    @State private var query = ""
    @State private var lookup: LookupTerm?
    /// HWC Chunker 在搜尋的整句裡找到、內建清單沒有的片語
    @State private var chunkerHits: (query: String, terms: [String]) = ("", [])
    @State private var sharedFile: BackupFile?
    @State private var askCode = false
    @State private var codeInput = ""
    @State private var detail: Word?
    @State private var destination: WordList?
    @State private var toast: String?
    @State private var photoItem: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var showFileImporter = false
    @State private var candidates: OCRCandidates?
    @State private var scan: ScanResult?
    @State private var busy = false
    @State private var showShelf = false
    @State private var openDestination = false

    private var suggestions: [DictEntry] { Dictionary_.suggestions(for: query) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SearchRow(text: $query, prompt: "輸入英文單字或中文意思", inList: false,
                              accessory: destinationAccessory, onSubmit: { submit() }) {
                        Color.clear.appMenuOpen($openDestination) {
                            AppChoices(selection: $destination, options: [("我的單字", nil)] + lists.map { ($0.name, $0) })
                        }
                    }
                    // 整句（三個字以上的英文）才跑 HWC Chunker；打字中途換了就丟掉舊的
                    .task(id: chunkerQuery) {
                        let q = chunkerQuery
                        guard !q.isEmpty else { return }
                        try? await Task.sleep(for: .milliseconds(300))
                        guard !Task.isCancelled else { return }
                        let spans = await DevPhrases.confident(in: q)
                        guard !Task.isCancelled else { return }
                        chunkerHits = (q, spans.map { SenseStore.normalize($0.text) })
                    }
                    if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                        suggestionList
                    } else {
                        SectionBox(header: "其他加入方式") {
                            VStack(spacing: 0) {
                                sourceRow("拍照掃描", "camera.viewfinder") { showCamera = true }
                                Divider().padding(.leading, 38)
                                sourceRow("從相簿選取照片", "photo.stack") { showPhotoPicker = true }
                                Divider().padding(.leading, 38)
                                sourceRow("匯入檔案", "doc.text") { showFileImporter = true }
                                Divider().padding(.leading, 38)
                                HStack(spacing: 14) {
                                    LIcon("doc.on.clipboard").foregroundStyle(Color.themeAccent).frame(width: 24)
                                    Text("貼上單字清單").foregroundStyle(.primary)
                                    Spacer()
                                    Button(action: paste) { Text("貼上").font(.app(.subheadline, .semibold)) }
                                        .buttonStyle(CompactPillButtonStyle(prominent: true))
                                }
                                .sectionRow()
                                Divider().padding(.leading, 38)
                                sourceRow("輸入分享代碼", "square.and.arrow.down.fill") { codeInput = ""; askCode = true }
                            }
                        }
                        SectionBox(header: "課文書架") {
                            Button { showShelf = true } label: {
                                HStack(spacing: 14) {
                                    LIcon("books.vertical").foregroundStyle(Color.themeAccent).frame(width: 24)
                                    Text("加入課文").foregroundStyle(.primary)
                                    Spacer()
                                    if !ProStore.shared.has(.textbook) {
                                        Label("Pro", pulso: "lock.fill").labelStyle(.titleAndIcon)
                                            .font(.app(.caption, .semibold)).foregroundStyle(.textSecondary)
                                    }
                                    LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                                }
                                .sectionRow()
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        SectionBox(header: "最近新增", horizontalPadding: 0) { recentList }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .hingeCentered()
            }
            .scrollsToTopOnReselect(.importing)
            .scrollDismissesKeyboard(.immediately)
            // 加入結果、錯誤一律用 alert（以前是畫面下方自己跳出來的提示）
            .appAlert(toast ?? "", isPresented: Binding(get: { toast != nil }, set: { if !$0 { toast = nil } })) {
                Button("好") {}
            }
            .liquidProgress(busy ? (1, 1) : nil) { _, _ in "正在辨識文字…" }
            .navigationTitle("新增")
            .themedBackground(title: "新增")
            .navigationDestination(isPresented: $showShelf) { BookshelfView() }
            #if DEBUG
            .task {   // device testing: JUANGO_TEXTBOOK=1 opens the shelf, JUANGO_TEXTBOOK_DEMO=1 adds a sample lesson
                let env = ProcessInfo.processInfo.environment
                if env["JUANGO_TEXTBOOK_DEMO"] == "1" || (Cloud.demoAccount && !Shelf.shared.ephemeral) { await Shelf.shared.addDemo() }
                if env["JUANGO_TEXTBOOK"] != nil { showShelf = true }
            }
            #endif
            .sheet(item: $detail) { WordDetailSheet(word: $0) }
            .sheet(item: $lookup) { item in
                WordConfirmSheet(term: item.term, destination: destination, preset: item.preset) { w in
                    query = ""; UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    withAnimation { toast = destination.map { "已加入「\($0.name)」" } ?? "已加入我的單字" }
                }
            }
            .backupImport($sharedFile, ctx: ctx) { r in withAnimation { toast = r } }
            .appAlert("輸入分享代碼", isPresented: $askCode) {
                TextField("例如 K7Q3-P9XM", text: $codeInput).textInputAutocapitalization(.characters).autocorrectionDisabled()
                Button("取消", role: .cancel) {}
                Button("查詢") {
                    let code = codeInput
                    Task {
                        busy = true; defer { busy = false }
                        do { sharedFile = try await Cloud.shared.fetch(code: code) }
                        catch { withAnimation { toast = error.localizedDescription } }
                    }
                }
            } message: { Text("分享代碼 8 碼，72 小時內有效。") }
            .task {   // simulator testing: SIMCTL_CHILD_JUANGO_LOOKUP=word opens the 確認單字 sheet
                if let t = ProcessInfo.processInfo.environment["JUANGO_LOOKUP"] { lookup = LookupTerm(term: t) }
            }
            .sheet(item: $candidates) { c in OCRPickerView(candidates: c, destination: destination) { n in
                withAnimation { toast = "已加入 \(n) 個單字" }
            } }
            .fullScreenCover(item: $scan) { r in
                ScanView(result: r, destination: destination) { n in withAnimation { toast = "已加入 \(n) 個單字" } }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in Task { await recognize(image) } }.ignoresSafeArea()
            }
            .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
            #if DEBUG
            .task {   // simulator testing: SIMCTL_CHILD_JUANGO_SCAN_IMAGE=/path/to/page.jpg
                if let p = ProcessInfo.processInfo.environment["JUANGO_SCAN_IMAGE"], let img = UIImage(contentsOfFile: p) { await recognize(img) }
            }
            #endif
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                        await recognize(img)
                    }
                    photoItem = nil
                }
            }
            .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.plainText, .commaSeparatedText, .text, .json]) { result in
                guard case .success(let url) = result else { return }
                if url.pathExtension.lowercased() == "json" {   // a JuanGo list or backup someone shared
                    do { sharedFile = try Backup.read(url) } catch { withAnimation { toast = error.localizedDescription } }
                    return
                }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                if let text = try? String(contentsOf: url, encoding: .utf8) { candidates = OCRCandidates(text: text, fromFile: true) }
            }
        }
    }

    private var destinationAccessory: SearchAccessory {
        SearchAccessory(icon: "tray.and.arrow.down",
                        color: destination == nil ? nil : .themeAccent,
                        label: "存到：\(destination?.name ?? "我的單字")") {
            openDestination = true
        }
    }

    private func sourceRow(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                LIcon(icon).foregroundStyle(Color.themeAccent).frame(width: 24)
                Text(title).foregroundStyle(.primary)
                Spacer()
            }
            .sectionRow()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var chunkerQuery: String {
        let q = query.trimmingCharacters(in: .whitespaces)
        return DevPhrases.enabled && q.allSatisfy(\.isASCII) && q.split(whereSeparator: \.isWhitespace).count >= 3 ? q : ""
    }

    /// 搜尋時的對照字、片語結果：片語整段、句中片語、同形異義字、中文意思對應的字。
    /// 每個結果各自一個區塊（同組只有第一個區塊放標題）。
    @ViewBuilder private var senseSections: some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        let store = SenseStore.shared
        let words = q.split(whereSeparator: \.isWhitespace)
        let exact = store.phrase(matching: q)
        if let p = exact {
            SectionBox(header: "片語", verticalPadding: 12) { PhraseCard(phrase: p) }
        }
        if q.allSatisfy(\.isASCII), words.count >= 2 {
            // 整段就是片語時，上面已經顯示過，不再列一次
            let found = store.matches(in: q).filter { $0.phrase.phraseKey != exact?.phraseKey }
            ForEach(Array(found.enumerated()), id: \.element.id) { i, m in
                SectionBox(header: i == 0 ? "句中片語" : nil, verticalPadding: 12) {
                    PhraseCard(phrase: m.phrase, matched: m.matched)
                }
            }
            let listed = Set(found.map { m in SenseStore.normalize(m.matched) } + (exact == nil ? [] : [SenseStore.normalize(q)]))
            let extra = chunkerHits.query == q ? chunkerHits.terms.filter { !listed.contains($0) && store.phrase(matching: $0) == nil } : []
            if !extra.isEmpty {
                SectionBox(header: "Chunker 1.0 (Beta)") {
                    VStack(spacing: 0) {
                        ForEach(Array(extra.enumerated()), id: \.element) { i, t in
                            if i > 0 { Divider() }
                            Button { lookup = LookupTerm(term: t) } label: {
                                HStack {
                                    Text(t).font(.app(.headline)).foregroundStyle(.primary)
                                    Text(Dictionary_.lookup(t)?.zh.first ?? WordTranslator.shared.cached(t)?.meanings.first ?? "")
                                        .foregroundStyle(.textSecondary).lineLimit(1)
                                    Spacer()
                                }
                                .sectionRow()
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        if q.allSatisfy(\.isASCII), words.count == 1 {
            let term = q.lowercased()
            let same = store.senses(for: term)
            if same.count >= 2 {
                SectionBox(header: "同形異義字",
                           footer: "各意思的讀音依資料庫朗讀。加入單字時請選擇一個意思；同形異義字僅保留最後選擇的意思。",
                           verticalPadding: 12) {
                    ContrastCard(term: term, senses: same) { s in lookup = LookupTerm(term: term, preset: s.dictEntry(term: term)) }
                }
            }
            let related = Array(store.phrases(containing: term).prefix(8))
            ForEach(Array(related.enumerated()), id: \.element.id) { i, p in
                SectionBox(header: i == 0 ? "相關片語" : nil, verticalPadding: 12) { PhraseCard(phrase: p) }
            }
        }
        if q.unicodeScalars.contains(where: { $0.value > 0x2E80 }) {
            let hits = store.senses(meaningContaining: q)
            if !hits.isEmpty {
                SectionBox(header: "意思含「\(q)」") {
                    VStack(spacing: 0) {
                        ForEach(Array(hits.enumerated()), id: \.element.sense.senseId) { i, hit in
                            if i > 0 { Divider() }
                            Button { lookup = LookupTerm(term: hit.term, preset: hit.sense.dictEntry(term: hit.term)) } label: {
                                HStack {
                                    Text(hit.term).font(.app(.headline)).foregroundStyle(.primary)
                                    Text(hit.sense.meaningZh).foregroundStyle(.textSecondary).lineLimit(1)
                                    Spacer()
                                }
                                .sectionRow()
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var suggestionList: some View {
        senseSections
        let list = suggestions                      // 一次：這個畫面重算一次不要掃好幾遍字典
        let saved = Library.savedTerms(list.map(\.w), in: ctx)
        SectionBox {
            VStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, e in
                    if i > 0 { Divider() }
                    Button { lookup = LookupTerm(term: e.w) } label: {
                        HStack {
                            Text(e.w).font(.app(.headline)).foregroundStyle(.primary)
                            Text(e.zh.first ?? "").foregroundStyle(.textSecondary).lineLimit(1)
                            Spacer()
                            if saved.contains(e.w.lowercased()) { LIcon("checkmark.circle.fill").foregroundStyle(Color.knowInk).accessibilityLabel("已收藏") }
                        }
                        .sectionRow()
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if list.first?.w != query.lowercased() {
                    if !list.isEmpty { Divider() }
                    Button(action: submit) {
                        HStack {
                            Label { Text("查詢「\(query)」") } icon: { LIcon("magnifyingglass") }
                            Spacer()
                        }
                        .sectionRow()
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// Recently added words; swipe left or long-press to delete.
    @ViewBuilder private var recentList: some View {
        if recent.isEmpty {
            Text("尚未新增任何單字。請於上方搜尋，或拍攝課本、講義、螢幕截圖。")
                .font(.app(.subheadline)).foregroundStyle(.textSecondary)
                .padding(.horizontal, 16)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(Array(recent.prefix(60).enumerated()), id: \.element.id) { i, w in
                    if i > 0 { Divider().padding(.horizontal, 16) }
                    SwipeToDeleteRow(edgeInset: 16, onTap: { detail = w }, onDelete: { Library.remove(w, in: ctx) }) {
                        if w.isLive {
                            LabeledContent {
                                Text(w.primaryMeaning).lineLimit(1)
                            } label: {
                                Text(w.term).foregroundStyle(.primary)
                            }
                            .sectionRow()
                        }
                    }
                    .appContextMenu {
                        AppMenuRow(title: "念出來", icon: "speaker.wave.2") { Speech.say(w.term) }
                        AppMenuRow(title: "刪除", icon: "trash", destructive: true) { Library.remove(w, in: ctx) }
                    }
                }
            }
        }
    }

    /// Opens the clipboard's text in the word picker. For text from another app iOS asks the reader first;
    /// answering 不允許 reads the same as an empty clipboard.
    private func paste() {
        let text = ChunkerMode.on ? ChunkerMode.article : (UIPasteboard.general.strings?.joined(separator: "\n") ?? "")
        if text.isEmpty { toast = "未讀取到可貼上的文字" }
        else { candidates = OCRCandidates(text: text, fromFile: true) }
    }

    private func submit() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        if q.unicodeScalars.contains(where: { $0.value > 0x2E80 }), let first = suggestions.first {
            lookup = LookupTerm(term: first.w)
        } else {
            lookup = LookupTerm(term: q.lowercased())
        }
    }

    private func recognize(_ image: UIImage) async {
        busy = true
        defer { busy = false }
        guard let r = await PhotoScanner.scan(image) else { return }
        if r.tokens.isEmpty {
            candidates = OCRCandidates(text: "", fromFile: false)   // shows "未找到英文單字"
        } else {
            try? await Task.sleep(for: .milliseconds(350))   // let the camera / picker finish dismissing
            scan = r
        }
    }
}

extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

// MARK: - OCR / file candidates

struct OCRCandidates: Identifiable {
    let id = UUID()
    var known: [DictEntry] = []
    var unknown: [(term: String, meaning: String)] = []
    var text = ""   // 原文，Dev 版用來找片語

    static let stopwords: Set<String> = ["the", "and", "for", "are", "was", "were", "with", "that", "this", "from", "have", "has",
        "you", "your", "his", "her", "its", "our", "their", "they", "them", "she", "him", "but", "not", "all", "can", "will",
        "would", "should", "could", "into", "about", "there", "here", "what", "when", "where", "which", "who", "how", "than",
        "then", "also", "very", "just", "been", "being", "had", "did", "does", "out", "one", "two", "some", "any", "more",
        "a", "an", "is", "be", "am", "to", "of", "in", "on", "at", "by", "it", "as", "or", "if", "so", "do", "we", "my", "me", "us",
        "i", "he", "no", "up", "go", "many", "much", "every", "make"]

    init(text: String, fromFile: Bool) {
        self.text = fromFile ? text : ""
        var seen = Set<String>()
        // 「單字,意思」清單的每一行都很短；只要有一行又長又有逗號，整份就是文章，逗號不是分欄
        let hasProse = text.components(separatedBy: .newlines).contains { l in
            guard l.contains(",") || l.contains("\t") else { return false }
            let first = l.components(separatedBy: CharacterSet(charactersIn: ",\t"))[0].trimmingCharacters(in: .whitespaces)
            return l.count > 80 || first.split(separator: " ").count > 3
        }
        for rawLine in text.components(separatedBy: .newlines) {
            if fromFile, !hasProse, rawLine.contains(",") || rawLine.contains("\t") {
                let parts = rawLine.components(separatedBy: CharacterSet(charactersIn: ",\t"))
                let term = parts[0].trimmingCharacters(in: .whitespaces).lowercased()
                let meaning = parts.dropFirst().joined(separator: " ").trimmingCharacters(in: .whitespaces)
                guard !term.isEmpty, seen.insert(term).inserted else { continue }
                if let e = Dictionary_.lookup(term) { known.append(e) } else { unknown.append((term, meaning)) }
                continue
            }
            for token in rawLine.components(separatedBy: CharacterSet.letters.inverted) {
                let t = token.lowercased()
                guard t.count >= 3, t.allSatisfy({ $0.isASCII }), !Self.stopwords.contains(t), seen.insert(t).inserted else { continue }
                if let e = Dictionary_.lookup(t) {
                    if !known.contains(e) { known.append(e) }
                } else {
                    unknown.append((t, ""))
                }
            }
        }
    }
}

struct OCRPickerView: View {
    let candidates: OCRCandidates
    var destination: WordList?
    var onDone: (Int) -> Void
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var selected = Set<String>()
    @State private var partial: Int?
    @AppStorage("ownBar") private var ownBar = true
    @State private var senseChoice: [String: Sense] = [:]
    @State private var choosing: [String]?
    @State private var shownMeanings: Set<String> = []   // 錄影模式：已經出現中文意思的片語
    @State private var phrases: [DevPhrases.Found] = []   // Dev 版：模型從文章裡找到的片語
    @State private var phrasesLoading = false

    /// 同拼字的對照字：要使用者選意思，不替他猜
    private var contrastKnown: [String] { candidates.known.map(\.w).filter { SenseStore.shared.isContrast($0) } }
    private var plainKnown: [DictEntry] { candidates.known.filter { !SenseStore.shared.isContrast($0.w) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if candidates.known.isEmpty && candidates.unknown.isEmpty {
                        EmptyState("未找到英文單字", icon: "text.viewfinder", message: "請改用更清晰的照片後再試一次。")
                            .frame(maxWidth: .infinity).padding(.top, 40)
                    }
                    // 片語放最上面：下面的單字清單很長，錄影／截圖才拍得到
                    if DevPhrases.enabled || ChunkerMode.on, phrasesLoading || !phrases.isEmpty {
                        SectionBox(header: "Chunker 1.0 (Beta)", footer: phrasesLoading ? "分析文章中⋯" : "不看清單、由模型從文章裡認出的片語；括號是出現次數。") {
                            VStack(spacing: 0) {
                                ForEach(Array(phrases.enumerated()), id: \.element.id) { i, p in
                                    if i > 0 { Divider() }
                                    row(p.term, ChunkerMode.on ? (shownMeanings.contains(p.term) ? ChunkerMode.meanings[p.term] ?? "" : "")
                                         : (Dictionary_.lookup(p.term)?.zh.first ?? WordTranslator.shared.cached(p.term)?.meanings.first ?? "") + (p.count > 1 ? "（×\(p.count)）" : ""), level: nil)
                                }
                            }
                        }
                    }
                    if !contrastKnown.isEmpty {
                        SectionBox(header: "同形異義字需選擇意思", footer: "這些單字有兩種意思，請選擇要加入的詞義。") {
                            VStack(spacing: 0) {
                                ForEach(Array(contrastKnown.enumerated()), id: \.element) { i, term in
                                    if i > 0 { Divider() }
                                    Button { choosing = [term] } label: {
                                        HStack(spacing: 12) {
                                            LIcon(senseChoice[term] != nil ? "checkmark.circle.fill" : "circle")
                                                .foregroundStyle(senseChoice[term] != nil ? Color.themeAccent : .secondary)
                                            Text(term).font(.app(.headline)).foregroundStyle(.primary)
                                            Text(senseChoice[term]?.meaningZh ?? "請選意思").foregroundStyle(.textSecondary)
                                            Spacer()
                                        }
                                        .sectionRow().contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    if !plainKnown.isEmpty {
                        SectionBox(header: "字典已收錄的單字") {
                            VStack(spacing: 0) {
                                ForEach(Array(plainKnown.enumerated()), id: \.element.id) { i, e in
                                    if i > 0 { Divider() }
                                    row(e.w, e.zh.first ?? "", level: levelLabel(e.lv))
                                }
                            }
                        }
                    }
                    if !candidates.unknown.isEmpty {
                        SectionBox(header: "其他字",
                                   footer: WordTranslator.shared.provider != .none ? "加入後以 AI 翻譯。" : nil) {
                            VStack(spacing: 0) {
                                ForEach(Array(candidates.unknown.enumerated()), id: \.element.term) { i, u in
                                    if i > 0 { Divider() }
                                    row(u.term, u.meaning.isEmpty ? WordTranslator.shared.cached(u.term)?.meanings.joined(separator: "・") ?? "" : u.meaning, level: nil)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
            }
            .themedBackground()
            .navigationTitle("選擇要加入的單字")
            .navigationBarTitleDisplayMode(.inline)
            .ownLeadingButton(icon: "xmark", label: "取消") { dismiss() }
            .ownBarItems([
                OwnBarButton(title: selected.count == candidates.known.count ? "全不選" : "選取字典收錄的單字",
                             icon: selected.count == candidates.known.count ? "checklist.unchecked" : "checklist.checked") {
                    selected = selected.count == candidates.known.count ? [] : Set(candidates.known.map(\.w))
                },
            ] + (selected.isEmpty ? [] : [OwnBarButton(title: "加入 \(selected.count) 個", icon: "checkmark") { tryAdd() }]), back: false)
            .toolbar {
                if !ownBar {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("加入 \(selected.count) 個") { tryAdd() }.disabled(selected.isEmpty)
                    }
                    ToolbarItem(placement: .bottomBar) {
                        Button(selected.count == candidates.known.count ? "全不選" : "選取字典收錄的單字") {
                            selected = selected.count == candidates.known.count ? [] : Set(candidates.known.map(\.w))
                        }
                    }
                }
            }
            .onAppear { selected = Set(plainKnown.map(\.w)) }
            .task {
                guard DevPhrases.enabled || ChunkerMode.on, !candidates.text.isEmpty else { return }
                phrasesLoading = true
                phrases = await DevPhrases.found(in: candidates.text, onUpdate: { r in withAnimation(.snappy(duration: 0.25)) { phrases = r } },
                                                 onMeaning: { t in withAnimation(.easeOut(duration: 0.2)) { _ = shownMeanings.insert(t) } })
                phrasesLoading = false
            }
            .sheet(isPresented: Binding(get: { choosing != nil }, set: { if !$0 { choosing = nil } })) {
                if let terms = choosing {
                    SenseChoiceSheet(terms: terms) { chosen in
                        for (t, s) in chosen { senseChoice[t] = s; selected.insert(t) }
                    }
                }
            }
            .quotaPartial($partial) { addSelected() }
        }
    }

    private func row(_ term: String, _ meaning: String, level: String?) -> some View {
        Button {
            if selected.contains(term) { selected.remove(term) } else { selected.insert(term) }
        } label: {
            HStack {
                LIcon(selected.contains(term) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected.contains(term) ? Color.themeAccent : .secondary)
                Text(term).font(.app(.headline))
                Text(meaning).foregroundStyle(.textSecondary)
                Spacer()
                if let level { Text(level).font(.app(.caption, .bold)).foregroundStyle(.textSecondary) }
            }
            .sectionRow()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
    }

    private func tryAdd() {
        let entries = candidates.known.filter { selected.contains($0.w) }.map { senseChoice[$0.w]?.dictEntry(term: $0.w) ?? $0 }
            + candidates.unknown.filter { selected.contains($0.term) }.map { DictEntry.custom($0.term, meaning: $0.meaning) }
            + phrases.filter { selected.contains($0.term) }.map { Dictionary_.lookup($0.term) ?? DictEntry.custom($0.term, meaning: ChunkerMode.on ? ChunkerMode.meanings[$0.term] ?? "" : "") }
        partial = WordQuota.batch(entries, list: destination, in: ctx) { addSelected() }
    }

    private func addSelected() {
        var n = 0
        for e in candidates.known where selected.contains(e.w) {
            let entry = senseChoice[e.w]?.dictEntry(term: e.w) ?? e
            if Library.add(entry, to: destination, in: ctx) != nil { n += 1 }
        }
        var untranslated: [Word] = []
        for u in candidates.unknown where selected.contains(u.term) {
            let w: Word?
            if u.meaning.isEmpty, let ai = WordTranslator.shared.cached(u.term) {
                w = Library.add(ai.entry(for: u.term), to: destination, in: ctx)
            } else {
                w = Library.add(.custom(u.term, meaning: u.meaning), to: destination, in: ctx)
                if let w, u.meaning.isEmpty { untranslated.append(w) }
            }
            if w != nil { n += 1 }
        }
        for p in phrases where selected.contains(p.term) {
            let w: Word?
            if let e = Dictionary_.lookup(p.term) { w = Library.add(e, to: destination, in: ctx) }
            else if ChunkerMode.on, let zh = ChunkerMode.meanings[p.term] { w = Library.add(.custom(p.term, meaning: zh), to: destination, in: ctx) }   // 錄影模式：寫死的意思，「最近新增」才有翻譯
            else if let ai = WordTranslator.shared.cached(p.term) { w = Library.add(ai.entry(for: p.term), to: destination, in: ctx) }
            else { w = Library.add(.custom(p.term, meaning: ""), to: destination, in: ctx); if let w { untranslated.append(w) } }
            if w != nil { n += 1 }
        }
        WordTranslator.shared.fill(untranslated, in: ctx)
        onDone(n)
        dismiss()
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ p: CameraPicker) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onImage(img) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
