import SwiftUI
import SwiftData
import PhotosUI
import VisionKit
import PDFKit
import UniformTypeIdentifiers
import Translation

// MARK: - Shelf

/// 課文書架: scanned textbooks, read like e-books. Pro; a free account can try 1 lesson of up to 3 pages.
struct BookshelfView: View {
    @State private var openLesson: UUID?
    @State private var newBook = false
    @State private var paywall = false
    private var shelf: Shelf { .shared }

    @AppStorage("ownBar") private var ownBar = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let m = shelf.syncMessage {
                    SectionBox {
                        Label { Text(m) } icon: { LIcon("exclamationmark.icloud") }
                            .font(.app(.footnote)).foregroundStyle(.textSecondary)
                            .sectionRow()
                    }
                }
                if shelf.liveBooks.isEmpty {
                    SectionBox {
                        VStack(spacing: 14) {
                            EmptyState("書架目前沒有書籍", icon: "books.vertical",
                                       message: "拍攝課本、講義或補充閱讀，整理為可點字查詢的電子書。")
                            Button { add() } label: { Text("新增第一本書") }
                                .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
                        }
                        .padding(.vertical, 12)
                    }
                    footer.padding(.horizontal, 14)
                } else {
                    SectionBox {
                        VStack(spacing: 0) {
                            ForEach(Array(shelf.liveBooks.enumerated()), id: \.element.id) { i, b in
                                if i > 0 { Divider() }
                                NavigationLink { BookView(bookID: b.id) } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(b.title).font(.app(.headline)).foregroundStyle(.primary)
                                            Text([b.subject, "\(shelf.lessons(in: b.id).count) 課"].compactMap { $0 }.joined(separator: "・"))
                                                .font(.app(.caption)).foregroundStyle(.textSecondary)
                                        }
                                        Spacer()
                                        LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                                    }
                                    .sectionRow().contentShape(Rectangle())
                                }
                                .buttonStyle(.press)
                                .bookMenu(b)
                            }
                        }
                    }
                    footer.padding(.horizontal, 14)
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .themedBackground(title: "課文書架 (Beta)")
        .navigationTitle("課文書架 (Beta)")
        .ownBarItems([OwnBarButton(title: "新增書", icon: "plus") { add() }],
                     menu: Cloud.shared.signedIn ? ("更多", "ellipsis") : nil) {
            AppMenuRow(title: "立即同步", icon: "arrow.triangle.2.circlepath") { Task { await shelf.sync() } }
        }
        .toolbar {
            if !ownBar {
            ToolbarItem(placement: .primaryAction) {
                Button { add() } label: { LIcon("plus") }.accessibilityLabel("新增書")
            }
            if Cloud.shared.signedIn {
                ToolbarItem(placement: .primaryAction) {
                    AppPopMenu {
                        AppMenuRow(title: "立即同步", icon: "arrow.triangle.2.circlepath") { Task { await shelf.sync() } }
                    } label: { LIcon("ellipsis") }
                    .accessibilityLabel("更多")
                }
            }
            }
        }
        .sheet(isPresented: $newBook) { BookEditor(bookID: nil) }
        .sheet(isPresented: $paywall) { ProPaywall() }
        .task { await shelf.sync() }
        .refreshable { await shelf.sync() }
        .navigationDestination(item: $openLesson) { LessonReader(lessonID: $0) }
        .toolbarVisibility(.hidden, for: .tabBar)   // 課本專區裡的每一頁都不顯示分頁列
        #if DEBUG
        .task {   // JUANGO_TEXTBOOK=lesson opens the first lesson
            guard ProcessInfo.processInfo.environment["JUANGO_TEXTBOOK"] == "lesson" else { return }
            try? await Task.sleep(for: .seconds(1))
            if let b = shelf.liveBooks.first, let l = shelf.lessons(in: b.id).first { openLesson = l.id }
        }
        #endif
    }

    private func add() { if shelf.canAddBook { newBook = true } else { paywall = true } }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if shelf.isPro, shelf.pageCount >= Shelf.warnPages {
                Text("已用 \(shelf.pageCount) / \(Shelf.proPages) 頁，即將達到上限，建議刪除已讀完的課程。").foregroundStyle(Color.againInk)
            }
            Text("課文受著作權保護，書架僅供本人閱覽，無法分享或匯出。").foregroundStyle(.textSecondary)
        }
        .font(.app(.footnote))
    }
}

struct BookCover: View {
    let book: TBBook
    private var shelf: Shelf { .shared }

    var body: some View {
        let lessons = shelf.lessons(in: book.id)
        let last = lessons.max { $0.updatedAt < $1.updatedAt }
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: Radius.section, style: .continuous).fill(Color.themeAccent.opacity(0.18))
                Text(book.title).font(.app(.title3, .bold)).foregroundStyle(Color.themeAccent)
                    .multilineTextAlignment(.center).padding(12)
            }
            .aspectRatio(3 / 4, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Radius.section, style: .continuous))
            // a hair in from the cover's edge
            VStack(alignment: .leading, spacing: 6) {
                Text(book.title).font(.app(.headline)).lineLimit(1)
                Text([book.subject, "\(lessons.count) 課"].compactMap { $0 }.joined(separator: "・"))
                    .font(.app(.caption)).foregroundStyle(.textSecondary)
                if let last {
                    Text("讀到 \(last.title) 第 \(last.lastReadPage + 1) 頁").font(.app(.caption)).foregroundStyle(.textSecondary).lineLimit(1)
                }
            }
            .padding(.leading, 3)
        }
        .accessibilityElement(children: .combine)
    }
}

/// New book, or the title and subject of one.
/// Hold a book on a shelf to rename or delete it without opening it.
private struct BookMenu: ViewModifier {
    let book: TBBook
    @State private var editing = false
    @State private var confirmDelete = false

    func body(content: Content) -> some View {
        content
            .appContextMenu {
                AppMenuRow(title: "編輯書名", icon: "pencil") { editing = true }
                AppMenuRow(title: "刪除此書", icon: "trash", destructive: true) { confirmDelete = true }
            }
            .sheet(isPresented: $editing) { BookEditor(bookID: book.id) }
            .appAlert("刪除「\(book.title)」？", isPresented: $confirmDelete) {
                Button("刪除此書與所有課次", role: .destructive) { Shelf.shared.deleteBook(book.id) }
                Button("取消", role: .cancel) {}
            } message: { Text("所有裝置上的此書都將刪除，且無法復原。") }
    }
}

extension View {
    func bookMenu(_ book: TBBook) -> some View { modifier(BookMenu(book: book)) }
}

struct BookEditor: View {
    let bookID: UUID?
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var subject = ""
    private var shelf: Shelf { .shared }
    @AppStorage("ownBar") private var ownBar = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SectionBox {
                        VStack(spacing: 0) {
                            TextField("書名，例如「龍騰 B3」", text: $title).sectionRow()
                            Divider()
                            TextField("科目，選填", text: $subject).sectionRow()
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
            }
            .font(.app(.body))
            .themedBackground()
            .navigationTitle(bookID == nil ? "新增書" : "編輯書")
            .navigationBarTitleDisplayMode(.inline)
            .ownLeadingButton(icon: "xmark", label: "取消") { dismiss() }
            .ownBarItems(title.trimmingCharacters(in: .whitespaces).isEmpty ? [] : [
                OwnBarButton(title: "儲存", icon: "checkmark") {
                    let t = title.trimmingCharacters(in: .whitespaces), s = subject.trimmingCharacters(in: .whitespaces)
                    if let bookID { shelf.updateBook(bookID, title: t, subject: s) } else { shelf.addBook(title: t, subject: s) }
                    dismiss()
                }
            ], back: false)
            .toolbar {
                if !ownBar {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("儲存") {
                            let t = title.trimmingCharacters(in: .whitespaces), s = subject.trimmingCharacters(in: .whitespaces)
                            if let bookID { shelf.updateBook(bookID, title: t, subject: s) } else { shelf.addBook(title: t, subject: s) }
                            dismiss()
                        }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty).bold()
                    }
                }
            }
            .onAppear {
                if let bookID, let b = shelf.book(bookID) { title = b.title; subject = b.subject ?? "" }
            }
        }
        .presentationDetents([.medium]).calmSheet()
    }
}

// MARK: - Book (its lessons)

struct BookView: View {
    let bookID: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var naming: UUID?? = nil      // .some(nil) = new lesson, .some(id) = rename
    @State private var name = ""
    @State private var open: UUID?
    @State private var paywall = false
    @State private var editing = false
    @State private var confirmDelete = false
    private var shelf: Shelf { .shared }

    @AppStorage("ownBar") private var ownBar = true
    @ViewBuilder private var bookItems: some View {
        AppMenuRow(title: "編輯書名", icon: "pencil") { editing = true }
        AppMenuRow(title: "刪除此書", icon: "trash", destructive: true) { confirmDelete = true }
    }

    var body: some View {
        let lessons = shelf.lessons(in: bookID)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionBox(footer: !shelf.isPro ? "免費版可建 1 課，最多 3 頁。" : nil, horizontalPadding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(lessons.enumerated()), id: \.element.id) { i, l in
                            if i > 0 { Divider().padding(.horizontal, 16) }
                            // 列本身會吃掉點擊（SwipeToDeleteRow 的 onTapGesture），所以用 onTap 導航，不放 NavigationLink
                            SwipeToDeleteRow(edgeInset: 16, onTap: { open = l.id }, onDelete: { shelf.deleteLesson(l.id) }) {
                                HStack {
                                    row(l)
                                    Spacer()
                                    LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                                }
                                .sectionRow()
                            }
                            .appContextMenu {
                                AppMenuRow(title: "重新命名", icon: "pencil") { name = l.title; naming = .some(l.id) }
                                AppMenuRow(title: "刪除", icon: "trash", destructive: true) { shelf.deleteLesson(l.id) }
                            }
                        }
                        if !lessons.isEmpty { Divider().padding(.horizontal, 16) }
                        Button { newLesson(count: lessons.count) } label: {
                            HStack {
                                Label { Text("新增一課").foregroundStyle(Color.themeAccent) } icon: {
                                    LIcon(shelf.canAddLesson ? "plus" : "lock.fill").foregroundStyle(Color.themeAccent)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 16).sectionRow().contentShape(Rectangle())
                        }
                        .buttonStyle(.press)
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .themedBackground(title: shelf.book(bookID)?.title ?? "")
        .navigationTitle(shelf.book(bookID)?.title ?? "")
        .ownBarItems([], menu: ("更多", "ellipsis")) { bookItems }
        .toolbar {
            if !ownBar { ToolbarItem(placement: .primaryAction) {
                AppPopMenu { bookItems } label: { LIcon("ellipsis") }
                .accessibilityLabel("更多")
            } }
        }
        .navigationDestination(item: $open) { LessonReader(lessonID: $0) }
        .toolbarVisibility(.hidden, for: .tabBar)   // 書本和裡面的每一頁都不顯示分頁列
        .sheet(isPresented: $editing) { BookEditor(bookID: bookID) }
        .sheet(isPresented: $paywall) { ProPaywall() }
        .appAlert(naming == .some(nil) ? "新增一課" : "重新命名", isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField("例如 Lesson 3", text: $name)
            Button(naming == .some(nil) ? "新增" : "儲存") {
                let t = name.trimmingCharacters(in: .whitespaces)
                guard let target = naming else { return }
                if let id = target { if !t.isEmpty { shelf.renameLesson(id, title: t) } }
                else { open = shelf.addLesson(to: bookID, title: t.isEmpty ? Shelf.untitledLesson : t).id }
            }
            Button("取消", role: .cancel) {}
        } message: { Text(naming == .some(nil) ? "留白時，將以拍攝頁面上的標題自動命名。標題可於日後修改。" : "標題可於日後修改。") }
        .appAlert("刪除「\(shelf.book(bookID)?.title ?? "")」？", isPresented: $confirmDelete) {
            Button("刪除此書與所有課次", role: .destructive) { shelf.deleteBook(bookID); dismiss() }
            Button("取消", role: .cancel) {}
        } message: { Text("所有裝置上的此書都將刪除，且無法復原。") }
    }

    private func row(_ l: TBLesson) -> some View {
        let n = shelf.pages(in: l.id).count
        return VStack(alignment: .leading, spacing: 3) {
            Text(l.title).font(.app(.headline))
            Text(n == 0 ? "尚無頁面" : "\(n) 頁・已讀至第 \(min(l.lastReadPage, n - 1) + 1) 頁")
                .font(.app(.caption)).foregroundStyle(.textSecondary)
        }
    }

    private func newLesson(count: Int) {
        guard shelf.canAddLesson else { paywall = true; return }
        name = "第 \(count + 1) 課"
        naming = .some(nil)
    }
}

// MARK: - Reading a lesson

struct LessonReader: View {
    let lessonID: UUID
    @AppStorage("textbook.scale") private var scale = 1.15
    @AppStorage("textbook.levels") private var levels = false
    @State private var index = 0
    @State private var progress: (Int, Int)?
    @State private var paywall = false
    @State private var camera = false
    @State private var photos = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var files = false
    @State private var renaming = false
    @State private var name = ""
    @State private var notice: String?
    @AppStorage("ownBar") private var ownBar = true
    /// 往下捲過的頁：上方才需要底色
    @State private var scrolled: Set<Int> = []
    @State private var showGrammar = false
    /// 從生字頁按「回到課文」要回到的那一頁
    @State private var lastPage = 0
    private var shelf: Shelf { .shared }

    var body: some View {
        let pages = shelf.pages(in: lessonID)
        Group {
            if pages.isEmpty {
                VStack(spacing: 14) {
                    EmptyState("本課尚無頁面", icon: "doc.viewfinder",
                               message: "請拍攝課文與單字表。可一次拍攝多頁，App 會自動裁切、校正並整理為電子版。")
                    addButtons
                }
                .padding(24)
            } else {
                pager(pages).safeAreaInset(edge: .bottom, spacing: 0) { lessonBar(pages) }
            }
        }
        // the pager scrolls sideways: the wide-window side margins go on each page instead (readableColumn)
        .themedBackground(insetsScrollContent: false)
        .toolbarVisibility(.hidden, for: .tabBar)   // 閱讀時把整個畫面留給課文
        .columnTitle(shelf.lesson(lessonID)?.title ?? "", subtitle: pages.isEmpty ? "" : pageLabel(pages))
        .ownBarItems([], menu: ("更多", "ellipsis")) { menuItems(pages) }
        .toolbar { if !ownBar { ToolbarItem(placement: .primaryAction) { menu(pages) } } }
        .liquidProgress(progress) { "正在整理第 \($0) / \($1) 頁…" }
        .onAppear { if let l = shelf.lesson(lessonID) { index = min(l.lastReadPage, max(0, pages.count - 1)) } }
        .task { await shelf.markGrammar(lessonID) }
        // saving writes the whole shelf to disk: wait until the swipe has settled, or it drops frames
        .task(id: index) {
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { saveLastRead() }
        }
        .onDisappear { saveLastRead() }
        .fullScreenCover(isPresented: $camera) {
            DocumentCamera { add($0) }.ignoresSafeArea()
        }
        .photosPicker(isPresented: $photos, selection: $photoItems, maxSelectionCount: 20, matching: .images)
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                var images: [UIImage] = []
                for item in items {
                    if let d = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: d) { images.append(img) }
                }
                photoItems = []
                add(images)
            }
        }
        .fileImporter(isPresented: $files, allowedContentTypes: [.pdf, .image], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            var images: [UIImage] = []
            for url in urls {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                if url.pathExtension.lowercased() == "pdf" { images += PDFPages.images(url) }
                else if let img = UIImage(contentsOfFile: url.path) { images.append(img) }
            }
            add(images)
        }
        .sheet(isPresented: $paywall) { ProPaywall() }
        .appAlert("重新命名", isPresented: $renaming) {
            TextField("課名", text: $name)
            Button("儲存") { let t = name.trimmingCharacters(in: .whitespaces); if !t.isEmpty { shelf.renameLesson(lessonID, title: t) } }
            Button("取消", role: .cancel) {}
        }
        .appAlert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("好") {}
        }
        #if DEBUG
        .task {   // JUANGO_TEXTBOOK_VIEW=words | list (the word-list page)
            switch ProcessInfo.processInfo.environment["JUANGO_TEXTBOOK_VIEW"] {
            case "words": index = pages.count
            case "list": index = pages.firstIndex { $0.content.isVocab } ?? 0
            default: break
            }
        }
        #endif
    }

    /// 課文頁底部：生字和文法重點直接看得到（原本要滑到最後一頁、或剛好拍到單字表才會出現）
    private func lessonBar(_ pages: [TBPage]) -> some View {
        let words = shelf.lessonWords(lessonID).filter { $0.kind != "bold" && !(LessonScan.markWords && $0.kind == "dict") }.count, points = shelf.grammarPoints(lessonID).count
        let onWords = index >= pages.count
        return HStack(spacing: 10) {
            Button {
                withAnimation(.snappy) { index = onWords ? min(lastPage, pages.count - 1) : pages.count }
            } label: {
                Label(onWords ? "回到課文" : words > 0 ? "本課生字 \(words)" : "本課生字", pulso: onWords ? "book" : "character.book.closed")
                    .frame(maxWidth: .infinity)
            }
            if points > 0 {   // 課本單字表沒有列文法就不放空的按鈕
                Button { showGrammar = true } label: {
                    Label("文法重點 \(points)", pulso: "text.quote").frame(maxWidth: .infinity)
                }
            }
        }
        .buttonStyle(PillButtonStyle(height: 46))
        .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 4)
        .readableColumn()
        .bottomBarFade()
        .onChange(of: index, initial: true) { _, i in if i < pages.count { lastPage = i } }
        .sheet(isPresented: $showGrammar) {
            LessonGrammarSheet(lessonID: lessonID) { page in withAnimation(.snappy) { index = page } }
        }
    }

    private func saveLastRead() {
        if index < shelf.pages(in: lessonID).count { shelf.setLastRead(lessonID, page: index) }
    }

    private var addButtons: some View {
        VStack(spacing: 10) {
            Button { start { camera = true } } label: { Label("拍照", pulso: "camera.viewfinder") }
                .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
            Button { start { photos = true } } label: { Label("從相簿選取照片", pulso: "photo.stack") }
                .buttonStyle(PillButtonStyle())
            Button { start { files = true } } label: { Label("匯入 PDF 或圖片檔", pulso: "doc") }
                .buttonStyle(PillButtonStyle())
        }
    }

    private func menu(_ pages: [TBPage]) -> some View {
        AppPopMenu { menuItems(pages) } label: { LIcon("ellipsis.circle") }
            .accessibilityLabel("更多")
    }

    @ViewBuilder private func menuItems(_ pages: [TBPage]) -> some View {
        Group {
            AppMenuHeader("字級")
            AppMenuRow(title: "放大字", icon: "textformat.size.larger") { scale = min(2, scale + 0.1) }
            AppMenuRow(title: "縮小字", icon: "textformat.size.smaller") { scale = max(0.8, scale - 0.1) }
            Divider()
            AppMenuRow(title: "顯示大考等級顏色", on: levels) { levels.toggle() }
            AppMenuHeader("新增頁面")
            AppMenuRow(title: "拍照", icon: "camera.viewfinder") { start { camera = true } }
            AppMenuRow(title: "從相簿選取照片", icon: "photo.stack") { start { photos = true } }
            AppMenuRow(title: "匯入 PDF 或圖片檔", icon: "doc") { start { files = true } }
            Divider()
            AppMenuRow(title: "重新命名此課", icon: "pencil") { name = shelf.lesson(lessonID)?.title ?? ""; renaming = true }
            if index < pages.count {
                AppMenuRow(title: "刪除此頁", icon: "trash", destructive: true) {
                    shelf.deletePage(pages[index].id)
                    index = max(0, index - 1)
                }
            }
        }
    }

    private func pageLabel(_ pages: [TBPage]) -> String {
        index < pages.count ? "第 \(index + 1) / \(pages.count) 頁\(pages[index].content.isVocab ? "・單字表" : "")" : "本課生字"
    }

    /// The pages side by side. A paging TabView cut them off above the tab bar (a hard strip behind its glass)
    /// and sat the word list off centre; these run edge to edge and are held clear of both bars by padding
    /// (inside the sideways scroll view the pages lose the top inset and slid under the navigation bar).
    private func pager(_ pages: [TBPage]) -> some View {
        // read outside the part that ignores the safe area, where the bars' heights are still known
        GeometryReader { geo in
            pager(pages, bars: geo.safeAreaInsets)
                .scrollEdgeEffectHidden(true, for: .all)
                // 系統的頂部底色會一直在：改成捲動後才出現，停在最上面時只有紙紋
                .overlay(alignment: .top) {
                    ZStack { AppSettings.shared.theme.background; PaperGrainView() }
                        .overlay(alignment: .bottom) { Divider() }
                        .frame(height: geo.safeAreaInsets.top)
                        .offset(y: -geo.safeAreaInsets.top)
                        .opacity(scrolled.contains(index) ? 1 : 0)
                        .animation(.easeOut(duration: 0.18), value: scrolled.contains(index))
                        .allowsHitTesting(false)
                }
        }
        .overlay(alignment: .bottomTrailing) {
            if index < pages.count, case let n = pages[index].pending.count, n > 0 {
                Button("全部接受 \(n) 個修正") { shelf.acceptAll(page: pages[index].id) }
                    .buttonStyle(CompactPillButtonStyle())
                    .padding(.horizontal, 20).padding(.bottom, 8)
            }
        }
    }

    private func pager(_ pages: [TBPage], bars: EdgeInsets) -> some View {
        ScrollView(.horizontal) {
            // every page is built when the lesson opens: a lazy stack laid a page's text out in the middle of the swipe
            HStack(spacing: 0) {
                ForEach(0...pages.count, id: \.self) { i in
                    Group {
                        if i < pages.count {
                            PageView(pageID: pages[i].id, lessonID: lessonID, scale: scale, levels: levels)
                        } else {
                            LessonWordsView(lessonID: lessonID)
                        }
                    }
                    .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 4 } action: { _, on in
                        if on { scrolled.insert(i) } else { scrolled.remove(i) }
                    }
                    .safeAreaPadding(.top, bars.top)
                    .safeAreaPadding(.bottom, bars.bottom)
                    .readableColumn()
                    // the sides too: iPhone Duo's tab bar stands at the side, and the next page showed beside it
                    .padding(.leading, bars.leading)
                    .padding(.trailing, bars.trailing)
                    .containerRelativeFrame([.horizontal, .vertical])
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: Binding(get: { index }, set: { if let i = $0 { index = i } }))
        .scrollIndicators(.hidden)
        .ignoresSafeArea(.container)
    }

    /// Opens an import only when there's room for another page.
    private func start(_ open: () -> Void) {
        if shelf.pagesLeft > 0 { open() } else { paywall = true }
    }

    private func add(_ images: [UIImage]) {
        guard !images.isEmpty else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(350))   // let the camera or picker finish closing
            let before = shelf.pages(in: lessonID).count
            let added = await PageImporter.add(images, to: lessonID) { progress = ($0, $1) }
            progress = nil
            if added > 0 { index = before }
            if added < images.count {
                if shelf.isPro { notice = "已達 \(Shelf.proPages) 頁上限，僅加入 \(added) 頁。" }
                else { paywall = true }
            }
        }
    }
}

// MARK: - 本課文法重點

/// 整課的文法重點：每個重點、課本的說明，和課文裡用到它的句子（點句子跳到那一頁）
private struct LessonGrammarSheet: View {
    let lessonID: UUID
    var onPage: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ownBar") private var ownBar = true
    private var shelf: Shelf { .shared }

    private struct Hit: Identifiable { let page: Int; let mark: TBMark; let text: String; var id: String { "\(page)-\(mark.id)" } }

    var body: some View {
        let points = shelf.grammarPoints(lessonID)
        let pages = shelf.pages(in: lessonID)
        let hits = pages.enumerated().flatMap { i, p in
            shelf.lessonMarks(p).grammar.map { Hit(page: i, mark: $0, text: p.sentence(p: $0.p, s: $0.s)) }
        }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if points.isEmpty {
                        EmptyState("本課尚無文法重點", icon: "books.vertical",
                                   message: "課文中未找到常見句型。拍攝課本印有「文法重點」的單字表頁後，App 會依課本所列重點標示句子。")
                            .frame(maxWidth: .infinity).padding(.top, 24)
                    }
                    ForEach(points) { g in
                        let mine = hits.filter { $0.mark.g == g.title }
                        SectionBox(header: g.title) {
                            VStack(alignment: .leading, spacing: 0) {
                                if let note = g.note, !note.isEmpty {
                                    Text(note).font(.app(.subheadline)).foregroundStyle(.textSecondary)
                                        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10)
                                    Divider()
                                }
                                if mine.isEmpty {
                                    Text("課文中未找到使用此文法的句子。").font(.app(.footnote)).foregroundStyle(.textSecondary).sectionRow()
                                }
                                ForEach(Array(mine.enumerated()), id: \.element.id) { i, h in
                                    if i > 0 { Divider() }
                                    Button { dismiss(); onPage(h.page) } label: {
                                        HStack(spacing: 10) {
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(h.text).font(.app(.body)).foregroundStyle(.primary).multilineTextAlignment(.leading)
                                                Text("第 \(h.page + 1) 頁" + (h.mark.why.map { $0.isEmpty ? "" : "・用到：\($0)" } ?? ""))
                                                    .font(.app(.caption)).foregroundStyle(.textSecondary)
                                            }
                                            Spacer(minLength: 0)
                                            LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                                        }
                                        .padding(.vertical, 10).contentShape(Rectangle())
                                    }
                                    .buttonStyle(.press)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
            }
            .themedBackground()
            .navigationTitle("本課文法重點").navigationBarTitleDisplayMode(.inline)
            .ownBarItems([OwnBarButton(title: "完成", icon: "checkmark") { dismiss() }], back: false)
            .toolbar { if !ownBar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } } }
        }
        .task { await shelf.markGrammar(lessonID) }
    }
}

// MARK: - One page

struct WordTap: Identifiable {
    let page: UUID
    let pos: TBPos
    var id: String { "\(page)-\(pos.p)-\(pos.s)-\(pos.w)" }
}

/// Colours for the word list's kinds and the grammar marks, the same in the text, the legend and the list.
enum TBStyle {
    static func color(_ kind: String) -> Color {
        switch kind {
        case "general": Color.hsnuSky
        case "phrase": Color.hsnuMagenta
        case "grammar": Color.knowInk
        default: Color.themeAccent
        }
    }
    /// 句子標記與文法卡片的底色，跟著主題與深淺色（見 AppTheme.markFill／markCard）
    static var grammarFill: Color { AppSettings.shared.theme.markFill }
    static var grammarCard: Color { AppSettings.shared.theme.markCard }
}

private struct PageView: View {
    let pageID: UUID
    let lessonID: UUID
    let scale: Double
    let levels: Bool
    @Query(filter: #Predicate<Word> { $0.inMyWords }) private var mine: [Word]
    @State private var tap: WordTap?
    @State private var phrase: LessonPhrase?
    @State private var lookup: LookupTerm?
    @State private var translating = false
    @State private var translateText = ""
    /// HWC Chunker 在本頁找到的片語位置（單字表的片語之外）；key 是頁面內容，改過字會重跑
    @State private var chunker: (key: String, at: Set<TBPos>) = ("", [])
    private var shelf: Shelf { .shared }

    var body: some View {
        if let page = shelf.page(pageID) {
            let saved = Set(mine.map(\.term))
            ScrollView {
                Group {
                    if page.content.isVocab {
                        VocabPageView(page: page, fontSize: fontSize, saved: saved) { e in
                            if e.kind == "phrase" || e.t.contains(" ") { phrase = LessonPhrase(listed: e) } else { lookup = LookupTerm(term: e.t) }
                        }
                    } else {
                        textPage(page, saved: saved)
                    }
                }
                .padding(.horizontal, 22).padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .sheet(item: $tap) { t in TBWordSheet(pageID: t.page, lessonID: lessonID, pos: t.pos) }
            .sheet(item: $phrase) { PhraseSheet(phrase: $0) { tap = $0 } }
            .sheet(item: $lookup) { WordConfirmSheet(term: $0.term) }
            #if DEBUG
            .task {   // JUANGO_TEXTBOOK_VIEW=fix opens the first suggestion
                guard ProcessInfo.processInfo.environment["JUANGO_TEXTBOOK_VIEW"] == "fix", let c = page.pending.first else { return }
                try? await Task.sleep(for: .seconds(1))
                tap = WordTap(page: page.id, pos: c.pos)
            }
            #endif
            .translationPresentation(isPresented: $translating, text: translateText)
        }
    }

    private var fontSize: CGFloat { UIFont.preferredFont(forTextStyle: .body).pointSize * scale }

    @ViewBuilder private func textPage(_ page: TBPage, saved: Set<String>) -> some View {
        let index = shelf.index(lessonID)
        let found = shelf.lessonMarks(page)
        let marks = found.grammar
        let grammarSentences = Set(marks.map { "\($0.p)-\($0.s)" })
        let key = chunkerKey(page)
        let model = chunker.key == key && !key.isEmpty ? chunker.at.subtracting(found.phrase) : []
        VStack(alignment: .leading, spacing: 18) {
            if page.content.isEmpty {
                Text("本頁未辨識到英文，建議刪除後重新拍攝。").font(.app(.body)).foregroundStyle(.textSecondary)
            }
            legend(kinds: Set(found.kinds.values), phrase: !found.phrase.isEmpty, grammar: !marks.isEmpty, chunker: !model.isEmpty)
            ForEach(page.content.paragraphs.indices, id: \.self) { p in
                paragraph(page, p, saved: saved, found: found, model: model, grammar: grammarSentences)
            }
            if !marks.isEmpty { grammarList(page, marks, index, scanned: found.scanned) }
        }
        .task(id: key) {
            guard !key.isEmpty else { return }
            var at = Set<TBPos>()
            for (p, para) in page.content.paragraphs.enumerated() where para.style == nil {
                for s in para.sentences.indices {
                    let words = para.sentences[s].words.indices.map { page.shown(TBPos(p: p, s: s, w: $0)) }
                    for span in await DevPhrases.confident(in: page.sentence(p: p, s: s)) {
                        for w in DevPhrases.positions(of: span.text, in: words) { at.insert(TBPos(p: p, s: s, w: w)) }
                    }
                    if Task.isCancelled { return }
                }
            }
            chunker = (key, at)
        }
    }

    /// 本頁內文（含已接受的修正）；Chunker 沒開就是空的，不跑模型
    private func chunkerKey(_ page: TBPage) -> String {
        guard DevPhrases.enabled else { return "" }
        return page.content.paragraphs.indices.filter { page.content.paragraphs[$0].style == nil }
            .flatMap { p in page.content.paragraphs[p].sentences.indices.map { page.sentence(p: p, s: $0) } }
            .joined(separator: "\n")
    }

    /// what the colours mean, for the ones on this page
    @ViewBuilder private func legend(kinds: Set<String>, phrase: Bool, grammar: Bool, chunker: Bool) -> some View {
        let items: [(String, String)] = ["word", "general", "key"].filter(kinds.contains).map { ($0, LessonIndex.kindName($0)) }
            + (phrase ? [("phrase", "片語")] : []) + (chunker ? [("chunker", "Chunker 片語")] : []) + (grammar ? [("grammar", "文法重點")] : [])
        if !items.isEmpty {
            HStack(spacing: 12) {
                ForEach(items, id: \.0) { kind, name in
                    HStack(spacing: 5) {
                        switch kind {
                        case "phrase": Rectangle().fill(TBStyle.color(kind)).frame(width: 14, height: 2)
                        case "chunker":
                            HStack(spacing: 2) { ForEach(0..<3, id: \.self) { _ in Rectangle().fill(TBStyle.color("phrase")).frame(width: 3.5, height: 2) } }
                                .frame(width: 14)
                        case "grammar": RoundedRectangle(cornerRadius: 3).fill(TBStyle.grammarFill).frame(width: 14, height: 12)
                        default: Circle().fill(TBStyle.color(kind)).frame(width: 8, height: 8)
                        }
                        Text(name)
                    }
                }
            }
            .font(.app(.caption)).foregroundStyle(.textSecondary)
            .accessibilityElement(children: .combine)
        }
    }

    private func paragraph(_ page: TBPage, _ p: Int, saved: Set<String>,
                           found: LessonMarks, model: Set<TBPos>, grammar: Set<String>) -> some View {
        let para = page.content.paragraphs[p]
        let size = para.style == "title" ? fontSize * 1.55 : para.style == "subtitle" ? fontSize * 1.25 : fontSize
        let weight: Font.Weight? = para.style == "title" ? .bold : para.style == "subtitle" ? .semibold : nil
        return Text(attributed(page, p, saved: saved, found: found, model: model, grammar: grammar, size: size))
            .font(.app(size: size, weight))
            .lineSpacing(size * (para.style == nil ? 0.12 : 0.05))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, para.style == "subtitle" && p > 0 ? 6 : 0)
            .accessibilityAddTraits(para.style != nil ? .isHeader : [])
            .environment(\.openURL, OpenURLAction { url in
                let parts = url.pathComponents.compactMap { Int($0) }
                if parts.count == 3 {
                    let t = WordTap(page: page.id, pos: TBPos(p: parts[0], s: parts[1], w: parts[2]))
                    // 點到畫底線的片語就開片語，其他字開單字；片語面板裡可以改看單字
                    if found.phrase.contains(t.pos), var hit = shelf.phrase(at: t.pos, in: page) { hit.tapped = t; phrase = hit } else { tap = t }
                }
                return .handled
            })
            .appContextMenu {
                ForEach(para.sentences.indices, id: \.self) { s in
                    let text = page.sentence(p: p, s: s)
                    AppMenuRow(title: "聽：\(text.prefix(28))\(text.count > 28 ? "…" : "")", icon: "speaker.wave.2") { Speech.say(text) }
                }
                AppMenuHeader("此段格式")
                ForEach([("標題", "title"), ("副標題", "subtitle"), ("內文", "")], id: \.0) { name, style in
                    AppMenuRow(title: name, on: (para.style ?? "") == style) {
                        shelf.setStyle(page: page.id, paragraph: p, style.isEmpty ? nil : style)
                    }
                }
                AppMenuRow(title: "刪除此段", icon: "trash", destructive: true) { shelf.deleteParagraph(page: page.id, p) }
                Divider()
                AppMenuRow(title: "翻譯這段", icon: "translate") {
                    translateText = para.sentences.indices.map { page.sentence(p: p, s: $0) }.joined(separator: " ")
                    translating = true
                }
            }
    }

    private func attributed(_ page: TBPage, _ p: Int, saved: Set<String>,
                            found: LessonMarks, model: Set<TBPos>, grammar: Set<String>, size: CGFloat) -> AttributedString {
        var out = AttributedString()
        let mark = TBStyle.grammarFill          // 整段只取一次
        let isBody = page.content.paragraphs[p].style == nil
        for (s, sen) in page.content.paragraphs[p].sentences.enumerated() {
            let marked = grammar.contains("\(p)-\(s)")
            for (w, word) in sen.words.enumerated() {
                if s > 0 || w > 0 {
                    var space = AttributedString(" ")
                    if marked && w > 0 { space.backgroundColor = mark }
                    out += space
                }
                let pos = TBPos(p: p, s: s, w: w)
                let fix = page.correction(at: pos)
                var run = AttributedString(TBText.apply(fix, to: word.t))
                if marked { run.backgroundColor = mark }
                if word.isBold && isBody { run.font = .app(size: size, .bold) }
                let core = page.shown(pos)
                guard core.contains(where: \.isLetter) else { out += run; continue }
                run.link = URL(string: "juango-tb://w/\(p)/\(s)/\(w)")
                let entry = Dictionary_.lookup(core)
                let term = entry?.w ?? core.lowercased()
                if let kind = found.kinds[pos] {
                    run.foregroundColor = TBStyle.color(kind)
                    if kind == "word" || kind == "key", isBody { run.font = .app(size: size, .bold) }
                } else {
                    run.foregroundColor = levels ? Self.levelColor(entry?.lv) : Color.primary
                }
                if saved.contains(term) { run.backgroundColor = Color.themeAccent.opacity(0.16) }
                if fix?.isPending == true {
                    run.underlineStyle = Text.LineStyle(pattern: .dash, color: .orange)
                } else if found.phrase.contains(pos) {
                    run.underlineStyle = Text.LineStyle(pattern: .solid, color: TBStyle.color("phrase"))
                } else if model.contains(pos) {   // HWC Chunker 找到、單字表沒有的片語：虛線
                    run.underlineStyle = Text.LineStyle(pattern: .dash, color: TBStyle.color("phrase"))
                }
                out += run
            }
        }
        return out
    }

    /// 本頁文法重點: each marked sentence with the point it uses
    private func grammarList(_ page: TBPage, _ marks: [TBMark], _ index: LessonIndex, scanned: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("本頁文法重點").font(.app(.headline)).padding(.top, 8)
            ForEach(marks) { m in
                VStack(alignment: .leading, spacing: 5) {
                    Text(m.g).font(.app(.subheadline, .semibold)).foregroundStyle(TBStyle.color("grammar"))
                    Text(page.sentence(p: m.p, s: m.s)).font(.app(.subheadline))
                    if let why = m.why, !why.isEmpty {
                        Text("用到：\(why)").font(.app(.footnote)).foregroundStyle(.textSecondary)
                    }
                    if let note = (scanned ? LessonScan.patterns.map(\.grammar) : index.grammar).first(where: { $0.title == m.g })?.note {
                        Text(note).font(.app(.footnote)).foregroundStyle(.textSecondary).lineLimit(4)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .outlinedHardShadow(radius: Radius.md + 7, fill: TBStyle.grammarCard)
                .accessibilityElement(children: .combine)
            }
            Text(scanned ? "依常見句型找出。拍攝本課單字表後，將以課本所列文法重點為準。" : page.content.checkedBy == "ai" ? "由 Apple Intelligence 對照本課單字表的文法重點找出。" : "依本課單字表文法重點的句型找出。")
                .font(.app(.caption)).foregroundStyle(.textSecondary)
        }
    }

    static func levelColor(_ lv: String?) -> Color {
        switch Int(lv ?? "") {
        case 1, 2: Color.knowInk
        case 3, 4: Color.hsnuSky
        case 5, 6: Color.hsnuMagenta
        default: Color.primary
        }
    }
}

/// A 單字表 page as a tidy list: 生字, 一般生字, 片語, then 文法重點.
private struct VocabPageView: View {
    let page: TBPage
    let fontSize: CGFloat
    let saved: Set<String>
    var onTap: (TBEntry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("單字表").font(.app(size: fontSize * 1.55, .bold))
            ForEach(["word", "general", "phrase"], id: \.self) { kind in
                let list = (page.content.entries ?? []).filter { $0.kind == kind }
                if !list.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(LessonIndex.kindName(kind)).font(.app(.title3, .bold)).foregroundStyle(TBStyle.color(kind))
                            .padding(.bottom, 6).accessibilityAddTraits(.isHeader)
                        ForEach(list) { e in
                            Button { onTap(e) } label: { row(e) }.buttonStyle(.press)
                            Divider()
                        }
                    }
                }
            }
            if let grammar = page.content.grammar, !grammar.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("文法重點").font(.app(.title3, .bold)).foregroundStyle(TBStyle.color("grammar")).accessibilityAddTraits(.isHeader)
                    ForEach(Array(grammar.enumerated()), id: \.offset) { i, g in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(i + 1). \(g.title)").font(.app(size: fontSize, .semibold))
                            if let note = g.note { Text(note).font(.app(.subheadline)).foregroundStyle(.textSecondary) }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .outlinedHardShadow(radius: Radius.md + 7, fill: TBStyle.grammarCard)
                    }
                    Text("課文中使用這些文法的句子會加以標示。").font(.app(.caption)).foregroundStyle(.textSecondary)
                }
            }
            if (page.content.entries ?? []).isEmpty && (page.content.grammar ?? []).isEmpty {
                Text("本頁未辨識到單字。").font(.app(.body)).foregroundStyle(.textSecondary)
            }
        }
    }

    private func row(_ e: TBEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            line(e)
            if let ex = e.ex {
                Text(ex).font(.app(.subheadline)).foregroundStyle(.textSecondary).multilineTextAlignment(.leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    private func line(_ e: TBEntry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(e.t).font(.app(size: fontSize, .semibold)).foregroundStyle(.primary)
            if let pos = e.pos { Text(pos).font(.app(.subheadline)).italic().foregroundStyle(.textSecondary) }
            Spacer(minLength: 8)
            Text(e.meaning).font(.app(.subheadline)).foregroundStyle(.textSecondary).multilineTextAlignment(.trailing)
            if saved.contains(Dictionary_.lookup(e.t)?.w ?? e.t) {
                LIcon("checkmark.circle.fill").font(.app(.subheadline)).foregroundStyle(Color.knowInk).accessibilityLabel("已在我的單字")
            }
        }
    }
}

// MARK: - Tapped word

/// The small card for a tapped word: meaning, IPA, level, listen, add to 我的單字, and any suggested fix.
private struct TBWordSheet: View {
    let pageID: UUID
    let lessonID: UUID
    let pos: TBPos
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var saved: Word?
    @State private var editing = false
    @State private var editText = ""
    @State private var lookup: LookupTerm?
    @State private var repairing = false
    @State private var repaired: String?
    @State private var repairNote: String?
    @State private var phrase: LessonPhrase?
    private var shelf: Shelf { .shared }
    @AppStorage("ownBar") private var ownBar = true

    var body: some View {
        NavigationStack {
            page
                .navigationBarTitleDisplayMode(.inline)
                .ownLeadingButton(icon: "xmark", label: "關閉") { dismiss() }
                .toolbar { if !ownBar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } } } }
                .containerBackground(.clear, for: .navigation)
        }
    }

    @ViewBuilder private var page: some View {
        let page = shelf.page(pageID)
        let shown = page?.shown(pos) ?? ""
        let entry = Dictionary_.lookup(shown)
        let fix = page?.correction(at: pos)
        let listed = shelf.index(lessonID).entry(for: shown)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text(entry?.w ?? shown).font(.app(size: 34, .semibold)).lineLimit(1).minimumScaleFactor(0.5)
                    SpeakButton(text: entry?.w ?? shown)
                    Spacer()
                }
                HStack(spacing: 8) {
                    if let ipa = entry?.ipa, !ipa.isEmpty { Text("/\(ipa)/").foregroundStyle(.textSecondary) }
                    if let listed { Chip(text: "這課的\(LessonIndex.kindName(listed.kind))") }
                    if let lv = entry?.lv, Int(lv) != nil { Chip(text: "大考 \(lv) 級") }
                    else if entry?.tags?.contains("toeic") == true { Chip(text: "多益") }
                }
                .font(.app(.subheadline))
                if let listed, !listed.meaning.isEmpty {
                    Text([listed.pos, listed.meaning].compactMap { $0 }.joined(separator: " "))
                        .font(.app(.title3, .semibold)).foregroundStyle(.textSecondary)
                    Text("課本單字表的意思").font(.app(.caption)).foregroundStyle(.textSecondary)
                } else if let entry, !entry.zh.isEmpty {
                    Text([entry.pos, entry.zh.prefix(3).joined(separator: "；")].filter { !$0.isEmpty }.joined(separator: " "))
                        .font(.app(.title3, .semibold)).foregroundStyle(.textSecondary)
                } else {
                    Text("字典未收錄此單字，加入時將自動翻譯。").font(.app(.subheadline)).foregroundStyle(.textSecondary)
                }
                // 這個字在句子裡是片語的一部分：點進去看整個片語
                if let page, let hit = shelf.phrase(at: pos, in: page) {
                    Button { phrase = hit } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(hit.term).font(.app(.headline)).foregroundStyle(.primary)
                                Text((["片語"] + hit.meanings.prefix(2)).joined(separator: "・")).font(.app(.subheadline)).foregroundStyle(.textSecondary).lineLimit(1)
                            }
                            Spacer()
                            LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                        }
                        .padding(14).contentShape(Rectangle())
                        .outlinedHardShadow(radius: Radius.md + 7)
                    }
                    .buttonStyle(.pressCard)
                }
                if let fix, fix.isPending { suggestion(fix) }
                else if let fix, fix.status == "accepted" {
                    Text("原辨識為「\(fix.original)」，已修改為「\(fix.suggestion)」（\(fix.sourceName)）")
                        .font(.app(.footnote)).foregroundStyle(.textSecondary)
                }
                if let saved, saved.inMyWords {
                    Label("已在我的單字", pulso: "checkmark.circle.fill").font(.app(.subheadline, .semibold)).foregroundStyle(Color.knowInk)
                } else {
                    Button { add(entry, shown, listed) } label: { Text("加入我的單字") }
                        .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
                }
                if shelf.aiFixes { repairSection }
                Button { editText = shown; editing = true } label: { Label("修改辨識結果", pulso: "square.and.pencil") }
                    .buttonStyle(PillButtonStyle())
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 22)
            .padding(.top, ownBar ? 58 : 22)
        }
        .themedBackground(insetsScrollContent: false)
        .font(.app(.body))
        .presentationDetents([.medium, .large]).calmSheet()
        .task { saved = Library.word(entry?.w ?? shown, in: ctx) }
        .sheet(item: $lookup) { WordConfirmSheet(term: $0.term) { w in saved = w } }
        .sheet(item: $phrase) { PhraseSheet(phrase: $0) }
        .appAlert("修改辨識結果", isPresented: $editing) {
            TextField("正確的字", text: $editText).autocorrectionDisabled().textInputAutocapitalization(.never)
            Button("儲存") { manual(page) }
            Button("取消", role: .cancel) {}
        } message: { Text("僅修改此單字，課文其他內容不受影響。") }
    }

    @ViewBuilder private var repairSection: some View {
        if let repaired {
            VStack(alignment: .leading, spacing: 10) {
                Text("Apple Intelligence 建議").font(.app(.caption, .semibold)).foregroundStyle(.textSecondary)
                Text(repaired).font(.app(.subheadline))
                Text("AI 無法查看照片，請對照課本確認。").font(.app(.caption)).foregroundStyle(.textSecondary)
                HStack(spacing: 10) {
                    Button {
                        shelf.replaceSentence(page: pageID, p: pos.p, s: pos.s, with: repaired)
                        dismiss()
                    } label: { Text("換成這句") }
                        .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent))
                    Button { self.repaired = nil } label: { Text("保留原文") }.buttonStyle(PillButtonStyle())
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: Radius.md, style: .continuous).fill(Color.orange.opacity(0.12)))
        } else {
            Button {
                guard let sentence = shelf.page(pageID)?.sentence(p: pos.p, s: pos.s) else { return }
                repairing = true; repairNote = nil
                Task {
                    repaired = await OCRFixer.repair(sentence)
                    repairing = false
                    if repaired == nil { repairNote = "沒有可確定修正的內容。" }
                }
            } label: { Label(repairing ? "修復中…" : "以 Apple Intelligence 修復此句", pulso: "wand.and.stars") }
                .buttonStyle(PillButtonStyle())
                .disabled(repairing)
            if let repairNote { Text(repairNote).font(.app(.caption)).foregroundStyle(.textSecondary) }
        }
    }

    private func suggestion(_ fix: TBCorrection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("原本：\(fix.original) → 建議：\(fix.suggestion)").font(.app(.headline))
            Text("由\(fix.sourceName)找出，可能為辨識錯誤").font(.app(.caption)).foregroundStyle(.textSecondary)
            if let page = shelf.page(pageID) {
                Text(page.sentence(p: pos.p, s: pos.s)).font(.app(.subheadline)).foregroundStyle(.textSecondary)
            }
            HStack(spacing: 10) {
                Button { decide(fix, "accepted") } label: { Text("接受") }
                    .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent))
                Button { decide(fix, "rejected") } label: { Text("保留原文") }
                    .buttonStyle(PillButtonStyle())
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: Radius.md, style: .continuous).fill(Color.orange.opacity(0.12)))
    }

    private func decide(_ fix: TBCorrection, _ status: String) {
        var f = fix; f.status = status
        shelf.setCorrection(page: pageID, f)
    }

    private func manual(_ page: TBPage?) {
        let t = editText.trimmingCharacters(in: .whitespaces)
        guard let page, let word = page.content.word(pos), !t.isEmpty else { return }
        shelf.setCorrection(page: pageID, TBCorrection(p: pos.p, s: pos.s, w: pos.w, original: word.core, suggestion: t,
                                                       source: "manual", status: "accepted"))
        saved = Library.word(Dictionary_.lookup(t)?.w ?? t, in: ctx)
    }

    /// with the word list's meanings when the textbook lists the word
    private func add(_ entry: DictEntry?, _ shown: String, _ listed: TBEntry?) {
        let meanings = listed?.zh.flatMap { $0.isEmpty ? nil : $0 }
        if let entry, !entry.zh.isEmpty { saved = Library.add(entry, meanings: meanings, in: ctx) ?? saved }
        else if let listed, let meanings { saved = Library.add(.custom(listed.t, meaning: meanings[0]), meanings: meanings, in: ctx) ?? saved }
        else { lookup = LookupTerm(term: shown.lowercased()) }
    }
}

// MARK: - Tapped phrase

/// 片語的面板：課本的意思、組成和用法、課文那一句，可以加入我的單字
private struct PhraseSheet: View {
    let phrase: LessonPhrase
    /// 「只看單字」：關掉這個面板後開單字的
    var onWord: ((WordTap) -> Void)?
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var saved: Word?
    @State private var lookup: LookupTerm?
    @AppStorage("ownBar") private var ownBar = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(phrase.term).font(.app(size: 30, .semibold))
                        SpeakButton(text: phrase.term)
                        Spacer()
                    }
                    Chip(text: phrase.listed == nil ? "片語" : "這課的片語")
                    if let e = phrase.listed, !e.meaning.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text([e.pos, e.meaning].compactMap { $0 }.joined(separator: " "))
                                .font(.app(.title3, .semibold)).foregroundStyle(.textSecondary)
                            Text("課本單字表的意思").font(.app(.caption)).foregroundStyle(.textSecondary)
                        }
                    }
                    if let m = phrase.match {
                        PhraseCard(phrase: m.phrase, matched: m.matched)
                            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                            .outlinedHardShadow(radius: Radius.md + 7)
                    }
                    if let s = phrase.sentence, !s.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(s)
                            Text("課文中的句子").font(.app(.caption)).foregroundStyle(.textSecondary)
                        }
                    }
                    if phrase.meanings.isEmpty {
                        Text("字典未收錄此片語，加入時將自動翻譯。").font(.app(.subheadline)).foregroundStyle(.textSecondary)
                    }
                    if let saved, saved.inMyWords {
                        Label("已在我的單字", pulso: "checkmark.circle.fill").font(.app(.subheadline, .semibold)).foregroundStyle(Color.knowInk)
                    } else {
                        Button { add() } label: { Text("加入我的單字") }
                            .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
                    }
                    if let t = phrase.tapped, let onWord, let word = Shelf.shared.page(t.page)?.shown(t.pos) {
                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onWord(t) }   // 等這個面板收完
                        } label: { Text("只看單字「\(word)」") }
                            .buttonStyle(PillButtonStyle())
                    }
                }
                .padding(.horizontal, 22).padding(.bottom, 22).padding(.top, ownBar ? 58 : 22)
            }
            .themedBackground(insetsScrollContent: false)
            .font(.app(.body))
            .navigationBarTitleDisplayMode(.inline)
            .ownLeadingButton(icon: "xmark", label: "關閉") { dismiss() }
            .toolbar { if !ownBar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } } } }
            .containerBackground(.clear, for: .navigation)
        }
        .presentationDetents([.medium, .large]).calmSheet()
        .task { saved = Library.word(phrase.term, in: ctx) }
        .sheet(item: $lookup) { WordConfirmSheet(term: $0.term) { w in saved = w } }
    }

    private func add() {
        let meanings = phrase.meanings
        guard !meanings.isEmpty else { lookup = LookupTerm(term: phrase.term); return }
        let isNew = Library.word(phrase.term, in: ctx) == nil
        let entry = Dictionary_.lookup(phrase.term).flatMap { $0.w == phrase.term ? $0 : nil } ?? .custom(phrase.term, meaning: meanings[0])
        guard let w = Library.add(entry, meanings: meanings, in: ctx) else { return }
        // 課文那一句真的用到這個片語才當例句
        if let ex = phrase.sentence, isNew || w.example.isEmpty, WordMatch.found(w.term, in: ex) {
            w.example = ex; w.exampleZh = ""
        }
        try? ctx.save()
        saved = w
    }
}

// MARK: - 這課的生字

private struct LessonWordsView: View {
    let lessonID: UUID
    @Environment(\.modelContext) private var ctx
    @Query(filter: #Predicate<Word> { $0.inMyWords }) private var mine: [Word]
    @State private var lookup: LookupTerm?
    @State private var phrase: LessonPhrase?
    @State private var draft: BookDraft?
    @State private var note: String?
    @State private var partial: Int?
    /// bold words ticked to be added together
    /// what 全部加入 / 加入所選 was asked to add, for when the quota only takes part of it
    @State private var batch: [LessonWord] = []
    @State private var picked: Set<String> = []
    /// meanings the AI supplied for bold words the dictionary doesn't have
    @State private var filled: [String: AIWordInfo] = [:]
    @State private var filling = false
    @State private var practice: StudyRequest?
    @State private var startAfterAdd = false
    private var shelf: Shelf { .shared }

    var body: some View {
        let saved = Set(mine.map(\.term))
        let all = shelf.lessonWords(lessonID)
        let fresh = all.filter { !saved.contains($0.entry.w) }
        let fromList = !shelf.index(lessonID).entries.isEmpty
        // bold words wait to be confirmed one by one, so "全部加入" leaves them out
        let pending = fresh.filter { $0.kind == "bold" }.map { w -> LessonWord in
            guard let i = filled[w.entry.w] else { return w }
            return LessonWord(entry: i.entry(for: w.entry.w), kind: w.kind, meanings: i.meanings, example: w.example, unsure: w.unsure)
        }
        let addable = pending.filter { !$0.entry.zh.isEmpty && !$0.unsure }
        let chosen = addable.filter { picked.contains($0.entry.w) }
        let blank = pending.filter { $0.entry.zh.isEmpty }.map(\.entry.w)
        let ready = fresh.filter { $0.kind != "bold" && !(LessonScan.markWords && $0.kind == "dict") }
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if fresh.isEmpty {
                    SectionBox(header: "本課生字") {
                        Text(all.isEmpty ? "本課尚無大考或多益單字。拍攝課本單字表後，將以課本所列生字為準。"
                             : "本課生字均已收錄於「我的單字」。")
                            .font(.app(.subheadline)).foregroundStyle(.textSecondary)
                            .padding(.vertical, 8)
                    }
                }
                ForEach(["word", "general", "key", "phrase"] + (LessonScan.markWords ? [] : ["dict"]), id: \.self) { kind in
                    let list = fresh.filter { $0.kind == kind }
                    if !list.isEmpty {
                        SectionBox(header: kind == "dict" ? "本課生字" : LessonIndex.kindName(kind),
                                   footer: kind == "key" ? "大考 4 級以上與雅思、托福單字。拍攝本課單字表後，將以課本所列生字為準。"
                                       : kind == "dict" ? "本課尚未收藏的大考字和多益字。" : nil) {
                            VStack(spacing: 0) {
                                ForEach(Array(list.enumerated()), id: \.element.id) { i, w in
                                    if i > 0 { Divider() }
                                    Button { open(w) } label: {
                                        row(w).sectionRow().contentShape(Rectangle())
                                    }
                                    .buttonStyle(.press)
                                }
                            }
                        }
                    }
                }
                if !pending.isEmpty {
                    SectionBox(header: "課文粗體字・待確認",
                               footer: "依印刷粗細判斷，可能有誤。意思取自內建字典或標示的 AI 補充，請對照課本後再加入。") {
                        VStack(spacing: 0) {
                            ForEach(Array(pending.enumerated()), id: \.element.id) { i, w in
                                if i > 0 { Divider() }
                                pendingRow(w).sectionRow()
                            }
                            if !addable.isEmpty {
                                Divider()
                                Button {
                                    picked = chosen.count == addable.count ? [] : Set(addable.map(\.entry.w))
                                } label: {
                                    HStack {
                                        Label(chosen.count == addable.count ? "取消全選" : "全選", pulso: "checklist")
                                            .foregroundStyle(Color.themeAccent)
                                        Spacer()
                                    }
                                    .sectionRow().contentShape(Rectangle())
                                }
                                .buttonStyle(.press)
                                Divider()
                                Button { addAll(chosen, thenStudy: false); picked = [] } label: {
                                    HStack {
                                        Label("加入所選 \(chosen.count) 個", pulso: "plus.circle").foregroundStyle(Color.themeAccent)
                                        Spacer()
                                    }
                                    .sectionRow().contentShape(Rectangle())
                                }
                                .buttonStyle(.press)
                                .disabled(chosen.isEmpty)
                            }
                            if !blank.isEmpty, WordTranslator.shared.provider != .none {
                                Divider()
                                Button {
                                    filling = true
                                    Task {
                                        filled.merge(await WordTranslator.shared.translate(blank)) { _, new in new }
                                        filling = false
                                    }
                                } label: {
                                    HStack {
                                        Label(filling ? "查詢中…" : "以 AI 補充 \(blank.count) 個單字的意思", pulso: "sparkles")
                                            .foregroundStyle(Color.themeAccent)
                                        Spacer()
                                    }
                                    .sectionRow().contentShape(Rectangle())
                                }
                                .buttonStyle(.press)
                                .disabled(filling)
                            }
                        }
                    }
                }
                if !ready.isEmpty {
                    SectionBox(footer: fromList ? "將以課本單字表的意思加入。" : nil) {
                        VStack(spacing: 0) {
                            Button { addAll(ready, thenStudy: false) } label: {
                                HStack {
                                    Label("全部加入 \(ready.count) 個", pulso: "plus.circle").foregroundStyle(Color.themeAccent)
                                    Spacer()
                                }
                                .sectionRow().contentShape(Rectangle())
                            }
                            .buttonStyle(.press)
                            Divider()
                            Button { addAll(ready, thenStudy: true) } label: {
                                HStack {
                                    Label("加入並開始練習", pulso: "play.circle").foregroundStyle(Color.themeAccent)
                                    Spacer()
                                }
                                .sectionRow().contentShape(Rectangle())
                            }
                            .buttonStyle(.press)
                        }
                    }
                }
                if !all.isEmpty {
                    SectionBox(footer: "將本課單字分享給使用相同課本的同學，不含課文與照片。") {
                        Button { submitLesson() } label: {
                            HStack {
                                Label("投稿本課單字", pulso: "square.and.arrow.up").foregroundStyle(Color.themeAccent)
                                Spacer()
                            }
                            .sectionRow().contentShape(Rectangle())
                        }
                        .buttonStyle(.press)
                    }
                }
                let easy = LessonScan.markWords ? fresh.filter { $0.kind == "dict" } : []
                if !easy.isEmpty {
                    SectionBox(header: "其他單字", footer: "較基礎的大考字與多益字，可點選後個別加入。") {
                        VStack(spacing: 0) {
                            ForEach(Array(easy.enumerated()), id: \.element.id) { i, w in
                                if i > 0 { Divider() }
                                Button { open(w) } label: {
                                    row(w).sectionRow().contentShape(Rectangle())
                                }
                                .buttonStyle(.press)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28)
        }
        .sheet(item: $lookup) { WordConfirmSheet(term: $0.term) }
        .sheet(item: $phrase) { PhraseSheet(phrase: $0) }
        .fullScreenCover(item: $draft) { BookSubmitView(draft: $0) }
        .appAlert(note ?? "", isPresented: Binding(get: { note != nil }, set: { if !$0 { note = nil } })) { Button("好") {} }
        .quotaPartial($partial) { add(batch, thenStudy: startAfterAdd) }
        .fullScreenCover(item: $practice) { StudyFlow(request: $0) }
    }

    private func submitLesson() {
        guard Cloud.shared.signedIn else { note = "投稿前請先至「設定 › 帳號」登入。"; return }
        let d = BookDraft(lesson: lessonID)
        if d.words.count < BookWords.minWords { note = "至少需要 \(BookWords.minWords) 個附中文意思的單字，請先拍攝本課的單字表。" } else { draft = d }
    }

    private func open(_ w: LessonWord) {
        if w.kind == "phrase" || w.entry.w.contains(" ") { phrase = LessonPhrase(w) } else { lookup = LookupTerm(term: w.entry.w) }
    }

    private func row(_ w: LessonWord) -> some View {
        HStack {
            Text(w.entry.w).font(.app(.headline)).foregroundStyle(.primary)
            Text(w.meanings?.first ?? w.entry.zh.first ?? "").font(.app(.subheadline)).foregroundStyle(.textSecondary).lineLimit(1)
            Spacer()
            if Int(w.entry.lv) != nil { Text("\(w.entry.lv) 級").font(.app(.caption)).foregroundStyle(.textSecondary) }
            else if ["雅思", "托福"].contains(w.entry.lv) { Text(w.entry.lv).font(.app(.caption)).foregroundStyle(.textSecondary) }
            else if w.entry.tags?.contains("toeic") == true { Text("多益").font(.app(.caption)).foregroundStyle(.textSecondary) }
        }
    }

    private func pendingRow(_ w: LessonWord) -> some View {
        let meaning = w.entry.zh.prefix(3).joined(separator: "；")
        return HStack(alignment: .top, spacing: 10) {
            Button { lookup = LookupTerm(term: w.entry.w) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(w.entry.w).font(.app(.headline)).foregroundStyle(.primary)
                        Text(w.entry.pos).font(.app(.caption)).italic().foregroundStyle(.textSecondary)
                        if filled[w.entry.w] != nil { Text("AI 補充").font(.app(.caption, .semibold)).foregroundStyle(.orange) }
                        if w.unsure { Text("辨識待確認").font(.app(.caption, .semibold)).foregroundStyle(.orange) }
                    }
                    Text(meaning.isEmpty ? "中文待確認" : meaning).font(.app(.subheadline)).foregroundStyle(.textSecondary)
                    if let ex = w.example { Text(ex).font(.app(.caption)).foregroundStyle(.textSecondary).lineLimit(3) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.press)
            // without a meaning or a sure reading, the word goes through the confirm sheet instead
            if !meaning.isEmpty && !w.unsure {
                Button { picked.formSymmetricDifference([w.entry.w]) } label: {
                    LIcon(picked.contains(w.entry.w) ? "checkmark.circle.fill" : "circle")
                }
                .buttonStyle(.press).foregroundStyle(Color.themeAccent)
                .accessibilityLabel("選取 \(w.entry.w)")
            }
        }
    }

    private func addAll(_ words: [LessonWord], thenStudy: Bool) {
        startAfterAdd = thenStudy
        batch = words
        partial = WordQuota.batch(words.map(\.entry), list: nil, in: ctx) { add(words, thenStudy: thenStudy) }
    }

    private func add(_ words: [LessonWord], thenStudy: Bool) {
        let added = words.compactMap { w -> Word? in
            let isNew = Library.word(w.entry.w, in: ctx) == nil
            guard let word = Library.add(w.entry, meanings: w.meanings, in: ctx) else { return nil }
            // the textbook's own sentence, over the dictionary's, when it really uses the word
            if let ex = w.example, isNew || word.example.isEmpty, WordMatch.found(word.term, in: ex) {
                word.example = ex; word.exampleZh = ""
            }
            return word
        }
        try? ctx.save()
        if thenStudy, !added.isEmpty { practice = StudyRequest(title: shelf.lesson(lessonID)?.title ?? "本課生字", words: added) }
    }
}

// MARK: - Importing

/// VisionKit's document camera: finds the page edges, straightens them and takes several pages in a row.
struct DocumentCamera: View {
    var onPages: ([UIImage]) -> Void
    var body: some View {
        if VNDocumentCameraViewController.isSupported { Scanner(onPages: onPages) } else { CameraPicker { onPages([$0]) } }
    }

    private struct Scanner: UIViewControllerRepresentable {
        var onPages: ([UIImage]) -> Void
        @Environment(\.dismiss) private var dismiss

        func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
            let vc = VNDocumentCameraViewController()
            vc.delegate = context.coordinator
            return vc
        }
        func updateUIViewController(_ vc: VNDocumentCameraViewController, context: Context) {}
        func makeCoordinator() -> Coordinator { Coordinator(self) }

        final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
            let parent: Scanner
            init(_ p: Scanner) { parent = p }
            func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
                parent.onPages((0..<scan.pageCount).map { scan.imageOfPage(at: $0) })
                parent.dismiss()
            }
            func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { parent.dismiss() }
            func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { parent.dismiss() }
        }
    }
}

enum PDFPages {
    /// each page drawn about 2000 px on the long side (up to 30 pages)
    static func images(_ url: URL) -> [UIImage] {
        guard let doc = PDFDocument(url: url) else { return [] }
        return (0..<min(doc.pageCount, 30)).compactMap { doc.page(at: $0) }.map { page in
            let r = page.bounds(for: .mediaBox)
            let k = 2000 / max(r.width, r.height, 1)
            return page.thumbnail(of: CGSize(width: r.width * k, height: r.height * k), for: .mediaBox)
        }
    }
}
