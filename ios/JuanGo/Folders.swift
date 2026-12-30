import SwiftData
import SwiftUI

/// 資料夾，像檔案管理器一樣可以一層一層放：清單的 `folder` 存完整路徑「高一/英文」（舊版 App 會把整串當成一個名稱，資料不會壞）。
/// 裡面沒有清單的資料夾記在同步紀錄裡（`SyncRecords` 的 "folder"），所以空資料夾也留得住、也會同步。和 Android 的 store.dart 相同。
@MainActor @Observable final class Folders {
    static let shared = Folders()

    /// 記在同步紀錄裡的資料夾
    private(set) var kept: Set<String> = []
    private init() { reload() }

    /// 同步紀錄換過內容之後呼叫
    func reload() {
        let now = Set(SyncRecords.changes.compactMap { $0.kind == "folder" && $0.on ? $0.list : nil })
        if now != kept { kept = now }
    }

    private func mark(_ path: String, _ on: Bool) {
        guard !path.isEmpty, kept.contains(path) != on else { return }
        SyncRecords.mark("folder", on: on, list: path)
        if on { kept.insert(path) } else { kept.remove(path) }
    }

    // MARK: 路徑

    nonisolated static func name(_ path: String) -> String { path.split(separator: "/").last.map(String.init) ?? "" }
    nonisolated static func parent(_ path: String) -> String { path.split(separator: "/").dropLast().joined(separator: "/") }
    nonisolated static func join(_ parent: String, _ name: String) -> String { parent.isEmpty ? name : parent + "/" + name }
    nonisolated static func depth(_ path: String) -> Int { path.split(separator: "/").count - 1 }
    /// 給人看的：「高一 › 英文」
    nonisolated static func display(_ path: String) -> String { path.split(separator: "/").joined(separator: " › ") }
    /// 名稱裡的 / 換成全形，不會被當成下一層
    nonisolated static func clean(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/", with: "／")
    }
    nonisolated static func contains(_ folder: String, _ path: String) -> Bool { path == folder || path.hasPrefix(folder + "/") }

    // MARK: 查詢

    /// 全部資料夾（含每一層的上層），照樹狀順序
    func all(_ lists: [WordList]) -> [String] {
        var out = Set<String>()
        for p in kept.union(lists.map(\.folder)) {
            var path = p.split(separator: "/").joined(separator: "/")
            while !path.isEmpty, out.insert(path).inserted { path = Self.parent(path) }
        }
        return out.sorted { a, b in
            let x = a.split(separator: "/"), y = b.split(separator: "/")
            for (i, j) in zip(x, y) where i != j {
                let r = i.localizedStandardCompare(j)
                return r == .orderedSame ? i < j : r == .orderedAscending
            }
            return x.count < y.count
        }
    }

    /// 這一層裡的資料夾；"" 是最外層
    func children(of path: String, _ lists: [WordList]) -> [String] { all(lists).filter { Self.parent($0) == path } }

    /// 資料夾裡直接看得到幾樣東西
    func count(in path: String, _ lists: [WordList]) -> Int { children(of: path, lists).count + lists.count { $0.folder == path } }

    // MARK: 變動（呼叫的人要存檔）

    func create(_ path: String) { mark(path, true) }

    func removeAll() { for p in kept { mark(p, false) } }

    func move(_ list: WordList, to path: String) {
        mark(list.folder, true)   // 最後一個清單搬走後，原本的資料夾還在
        mark(path, true)
        list.file(inFolder: path)
    }

    /// 改名或搬到別的地方：裡面的清單和資料夾一起跟著走
    func repath(_ old: String, to new: String, _ lists: [WordList]) {
        guard old != new, !old.isEmpty, !new.isEmpty, !Self.contains(old, new) else { return }
        for l in lists where Self.contains(old, l.folder) { l.file(inFolder: new + l.folder.dropFirst(old.count)) }
        for p in kept where Self.contains(old, p) { mark(p, false); mark(new + p.dropFirst(old.count), true) }
        mark(new, true)
    }

    /// 解散：裡面的東西移到上一層
    func dissolve(_ path: String, _ lists: [WordList]) {
        let up = Self.parent(path)
        func moved(_ p: String) -> String { p == path ? up : Self.join(up, String(p.dropFirst(path.count + 1))) }
        for l in lists where Self.contains(path, l.folder) { l.file(inFolder: moved(l.folder)) }
        for p in kept where Self.contains(path, p) {
            mark(p, false)
            if p != path { mark(moved(p), true) }
        }
        mark(up, true)
    }

    /// 可以把資料夾搬到這裡：不能放進自己裡面，那一層也不能有同名的
    func canMove(_ folder: String, to parent: String, _ lists: [WordList]) -> Bool {
        !Self.contains(folder, parent) && !all(lists).contains(Self.join(parent, Self.name(folder)))
    }
}

struct FolderRoute: Hashable { let path: String }

/// 要移到別的資料夾的東西
enum FolderItem: Identifiable {
    case list(WordList), folder(String)
    var id: String { switch self { case .list(let l): "l\(l.persistentModelID.hashValue)"; case .folder(let p): "f\(p)" } }
    @MainActor var parent: String { switch self { case .list(let l): l.folder; case .folder(let p): Folders.parent(p) } }
}

/// The list being renamed, and the list or folder being moved, on one screen.
struct ListEditing {
    var renaming: WordList?
    var moving: FolderItem?
    var name = ""
    mutating func rename(_ l: WordList) { name = l.name; renaming = l }
}

private struct ListEditingModifier: ViewModifier {
    @Binding var editing: ListEditing
    var onMovedFolder: (String) -> Void
    @Environment(\.modelContext) private var ctx

    func body(content: Content) -> some View {
        content
            .appAlert("重新命名清單", isPresented: Binding(get: { editing.renaming != nil }, set: { if !$0 { editing.renaming = nil } })) {
                TextField("清單名稱", text: $editing.name)
                Button("儲存") { editing.renaming?.rename(to: editing.name, in: ctx) }
                    .disabled(!WordList.isNewName(editing.name, in: ctx))
                Button("取消", role: .cancel) {}
            }
            .sheet(item: $editing.moving) { MoveToFolderSheet(item: $0, onMovedFolder: onMovedFolder) }
    }
}

extension View {
    /// onMovedFolder：資料夾搬完後的新路徑（停在那個資料夾的頁面要跟著換）
    func listEditing(_ editing: Binding<ListEditing>, onMovedFolder: @escaping (String) -> Void = { _ in }) -> some View {
        modifier(ListEditingModifier(editing: editing, onMovedFolder: onMovedFolder))
    }
}

/// 「建立新清單」「建立新資料夾」：最外層和每個資料夾裡都有
struct NewItemRows: View {
    let folder: String
    @Environment(\.modelContext) private var ctx
    @State private var newList = false
    @State private var name = ""
    @State private var newFolder = false

    var body: some View {
        SectionBox {
            VStack(spacing: 0) {
                row("建立新清單", "plus.circle.fill") { name = ""; newList = true }
                Divider().padding(.leading, 38)
                row("建立新資料夾", "folder.badge.plus") { newFolder = true }
            }
        }
        .sheet(isPresented: $newFolder) { FolderEditor(folder: nil, parent: folder) }
        .appAlert("建立新清單", isPresented: $newList) {
            TextField("清單名稱", text: $name)
            Button("建立") {
                let n = name.trimmingCharacters(in: .whitespaces)
                guard WordList.isNewName(n, in: ctx) else { return }
                let l = WordList(name: n)
                ctx.insert(l)
                if !folder.isEmpty { Folders.shared.move(l, to: folder) }
                try? ctx.save()
            }
            .disabled(!WordList.isNewName(name, in: ctx))
            Button("取消", role: .cancel) {}
        }
    }

    private func row(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                LIcon(icon).foregroundStyle(Color.themeAccent).frame(width: 24)
                Text(title).font(.app(.headline)).foregroundStyle(Color.themeAccent)
                Spacer()
            }
            .sectionRow().contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }
}

/// A saved list's row: hold it to rename, move or delete.
struct ListRow: View {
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
        .buttonStyle(.press)
        .appContextMenu {
            AppMenuRow(title: "重新命名", icon: "pencil") { editing.rename(list) }
            AppMenuRow(title: "移到資料夾", icon: "folder") { editing.moving = .list(list) }
            AppMenuRow(title: "刪除清單", icon: "trash", destructive: true) { Library.remove([list], in: ctx) }
        }
    }
}

/// 一層裡的資料夾
struct FolderRows: View {
    let parent: String
    @Binding var editing: ListEditing
    @Query private var lists: [WordList]

    var body: some View {
        let folders = Folders.shared.children(of: parent, lists)
        if !folders.isEmpty {
            SectionBox(header: "資料夾") {
                VStack(spacing: 0) {
                    ForEach(Array(folders.enumerated()), id: \.element) { i, f in
                        if i > 0 { Divider().padding(.leading, 38) }
                        FolderRow(path: f, count: Folders.shared.count(in: f, lists), editing: $editing)
                    }
                }
            }
        }
    }
}

/// A folder's row: hold it to edit, move or dissolve it.
private struct FolderRow: View {
    let path: String
    let count: Int
    @Binding var editing: ListEditing
    @Environment(\.modelContext) private var ctx
    @Query private var lists: [WordList]
    @State private var editingFolder = false
    @State private var confirmDissolve = false

    var body: some View {
        NavigationLink(value: FolderRoute(path: path)) {
            HStack(spacing: 14) {
                LIcon("folder.fill").foregroundStyle(Color.themeAccent).frame(width: 24)
                Text(Folders.name(path)).foregroundStyle(.primary)
                Spacer()
                Text("\(count)").foregroundStyle(.textSecondary).monospacedDigit()
                LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
            }
            .sectionRow()
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .appContextMenu {
            AppMenuRow(title: "編輯資料夾", icon: "pencil") { editingFolder = true }
            AppMenuRow(title: "移到資料夾", icon: "folder") { editing.moving = .folder(path) }
            AppMenuRow(title: "解散資料夾", icon: "folder.badge.minus") { confirmDissolve = true }
        }
        .sheet(isPresented: $editingFolder) { FolderEditor(folder: path) }
        .appAlert("解散資料夾「\(Folders.name(path))」？", isPresented: $confirmDissolve) {
            Button("解散", role: .destructive) { Folders.shared.dissolve(path, lists); try? ctx.save() }
            Button("取消", role: .cancel) {}
        } message: { Text(dissolveNote(path)) }
    }
}

private func dissolveNote(_ path: String) -> String {
    let up = Folders.parent(path)
    return up.isEmpty ? "其中的清單與資料夾會移到最外層，單字均會保留。" : "其中的清單與資料夾會移到「\(Folders.name(up))」，單字均會保留。"
}

private struct MoveToFolderSheet: View {
    let item: FolderItem
    var onMovedFolder: (String) -> Void = { _ in }
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WordList.createdAt) private var lists: [WordList]
    @State private var creating = false
    @State private var newName = ""
    @AppStorage("ownBar") private var ownBar = true

    private var moving: String? { if case .folder(let p) = item { p } else { nil } }
    /// 新資料夾建在目前這一層
    private var created: String { Folders.join(item.parent, Folders.clean(newName)) }
    private var canCreate: Bool { !Folders.clean(newName).isEmpty && !Folders.shared.all(lists).contains(created) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SectionBox {
                        Button { newName = ""; creating = true } label: {
                            HStack {
                                Label { Text("建立新資料夾").foregroundStyle(Color.themeAccent) } icon: { LIcon("plus.circle.fill").foregroundStyle(Color.themeAccent) }
                                    .font(.app(.headline))
                                Spacer()
                            }
                            .sectionRow().contentShape(Rectangle())
                        }
                        .buttonStyle(.press)
                    }
                    SectionBox {
                        VStack(spacing: 0) {
                            row("不放入資料夾", "")
                            // 不能搬進自己裡面，所以自己和下層都不列
                            ForEach(Folders.shared.all(lists).filter { p in moving.map { !Folders.contains($0, p) } ?? true }, id: \.self) { p in
                                Divider()
                                row(Folders.name(p), p)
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
                Button("建立") { if canCreate { move(to: created) } }.disabled(!canCreate)
                Button("取消", role: .cancel) {}
            }
        }
    }

    @ViewBuilder private func row(_ title: String, _ folder: String) -> some View {
        let here = item.parent == folder
        // 那一層已經有同名的資料夾
        let blocked = !here && moving.map { !Folders.shared.canMove($0, to: folder, lists) } ?? false
        Button { move(to: folder) } label: {
            HStack {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).foregroundStyle(.primary)
                        if blocked { Text("已有同名資料夾").font(.app(.caption)).foregroundStyle(.textSecondary) }
                    }
                } icon: { LIcon(folder.isEmpty ? "tray" : "folder.fill").foregroundStyle(Color.themeAccent) }
                Spacer()
                if here { LIcon("checkmark").foregroundStyle(Color.themeAccent) }
            }
            .padding(.leading, folder.isEmpty ? 0 : CGFloat(Folders.depth(folder)) * 22)
            .sectionRow().contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(blocked)
    }

    private func move(to folder: String) {
        switch item {
        case .list(let l): Folders.shared.move(l, to: folder)
        case .folder(let p) where Folders.parent(p) != folder:
            let new = Folders.join(folder, Folders.name(p))
            if !folder.isEmpty { Folders.shared.create(folder) }
            Folders.shared.create(Folders.parent(p))
            Folders.shared.repath(p, to: new, lists)
            onMovedFolder(new)
        default: break
        }
        try? ctx.save()
        dismiss()
    }
}

/// A new folder, or an existing one's name and which lists are in it.
struct FolderEditor: View {
    let folder: String?
    /// 新資料夾建在哪一層
    var parent = ""
    var onSave: (String) -> Void = { _ in }
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WordList.createdAt) private var lists: [WordList]
    @State private var name = ""
    @State private var picked = Set<PersistentIdentifier>()
    @AppStorage("ownBar") private var ownBar = true

    private var up: String { folder.map(Folders.parent) ?? parent }
    private var trimmed: String { Folders.clean(name) }
    private var path: String { Folders.join(up, trimmed) }
    private var taken: Bool { !trimmed.isEmpty && path != folder && Folders.shared.all(lists).contains(path) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SectionBox(footer: taken ? "這裡已有同名資料夾。" : up.isEmpty ? nil : "位置：\(Folders.display(up))") {
                        TextField("資料夾名稱", text: $name).sectionRow()
                    }
                    if !lists.isEmpty {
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
                                                if !l.folder.isEmpty, l.folder != folder { Text("目前在「\(Folders.display(l.folder))」").font(.app(.caption)).foregroundStyle(.textSecondary) }
                                            }
                                            Spacer()
                                        }
                                        .sectionRow().contentShape(Rectangle())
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
            .foregroundStyle(.primary)
            .navigationTitle(folder == nil ? "新資料夾" : "編輯資料夾")
            .ownLeadingButton(icon: "xmark", label: "取消") { dismiss() }
            .ownBarItems((trimmed.isEmpty || taken) ? [] : [
                OwnBarButton(title: "儲存", icon: "checkmark") { save() }
            ], back: false)
            .toolbar {
                if !ownBar {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("儲存") { save() }.disabled(trimmed.isEmpty || taken) }
                }
            }
            .onAppear {
                guard let folder, name.isEmpty else { return }
                name = Folders.name(folder)
                picked = Set(lists.filter { $0.folder == folder }.map(\.persistentModelID))
            }
        }
    }

    private func save() {
        let path = path
        if let folder { Folders.shared.repath(folder, to: path, lists) }
        Folders.shared.create(path)
        for l in lists {
            if picked.contains(l.persistentModelID) { Folders.shared.move(l, to: path) }
            else if l.folder == path { Folders.shared.move(l, to: up) }   // 拿出來就回到上一層
        }
        try? ctx.save()
        onSave(path)
        dismiss()
    }
}

struct FolderView: View {
    @State var path: String
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WordList.createdAt) private var lists: [WordList]
    @State private var editingList = ListEditing()
    @State private var editingFolder = false
    @State private var confirmDissolve = false
    @AppStorage("ownBar") private var ownBar = true

    private var inside: [WordList] { lists.filter { $0.folder == path } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                NewItemRows(folder: path)
                FolderRows(parent: path, editing: $editingList)
                if !inside.isEmpty {
                    SectionBox(header: "清單") {
                        VStack(spacing: 0) {
                            ForEach(Array(inside.enumerated()), id: \.element.id) { i, l in
                                if i > 0 { Divider().padding(.leading, 38) }
                                ListRow(list: l, editing: $editingList)
                            }
                        }
                    }
                } else if Folders.shared.children(of: path, lists).isEmpty {
                    EmptyState("資料夾內尚無內容", icon: "tray").frame(maxWidth: .infinity).padding(.top, 24)
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .navigationTitle(Folders.name(path))
        .themedBackground(title: Folders.name(path))
        .listEditing($editingList) { new in
            // 搬的可能是這一頁自己，也可能是裡面的資料夾
            if Folders.name(new) == Folders.name(path), !Folders.shared.all(lists).contains(path) { path = new }
        }
        .sheet(isPresented: $editingFolder) { FolderEditor(folder: path) { path = $0 } }
        .appAlert("解散資料夾「\(Folders.name(path))」？", isPresented: $confirmDissolve) {
            Button("解散", role: .destructive) { Folders.shared.dissolve(path, lists); try? ctx.save(); dismiss() }
            Button("取消", role: .cancel) {}
        } message: { Text(dissolveNote(path)) }
        .ownBarItems([], menu: ("資料夾選項", "ellipsis.circle")) { menuItems }
        .toolbar {
            if !ownBar { ToolbarItem { AppPopMenu { menuItems } label: { Label("資料夾選項", pulso: "ellipsis.circle") } } }
        }
    }

    @ViewBuilder private var menuItems: some View {
        AppMenuRow(title: "編輯資料夾", icon: "pencil") { editingFolder = true }
        AppMenuRow(title: "移到資料夾", icon: "folder") { editingList.moving = .folder(path) }
        AppMenuRow(title: "解散資料夾", icon: "folder.badge.minus") { confirmDissolve = true }
    }
}
