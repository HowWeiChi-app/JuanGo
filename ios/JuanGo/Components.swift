import SwiftUI
import SwiftData
import Translation

// MARK: - Flow layout for tappable sentences

struct FlowLayout: Layout {
    var spacing: CGFloat = 4
    var lineSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, lineH: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > maxW + 0.5 { y += lineH + lineSpacing; x = 0; lineH = 0 }
            x += s.width + spacing
            lineH = max(lineH, s.height)
            widest = max(widest, x - spacing)
        }
        // Take the whole offered width: returning exactly the widest line made placement (which compares
        // against these bounds) wrap a chip that measured as fitting, drawing it over the next section.
        return CGSize(width: proposal.width ?? widest, height: y + lineH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, lineH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX + 0.5 { y += lineH + lineSpacing; x = bounds.minX; lineH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            lineH = max(lineH, s.height)
        }
    }
}

/// An example sentence where every English word can be tapped to look it up.
struct TappableSentence: View {
    let sentence: String
    var highlight: String = ""
    var font: Font? = nil   // nil = .app(.title3, .semibold)
    var onTap: (String) -> Void

    private var tokens: [(id: Int, text: String, word: String)] {
        sentence.split(separator: " ").enumerated().map { i, raw in
            let text = String(raw)
            let word = text.trimmingCharacters(in: .punctuationCharacters.union(.symbols))
            return (i, text, word)
        }
    }

    // One wrapping Text with a link per word: native line breaking keeps the measured
    // height right (a custom flow layout overlapped the translation below it).
    var body: some View {
        Text(attributed)
            .font(font ?? .app(.title3, .semibold))
            .lineHeight(.multiple(factor: 1.35))   // 手寫字型自己的行高約是字級的 1.6 倍，太鬆；Android 也是 1.35
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.openURL, OpenURLAction { url in
                if let i = Int(url.lastPathComponent), tokens.indices.contains(i) { onTap(tokens[i].word) }
                return .handled
            })
            // VoiceOver would read a cloze's "____" as a run of underscores
            .accessibilityLabel(sentence.replacingOccurrences(of: "____", with: "空格"))
    }

    /// Tokens that are the word itself, found the same way the cloze finds it (studied for study, a phrase
    /// with sth in the middle): "keep the project alive" marks keep and alive, not the project.
    private var keyTokens: Set<Int> {
        guard !highlight.isEmpty, let p = WordMatch.pattern(for: highlight),
              let re = try? NSRegularExpression(pattern: p, options: .caseInsensitive) else { return [] }
        let ns = sentence as NSString
        guard let m = re.firstMatch(in: sentence, range: NSRange(location: 0, length: ns.length)) else { return [] }
        let gaps = (1..<max(1, m.numberOfRanges)).map { m.range(at: $0) }.filter { $0.location != NSNotFound }
        var keys = Set<Int>(), at = 0
        for (i, raw) in sentence.split(separator: " ").enumerated() {
            let r = ns.range(of: String(raw), range: NSRange(location: at, length: ns.length - at))
            at = r.location + r.length
            if NSIntersectionRange(r, m.range).length > 0, !gaps.contains(where: { NSIntersectionRange(r, $0).length > 0 }) { keys.insert(i) }
        }
        return keys
    }

    private var attributed: AttributedString {
        var out = AttributedString()
        let keys = keyTokens
        for (i, t) in tokens.enumerated() {
            if i > 0 { out += AttributedString(" ") }
            let isKey = keys.contains(i)
            var run = AttributedString(t.text)
            if !t.word.isEmpty { run.link = URL(string: "juango-word://word/\(i)") }
            run[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self] = .themeAccent
            run[AttributeScopes.SwiftUIAttributes.UnderlineStyleAttribute.self] =
                Text.LineStyle(pattern: isKey ? .solid : .dot, color: .themeAccent.opacity(isKey ? 0.9 : 0.35))
            if isKey { run.inlinePresentationIntent = .stronglyEmphasized }
            out += run
        }
        return out
    }
}

struct SpeakButton: View {
    let text: String
    /// 讀音（不含斜線）；對照字用資料庫的 ipa_us
    var ipa: String? = nil
    var body: some View {
        Button { Speech.say(text, ipa: ipa) } label: { LIcon("speaker.wave.2.fill") }.accessibilityLabel("念出來")
            .buttonStyle(.press)
            .foregroundStyle(.tint)
    }
}

struct Chip: View {
    let text: String
    var body: some View {
        Text(text).font(.app(.subheadline, .semibold))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: Radius.md, style: .continuous).fill(Color.primary.opacity(0.06)))
    }
}

/// Identifiable wrapper so a looked-up term can drive `.sheet(item:)`.
/// `preset`: 對照字選定的意思（確認單字直接用它，不再查內建字庫）
struct LookupTerm: Identifiable { let term: String; var preset: DictEntry? = nil; var id: String { term + (preset?.sense ?? "") } }

// MARK: - Confirm word sheet

/// "確認單字": shows a term with IPA and meanings; add to My Words / another list / edit details.
/// 詞性小標籤（n.、v.、adj. …），字庫與相似字詞用，一眼看出是哪種詞性
struct PosChip: View {
    let text: String
    var body: some View {
        if !text.trimmingCharacters(in: .whitespaces).isEmpty {
            Text(text).font(.app(.caption2, .bold)).foregroundStyle(Color.themeAccent)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.themeAccent.opacity(0.12)))
                .fixedSize()
        }
    }
}

struct WordConfirmSheet: View {
    let term: String
    var destination: WordList? = nil
    var preset: DictEntry? = nil
    var onAdded: ((Word) -> Void)? = nil

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var entry: DictEntry?
    @State private var chosen: [String] = []
    @State private var translating = false
    /// Apple 翻譯支援，但手機還沒下載英文／繁體中文
    @State private var needsLanguages = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var aiSource: String?
    /// 查不到時，拼字只差一個字母的內建字
    @State private var spelling: String?
    @State private var showLists = false
    @State private var showEdit = false
    @State private var saved: Word?
    @State private var detent = PresentationDetent.height(500)   // 點太快時系統會把它撐成全螢幕：每次開都從半高開始
    @AppStorage("ownBar") private var ownBar = true

    var body: some View {
        NavigationStack {
            page
                .navigationTitle("確認單字")
                .navigationBarTitleDisplayMode(.inline)
                .ownLeadingButton(icon: "xmark", label: "關閉") { dismiss() }
                .toolbar { if !ownBar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } } } }
                .containerBackground(.clear, for: .navigation)
        }
        // on the stack, not the page inside it: there the half height was ignored and the sheet filled the screen
        .presentationDetents([.height(500), .large], selection: $detent).calmSheet()
        .onAppear { detent = .height(500) }
    }

    @ViewBuilder private var page: some View {
        VStack(spacing: 18) {
            Text(entry?.w ?? term).font(.app(size: 40, .semibold)).minimumScaleFactor(0.5).lineLimit(1)
            if let spelling, Dictionary_.lookup(term) == nil {
                Text("您是否要查詢「\(spelling)」？").font(.app(.footnote)).foregroundStyle(.textSecondary)
            }
            HStack(spacing: 10) {
                if let ipa = entry?.ipa, !ipa.isEmpty { Text("/\(ipa)/").foregroundStyle(.textSecondary) }
                SpeakButton(text: entry?.w ?? term)
            }
            meaningPicker
            if let aiSource, !translating {
                Text("由 AI 產生（\(aiSource)），可能有誤").font(.app(.caption)).foregroundStyle(.textTertiary)
            }
            if needsLanguages, !translating, noMeaning {
                Text("下載「英文」與「繁體中文」後即可使用 Apple 翻譯：\n設定 › App › 翻譯 › 已下載的語言")
                    .font(.app(.footnote)).foregroundStyle(.textSecondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let saved, saved.inMyWords {
                Button { removeFromMyWords(saved) } label: { Text("取消加入") }
                    .buttonStyle(PillButtonStyle())
            } else {
                Button { add(myWords: true) } label: { Text(destination.map { "加入「\($0.name)」" } ?? "加入我的單字") }
                    .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
                    .disabled(entry == nil || translating || noMeaning)
            }
            Button { showLists = true } label: { Label("加入其他清單", pulso: "text.badge.plus") }
                .buttonStyle(PillButtonStyle())
                .disabled(entry == nil || noMeaning)
            Button { showEdit = true } label: { Label("編輯詳細資料", pulso: "square.and.pencil") }
                .buttonStyle(PillButtonStyle())
                .disabled(entry == nil)
        }
        .padding(22)
        .task { await load() }
        .onChange(of: scenePhase) { _, now in
            if now == .active, needsLanguages, !translating, noMeaning { Task { await appleTranslate() } }
        }
        .sheet(isPresented: $showLists) {
            AddToListSheet { list in
                if let entry { saved = Library.add(entry, meanings: chosen, to: list, myWords: saved?.inMyWords ?? false, in: ctx) ?? saved }
            }
        }
        .sheet(isPresented: $showEdit) {
            if let entry {
                EditWordSheet(entry: entry, selected: chosen) { e, m in
                    self.entry = e; chosen = m
                }
            }
        }
    }

    /// nothing to learn yet: fill one in with 編輯詳細資料 first
    private var noMeaning: Bool { chosen.allSatisfy(\.isEmpty) }

    @ViewBuilder private var meaningPicker: some View {
        if translating {
            ProgressView("正在翻譯…")
        } else if let entry, !entry.pos.isEmpty, entry.zh.count <= 1, let m = chosen.first {
            Text("\(entry.pos) \(m)").font(.app(.title3, .semibold)).foregroundStyle(.textSecondary)
        } else if let entry, entry.zh.count > 1 {
            AppPopMenu(centered: true) {   // 按鈕在正中間，選單也對著它置中（和「為你精選」一樣）
                ForEach(entry.zh, id: \.self) { m in
                    AppMenuRow(title: m, on: chosen.first == m) { chosen = [m] + entry.zh.filter { $0 != m } }
                }
                AppMenuRow(title: "選擇多個意思…", icon: "checklist") { showEdit = true }
            } label: {
                HStack(spacing: 4) { Text((aiSource != nil && !entry.pos.isEmpty ? entry.pos + " " : "") + (chosen.first ?? entry.zh[0])); LIcon("chevron.up.chevron.down").font(.app(.caption)) }
                    .font(.app(.subheadline, .semibold))
                    .foregroundStyle(.themeAccent)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .outlinedHardShadow(radius: 18)
            }
            .buttonStyle(.pressCard)
        } else {
            Text(chosen.first ?? "查無解釋，可自行編輯")
                .font(.app(.title3, .semibold)).foregroundStyle(.textSecondary)
        }
    }

    private func load() async {
        DevLog.add("translate", "\(term): 打開確認單字")
        await DevLog.settings("確認單字")
        saved = Library.word(term, in: ctx)
        if let preset {
            entry = preset; chosen = preset.zh
            return
        }
        if let saved {
            entry = DictEntry(w: saved.term, ipa: saved.ipa, pos: saved.pos, zh: saved.meanings, def: saved.definition,
                              ex: saved.example, exZh: saved.exampleZh, lv: saved.cefr)
            chosen = saved.meanings
        } else if let e = Dictionary_.lookup(term) {
            entry = e; chosen = e.zh
        } else {
            entry = .custom(term, meaning: "")
            spelling = Dictionary_.nearSpelling(term)
            translating = true
            // AI (the user's API / Apple Intelligence, when turned on) gives part of speech + several meanings; Apple Translation is the fallback
            let translator = WordTranslator.shared
            DevLog.add("translate", "\(term): AI \(translator.providerName)")
            if let r = await translator.translate(term) {
                DevLog.add("translate", "\(term): AI ok")
                entry = r.entry(for: term); chosen = r.meanings; aiSource = r.source ?? "AI"
                translating = false
            } else if translator.unknown.contains(term.lowercased()) {
                translating = false   // not a word: no made-up meaning, and no Apple Translation spelling it out
            } else {
                await appleTranslate()
            }
        }
    }

    /// Only with the English→Chinese files already on the device, and never through .translationTask: its download
    /// sheet crashes iOS 27.2.1 (_UISceneHostingController _setSheetConfiguration: unrecognized selector, TestFlight
    /// 1.1.0 (11) on an iPhone 12). A session on installed languages shows no UI; without them the page says where to
    /// download them, and this runs again when the user comes back.
    private func appleTranslate() async {
        translating = true
        defer { translating = false }
        let from = Locale.Language(identifier: "en"), to = Locale.Language(identifier: "zh-Hant")
        let status = await LanguageAvailability().status(from: from, to: to)
        DevLog.add("translate", "\(term): Apple 翻譯語言包 \(status)")
        needsLanguages = status == .supported
        guard status == .installed else { return }
        DevLog.add("translate", "\(term): Apple 翻譯開始")
        guard let r = try? await TranslationSession(installedSource: from, target: to).translate(term) else {
            DevLog.add("translate", "\(term): Apple 翻譯失敗"); return
        }
        DevLog.add("translate", "\(term): Apple 翻譯完成")
        let m = r.targetText.trimmingCharacters(in: .whitespaces)
        entry = .custom(term, meaning: m)
        chosen = m.isEmpty ? [] : [m]
    }

    private func add(myWords: Bool) {
        guard let entry else { return }
        guard let w = Library.add(entry, meanings: chosen, to: destination, myWords: myWords, in: ctx) else { return }
        saved = w
        onAdded?(w)
        dismiss()
    }

    private func removeFromMyWords(_ w: Word) {
        if w.lists.isEmpty && !w.favorite { Library.remove(w, in: ctx); saved = nil } else { Library.unfile(w, from: nil); try? ctx.save() }
    }
}

// MARK: - Add to list sheet

/// 「加入到：我的單字」：拍照掃描、匯入文字時選存到哪個清單，也可以當場建立一個
struct DestinationRow: View {
    @Binding var list: WordList?   // nil 是我的單字
    @State private var choosing = false

    var body: some View {
        Button { choosing = true } label: {
            HStack(spacing: 10) {
                LIcon(list == nil ? "tray.full.fill" : "list.bullet.rectangle").foregroundStyle(Color.themeAccent)
                Text("加入到").foregroundStyle(.primary)
                Spacer()
                Text(list?.name ?? "我的單字").foregroundStyle(.textSecondary).lineLimit(1)
                LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
            }
            .padding(.vertical, 6).contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .sheet(isPresented: $choosing) { AddToListSheet(title: "加入到", current: .some(list)) { list = $0 } }
    }
}

/// 選單版的「存到哪裡」：資料夾一層一層點進去，選到清單才關。打開時停在目前選的清單那一層
struct DestinationChoices: View {
    @Binding var list: WordList?   // nil 是我的單字
    @Query(sort: \WordList.createdAt) private var lists: [WordList]
    @State private var path: String

    init(list: Binding<WordList?>) {
        _list = list
        _path = State(initialValue: list.wrappedValue?.folder ?? "")
    }

    var body: some View {
        let folders = Folders.shared.children(of: path, lists), here = lists.filter { $0.folder == path }
        Group {
            if path.isEmpty {
                AppMenuRow(title: "我的單字", on: list == nil) { list = nil }
            } else {
                AppMenuRow(title: Folders.name(path), subtitle: "返回上一層", icon: "chevron.left", closes: false) { path = Folders.parent(path) }
                Divider()
            }
            ForEach(folders, id: \.self) { f in
                AppMenuRow(title: Folders.name(f), icon: "folder", closes: false, more: true) { path = f }
            }
            ForEach(here) { l in
                AppMenuRow(title: l.name, on: l == list) { list = l }
            }
            if !path.isEmpty, folders.isEmpty, here.isEmpty { AppMenuHeader("此資料夾沒有清單") }
        }
        // 換一層就是新的列，滑動選取記的才是這一層的動作
        .id(path)
    }
}

struct AddToListSheet: View {
    var title: String
    /// 選「加入到哪裡」時目前選的清單（打勾，.some(nil) 是我的單字）；新建立的清單直接選起來
    var current: WordList??
    var onPick: (WordList?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var stack: [FolderRoute]
    @AppStorage("ownBar") private var ownBar = true

    init(title: String = "加入其他清單", current: WordList?? = nil, onPick: @escaping (WordList?) -> Void) {
        self.title = title; self.current = current; self.onPick = onPick
        // 從目前選的清單那一層開始，按返回可以一層一層往上
        var path = (current ?? nil)?.folder ?? "", up: [FolderRoute] = []
        while !path.isEmpty { up.insert(FolderRoute(path: path), at: 0); path = Folders.parent(path) }
        _stack = State(initialValue: up)
    }

    var body: some View {
        NavigationStack(path: $stack) {
            AddToListLevel(path: "", title: title, current: current) { onPick($0); dismiss() }
                .ownLeadingButton(icon: "xmark", label: "關閉") { dismiss() }
                .toolbar {
                    if !ownBar { ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } } }
                }
                .navigationDestination(for: FolderRoute.self) { r in
                    AddToListLevel(path: r.path, title: Folders.name(r.path), current: current) { onPick($0); dismiss() }
                }
        }
    }
}

/// 一層資料夾：裡面的資料夾可以再點進去，新清單建立在這一層
private struct AddToListLevel: View {
    let path: String
    let title: String
    let current: WordList??
    let pick: (WordList?) -> Void
    @Environment(\.modelContext) private var ctx
    @Query(sort: \WordList.createdAt) private var lists: [WordList]
    @State private var newName = ""
    @State private var creating = false
    @State private var search = ""

    /// 有打字就從這一層往下全部找，沒打字只列這一層
    private var shown: [WordList] {
        search.isEmpty ? lists.filter { $0.folder == path }
            : lists.filter { (path.isEmpty || Folders.contains(path, $0.folder)) && $0.name.localizedCaseInsensitiveContains(search) }
    }

    @ViewBuilder private func check(_ l: WordList?) -> some View {
        if let current, current?.persistentModelID == l?.persistentModelID { LIcon("checkmark").foregroundStyle(Color.themeAccent) }
    }

    var body: some View {
        let folders = search.isEmpty ? Folders.shared.children(of: path, lists) : [], shown = shown
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SearchRow(text: $search, prompt: "搜尋清單", inList: false)
                SectionBox {
                    Button { creating = true } label: {
                        HStack {
                            Label { Text("建立新清單").foregroundStyle(Color.themeAccent) } icon: { LIcon("plus.circle.fill").foregroundStyle(Color.themeAccent) }
                                .font(.app(.headline))
                            Spacer()
                        }
                        .sectionRow().contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                }
                if path.isEmpty || !folders.isEmpty || !shown.isEmpty {
                    SectionBox(horizontalPadding: 0) {
                        VStack(spacing: 0) {
                            if path.isEmpty {
                                Button { pick(nil) } label: {
                                    HStack {
                                        Label { Text("我的單字").foregroundStyle(.primary) } icon: { LIcon("tray.full.fill").foregroundStyle(Color.themeAccent) }
                                        Spacer()
                                        check(nil)
                                    }
                                    .padding(.horizontal, 16).sectionRow().contentShape(Rectangle())
                                }
                                .buttonStyle(.press)
                            }
                            ForEach(folders, id: \.self) { f in
                                if !path.isEmpty, f == folders.first {} else { Divider().padding(.horizontal, 16) }
                                NavigationLink(value: FolderRoute(path: f)) {
                                    HStack {
                                        Label { Text(Folders.name(f)).foregroundStyle(.primary) } icon: { LIcon("folder.fill").foregroundStyle(Color.themeAccent) }
                                        Spacer()
                                        Text("\(Folders.shared.count(in: f, lists))").foregroundStyle(.textSecondary).monospacedDigit()
                                        LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                                    }
                                    .padding(.horizontal, 16).sectionRow().contentShape(Rectangle())
                                }
                                .buttonStyle(.press)
                            }
                            ForEach(shown) { l in
                                if !path.isEmpty, folders.isEmpty, l == shown.first {} else { Divider().padding(.horizontal, 16) }
                                SwipeToDeleteRow(edgeInset: 16, onTap: { pick(l) }, onDelete: { Library.remove([l], in: ctx) }) {
                                    LabeledContent {
                                        HStack(spacing: 8) { Text("\(l.words.count)").foregroundStyle(.textSecondary).monospacedDigit(); check(l) }
                                    } label: {
                                        Label {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(l.name).foregroundStyle(.primary)
                                                if l.folder != path { Text(Folders.display(l.folder)).font(.app(.caption)).foregroundStyle(.textSecondary) }
                                            }
                                        } icon: { LIcon("list.bullet.rectangle").foregroundStyle(Color.themeAccent) }
                                    }
                                    .sectionRow()
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .systemSwipeContainer()
        .themedBackground()
        .foregroundStyle(.primary)
        .scrollDismissesKeyboard(.immediately)
        .navigationTitle(title)
        .appAlert("建立新清單", isPresented: $creating) {
            TextField("清單名稱", text: $newName)
            Button("建立") {
                let n = newName.trimmingCharacters(in: .whitespaces)
                newName = ""
                guard WordList.isNewName(n, in: ctx) else { return }
                let l = WordList(name: n)
                ctx.insert(l)
                if !path.isEmpty { Folders.shared.move(l, to: path) }
                try? ctx.save()
                if current != nil { pick(l) }
            }
            .disabled(!WordList.isNewName(newName, in: ctx))
            Button("取消", role: .cancel) { newName = "" }
        }
    }
}

// MARK: - Edit word details

struct EditWordSheet: View {
    @State var entry: DictEntry
    @State var selected: [String]
    var onSave: (DictEntry, [String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var custom = ""
    @AppStorage("ownBar") private var ownBar = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SectionBox(header: "單字") {
                        TextField("單字", text: $entry.w).font(.app(.title3, .bold)).textInputAutocapitalization(.never)
                            .sectionRow()
                    }
                    SectionBox(header: "選擇要保留的意思") {
                        VStack(spacing: 0) {
                            ForEach(Array(entry.zh.enumerated()), id: \.offset) { i, m in
                                if i > 0 { Divider() }
                                Button { toggle(m) } label: {
                                    HStack {
                                        LIcon(selected.contains(m) ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(selected.contains(m) ? Color.themeAccent : .secondary).font(.app(.title3))
                                        VStack(alignment: .leading) {
                                            Text(m).font(.app(.headline))
                                            if !entry.pos.isEmpty { Text(entry.pos).font(.app(.caption)).foregroundStyle(.textSecondary) }
                                        }
                                        Spacer()
                                        if i == 0 { Text("最常用").font(.app(.caption)).foregroundStyle(.textSecondary) }
                                    }
                                    .sectionRow()
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.press)
                                .foregroundStyle(.primary)
                            }
                            if !entry.zh.isEmpty { Divider() }
                            HStack {
                                TextField("新增自訂意思", text: $custom)
                                Button { addCustom() } label: { LIcon("plus.circle.fill").font(.app(.title2)).foregroundStyle(Color.themeAccent) }
                                    .buttonStyle(.press)
                                    .accessibilityLabel("新增這個意思")
                                    .disabled(custom.trimmingCharacters(in: .whitespaces).isEmpty)
                            }
                            .sectionRow()
                        }
                    }
                    SectionBox(header: "詞性與音標") {
                        VStack(spacing: 0) {
                            TextField("詞性，如 n. / v. / adj.", text: $entry.pos).sectionRow()
                            Divider()
                            TextField("音標", text: $entry.ipa).sectionRow()
                        }
                    }
                    SectionBox(header: "英文解釋") {
                        TextField("Definition", text: $entry.def, axis: .vertical).sectionRow()
                    }
                    SectionBox(header: "例句") {
                        VStack(spacing: 0) {
                            TextField("English example", text: $entry.ex, axis: .vertical).sectionRow()
                            Divider()
                            TextField("中文翻譯", text: $entry.exZh, axis: .vertical).sectionRow()
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
            }
            .scrollDismissesKeyboard(.immediately)
            .themedBackground()
            .navigationTitle("確認單字").navigationBarTitleDisplayMode(.inline)
            .ownLeadingButton(icon: "xmark", label: "取消") { dismiss() }
            .ownBarItems(entry.w.trimmingCharacters(in: .whitespaces).isEmpty ? [] : [
                OwnBarButton(title: "完成", icon: "checkmark") {
                    entry.w = entry.w.lowercased().trimmingCharacters(in: .whitespaces)
                    onSave(entry, selected.isEmpty ? Array(entry.zh.prefix(1)) : selected)
                    dismiss()
                }
            ], back: false)
            .toolbar {
                if !ownBar {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") {
                            entry.w = entry.w.lowercased().trimmingCharacters(in: .whitespaces)
                            onSave(entry, selected.isEmpty ? Array(entry.zh.prefix(1)) : selected)
                            dismiss()
                        }.disabled(entry.w.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
        }
    }

    private func toggle(_ m: String) {
        if let i = selected.firstIndex(of: m) { selected.remove(at: i) } else { selected.append(m) }
    }
    private func addCustom() {
        let m = custom.trimmingCharacters(in: .whitespaces)
        guard !m.isEmpty else { return }
        entry.zh.append(m); selected.append(m); custom = ""
    }
}

// MARK: - Mastery ladder

/// Level names used across JuanGo (0 = not studied yet).
let levelNames = ["未學", "初見", "認得", "熟悉", "穩固", "精通"]

/// Six steps from 未學 to 精通; each column's height shows how many words sit on that step.
struct MasteryCard: View {
    let distribution: [Int]
    /// false inside a List section (the section is the card).
    var boxed = true
    @State private var showInfo = false

    var body: some View {
        Group {
            if boxed { ladder.card() } else { ladder }
        }
        .appAlert("熟練階梯", isPresented: $showInfo) {
            Button("好") {}
        } message: {
            Text("答「會」晉升一階，答「不會」退回一階。\n初見 翻卡片 → 認得 英翻中 → 熟悉 中翻英 → 穩固 克漏字 → 精通 拼單字。\n達到精通並再次答對，即視為完全掌握。")
        }
    }

    private var ladder: some View {
        let top = max(1, distribution.max() ?? 1)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("熟練階梯").font(.app(.headline, .bold))
                Spacer()
                Button { showInfo = true } label: { LIcon("questionmark.circle") }.accessibilityLabel("說明").buttonStyle(.press).foregroundStyle(Color.themeAccent)
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(0..<6, id: \.self) { i in
                    VStack(spacing: 6) {
                        Text("\(distribution[i])").font(.app(.caption, .bold)).monospacedDigit()
                        RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                            .fill(i == 0 ? Color.secondary.opacity(0.18) : Color.themeAccent.opacity(0.25 + Double(i) * 0.15))
                            .frame(height: 8 + 62 * CGFloat(distribution[i]) / CGFloat(top))
                        Text(levelNames[i]).font(.app(.caption2, .semibold)).foregroundStyle(.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(levelNames[i]) \(distribution[i]) 個")
                }
            }
        }
    }
}

/// Score ring for the end of a round: the share of first answers that were 會.
struct ScoreRing: View {
    let good: Int, unsure: Int, again: Int
    @State private var shown = false
    private let trackWidth: CGFloat = 18

    var body: some View {
        let total = max(1, good + unsure + again)
        let pct = Int((Double(good) / Double(total) * 100).rounded())
        let parts: [(Double, Color)] = [
            (Double(good), Grade.good.ring),
            (Double(unsure), Grade.unsure.ring),
            (Double(again), Grade.again.ring)
        ]
        ZStack {
            // Neo-Brutalist hard offset shadow under the ring track
            Circle()
                .stroke(Color.inkShadow, lineWidth: trackWidth + 2)
                .padding(trackWidth / 2)
                .offset(x: 1.5, y: 2)
            // Opaque backing + subtle track tint so shadow never bleeds through unfilled parts
            Circle()
                .stroke(Color.cardFill, lineWidth: trackWidth)
                .padding(trackWidth / 2)
            Circle()
                .stroke(Color.secondary.opacity(0.12), lineWidth: trackWidth)
                .padding(trackWidth / 2)
            // Segmented trim arcs
            ForEach(0..<3, id: \.self) { k in
                let start = parts.prefix(k).map(\.0).reduce(0, +) / Double(total)
                let end = start + parts[k].0 / Double(total)
                Circle()
                    .trim(from: start, to: shown ? end : start)
                    .stroke(parts[k].1, style: StrokeStyle(lineWidth: trackWidth, lineCap: .butt))
                    .padding(trackWidth / 2)
                    .rotationEffect(.degrees(-90))
            }
            // Outer and inner ink outlines framing the ring
            Circle()
                .strokeBorder(Color.inkOutline, lineWidth: 1.5)
            Circle()
                .strokeBorder(Color.inkOutline, lineWidth: 1.5)
                .padding(trackWidth)
            VStack(spacing: 1) {
                Text("\(pct)%")
                    .font(.app(size: 34, .bold))
                    .monospacedDigit()
                Text("首次即會")
                    .font(.app(.caption, .semibold))
                    .foregroundStyle(.textSecondary)
            }
        }
        .onAppear { withAnimation(.easeOut(duration: 0.85)) { shown = true } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("首次即會 \(pct)%：會 \(good) 個、不確定 \(unsure) 個、不會 \(again) 個")
    }
}

// MARK: - Menus and pickers in the app font
// The system's menus and compact date picker can't use the app font, so a menu is a list of the app's own
// rows in a Liquid Glass panel (LiquidGlass.swift) that grows out of the button. From the toolbar it's the
// system's popover instead: only the system can turn the toolbar's own glass into the menu.

/// A button whose pop-up is a list of `AppMenuRow`s: the app's replacement for `Menu`.
struct AppPopMenu<Items: View, Label: View>: View {
    var width: CGFloat = 260
    /// true closes the menu and keeps it shut (a drag that started on the button took over)
    var suppress = false
    /// the panel's middle sits on the button's middle instead of at its edge
    var centered = false
    @ViewBuilder let items: () -> Items
    @ViewBuilder let label: () -> Label
    @State private var open = false

    var body: some View {
        Button { if !suppress { open = true } } label: { label() }
            .modifier(AppMenu(open: $open, width: width, centered: centered, items: items))
            .onChange(of: suppress) { _, now in if now { open = false } }
    }
}

extension View {
    /// Long press for a pop-up of `AppMenuRow`s: the app's replacement for `.contextMenu`.
    func appContextMenu<Items: View>(onOpen: @escaping () -> Void = {}, @ViewBuilder items: @escaping () -> Items) -> some View {
        modifier(AppContextMenu(onOpen: onOpen, items: items))
    }
}

private struct AppContextMenu<Items: View>: ViewModifier {
    let onOpen: () -> Void
    let items: () -> Items
    @State private var open = false
    @State private var anchor = AppMenuAnchor()

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { anchor.item = $0 }
            .accessibilityAction(named: "更多選項") { anchor.touch = nil; onOpen(); open = true }
            .modifier(AppMenu(open: $open, anchor: anchor, atTouch: true, onOpen: onOpen, items: items))
    }
}

/// UIKit's long press: it cancels the tap underneath and leaves scrolling alone. The finger can go on
/// to slide onto a row of the menu and let go there.
private struct AppLongPress: UIGestureRecognizerRepresentable {
    var duration = 0.5
    let began: (CGPoint) -> Void
    let moved: (CGPoint) -> Void
    let ended: (CGPoint) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let r = UILongPressGestureRecognizer()
        r.minimumPressDuration = duration
        return r
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        // not location(in: nil): on iPhone Duo's inner screen held upright that came back turned half way round
        let p = context.converter.location(in: .global)
        switch recognizer.state {
        case .began: began(p)
        case .changed: moved(p)
        case .ended: ended(p)
        default: break
        }
    }
}

/// Where the menu grows from, in window coordinates.
@MainActor private final class AppMenuAnchor {
    weak var view: UIView?
    var touch: CGPoint?
    /// the long-pressed item, in window coordinates
    var item: CGRect?
    /// nil when the view isn't where it looks (a toolbar button's label has no place of its own in the window)
    var frame: CGRect? {
        guard let view, view.window != nil, view.bounds.width > 0, view.bounds.height > 0 else { return nil }
        return view.convert(view.bounds, to: nil)
    }
}

/// Remembers where the window was last touched, without taking the touch from anyone.
private final class AppLastTouch: UIGestureRecognizer, UIGestureRecognizerDelegate {
    static var point = CGPoint.zero

    static func install() {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows where window.gestureRecognizers?.contains(where: { $0 is AppLastTouch }) != true {
                let r = AppLastTouch(target: nil, action: nil)
                r.cancelsTouchesInView = false
                r.delaysTouchesEnded = false
                r.delegate = r
                window.addGestureRecognizer(r)
            }
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let t = touches.first { Self.point = t.location(in: nil) }
        state = .failed
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

/// Whether the last touch was in a navigation bar or a toolbar, whatever the button's label is made of.
/// The side toolbar is only known by its glass's UIKit class name; if a later iOS renames it, the custom panel shows instead.
@MainActor private func appInToolbar(at point: CGPoint) -> Bool {
    let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    var view = window?.hitTest(point, with: nil)
    while let v = view {
        if v is UINavigationBar || v is UIToolbar || (String(describing: type(of: v)).contains("GlassInteractionView") && v.bounds.height < 80) { return true }
        view = v.superview
    }
    return false
}

@MainActor private func appPicture(of rect: CGRect) -> UIImage? {
    guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first,
          rect.width > 0, rect.height > 0 else { return nil }
    return UIGraphicsImageRenderer(bounds: rect).image { _ in
        window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
    }
}

private struct AppMenuProbe: UIViewRepresentable {
    let anchor: AppMenuAnchor

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.isUserInteractionEnabled = false
        anchor.view = v
        return v
    }

    func updateUIView(_ v: UIView, context: Context) { anchor.view = v }
}

/// What to do once a menu or an alert is gone.
@MainActor private final class AppAfterClose {
    var then: (() -> Void)?
}

/// Shows the menu's panel over everything, growing out of the view this is on (or out of the finger).
private struct OptionalGesture<G: UIGestureRecognizerRepresentable>: ViewModifier {
    var on: Bool
    var g: G
    @ViewBuilder func body(content: Content) -> some View {
        if on { content.gesture(g) } else { content }
    }
}

extension View {
    /// 不用長按，由程式開關的選單（教學用）
    func appMenuOpen<Items: View>(_ open: Binding<Bool>, width: CGFloat = 260, side: Int = 1, @ViewBuilder items: @escaping () -> Items) -> some View {
        modifier(AppMenu(open: open, gesture: false, side: side, width: width, items: items))
    }
}

private struct AppMenu<Items: View>: ViewModifier {
    @Binding var open: Bool
    var gesture = true
    var side = 0
    var anchor: AppMenuAnchor? = nil
    var atTouch = false
    var width: CGFloat = 260
    var centered = false
    var onOpen: () -> Void = {}
    let items: () -> Items
    @State private var own = AppMenuAnchor()
    @State private var model = LiquidMenuModel()
    @State private var cover = false
    @State private var system = false
    @State private var after = AppAfterClose()
    @State private var moved = false
    @State private var start = CGPoint.zero
    /// 彈出視窗和全螢幕蓋層只在選單開著時才掛上：一頁 60 列各帶一組，每次有 sheet 開關都要跟著重算，關掉後會卡一下
    @State private var attached = false

    private var place: AppMenuAnchor { anchor ?? own }

    func body(content: Content) -> some View {
        content
            .background(AppMenuProbe(anchor: place))
            .onAppear { AppLastTouch.install() }
            .modifier(OptionalGesture(on: gesture, g: AppLongPress(duration: atTouch ? 0.5 : 0.25) { p in
                start = p
                moved = false
                place.touch = p
                if atTouch { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
                onOpen()
                open = true
            } moved: { p in
                if hypot(p.x - start.x, p.y - start.y) > 12 { moved = true }
                if moved { model.track(p) }
            } ended: { p in
                model.release(at: p, commit: moved)
            }))
            .onChange(of: open) { _, now in now ? show() : hide() }
            .onChange(of: system) { _, now in if !now { open = false } }
            .background {
                if attached {
                    Color.clear.allowsHitTesting(false)
                .popover(isPresented: $system) {
                    let list = VStack(alignment: .leading, spacing: 0, content: items).padding(.vertical, 8).frame(width: width)
                    ViewThatFits(in: .vertical) {
                        list
                        ScrollView { list }.scrollEdgeEffectHidden(true, for: .all).frame(width: width)
                    }
                    .font(.app(.body))
                    .foregroundStyle(.primary)
                    .environment(\.appMenuClose) { then in
                        after.then = then
                        open = false
                    }
                    .presentationCompactAdaptation(.popover)
                    .onDisappear(perform: finish)
                }
                .appOverlay(cover, takesKeyboard: false, onDismiss: finish) {
                    LiquidMenuPanel(model: model, close: { open = false }, maxWidth: width) {
                        VStack(alignment: .leading, spacing: 0, content: items)
                    }
                    .font(.app(.body))
                    .foregroundStyle(.primary)
                    .environment(\.appMenuModel, model)
                    .environment(\.appMenuClose) { then in
                        after.then = then
                        open = false
                    }
                    .background(MenuWindowGate(model: model))
                }
                }
            }
    }

    private func show() {
        if attached { present(); return }
        attached = true
        DispatchQueue.main.async { present() }
    }

    private func present() {
        let frame = atTouch ? nil : place.frame
        if !atTouch, appInToolbar(at: AppLastTouch.point) {
            system = true
            return
        }
        // the same object every time: the cover can still hold the one from before it was shown
        model.open = false
        model.closing = false
        model.rows = [:]
        model.preview = nil
        if atTouch, let item = place.item, let picture = appPicture(of: item.insetBy(dx: 2, dy: -2)) {
            // like the system's context menu: the pressed item lifts, and the menu has its place beside it
            model.preview = picture
            model.source = item.insetBy(dx: 2, dy: -2)
        } else if let frame {
            model.source = frame
        } else {
            // VoiceOver opens a long-press menu without a touch: the middle of the row then
            let p = atTouch ? place.touch ?? place.frame.map { CGPoint(x: $0.midX, y: $0.midY) } ?? AppLastTouch.point
                            : AppLastTouch.point
            model.source = CGRect(x: p.x - 22, y: p.y - 22, width: 44, height: 44)
        }
        model.side = side
        if centered, !atTouch {
            // 面板的中線對著按鈕的中線
            model.source = CGRect(x: model.source.midX - width / 2, y: model.source.minY, width: width, height: model.source.height)
        }
        withoutAnimation { cover = true }
    }

    private func hide() {
        system = false
        guard cover else { return }
        model.closing = true
        model.highlight = nil
        let closing = model
        withAnimation(.spring(duration: 0.3, bounce: 0.1)) {
            closing.open = false
        } completion: {
            if !open { withoutAnimation { cover = false } }
        }
    }

    private func finish() {
        open = false
        attached = false
        // a sheet or an alert can't come up before the menu is gone
        let then = after.then
        after.then = nil
        if let then { Task { then() } }
    }

    private func withoutAnimation(_ change: () -> Void) {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t, change)
    }
}

extension EnvironmentValues {
    /// Closes the menu a row is in, then runs the closure once it's gone.
    @Entry var appMenuClose: ((_ then: (() -> Void)?) -> Void)? = nil
    @Entry var appMenuModel: LiquidMenuModel? = nil
}

// MARK: - Alerts in the app font
// The system's alert can't use the app font. `appAlert` takes what `.alert` takes: a title, buttons and
// text fields, and a message.

extension View {
    func appAlert<A: View>(_ title: String, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> A) -> some View {
        modifier(AppAlert(title: title, isPresented: isPresented, actions: actions, message: { EmptyView() }))
    }

    func appAlert<A: View, M: View>(_ title: String, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> A,
                                    @ViewBuilder message: @escaping () -> M) -> some View {
        modifier(AppAlert(title: title, isPresented: isPresented, actions: actions, message: message))
    }

    func appAlert<T, A: View, M: View>(_ title: String, isPresented: Binding<Bool>, presenting data: T?,
                                       @ViewBuilder actions: @escaping (T) -> A,
                                       @ViewBuilder message: @escaping (T) -> M) -> some View {
        appAlert(title, isPresented: isPresented) {
            if let data { actions(data) }
        } message: {
            if let data { message(data) }
        }
    }
}

private struct AppAlert<A: View, M: View>: ViewModifier {
    let title: String
    @Binding var isPresented: Bool
    let actions: () -> A
    let message: () -> M
    @State private var cover = false
    @State private var after = AppAfterClose()

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented, initial: true) { _, now in cover = now }
            .appOverlay(cover, onDismiss: finish) {
                AppAlertScreen(title: title, actions: actions, message: message) { then in
                    after.then = then
                    cover = false
                }
            }
    }

    /// The button's action runs once the card is gone, and before the caller hears that it closed, so the
    /// action still sees what was being asked about.
    private func finish() {
        guard let then = after.then else { return }
        after.then = nil
        Task { then(); isPresented = false }
    }
}

private struct AppAlertScreen<A: View, M: View>: View {
    let title: String
    let actions: () -> A
    let message: () -> M
    let close: (@escaping () -> Void) -> Void
    @State private var shown = false
    @State private var leaving = false
    /// 按鈕的停用狀態看的是呼叫端的 @State，另一個視窗不會自己收到通知：打字時重畫一次
    @State private var typed = 0

    var body: some View {
        let _ = typed
        let card = VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.app(.headline))
                VStack(alignment: .leading, spacing: 4, content: message).font(.app(.subheadline)).foregroundStyle(.textSecondary)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8).padding(.top, 4)
            Group(subviews: actions()) { items in
                AppAlertStack {
                    items
                    if items.isEmpty { Button("好") {} }
                }
            }
            .textFieldStyle(AppAlertField())
            .buttonStyle(AppAlertButton(close: leave))
        }
        .padding(.top, 8)   // the title keeps its distance from the rounder top
        .padding(AppAlertMetrics.padding)
        // concentric corners: the card's radius is the buttons' radius plus the space around them
        let corner = AppAlertMetrics.button / 2 + AppAlertMetrics.padding
        ZStack {
            AppAlertShade(shown: shown)
            ViewThatFits(in: .vertical) {
                card
                ScrollView { card }
            }
            .frame(width: 300)
            .font(.app(.body))
            .outlinedHardShadow(radius: corner, fill: .cardFill)
            .scaleEffect(shown ? 1 : leaving ? 0.92 : 1.18)
            .opacity(shown ? 1 : 0)
            .padding(.vertical, 24)
        }
        .accessibilityAddTraits(.isModal)
        .onAppear { withAnimation(.spring(duration: 0.36, bounce: 0.22)) { shown = true } }
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidChangeNotification)) { _ in
            Task { typed += 1 }
        }
    }

    /// The card fades and settles back before its cover is taken away.
    private func leave(_ then: @escaping () -> Void) {
        guard !leaving else { return }
        leaving = true
        withAnimation(.easeIn(duration: 0.18)) { shown = false } completion: { close(then) }
    }
}

/// 視窗後面的黑色遮罩
struct AppAlertShade: View {
    let shown: Bool
    var body: some View {
        Color.black.opacity(shown ? 0.3 : 0).ignoresSafeArea()
    }
}

extension View {
    /// 蓋在獨立的最上層 UIWindow，不用 fullScreenCover：玻璃按下時變大小的手勢掛在整個視窗上，
    /// 同一個視窗裡的話，後面的按鈕照樣收得到（會動但不執行）。進退場動畫由內容自己做
    func appOverlay<V: View>(_ shown: Bool, takesKeyboard: Bool = true, onDismiss: @escaping () -> Void, @ViewBuilder content: @escaping () -> V) -> some View {
        background(AppOverlay(shown: shown, takesKeyboard: takesKeyboard, onDismiss: onDismiss, content: content))
    }
}

/// 疊層視窗：`passThrough` 時整個視窗不吃觸控（選單開始收起的那一刻起，手指直接落到底下的頁面）
final class AppOverlayWindow: UIWindow {
    var passThrough = false
    /// 選單不用打字，就不搶主視窗：搶了再還，系統會連被 sheet 蓋住的搜尋框焦點也一起恢復，鍵盤自己彈出來
    var takesKeyboard = true
    override var canBecomeKey: Bool { takesKeyboard }
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        passThrough ? nil : super.hitTest(point, with: event)
    }
}

/// 放在選單面板裡：選單收起時讓所在的疊層視窗讓出觸控，不然收起動畫期間（還要半秒左右）捲不動底下的清單
struct MenuWindowGate: View {
    let model: LiquidMenuModel
    var body: some View { Color.clear.allowsHitTesting(false).background(Setter(closing: model.closing)) }

    private struct Setter: UIViewRepresentable {
        let closing: Bool
        func makeUIView(context: Context) -> UIView { let v = UIView(); v.isUserInteractionEnabled = false; return v }
        func updateUIView(_ v: UIView, context: Context) {
            DispatchQueue.main.async { (v.window as? AppOverlayWindow)?.passThrough = closing }
        }
    }
}

private struct AppOverlay<V: View>: UIViewRepresentable {
    let shown: Bool
    let takesKeyboard: Bool
    let onDismiss: () -> Void
    let content: () -> V

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ view: Probe, context: Context) {
        view.onDismiss = onDismiss
        view.takesKeyboard = takesKeyboard
        // the other window starts with an empty environment: hand over the whole of this one
        view.root = shown ? AnyView(content().environment(\.self, context.environment)) : nil
        view.scheme = context.environment.colorScheme
        view.sync()
    }

    static func dismantleUIView(_ view: Probe, coordinator: ()) { view.close() }

    final class Probe: UIView {
        var root: AnyView?
        var onDismiss: () -> Void = {}
        var scheme = ColorScheme.light
        private var overlay: AppOverlayWindow?
        private weak var before: UIWindow?
        var takesKeyboard = true
        /// 打開前正在輸入的欄位（被 sheet 蓋住的不算），關掉後還給它
        private weak var typing: UIView?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            sync()
        }

        func sync() {
            guard let root else {
                if overlay != nil { close(); Task { self.onDismiss() } }
                return
            }
            if let host = overlay?.rootViewController as? UIHostingController<AnyView> {
                host.rootView = root
            } else if let scene = window?.windowScene {
                let host = UIHostingController(rootView: root)
                host.view.backgroundColor = .clear
                let w = AppOverlayWindow(windowScene: scene)
                w.windowLevel = .normal + 1
                w.accessibilityViewIsModal = true
                w.rootViewController = host
                before = scene.keyWindow
                typing = before?.activeField
                w.takesKeyboard = takesKeyboard
                if takesKeyboard {
                    w.makeKeyAndVisible()
                } else {
                    typing?.resignFirstResponder()   // 鍵盤在最上層，不收會蓋住選單
                    w.isHidden = false
                }
                overlay = w
            }
            overlay?.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
        }

        func close() {
            guard let w = overlay else { return }
            overlay = nil
            w.isHidden = true
            w.rootViewController = nil
            if takesKeyboard { before?.makeKey() }
            if let typing {
                typing.becomeFirstResponder()
            } else if takesKeyboard, let before {
                before.endEditing(true)
                DispatchQueue.main.async { if before.isKeyWindow { before.endEditing(true) } }
            }
        }
    }
}

private extension UIView {
    var firstResponder: UIView? {
        if isFirstResponder { return self }
        for v in subviews { if let r = v.firstResponder { return r } }
        return nil
    }
}

private extension UIWindow {
    /// 最上層頁面裡正在輸入的欄位；底下那頁的欄位可能還掛著焦點，但鍵盤早就收了，不算
    var activeField: UIView? {
        var top = rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top?.view.firstResponder
    }
}

private enum AppAlertMetrics {
    static let button: CGFloat = 48
    static let padding: CGFloat = 14
}

/// The same capsule as the buttons, so a field's corners follow the card's too.
/// The keyboard is up as soon as an alert that asks for text opens, as in the system's alert.
private struct AppAlertFocus: ViewModifier {
    @FocusState private var focused: Bool
    func body(content: Content) -> some View {
        content.focused($focused).task { focused = true }
    }
}

private struct AppAlertField: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .modifier(AppAlertFocus())
            .padding(.horizontal, 18)
            .frame(minHeight: AppAlertMetrics.button)
            .background(Capsule().fill(Color.primary.opacity(0.08)))
    }
}

private struct AppAlertButton: PrimitiveButtonStyle {
    let close: (@escaping () -> Void) -> Void

    func makeBody(configuration: Configuration) -> some View {
        let role = configuration.role
        let primary = role == nil || role == .confirm
        Button { close { configuration.trigger() } } label: {
            configuration.label
                .multilineTextAlignment(.center)
        }
        .buttonStyle(PillButtonStyle(
            fill: primary ? .themeAccent : .cardFill,
            foreground: role == .destructive ? .red : primary ? .onAccent : .themeAccent,
            height: AppAlertMetrics.button,
            glass: primary
        ))
    }
}

/// Buttons and fields in the order written: the main action first, cancel last.
private struct AppAlertStack: Layout {
    private let gap: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        return CGSize(width: width, height: heights.reduce(0, +) + gap * CGFloat(max(0, heights.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for v in subviews {
            let p = ProposedViewSize(width: bounds.width, height: nil)
            v.place(at: CGPoint(x: bounds.minX, y: y), proposal: p)
            y += v.sizeThatFits(p).height + gap
        }
    }
}

struct AppMenuHeader: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).font(.app(.footnote, .semibold)).foregroundStyle(.textSecondary)
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

struct AppMenuRow: View {
    let title: String
    var subtitle: String? = nil
    /// set for a row that does something rather than picks a value; shown where the checkmark goes
    var icon: String? = nil
    var on = false
    var destructive = false
    /// false for rows where more than one can be picked
    var closes = true
    /// 不留圖示欄，文字貼齊左邊
    var bare = false
    /// 點了會進到下一層（資料夾），右邊有箭頭
    var more = false
    let action: () -> Void
    @Environment(\.appMenuClose) private var close
    @Environment(\.appMenuModel) private var menu
    @State private var id = UUID()
    @State private var frame = CGRect.zero

    private func perform() {
        // an action waits for the menu to go; a choice shows at once
        if closes, icon != nil {
            close?(action)
        } else {
            action()
            if closes { close?(nil) }
        }
    }

    var body: some View {
        Button(action: perform) {
            HStack(spacing: 10) {
                if !bare {
                    LIcon(icon ?? "checkmark").font(.app(.subheadline, .semibold)).opacity(icon != nil || on ? 1 : 0).frame(width: 20)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.app(.body))
                    if let subtitle { Text(subtitle).font(.app(.caption)).foregroundStyle(.textSecondary) }
                }
                Spacer(minLength: 0)
                if more { LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary) }
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .foregroundStyle(destructive ? Color.red : Color.primary)
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(on ? .isSelected : [])
        .background {
            Capsule().fill(.primary.opacity(menu?.highlight == id ? 0.1 : 0)).padding(.horizontal, 8).padding(.vertical, 1)
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
        // the row's own values change (checkmarks), so register what it does now
        .onChange(of: frame) { menu?.rows[id] = (frame, perform) }
        .onDisappear { menu?.rows[id] = nil }
    }
}

/// One choice out of a few; picking closes the pop-up.
struct AppChoices<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(label: String, value: Value)]

    var body: some View {
        ForEach(options, id: \.value) { o in
            AppMenuRow(title: o.label, on: o.value == selection) { selection = o.value }
        }
    }
}

/// A list row that picks one value, with the whole row tappable.
struct AppMenuPicker<Value: Hashable>: View {
    let title: String
    var icon: String? = nil
    /// 還沒選的時候顯示的字
    var placeholder = ""
    @Binding var selection: Value
    let options: [(label: String, value: Value)]
    @State private var open = false

    private var current: String { options.first { $0.value == selection }?.label ?? placeholder }

    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 12) {
                if let icon {
                    Label { Text(title) } icon: { LIcon(icon).foregroundStyle(.tint) }
                } else {
                    Text(title)
                }
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Text(current).lineLimit(1)
                    LIcon("chevron.up.chevron.down").font(.app(.footnote, .medium))
                }
                .foregroundStyle(Color.secondary)
                // on the value, so the pop-over's arrow points there and covers none of the row
                .modifier(AppMenu(open: $open) { AppChoices(selection: $selection, options: options) })
            }
            .font(.app(.body))
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }
}

/// A list row for a date or a time. The value is in the app font; the calendar and wheels are iOS's own.
struct AppDateRow: View {
    let title: String
    @Binding var date: Date
    var earliest: Date = .distantPast
    var time = false
    @State private var open = false
    @AppStorage("ownBar") private var ownBar = true

    private var current: String {
        date.formatted(Date.FormatStyle(date: time ? .omitted : .long, time: time ? .shortened : .omitted, locale: .zh))
    }

    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 12) {
                Text(title)
                Spacer(minLength: 0)
                Text(current).lineLimit(1)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .outlinedHardShadow(radius: 16)
            }
            .font(.app(.body))
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressCard)
        // a short sheet: the calendar is too wide for a pop-up beside the row
        .sheet(isPresented: $open) {
            NavigationStack {
                Group {
                    if time {
                        DatePicker(title, selection: $date, displayedComponents: .hourAndMinute)
                            .datePickerStyle(.wheel)
                    } else {
                        DatePicker(title, selection: $date, in: earliest..., displayedComponents: .date)
                            .datePickerStyle(.graphical)
                    }
                }
                .labelsHidden()
                .tint(Color.themeAccent)
                .padding(.horizontal, 16)
                .frame(maxHeight: .infinity, alignment: .top)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .ownBarItems([OwnBarButton(title: "完成", icon: "checkmark") { open = false }], back: false)
                .toolbar { if !ownBar { ToolbarItem(placement: .confirmationAction) { Button(role: .confirm) { open = false } } } }
            }
            .presentationDetents([.height(time ? 320 : 480)]).calmSheet()
        }
    }
}
