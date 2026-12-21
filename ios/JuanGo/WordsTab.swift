import SwiftUI
import SwiftData

enum WordSort: String, CaseIterable { case newest = "最新加入", oldest = "最早加入", alpha = "A → Z", level = "熟練度", due = "下次複習" }

struct WordsTab: View {
    @Environment(\.modelContext) private var ctx
    @Query private var words: [Word]
    @Query(sort: \WordList.createdAt) private var lists: [WordList]
    @State private var segment = 0
    @State private var openBook: UUID?
    @State private var newBook = false
    @State private var shelfPaywall = false
    @State private var shelfHits: [ShelfHit] = []
    @State private var shelfLookup: LookupTerm?
    @State private var contentTop: CGFloat = 0
    @State private var search = ""
    @State private var sort = WordSort.newest
    @State private var selecting = false
    @State private var selection = Set<PersistentIdentifier>()
    @State private var confirmBulkDelete = false
    @State private var newList = false
    @State private var newListName = ""
    @State private var moveSheet = false
    @State private var newFolder = false
    @State private var editingList = ListEditing()
    @State private var debugWord: Word?
    @State private var openRoute: ListRoute?
    @State private var confirmMerge = false
    /// junk terms whose merge notice was turned down with 不用 (newline-separated)
    @AppStorage("dismissedDuplicates") private var dismissedDuplicates = ""
    /// worked out when words are added or removed, not on every redraw (each word's spelling gets cleaned)
    @State private var duplicates: [(junk: Word, keep: Word)] = []

    @AppStorage("ownBar") private var ownBar = true

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    SearchRow(text: $search, prompt: "搜尋英文或中文", inList: false)
                    segmentPicker
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { contentTop = $0 }
                    switch segment {
                    case 0: allWords
                    case 1: myLists
                    case 3: ShelfCovers(open: $openBook)
                    default: decks
                    }
                    if segment == 0, !selecting, !shelfHits.isEmpty { shelfSection }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .hingeCentered()
            }
            .scrollsToTopOnReselect(.words)
            .task(id: search) { shelfHits = ShelfHit.search(search) }
            .sheet(item: $shelfLookup) { WordConfirmSheet(term: $0.term) }
            .overlay {
                if segment == 0, !search.isEmpty, filtered.isEmpty, shelfHits.isEmpty, !words.isEmpty {
                    EmptyState("查無「\(search)」", icon: "magnifyingglass", message: "請至「新增」查詢字典單字。")
                }
            }
            .task(id: "\(words.count)|\(dismissedDuplicates)") { duplicates = scanDuplicates }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("字庫")
            .themedBackground(title: "字庫")
            .ownBarItems(segment == 0 ? [OwnBarButton(title: selecting ? "完成" : "選取", icon: selecting ? "checkmark" : "checklist") { selecting.toggle(); selection = [] }]
                         : segment == 3 ? [OwnBarButton(title: "新增書籍", icon: "plus") { addBook() }] : [],
                         menu: segment == 0 ? ("排序", "arrow.up.arrow.down") : nil, menuFirst: true, back: false) {
                AppChoices(selection: $sort, options: WordSort.allCases.map { ($0.rawValue, $0) })
            }
            .toolbar {
                if !ownBar { ToolbarItemGroup {
                    if segment == 3 { Button("新增書籍", pulso: "plus") { addBook() } }
                    if segment == 0 {
                        AppPopMenu {
                            AppChoices(selection: $sort, options: WordSort.allCases.map { ($0.rawValue, $0) })
                        } label: { Label("排序", pulso: "arrow.up.arrow.down") }
                    }
                    if segment == 0 {
                        Button(selecting ? "完成" : "選取", pulso: selecting ? "checkmark" : "checklist") {
                            selecting.toggle(); selection = []
                        }
                    }
                } }
            }
            // above the tab bar: a bottom toolbar here is drawn underneath it
            .safeAreaInset(edge: .bottom) {
                if selecting && !selection.isEmpty {
                    HStack {
                        Button("加入清單", pulso: "text.badge.plus") { moveSheet = true }
                            .buttonStyle(.glass)
                        Spacer()
                        Button("刪除 \(selection.count) 個", pulso: "trash", role: .destructive) { confirmBulkDelete = true }
                            .buttonStyle(.glass).tint(.red)
                    }
                    .font(.app(.body))
                    .controlSize(.large)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                }
            }
            .navigationDestination(for: Word.self) { WordDetailView(word: $0) }
            .navigationDestination(item: $openBook) { BookView(bookID: $0) }
            .sheet(isPresented: $newBook) { BookEditor(bookID: nil) }
            .sheet(isPresented: $shelfPaywall) { ProPaywall() }
            .appAlert("刪除 \(selection.count) 個單字？", isPresented: $confirmBulkDelete) {
                Button("刪除", role: .destructive) { deleteSelected() }
                Button("取消", role: .cancel) {}
            } message: { Text("這些單字的學習進度將一併刪除；每日練習紀錄會保留。") }
            .navigationDestination(item: $debugWord) { WordDetailView(word: $0) }
            .navigationDestination(item: $openRoute) { ListWordsView(route: $0) }
            .task {   // simulator testing: SIMCTL_CHILD_JUANGO_WORD=reduce opens that word's page
                if let t = ProcessInfo.processInfo.environment["JUANGO_WORD"] { debugWord = words.first { $0.term == t } }
                if let n = ProcessInfo.processInfo.environment["JUANGO_SEGMENT"].flatMap(Int.init) { segment = n }
                if let q = ProcessInfo.processInfo.environment["JUANGO_SEARCH"] { search = q }   // JUANGO_SEARCH=keep alive
                if let v = ProcessInfo.processInfo.environment["JUANGO_SORT"].flatMap(WordSort.init(rawValue:)) { sort = v }   // JUANGO_SORT=下次複習
            }
            .navigationDestination(for: ListRoute.self) { ListWordsView(route: $0) }
            .navigationDestination(for: FolderRoute.self) { FolderView(name: $0.name) }
            .sheet(isPresented: $newFolder) { FolderEditor(folder: nil) }
            .listEditing($editingList)
            .appAlert("建立新清單", isPresented: $newList) {
                TextField("清單名稱", text: $newListName)
                Button("建立") {
                    let n = newListName.trimmingCharacters(in: .whitespaces)
                    if WordList.isNewName(n, in: ctx) { ctx.insert(WordList(name: n)); try? ctx.save() }
                    newListName = ""
                }
                .disabled(!WordList.isNewName(newListName, in: ctx))
                Button("取消", role: .cancel) { newListName = "" }
            }
            .sheet(isPresented: $moveSheet) {
                AddToListSheet { list in
                    for w in words where selection.contains(w.persistentModelID) && WordQuota.admit(w, in: ctx) {
                        Library.file(w, in: list)
                    }
                    try? ctx.save(); selecting = false; selection = []
                }
            }
        }
    }

    /// Search also finds the words of the lessons on the 課文書架, saved or not.
    private var shelfSection: some View {
        SectionBox(header: "課文書架") {
            LazyVStack(spacing: 0) {
                ForEach(Array(shelfHits.enumerated()), id: \.element.id) { i, h in
                    if i > 0 { Divider() }
                    Button { shelfLookup = LookupTerm(term: h.term) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(h.term).font(.app(.headline)).foregroundStyle(.primary)
                                if !h.meaning.isEmpty { Text(h.meaning).font(.app(.subheadline)).foregroundStyle(.textSecondary).lineLimit(1) }
                                Text(h.place).font(.app(.caption)).foregroundStyle(.textTertiary)
                            }
                            Spacer()
                            LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func addBook() { if Shelf.shared.canAddBook { newBook = true } else { shelfPaywall = true } }

    // MARK: segments

    private var filtered: [Word] {
        var ws = words
        if !search.isEmpty {
            // every word typed has to appear, in any order: "keep alive" finds "keep sth alive"
            let parts = search.replacingOccurrences(of: "’", with: "'").split(separator: " ").map(String.init)
            ws = ws.filter { w in
                parts.allSatisfy { p in w.term.replacingOccurrences(of: "’", with: "'").localizedCaseInsensitiveContains(p) || w.meanings.contains { $0.contains(p) } }
            }
        }
        switch sort {
        case .newest: ws.sort { $0.addedAt > $1.addedAt }
        case .oldest: ws.sort { $0.addedAt < $1.addedAt }
        case .alpha: ws.sort { $0.term.localizedCaseInsensitiveCompare($1.term) == .orderedAscending }   // "Monday" among the m's
        case .level: ws.sort { ($0.srsLevel, $0.term) < ($1.srsLevel, $1.term) }
        case .due:   // soonest first; words not studied yet go last
            ws.sort { (a: Word, b: Word) -> Bool in
                (a.isNew ? 1 : 0, a.dueDate ?? .distantPast, a.term) < (b.isNew ? 1 : 0, b.dueDate ?? .distantPast, b.term)
            }
        }
        return ws
    }

    /// Words grouped by the day they were added, newest or oldest first (spelled out with explicit types:
    /// the inline version took the compiler most of a second to type-check).
    private var dayGroups: (days: [Date], words: [Date: [Word]]) {
        let newest = sort == .newest
        var byDay: [Date: [Word]] = [:]
        for w in filtered { byDay[Calendar.current.startOfDay(for: w.addedAt), default: []].append(w) }
        for (d, ws) in byDay {
            byDay[d] = ws.sorted { (a: Word, b: Word) -> Bool in newest ? a.addedAt > b.addedAt : a.addedAt < b.addedAt }
        }
        let days: [Date] = byDay.keys.sorted { (a: Date, b: Date) -> Bool in newest ? a > b : a < b }
        return (days, byDay)
    }

    /// 全部／清單／內建字庫, as a row of the list, right under the search field.
    private var segmentBinding: Binding<Int> {
        Binding(
            get: { segment },
            set: { new in
                guard new != segment else { return }
                segment = new
            }
        )
    }

    private var segmentPicker: some View {
        OutlinedSegmentedPicker(selection: segmentBinding, options: [
            (0, "全部 \(words.count)"),
            (1, "清單"),
            (3, "課文"),
            (2, "內建字庫"),
        ])
    }
    private var segmentRow: some View {
        Section { segmentPicker.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)) }
    }

    @ViewBuilder private var allWords: some View {
        if words.isEmpty {
            EmptyState("尚無單字", icon: "character.book.closed", message: "請至「新增」或「探索」收集第一個單字。")
                .padding(.vertical, 40)
        } else {
            let dups = search.isEmpty && !selecting ? duplicates : []
            if !dups.isEmpty { duplicateNotice(dups) }
            if sort == .newest || sort == .oldest {
                let groups = dayGroups
                ForEach(groups.days, id: \.self) { day in
                    let dayWords = groups.words[day] ?? []
                    SectionBox(header: dayLabel(day), horizontalPadding: 0) {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(dayWords.enumerated()), id: \.element.persistentModelID) { i, w in
                                if i > 0 { Divider().padding(.horizontal, 16) }
                                SwipeToDeleteRow(enabled: !selecting, edgeInset: 16,
                                                 onTap: { if selecting { toggleSel(w) } else { debugWord = w } },
                                                 onDelete: { Library.remove(w, in: ctx) }) {
                                    row(w)
                                }
                            }
                        }
                    }
                }
            } else {
                SectionBox(horizontalPadding: 0) {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(filtered.enumerated()), id: \.element.persistentModelID) { i, w in
                            if i > 0 { Divider().padding(.horizontal, 16) }
                            SwipeToDeleteRow(enabled: !selecting, edgeInset: 16,
                                             onTap: { if selecting { toggleSel(w) } else { debugWord = w } },
                                             onDelete: { Library.remove(w, in: ctx) }) {
                                row(w)
                            }
                        }
                    }
                }
            }
        }
    }

    /// Scanned words with phonetics glued on whose clean spelling is saved too ("accuracy takjoresi" beside "accuracy").
    private var scanDuplicates: [(junk: Word, keep: Word)] {
        let byTerm = Dictionary(words.map { ($0.term, $0) }, uniquingKeysWith: { a, _ in a })
        let dismissed = Set(dismissedDuplicates.split(separator: "\n").map(String.init))
        return words.compactMap { w in
            let clean = GlossaryParser.cleanTerm(w.term)
            guard clean != w.term, let keep = byTerm[clean], !dismissed.contains(w.term) else { return nil }
            return (w, keep)
        }
        .sorted { $0.junk.term < $1.junk.term }
    }

    private func duplicateNotice(_ dups: [(junk: Word, keep: Word)]) -> some View {
        SectionBox {
            VStack(alignment: .leading, spacing: 10) {
                Label("\(dups.count) 個因掃描時與音標相連而重複的單字", pulso: "doc.on.doc")
                    .font(.app(.headline)).foregroundStyle(.primary)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(dups, id: \.junk.persistentModelID) { d in
                        Text("\(d.junk.term) → \(d.keep.term)").font(.app(.subheadline)).foregroundStyle(.textSecondary)
                    }
                }
                HStack(spacing: 10) {
                Button("不用") {
                    withAnimation { dismissedDuplicates = (dismissedDuplicates.split(separator: "\n").map(String.init) + dups.map(\.junk.term)).joined(separator: "\n") }
                }
                .buttonStyle(PillButtonStyle(foreground: .themeAccent, height: 44))
                .frame(maxWidth: 110)
                Button("合併至正確的單字") { confirmMerge = true }
                    .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, height: 44, glass: true))
                    // on the button, so the confirmation points at it rather than at the top of the screen
                    .appAlert("合併 \(dups.count) 個重複字？", isPresented: $confirmMerge) {
                        Button("合併並刪除重複的 \(dups.count) 筆", role: .destructive) { merge(dups) }
                        Button("取消", role: .cancel) {}
                    } message: {
                        Text("清單、收藏、中文意思與練習紀錄將移至正確的單字，並刪除與音標相連的項目。")
                    }
                }
            }
            .padding(.vertical, 6)
        }
    }

    private func merge(_ dups: [(junk: Word, keep: Word)]) {
        for (junk, keep) in dups {
            if junk.inMyWords { Library.file(keep, in: nil) }
            if junk.favorite { Library.setFavorite(keep, true, in: ctx) }
            for l in junk.lists { Library.file(keep, in: l) }
            for m in junk.meanings where !keep.meanings.contains(m) { keep.meanings.append(m) }
            if junk.srsLevel > keep.srsLevel {
                keep.srsLevel = junk.srsLevel; keep.dueDate = junk.dueDate; keep.lastReviewed = junk.lastReviewed
            }
            keep.reviewCount += junk.reviewCount
            let old = junk.term, new = keep.term
            for log in (try? ctx.fetch(FetchDescriptor<ReviewLog>(predicate: #Predicate { $0.term == old }))) ?? [] { log.term = new }
            Library.remove(junk, in: ctx)
        }
        try? ctx.save()
    }

    @ViewBuilder private func row(_ w: Word) -> some View {
        if w.isLive { liveRow(w) }
    }

    private func liveRow(_ w: Word) -> some View {
        HStack {
            if selecting {
                LIcon(selection.contains(w.persistentModelID) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selection.contains(w.persistentModelID) ? Color.themeAccent : .secondary)
            }
            // Five-step level bar on the left edge.
            VStack(spacing: 2) {
                ForEach((1...5).reversed(), id: \.self) { k in
                    RoundedRectangle(cornerRadius: 1).fill(k <= w.srsLevel ? Color.themeAccent : Color.secondary.opacity(0.18)).frame(width: 4, height: 5)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) { Text(w.term).font(.app(.headline, .bold)).foregroundStyle(.primary); PosChip(text: w.pos) }
                if AppSettings.shared.listShowMeaning {
                    Text(w.meaningLine).font(.app(.subheadline)).foregroundStyle(.textSecondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if w.favorite { LIcon("heart.fill").font(.app(.caption)).foregroundStyle(Color.themeAccent).accessibilityLabel("喜歡") }
            // sorted by 下次複習, the row says when rather than the level
            Text(sort == .due && !w.isNew ? w.dueDate.map(dueText) ?? "已到期" : levelNames[max(0, min(5, w.srsLevel))])
                .font(.app(.caption, .semibold)).foregroundStyle(.textSecondary)
            if !selecting {
                LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
            }
        }
        .sectionRow()
        .appContextMenu {
            AppMenuRow(title: w.favorite ? "取消喜歡" : "喜歡", icon: w.favorite ? "heart.slash" : "heart") {
                if WordQuota.admit(w, in: ctx) { Library.setFavorite(w, !w.favorite, in: ctx) }
            }
            AppMenuRow(title: "念出來", icon: "speaker.wave.2") { Speech.say(w.term) }
            AppMenuRow(title: "刪除", icon: "trash", destructive: true) { Library.remove(w, in: ctx) }
        }
    }

    /// the search field narrows 清單 and 內建字庫 by name too
    private func matches(_ name: String) -> Bool {
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty || name.localizedCaseInsensitiveContains(q)
    }

    @ViewBuilder private var myLists: some View {
        if search.isEmpty {
            SectionBox {
                VStack(spacing: 0) {
                    Button { newList = true } label: {
                        HStack(spacing: 14) {
                            LIcon("plus.circle.fill").foregroundStyle(Color.themeAccent).frame(width: 24)
                            Text("建立新清單").font(.app(.headline)).foregroundStyle(Color.themeAccent)
                            Spacer()
                        }
                        .sectionRow().contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if !lists.isEmpty {
                        Divider().padding(.leading, 38)
                        Button { newFolder = true } label: {
                            HStack(spacing: 14) {
                                LIcon("folder.badge.plus").foregroundStyle(Color.themeAccent).frame(width: 24)
                                Text("建立新資料夾").font(.app(.headline)).foregroundStyle(Color.themeAccent)
                                Spacer()
                            }
                            .sectionRow().contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            let folders = lists.folderNames
            if !folders.isEmpty {
                SectionBox(header: "資料夾") {
                    VStack(spacing: 0) {
                        ForEach(Array(folders.enumerated()), id: \.element) { i, f in
                            if i > 0 { Divider().padding(.leading, 38) }
                            FolderRow(name: f, count: lists.count { $0.folder == f })
                        }
                    }
                }
            }
        }
        SectionBox(header: "清單", horizontalPadding: 0) {
            let shownLists = lists.filter { search.isEmpty ? $0.folder.isEmpty : matches($0.name) }
            VStack(spacing: 0) {
                if matches("我的單字") {
                    NavigationLink(value: ListRoute.myWords) { listLabel("我的單字", "tray.full.fill", words.filter(\.inMyWords).count) }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)
                }
                if matches("喜歡") {
                    if matches("我的單字") { Divider().padding(.leading, 54).padding(.trailing, 16) }
                    NavigationLink(value: ListRoute.favorites) { listLabel("喜歡", "heart.fill", words.filter(\.favorite).count) }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)
                }
                ForEach(shownLists) { l in
                    if matches("我的單字") || matches("喜歡") || l.id != shownLists.first?.id { Divider().padding(.leading, 54).padding(.trailing, 16) }
                    SwipeToDeleteRow(edgeInset: 16, onTap: { openRoute = .custom(l.persistentModelID) }, onDelete: { Library.remove([l], in: ctx) }) {
                        HStack(spacing: 14) {
                            LIcon("list.bullet.rectangle").foregroundStyle(Color.themeAccent).frame(width: 24)
                            Text(l.name).foregroundStyle(.primary)
                            Spacer()
                            Text("\(l.words.count)").foregroundStyle(.textSecondary).monospacedDigit()
                            LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                        }
                        .sectionRow()
                    }
                    .appContextMenu {
                        AppMenuRow(title: "重新命名", icon: "pencil") { editingList.rename(l) }
                        AppMenuRow(title: "移到資料夾", icon: "folder") { editingList.moving = l }
                        AppMenuRow(title: "刪除清單", icon: "trash", destructive: true) { Library.remove([l], in: ctx) }
                    }
                }
            }
        }
    }

    @ViewBuilder private var decks: some View {
        let exam = Deck.examDecks.filter { matches($0.rawValue) }, test = Deck.testDecks.filter { matches($0.rawValue) }
        let lvs = examLevels.filter { matches(levelLabel($0)) }
        if !exam.isEmpty { SectionBox(header: "大考詞彙") { VStack(spacing: 0) { deckLinks(exam) } } }
        if !test.isEmpty { SectionBox(header: "國中小・檢定考試") { VStack(spacing: 0) { deckLinks(test) } } }
        if !lvs.isEmpty {
            SectionBox(header: "依等級") {
                VStack(spacing: 0) {
                    ForEach(Array(lvs.enumerated()), id: \.element) { i, lv in
                        if i > 0 { Divider().padding(.leading, 38) }
                        NavigationLink(value: ListRoute.level(lv)) { listLabel(levelLabel(lv), "chart.bar.fill", Dictionary_.entries(level: lv).count) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func deckLinks(_ decks: [Deck]) -> some View {
        let have = Set(words.filter(\.inMyWords).map(\.term))
        return ForEach(Array(decks.enumerated()), id: \.element.id) { i, d in
            if i > 0 { Divider() }
            let all = Dictionary_.entries(deck: d)
            // how far into each deck the saved words reach
            let added = have.isEmpty ? 0 : all.count { have.contains($0.w) }
            NavigationLink(value: ListRoute.deck(d.rawValue)) {
                HStack {
                    VStack(alignment: .leading) {
                        Text(d.rawValue).font(.app(.headline)).foregroundStyle(.primary)
                        Text("\(all.count) 個單字\(added > 0 ? "・已加入 \(added)" : "")・\(d.subtitle)")
                            .font(.app(.caption)).foregroundStyle(.textSecondary)
                    }
                    Spacer()
                    LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                }
                .sectionRow()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func listLabel(_ name: String, _ icon: String, _ n: Int) -> some View {
        HStack(spacing: 14) {
            LIcon(icon).foregroundStyle(Color.themeAccent).frame(width: 24)
            Text(name).foregroundStyle(.primary)
            Spacer()
            Text("\(n)").foregroundStyle(.textSecondary).monospacedDigit()
            LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
        }
        .sectionRow()
        .contentShape(Rectangle())
    }

    private func dayLabel(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "今天" }
        if cal.isDateInYesterday(d) { return "昨天" }
        return d.formatted(.dateTime.month().day().locale(.zh))
    }

    private func toggleSel(_ w: Word) {
        if selection.contains(w.persistentModelID) { selection.remove(w.persistentModelID) } else { selection.insert(w.persistentModelID) }
    }

    private func deleteSelected() {
        Library.remove(words.filter { selection.contains($0.persistentModelID) }, in: ctx)
        selection = []; selecting = false
    }
}

enum ListRoute: Hashable {
    case myWords, favorites, custom(PersistentIdentifier), deck(String), level(String)
}

struct ListWordsView: View {
    let route: ListRoute
    @Environment(\.modelContext) private var ctx
    @Query private var words: [Word]
    @State private var lookup: LookupTerm?
    @State private var sharing = false
    @State private var shareResult: String?
    @State private var shareCodeValue: String?
    @State private var practice: StudyRequest?
    @State private var query = ""
    @State private var editingList = ListEditing()
    private var customList: WordList? { if case .custom(let id) = route { ctx.model(for: id) as? WordList } else { nil } }
    // a deck's words not added yet, for picking the rest of a deck
    #if DEBUG
    @State private var onlyNew = ProcessInfo.processInfo.environment["JUANGO_ONLYNEW"] != nil
    #else
    @State private var onlyNew = false
    #endif

    @AppStorage("ownBar") private var ownBar = true

    var body: some View {
        let have = Set(words.map(\.term))   // once, not a scan of every saved word for each of the deck's rows
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                // built-in decks only: a saved list is short enough to scroll
                if isDeck { SearchRow(text: $query, prompt: "搜尋英文或中文", inList: false) }
                if route == .myWords, WordQuota.isOver(words) { QuotaBanner(words: words) }
                if route == .myWords, WordQuota.usage(words.filter(WordQuota.counts).count, unlimited: WordQuota.unlimited) != nil {
                    SectionBox { QuotaUsage(words: words).sectionRow() }
                }
                switch route {
                case .deck, .level:
                    let shown = onlyNew ? entries.filter { !have.contains($0.w) } : entries
                    if onlyNew && shown.isEmpty {
                        EmptyState(query.isEmpty ? "此字庫單字已全部加入" : "沒有尚未加入的單字", icon: "checkmark.circle")
                            .frame(maxWidth: .infinity).padding(.top, 40)
                    } else if !shown.isEmpty {
                        SectionBox(horizontalPadding: 0) {
                            LazyVStack(spacing: 0) {
                                ForEach(Array(shown.enumerated()), id: \.element.id) { i, e in
                                    if i > 0 { Divider().padding(.horizontal, 16) }
                                    let saved = have.contains(e.w)
                                    HStack {
                                        VStack(alignment: .leading) {
                                            HStack(spacing: 6) { Text(e.w).font(.app(.headline)); PosChip(text: e.pos) }
                                            Text(e.zh.joined(separator: "・")).font(.app(.subheadline)).foregroundStyle(.textSecondary)
                                        }
                                        Spacer()
                                        Text(levelLabel(e.lv)).font(.app(.caption, .bold)).foregroundStyle(.textSecondary)
                                        Button { if !saved { Library.add(e, in: ctx) } } label: {
                                            LIcon(saved ? "checkmark.circle.fill" : "plus.circle.fill").font(.app(.title2))
                                        }.buttonStyle(.plain).foregroundStyle(saved ? Color.knowInk : .themeAccent)
                                        .accessibilityLabel(saved ? "已加入我的單字" : "加入我的單字")
                                    }
                                    .padding(.horizontal, 16)
                                    .sectionRow()
                                    .contentShape(Rectangle())
                                    .onTapGesture { lookup = LookupTerm(term: e.w) }
                                }
                            }
                        }
                    }
                default:
                    if routeWords.isEmpty {
                        EmptyState("清單內尚無內容", icon: "tray")
                            .frame(maxWidth: .infinity).padding(.top, 40)
                    } else {
                        SectionBox(horizontalPadding: 0) {
                            LazyVStack(spacing: 0) {
                                ForEach(Array(routeWords.enumerated()), id: \.element.id) { i, w in
                                    if i > 0 { Divider().padding(.horizontal, 16) }
                                    NavigationLink(value: w) {
                                        SwipeToDeleteRow(edgeInset: 16, onDelete: { removeFromRoute(w) }) {
                                            if w.isLive { HStack {
                                                VStack(alignment: .leading) {
                                                    HStack(spacing: 6) { Text(w.term).font(.app(.headline)).foregroundStyle(.primary); PosChip(text: w.pos) }
                                                    Text(w.meaningLine).font(.app(.subheadline)).foregroundStyle(.textSecondary)
                                                }
                                                Spacer()
                                                LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                                            }
                                            .sectionRow() }
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .navigationTitle(title)
        .themedBackground(title: title)
        .sheet(item: $lookup) { WordConfirmSheet(term: $0.term) }
        .overlay { if sharing { ProgressView("上傳中…").padding(24).background(.regularMaterial, in: .rect(cornerRadius: Radius.section)) } }
        .appAlert(shareCodeValue == nil ? "分享清單" : "已建立分享代碼",
               isPresented: Binding(get: { shareResult != nil }, set: { if !$0 { shareResult = nil; shareCodeValue = nil } })) {
            if let c = shareCodeValue {
                Button("拷貝代碼") { UIPasteboard.general.string = c }
                Button("傳給朋友") { presentShareSheet(["於 JuanGo 輸入分享代碼 \(c)，加入我的單字清單「\(title)」"]) }
            }
            Button("好") {}
        } message: { Text(shareResult ?? "") }
        .fullScreenCover(item: $practice) { StudyFlow(request: $0) }
        .scrollDismissesKeyboard(.immediately)
        .ownBarItems((isDeck ? [OwnBarButton(title: onlyNew ? "顯示全部" : "僅顯示未加入", icon: onlyNew ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle") { withAnimation { onlyNew.toggle() } }] : [])
                     + (routeWords.isEmpty ? [] : [OwnBarButton(title: "練習", icon: "play.fill") { practice = StudyRequest(title: title, words: routeWords.shuffled()) }]),
                     menu: customList != nil ? ("清單選項", "ellipsis.circle")
                         : routeWords.isEmpty ? nil : ("分享清單", "square.and.arrow.up")) { menuItems }
        .listEditing($editingList)
        .toolbar {
            if !ownBar {
            if isDeck {
                ToolbarItem {
                    Button(onlyNew ? "顯示全部" : "僅顯示未加入", pulso: onlyNew ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle") {
                        withAnimation { onlyNew.toggle() }
                    }
                }
            }
            if !routeWords.isEmpty {
                // practise the list from here, not only from 主頁 › 我的清單
                ToolbarItem {
                    Button("練習", pulso: "play.fill") { practice = StudyRequest(title: title, words: routeWords.shuffled()) }
                }
            }
            if customList != nil || !routeWords.isEmpty {
                ToolbarItem {
                    AppPopMenu { menuItems } label: {
                        Label(customList != nil ? "清單選項" : "分享清單", pulso: customList != nil ? "ellipsis.circle" : "square.and.arrow.up")
                    }
                }
            }
            }
        }
    }

    @ViewBuilder private var menuItems: some View {
        if let l = customList {
            AppMenuRow(title: "重新命名", icon: "pencil") { editingList.rename(l) }
            AppMenuRow(title: "移到資料夾", icon: "folder") { editingList.moving = l }
        }
        if !routeWords.isEmpty { shareItems }
    }

    @ViewBuilder private var shareItems: some View {
        AppMenuRow(title: "產生分享代碼", icon: "number") { Task { await shareCode() } }
        AppMenuRow(title: "分享成檔案", icon: "doc") {
            if let url = try? Backup.write(Backup.list(name: title, words: routeWords)) { presentShareSheet(url) }
        }
    }

    private func shareCode() async {
        guard Cloud.shared.signedIn else { shareResult = "請先至「設定 › 帳號」登入以產生分享代碼，或改用「分享成檔案」。"; return }
        sharing = true; defer { sharing = false }
        do {
            let code = try await Cloud.shared.share(Backup.list(name: title, words: routeWords), key: "\(route)")
            shareCodeValue = Cloud.pretty(code)
            shareResult = "分享代碼：\(Cloud.pretty(code))\n他人於「新增 › 輸入分享代碼」輸入即可加入此清單（\(routeWords.count) 個字）。代碼 72 小時後失效，再次分享將更新內容並重新計算 72 小時。"
        } catch { shareResult = error.localizedDescription }
    }

    private var title: String {
        switch route {
        case .myWords: "我的單字"
        case .favorites: "喜歡"
        case .custom(let id): (ctx.model(for: id) as? WordList)?.name ?? "清單"
        case .deck(let d): d
        case .level(let lv): "大考詞彙\(levelLabel(lv))"
        }
    }
    private var entries: [DictEntry] {
        let all: [DictEntry] = switch route {
        case .deck(let d): Dictionary_.entries(deck: Deck(rawValue: d) ?? .basic)
        case .level(let lv): Dictionary_.entries(level: lv)
        default: []
        }
        // finding one word among a deck's thousands: English from the start of the word, or any Chinese meaning
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter { $0.w.lowercased().hasPrefix(q) || $0.zh.contains { $0.contains(q) } }
    }
    private var isDeck: Bool { if case .deck = route { true } else if case .level = route { true } else { false } }
    private var routeWords: [Word] {
        switch route {
        case .myWords: words.filter(\.inMyWords).sorted { $0.addedAt > $1.addedAt }
        case .favorites: words.filter(\.favorite)
        case .custom(let id): (ctx.model(for: id) as? WordList)?.words.sorted { $0.term < $1.term } ?? []
        default: []
        }
    }
    private func removeFromRoute(_ w: Word) {
        switch route {
        case .myWords: Library.unfile(w, from: nil)
        case .favorites: Library.setFavorite(w, false, in: ctx)
        case .custom(let id): if let l = ctx.model(for: id) as? WordList { Library.unfile(w, from: l) }
        default: break
        }
        try? ctx.save()
    }
}

// MARK: - 清單改名與資料夾

struct FolderRoute: Hashable { let name: String }

extension [WordList] {
    var folderNames: [String] { Set(map(\.folder)).filter { !$0.isEmpty }.sorted { $0.localizedStandardCompare($1) == .orderedAscending } }
}

/// The list being renamed or moved on one screen.
struct ListEditing {
    var renaming: WordList?
    var moving: WordList?
    var name = ""
    mutating func rename(_ l: WordList) { name = l.name; renaming = l }
}

private struct ListEditingModifier: ViewModifier {
    @Binding var editing: ListEditing
    @Environment(\.modelContext) private var ctx

    func body(content: Content) -> some View {
        content
            .appAlert("重新命名清單", isPresented: Binding(get: { editing.renaming != nil }, set: { if !$0 { editing.renaming = nil } })) {
                TextField("清單名稱", text: $editing.name)
                Button("儲存") { editing.renaming?.rename(to: editing.name, in: ctx) }
                    .disabled(!WordList.isNewName(editing.name, in: ctx))
                Button("取消", role: .cancel) {}
            }
            .sheet(item: $editing.moving) { MoveToFolderSheet(list: $0) }
    }
}

extension View {
    func listEditing(_ editing: Binding<ListEditing>) -> some View { modifier(ListEditingModifier(editing: editing)) }
}

/// A saved list's row: swipe or hold it to rename, move or delete.
private struct ListRow: View {
    let list: WordList
    @Binding var editing: ListEditing
    @Environment(\.modelContext) private var ctx

    var body: some View {
        NavigationLink(value: ListRoute.custom(list.persistentModelID)) {
            HStack(spacing: 14) {
                LIcon("list.bullet.rectangle").foregroundStyle(Color.themeAccent).frame(width: 24)
                Text(list.name).foregroundStyle(.primary)
                Spacer()
                Text("\(list.words.count)").foregroundStyle(.textSecondary).monospacedDigit()
                LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
            }
            .sectionRow()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .appContextMenu {
            AppMenuRow(title: "重新命名", icon: "pencil") { editing.rename(list) }
            AppMenuRow(title: "移到資料夾", icon: "folder") { editing.moving = list }
            AppMenuRow(title: "刪除清單", icon: "trash", destructive: true) { Library.remove([list], in: ctx) }
        }
    }
}

/// A folder's row: hold it to edit or dissolve it.
private struct FolderRow: View {
    let name: String
    let count: Int
    @Environment(\.modelContext) private var ctx
    @Query private var lists: [WordList]
    @State private var editing = false
    @State private var confirmDissolve = false

    var body: some View {
        NavigationLink(value: FolderRoute(name: name)) {
            HStack(spacing: 14) {
                LIcon("folder.fill").foregroundStyle(Color.themeAccent).frame(width: 24)
                Text(name).foregroundStyle(.primary)
                Spacer()
                Text("\(count)").foregroundStyle(.textSecondary).monospacedDigit()
                LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
            }
            .sectionRow()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .appContextMenu {
            AppMenuRow(title: "編輯資料夾", icon: "pencil") { editing = true }
            AppMenuRow(title: "解散資料夾", icon: "folder.badge.minus") { confirmDissolve = true }
        }
        .sheet(isPresented: $editing) { FolderEditor(folder: name) }
        .appAlert("解散資料夾「\(name)」？", isPresented: $confirmDissolve) {
            Button("解散", role: .destructive) {
                for l in lists where l.folder == name { l.file(inFolder: "") }
                try? ctx.save()
            }
            Button("取消", role: .cancel) {}
        } message: { Text("其中的清單與單字均會保留。") }
    }
}

private struct MoveToFolderSheet: View {
    let list: WordList
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WordList.createdAt) private var lists: [WordList]
    @State private var creating = false
    @State private var newName = ""
    @AppStorage("ownBar") private var ownBar = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SectionBox {
                        Button { creating = true } label: {
                            HStack {
                                Label { Text("建立新資料夾").foregroundStyle(Color.themeAccent) } icon: { LIcon("plus.circle.fill").foregroundStyle(Color.themeAccent) }
                                    .font(.app(.headline))
                                Spacer()
                            }
                            .sectionRow().contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    SectionBox {
                        VStack(spacing: 0) {
                            row("不放入資料夾", "")
                            ForEach(lists.folderNames, id: \.self) { folder in
                                Divider()
                                row(folder, folder)
                            }
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
            }
            .themedBackground()
            .foregroundStyle(.primary)
            .navigationTitle("移到資料夾")
            .ownLeadingButton(icon: "xmark", label: "關閉") { dismiss() }
            .toolbar { if !ownBar { ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } } } }
            .appAlert("建立新資料夾", isPresented: $creating) {
                TextField("資料夾名稱", text: $newName)
                Button("建立") {
                    let n = newName.trimmingCharacters(in: .whitespaces)
                    if !n.isEmpty { move(to: n) }
                }
                .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                Button("取消", role: .cancel) { newName = "" }
            }
        }
    }

    private func row(_ title: String, _ folder: String) -> some View {
        Button { move(to: folder) } label: {
            HStack {
                Label { Text(title).foregroundStyle(.primary) } icon: { LIcon(folder.isEmpty ? "tray" : "folder.fill").foregroundStyle(Color.themeAccent) }
                Spacer()
                if list.folder == folder { LIcon("checkmark").foregroundStyle(Color.themeAccent) }
            }
            .sectionRow().contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func move(to folder: String) {
        list.file(inFolder: folder)
        try? ctx.save()
        dismiss()
    }
}

/// A new folder, or an existing one's name and which lists are in it.
struct FolderEditor: View {
    let folder: String?
    var onSave: (String) -> Void = { _ in }
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WordList.createdAt) private var lists: [WordList]
    @State private var name = ""
    @State private var picked = Set<PersistentIdentifier>()
    @AppStorage("ownBar") private var ownBar = true

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }
    private var taken: Bool { trimmed != folder && lists.folderNames.contains(trimmed) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SectionBox(footer: taken ? "已有同名資料夾。" : nil) {
                        TextField("資料夾名稱", text: $name).sectionRow()
                    }
                    SectionBox(header: "放入的清單") {
                        VStack(spacing: 0) {
                            ForEach(Array(lists.enumerated()), id: \.element.id) { i, l in
                                if i > 0 { Divider() }
                                let on = picked.contains(l.persistentModelID)
                                Button { if on { picked.remove(l.persistentModelID) } else { picked.insert(l.persistentModelID) } } label: {
                                    HStack {
                                        LIcon(on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Color.themeAccent : .secondary)
                                        VStack(alignment: .leading) {
                                            Text(l.name).foregroundStyle(.primary)
                                            if !l.folder.isEmpty, l.folder != folder { Text("目前在「\(l.folder)」").font(.app(.caption)).foregroundStyle(.textSecondary) }
                                        }
                                        Spacer()
                                    }
                                    .sectionRow().contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
            }
            .themedBackground()
            .foregroundStyle(.primary)
            .navigationTitle(folder == nil ? "新資料夾" : "編輯資料夾")
            .ownLeadingButton(icon: "xmark", label: "取消") { dismiss() }
            .ownBarItems((trimmed.isEmpty || picked.isEmpty || taken) ? [] : [
                OwnBarButton(title: "儲存", icon: "checkmark") { save() }
            ], back: false)
            .toolbar {
                if !ownBar {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("儲存") { save() }.disabled(trimmed.isEmpty || picked.isEmpty || taken)
                    }
                }
            }
            .onAppear {
                guard let folder, name.isEmpty else { return }
                name = folder
                picked = Set(lists.filter { $0.folder == folder }.map(\.persistentModelID))
            }
        }
    }

    private func save() {
        for l in lists {
            if picked.contains(l.persistentModelID) { l.file(inFolder: trimmed) }
            else if let folder, l.folder == folder { l.file(inFolder: "") }
        }
        try? ctx.save()
        onSave(trimmed)
        dismiss()
    }
}

struct FolderView: View {
    @State var name: String
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WordList.createdAt) private var lists: [WordList]
    @State private var editingList = ListEditing()
    @State private var editingFolder = false
    @State private var confirmDissolve = false
    @AppStorage("ownBar") private var ownBar = true

    private var inside: [WordList] { lists.filter { $0.folder == name } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if inside.isEmpty {
                    EmptyState("資料夾內尚無內容", icon: "tray").frame(maxWidth: .infinity).padding(.top, 40)
                } else {
                    SectionBox {
                        VStack(spacing: 0) {
                            ForEach(Array(inside.enumerated()), id: \.element.id) { i, l in
                                if i > 0 { Divider() }
                                ListRow(list: l, editing: $editingList)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .navigationTitle(name)
        .themedBackground(title: name)
        .listEditing($editingList)
        .sheet(isPresented: $editingFolder) { FolderEditor(folder: name) { name = $0 } }
        .appAlert("解散資料夾「\(name)」？", isPresented: $confirmDissolve) {
            Button("解散", role: .destructive) {
                for l in inside { l.file(inFolder: "") }
                try? ctx.save()
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: { Text("其中的清單與單字均會保留。") }
        .ownBarItems([], menu: ("資料夾選項", "ellipsis.circle")) { menuItems }
        .toolbar {
            if !ownBar { ToolbarItem { AppPopMenu { menuItems } label: { Label("資料夾選項", pulso: "ellipsis.circle") } } }
        }
    }

    @ViewBuilder private var menuItems: some View {
        AppMenuRow(title: "編輯資料夾", icon: "pencil") { editingFolder = true }
        AppMenuRow(title: "解散資料夾", icon: "folder.badge.minus") { confirmDissolve = true }
    }
}

// MARK: - Word detail

struct WordDetailView: View {
    @Bindable var word: Word
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query private var library: [Word]
    @State private var showTranslation = true
    @State private var lookup: LookupTerm?
    @State private var showLists = false
    @State private var editing = false
    @State private var confirmDelete = false
    @State private var confirmReset = false
    @State private var confirmDictMeaning = false
    @State private var reporting = false

    /// Picked once when the page opens: as a computed property it reshuffled on every redraw (tapping ♡,
    /// showing the translation, an example saved in the background) and the chips changed under the finger.
    @State private var related: [DictEntry] = []
    private func pickRelated() {
        let lv = cefrToExam[word.cefr] ?? word.cefr
        let saved = Set(library.map(\.term))
        let synTerms = Set(synonyms.map(\.w))
        related = Array(Dictionary_.entries(level: lv)
            .filter { $0.w != word.term && !saved.contains($0.w) && !synTerms.contains($0.w) }
            .shuffled().prefix(4))
    }

    @AppStorage("ownBar") private var ownBar = true
    @ViewBuilder private var moreItems: some View {
        AppMenuRow(title: "編輯詳細資料", icon: "square.and.pencil") { editing = true }
        if dictMeanings != nil {
            AppMenuRow(title: "改用字典的解釋", icon: "book") { confirmDictMeaning = true }
        }
        AppMenuRow(title: "重設學習進度", icon: "arrow.counterclockwise") { confirmReset = true }
        AppMenuRow(title: "回報問題", icon: "exclamationmark.bubble") { reporting = true }
        AppMenuRow(title: "刪除單字", icon: "trash", destructive: true) { confirmDelete = true }
    }


    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Dictionary-style header: headword, pronunciation, tags, then numbered meanings.
                VStack(alignment: .leading, spacing: 10) {
                    Text(word.term).font(.app(size: 42, .bold)).minimumScaleFactor(0.5).lineLimit(1)
                    HStack(spacing: 8) {
                        SpeakButton(text: word.term)
                        if !word.ipa.isEmpty { Text("/\(word.ipa)/").foregroundStyle(.textSecondary) }
                    }.font(.app(.subheadline))
                    FlowLayout(spacing: 6, lineSpacing: 6) {
                        if !word.pos.isEmpty { detailTag(word.pos) }
                        // "—" marks a word with no level (scanned phrases, AI lookups): no tag rather than a dash
                        let lv = cefrToExam[word.cefr] ?? word.cefr
                        if !lv.isEmpty, lv != "—" { detailTag(levelLabel(lv)) }
                        detailTag(levelNames[max(0, min(5, word.srsLevel))])
                        ExamYearsTag(term: word.term)
                    }
                    Divider().padding(.vertical, 4)
                    ForEach(Array(word.meanings.enumerated()), id: \.offset) { k, m in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(k + 1)").font(.app(.caption, .bold)).foregroundStyle(Color.themeAccent).frame(width: 14)
                            // the most common meaning is larger and underlined: the app's Chinese faces have no bold
                            Text(m).font(.app(k == 0 ? .title3 : .body)).underline(k == 0)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !word.example.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("例句").font(.app(.subheadline, .bold))
                            Button { Speech.say(word.example) } label: { LIcon("speaker.wave.2.fill").font(.app(.subheadline)) }
                                .buttonStyle(.borderless).foregroundStyle(Color.themeAccent)
                                .accessibilityLabel("念例句")
                            Spacer()
                            if ExampleStore.isAvailable {
                                if ExampleStore.shared.isReplacing(word) {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Button { ExampleStore.shared.rewrite(word) } label: {
                                        Label("換一句", pulso: "arrow.triangle.2.circlepath").font(.app(.caption, .bold))
                                    }.foregroundStyle(.textSecondary).buttonStyle(.borderless)
                                }
                            }
                            if !word.exampleZh.isEmpty {
                                Button { withAnimation { showTranslation.toggle() } } label: {
                                    Label("翻譯", pulso: showTranslation ? "chevron.up" : "chevron.down").font(.app(.caption, .bold))
                                }.foregroundStyle(.textSecondary)
                            }
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            TappableSentence(sentence: word.example, highlight: word.term, font: .app(.callout, .semibold)) { lookup = LookupTerm(term: $0) }
                                .shadow(color: .sentenceEcho, radius: 0, x: 1, y: 1.5)
                            if showTranslation, !word.exampleZh.isEmpty { Text(word.exampleZh).font(.app(.footnote, .semibold)).foregroundStyle(.textSecondary) }
                        }.card(radius: Radius.section)
                        DevPhraseRow(sentence: word.example)
                    }
                }
                if !synonyms.isEmpty { wordGrid("同義字", synonyms, matchMeanings: wordMeanings) }
                if !related.isEmpty { wordGrid("相同程度", related) }
                if !word.definition.isEmpty {
                    section("英文解釋") { Text(word.definition).font(.app(.body)) }
                }
                section("學習狀態") {
                    VStack(alignment: .leading, spacing: 6) {
                        LabeledContent("加入日期", value: word.addedAt.formatted(.dateTime.year().month().day().locale(.zh)))
                        LabeledContent("複習次數", value: "\(word.reviewCount)")
                        if let due = word.dueDate { LabeledContent("下次複習", value: dueText(due)) }
                        if !word.lists.isEmpty { LabeledContent("清單", value: word.lists.map(\.name).joined(separator: "、")) }
                    }.font(.app(.subheadline))
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, ownBar ? 58 : 6)
            .padding(.bottom, 30)
        }
        .themedBackground()
        .onAppear { if AppSettings.shared.detailAutoSpeak { Speech.say(word.term) }; if related.isEmpty { pickRelated() } }
        .ownBarItems([OwnBarButton(title: "加入清單", icon: "folder") { showLists = true },
                      OwnBarButton(title: "喜歡", icon: word.favorite ? "heart.fill" : "heart") { if WordQuota.admit(word, in: ctx) { Library.setFavorite(word, !word.favorite, in: ctx) } }],
                     menu: ("更多", "ellipsis")) { moreItems }
        .toolbar {
            if !ownBar { ToolbarItemGroup {
                Button("加入清單", pulso: "folder") { showLists = true }
                Button("喜歡", pulso: word.favorite ? "heart.fill" : "heart") { if WordQuota.admit(word, in: ctx) { Library.setFavorite(word, !word.favorite, in: ctx) } }
                    .tint(word.favorite ? .pink : nil)
                AppPopMenu { moreItems } label: { LIcon("ellipsis") }
                .accessibilityLabel("更多")
            } }
        }
        .sheet(item: $lookup) { WordConfirmSheet(term: $0.term) }
        .sheet(isPresented: $reporting) { WordReportSheet(word: word) }
        .sheet(isPresented: $showLists) {
            AddToListSheet { list in
                guard WordQuota.admit(word, in: ctx) else { return }
                Library.file(word, in: list)
                try? ctx.save()
            }
        }
        .sheet(isPresented: $editing) {
            EditWordSheet(entry: DictEntry(w: word.term, ipa: word.ipa, pos: word.pos,
                                           zh: Array(Set(word.meanings + (Dictionary_.lookup(word.term)?.zh ?? []))).sorted { a, b in
                                               (word.meanings.firstIndex(of: a) ?? 99) < (word.meanings.firstIndex(of: b) ?? 99) },
                                           def: word.definition, ex: word.example, exZh: word.exampleZh, lv: word.cefr),
                          selected: word.meanings) { e, m in
                word.ipa = e.ipa; word.pos = e.pos; word.meanings = m; word.definition = e.def
                word.example = e.ex; word.exampleZh = e.exZh
                try? ctx.save()
            }
        }
        .appAlert("刪除「\(word.term)」？", isPresented: $confirmDelete) {
            Button("刪除", role: .destructive) { dismiss(); Library.remove(word, in: ctx) }
            Button("取消", role: .cancel) {}
        } message: { Text("此單字的學習進度將一併刪除；每日練習紀錄會保留。") }
        .appAlert("改用字典的解釋？", isPresented: $confirmDictMeaning) {
            Button("改用") { if let d = dictMeanings { word.meanings = d; try? ctx.save() } }
            Button("取消", role: .cancel) {}
        } message: {
            Text("目前：\(word.meanings.joined(separator: "、"))\n字典：\((dictMeanings ?? []).joined(separator: "、"))")
        }
        .appAlert("重設「\(word.term)」的學習進度？", isPresented: $confirmReset) {
            Button("重設", role: .destructive) { word.srsLevel = 0; word.dueDate = nil; word.reviewCount = 0; try? ctx.save() }
            Button("取消", role: .cancel) {}
        } message: { Text("此單字將回到「未學」狀態，之後視為新單字重新練習。") }
    }

    /// The dictionary's meanings when they differ from the saved copy (the dictionary gets corrected; a saved
    /// word keeps its own, which the user may have edited, until they choose to take the dictionary's).
    private var dictMeanings: [String]? {
        guard let d = Dictionary_.lookup(word.term), d.w.lowercased() == word.term.lowercased(), !d.zh.isEmpty,
              d.zh != word.meanings else { return nil }
        return d.zh
    }

    private var wordMeanings: [String] {
        let dict = Dictionary_.lookup(word.term)?.zh ?? []
        return word.meanings + dict.filter { !word.meanings.contains($0) }
    }

    private var synonyms: [DictEntry] {
        Dictionary_.similar(to: word.term, meanings: wordMeanings, pos: word.pos)
    }

    /// Related words as a wrap of tappable chips; the + adds one straight to 我的單字.
    private func wordGrid(_ title: String, _ entries: [DictEntry], matchMeanings: [String]? = nil) -> some View {
        // the chips stay put once picked, so one that was just added shows a check instead of its +
        let mine = Set(library.filter(\.inMyWords).map(\.term))
        return VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.app(.subheadline, .bold))
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(entries) { e in
                    let meaning = matchMeanings.map { Dictionary_.matchingMeaning(of: e, for: $0) } ?? (e.zh.first ?? "")
                    HStack(spacing: 4) {
                        Button { lookup = LookupTerm(term: e.w) } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 5) { Text(e.w).font(.app(.subheadline, .bold)); PosChip(text: e.pos) }
                                Text(meaning).font(.app(.caption)).foregroundStyle(.textSecondary).lineLimit(1)
                            }
                            .padding(.leading, 12).padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        let added = mine.contains(e.w)
                        Button { if !added { Library.add(e, in: ctx) } } label: {
                            LIcon(added ? "checkmark" : "plus")
                                .font(.app(.caption, .bold))
                                .frame(minWidth: 32, minHeight: 36)
                                .padding(.trailing, 4)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(added ? "已加入我的單字" : "加入我的單字")
                        .buttonStyle(.plain).foregroundStyle(added ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.themeAccent))
                    }
                    .outlinedHardShadow()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.app(.subheadline, .bold))
            content().card(radius: Radius.section)
        }
    }

    private func detailTag(_ t: String) -> some View {
        Text(t).font(.app(.caption, .bold)).foregroundStyle(Color.themeAccent)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: Radius.section).fill(Color.themeAccent.opacity(0.1)))
    }
}

/// The word's page on its own in a sheet (from a round, its summary or 新增): there's no back button there,
/// so it gets a close button instead of relying on the swipe down.
struct WordDetailSheet: View {
    let word: Word
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ownBar") private var ownBar = true
    var body: some View {
        NavigationStack {
            WordDetailView(word: word)
                .ownLeadingButton(icon: "xmark", label: "關閉") { dismiss() }
                .toolbar { if !ownBar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } } } }
        }
    }
}

/// When a word is next due, in days: reviews come due at the start of a day, so "in 6 hours" would only mean 明天.
func dueText(_ due: Date) -> String {
    guard due > .now else { return "已到期" }
    let cal = Calendar.current
    let d = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: due)).day ?? 0
    return d <= 0 ? "今天" : d == 1 ? "明天" : d == 2 ? "後天" : "\(d) 天後"
}

/// The 課文 segment of 字庫: the books of the 課文書架, by their covers.
private struct ShelfCovers: View {
    @Binding var open: UUID?
    private var shelf: Shelf { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14, alignment: .top)], spacing: 18) {
                ForEach(shelf.liveBooks) { b in
                    BookCover(book: b)
                        .contentShape(Rectangle())
                        .onTapGesture { open = b.id }
                        .accessibilityAddTraits(.isButton)
                        .bookMenu(b)
                }
            }
            .padding(.bottom, 8)
            .task { await shelf.sync() }
            Text("課文受著作權保護，僅供本人閱讀，無法分享或匯出。")
                .font(.app(.footnote)).foregroundStyle(.textSecondary)
                .padding(.horizontal, 14)
        }
    }
}

private struct ShelfHit: Identifiable {
    let term: String, meaning: String, place: String
    var id: String { term }

    @MainActor static func search(_ query: String) -> [ShelfHit] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        let shelf = Shelf.shared
        var seen = Set<String>(), out: [ShelfHit] = []
        for book in shelf.liveBooks {
            for lesson in shelf.lessons(in: book.id) {
                for w in shelf.lessonWords(lesson.id) {
                    let meanings = w.meanings ?? w.entry.zh
                    guard w.entry.w.localizedCaseInsensitiveContains(q) || meanings.contains(where: { $0.contains(q) }),
                          seen.insert(w.entry.w).inserted else { continue }
                    out.append(ShelfHit(term: w.entry.w, meaning: meanings.prefix(3).joined(separator: "・"),
                                        place: "\(book.title)・\(lesson.title)"))
                    if out.count == 30 { return out }
                }
            }
        }
        // then every other English word printed in a lesson
        let low = q.lowercased()
        guard low.allSatisfy(\.isASCII), low.count >= 2 else { return out }
        for book in shelf.liveBooks {
            for lesson in shelf.lessons(in: book.id) {
                for page in shelf.pages(in: lesson.id) {
                    for (pos, _) in page.content.allWords {
                        let word = page.shown(pos).lowercased()
                        guard word.hasPrefix(low), seen.insert(word).inserted else { continue }
                        out.append(ShelfHit(term: word, meaning: Dictionary_.lookup(word)?.zh.prefix(3).joined(separator: "・") ?? "",
                                            place: "\(book.title)・\(lesson.title)・內文"))
                        if out.count >= 30 { return out }
                    }
                }
            }
        }
        return out
    }
}

