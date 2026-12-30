// 群組：積分榜和共同清單（伺服器端在 supabase/48_群組.sql），以及分享代碼的期限。
// 和 Android 版 android/lib/groups.dart 相同。

import SwiftData
import SwiftUI

// MARK: 傳給別人的單字（群組共同清單、課本投稿共用）

/// 只有單字、詞性、中文：不含例句、課文和學習進度
struct SharedWord: Decodable, Identifiable, Hashable {
    var w: String
    var pos = ""
    var zh: [String] = []
    var id: String { w }
    var json: [String: Any] { ["w": w, "pos": pos, "zh": zh] }

    /// 做成和分享清單同一種檔案，加入時走同一套上限和合併規則；頁面沒寫的用字典補
    static func file(_ name: String, _ words: [SharedWord]) -> BackupFile {
        BackupFile(kind: .list, words: words.map { x in
            let d = Dictionary_.lookup(x.w).flatMap { $0.w == x.w ? $0 : nil }
            return .init(term: x.w, ipa: d?.ipa ?? "", pos: x.pos.isEmpty ? d?.pos ?? "" : x.pos, meanings: x.zh.isEmpty ? d?.zh ?? [] : x.zh,
                         definition: d?.def ?? "", example: d?.ex ?? "", exampleZh: d?.exZh ?? "", cefr: d?.lv ?? "—")
        }, lists: [.init(name: name, terms: words.map(\.w))])
    }
}

extension SharedWord {
    init(_ w: Word) { self.init(w: w.term, pos: w.pos, zh: w.meanings) }
}

/// 一列單字：英文、詞性、中文
struct SharedWordRow: View {
    let word: SharedWord
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(word.w).font(.app(.headline)).foregroundStyle(.primary)
            let sub = "\(word.pos) \(word.zh.joined(separator: "・"))".trimmingCharacters(in: .whitespaces)
            if !sub.isEmpty { Text(sub).font(.app(.subheadline)).foregroundStyle(.textSecondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// 選自己的哪個清單（我的單字，或其中一個清單）
struct OwnWordsSheet: View {
    let title: String
    /// 多一區「立即加入」：當場加的單字放進這個名稱的清單，加完直接選它
    var quickList: String? = nil
    let onPick: (String, [SharedWord]) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @AppStorage("ownBar") private var ownBar = true
    @Query(filter: #Predicate<Word> { $0.inMyWords }) private var mine: [Word]
    @Query(sort: \WordList.createdAt) private var lists: [WordList]
    @State private var ways = AddWays()
    @State private var typing = false
    @State private var text = ""
    @State private var lookup: LookupTerm?

    /// 剛建好的清單：查詢晚一拍才更新，先用這個，接著打開的畫面才拿得到清單
    @State private var made: WordList?
    private var quick: WordList? { quickList.flatMap { n in lists.first { $0.name == n } } ?? made }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let quick, !quick.words.isEmpty {
                        SectionBox(footer: "已存入清單「\(quick.name)」。可以繼續加入，完成後再投稿。") {
                            ActionRow(title: "投稿剛加入的 \(quick.words.count) 個單字", icon: "checkmark.circle.fill") { pick(quick.name, quick.words) }
                                .font(.app(.headline))
                        }
                    }
                    if quickList != nil {
                        SectionBox(header: "立即加入") {
                            VStack(spacing: 0) {
                                AddWayRow("輸入單字", "pencil") { text = ""; typing = true }
                                Divider().padding(.leading, 38)
                                AddWaysRows(ways: ways)
                            }
                        }
                    }
                    SectionBox(header: quickList == nil ? nil : "從字庫選擇") {
                        VStack(spacing: 0) {
                            row("tray.full.fill", "我的單字", mine)
                            ForEach(lists.filter { $0.name != quickList }) { l in
                                Divider()
                                row("list.bullet.rectangle", l.name, l.words, folder: l.folder)
                            }
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28)
            }
            .themedBackground(title: title)
            .navigationTitle(title)
            .ownLeadingButton(icon: "xmark", label: "關閉") { dismiss() }
            .toolbar { if !ownBar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } } } }
            .addWays(ways, destination: quick)
            .appAlert("輸入單字", isPresented: $typing) {
                TextField("英文單字或片語", text: $text).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("查詢") {
                    let t = text.trimmingCharacters(in: .whitespaces).lowercased()
                    guard t.first?.isASCII == true, t.first?.isLetter == true else { return }
                    makeQuick()
                    // 字庫已有的字：確認頁只會出現「取消加入」，所以直接放進清單
                    if let w = Library.word(t, in: ctx) {
                        if let l = Self.list(quickList ?? "", in: ctx) { Library.file(w, in: l); try? ctx.save() }
                    } else {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { lookup = LookupTerm(term: t) }
                    }
                }
                Button("取消", role: .cancel) {}
            }
            .sheet(item: $lookup) { WordConfirmSheet(term: $0.term, destination: quick, preset: $0.preset) }
            .onAppear { ways.prepare = makeQuick }
        }
    }

    /// 真的要加的時候才建清單；沒加任何字就關掉的話由 dropEmpty 收掉
    private func makeQuick() {
        guard let quickList, quick == nil else { return }
        let l = WordList(name: quickList)
        ctx.insert(l)
        try? ctx.save()
        made = l
    }

    private static func list(_ name: String, in ctx: ModelContext) -> WordList? {
        try? ctx.fetch(FetchDescriptor<WordList>(predicate: #Predicate { $0.name == name })).first
    }

    static func dropEmpty(_ name: String, in ctx: ModelContext) {
        if let l = list(name, in: ctx), l.words.isEmpty { Library.remove([l], in: ctx) }
    }

    private func pick(_ name: String, _ words: [Word]) {
        let picked = words.map { SharedWord($0) }
        dismiss()
        // 等這個面板收完再做下一步，不然下一個畫面會被擋下
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onPick(name, picked) }
    }

    private func row(_ icon: String, _ name: String, _ words: [Word], folder: String = "") -> some View {
        Button { pick(name, words) } label: {
            HStack {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).foregroundStyle(.primary)
                        if !folder.isEmpty { Text(Folders.display(folder)).font(.app(.caption)).foregroundStyle(.textSecondary) }
                    }
                } icon: { LIcon(icon).foregroundStyle(Color.themeAccent) }
                Spacer()
                Text("\(words.count)").foregroundStyle(.textSecondary).monospacedDigit()
            }
            .sectionRow().contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(words.isEmpty)
    }
}

// MARK: 資料

struct GroupInfo: Decodable, Identifiable, Hashable {
    struct Member: Decodable, Hashable {
        var name: String, rating: Int, tier: Int
        var pid: String? = nil, tierName: String? = nil
        var owner = false, me = false
    }
    struct List: Decodable, Identifiable, Hashable { var id: Int, name: String, count: Int }
    var id: String, name: String, code: String
    /// 自己是不是管理者
    var owner = false
    var members: [Member], lists: [List]
}

/// 我的群組。每個動作做完都重讀一次，畫面和伺服器一致
@MainActor @Observable
final class Groups {
    static let shared = Groups()
    private(set) var all: [GroupInfo]?
    private(set) var failed: String?
    /// 換帳號時清掉上一個人的
    @ObservationIgnored private var account: String?

    static func rpc(_ name: String, _ args: [String: Any] = [:]) async throws -> Data { try await Cloud.shared.rpc(name, args, timeout: 15) }

    func group(_ id: String) -> GroupInfo? { all?.first { $0.id == id } }

    func load() async {
        if Social.demo(.groups) {
            if account != "demo" {
                account = "demo"; failed = nil
                all = [GroupInfo(id: "g1", name: "二年三班", code: "K7Q3P9XM", owner: true, members: [
                    .init(name: "HowWeiChi", rating: 1342, tier: 3, pid: "me", tierName: "至尊星耀", owner: true, me: true),
                    .init(name: "單字狂人", rating: 1684, tier: 5, pid: "p2", tierName: "璀璨卷王"),
                    .init(name: "柚子", rating: 1342, tier: 3, pid: "p1", tierName: "至尊星耀"),
                ], lists: [.init(id: 5, name: "第一次段考", count: 2)])]
            }
            return
        }
        if account != Cloud.shared.session?.userID { account = Cloud.shared.session?.userID; all = nil; failed = nil }
        guard Cloud.shared.signedIn else { return }
        do {
            let d = JSONDecoder(); d.keyDecodingStrategy = .convertFromSnakeCase
            all = try d.decode([GroupInfo].self, from: await Self.rpc("group_mine"))
            failed = nil
        } catch { failed = BattleModel.clean(error) }
    }

    /// 做一件事再重讀；回傳伺服器的結果，失敗時丟出原因
    @discardableResult
    func run(_ name: String, _ args: [String: Any]) async throws -> Data {
        let d = try await Self.rpc(name, args)
        await load()
        return d
    }

    static func words(_ list: Int) async throws -> [SharedWord] {
        if Social.demo(.groups) { return [SharedWord(w: "harbor", pos: "n.", zh: ["港口"]), SharedWord(w: "dawn")] }
        return try JSONDecoder().decode([SharedWord].self, from: await rpc("group_list_words", ["p_list": list]))
    }
}

private struct Waiting: View {
    var body: some View { ProgressView().frame(maxWidth: .infinity).padding(.vertical, 16) }
}

private struct Note: View {
    let text: String
    var body: some View { Text(text).foregroundStyle(.textSecondary).sectionRow().frame(maxWidth: .infinity, alignment: .leading) }
}

/// 圖示加文字的一列按鈕
struct ActionRow: View {
    let title: String, icon: String
    var ink = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack {
                Label { Text(title).foregroundStyle(ink ? AnyShapeStyle(.primary) : AnyShapeStyle(Color.themeAccent)) } icon: { LIcon(icon).foregroundStyle(Color.themeAccent) }
                Spacer()
            }
            .sectionRow().contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }
}

// MARK: 我的群組

struct GroupsView: View {
    @State private var naming = false
    @State private var joining = false
    @State private var text = ""
    @State private var notice: String?
    @State private var opened: String?
    private var groups: Groups { .shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionBox {
                    VStack(spacing: 0) {
                        ActionRow(title: "建立群組", icon: "plus.circle.fill") { text = ""; naming = true }.font(.app(.headline))
                        Divider()
                        ActionRow(title: "輸入群組代碼", icon: "number", ink: true) { text = ""; joining = true }
                    }
                }
                SectionBox(header: "群組") {
                    VStack(spacing: 0) {
                        if let all = groups.all {
                            if all.isEmpty { Note(text: groups.failed ?? "尚未加入任何群組。") }
                            ForEach(Array(all.enumerated()), id: \.element.id) { i, g in
                                if i > 0 { Divider() }
                                NavigationLink { GroupView(id: g.id) } label: {
                                    HStack {
                                        Label {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(g.name).foregroundStyle(.primary)
                                                Text("\(g.members.count) 人・\(g.lists.count) 個共同清單").font(.app(.footnote)).foregroundStyle(.textSecondary)
                                            }
                                        } icon: { LIcon("person.3.fill").foregroundStyle(Color.themeAccent) }
                                        Spacer()
                                        LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                                    }
                                    .sectionRow().contentShape(Rectangle())
                                }
                                .buttonStyle(.press)
                            }
                        } else if let f = groups.failed { Note(text: f) } else { Waiting() }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .font(.app(.body))
        .themedBackground(title: "我的群組")
        .navigationTitle("我的群組")
        .task { await groups.load() }
        .navigationDestination(item: $opened) { GroupView(id: $0) }
        .appAlert("建立群組", isPresented: $naming) {
            TextField("群組名稱，例如「二年三班」", text: $text)
            Button("建立") {
                let n = text.trimmingCharacters(in: .whitespaces)
                if !n.isEmpty { enter("group_create", ["p_name": n]) }
            }
            Button("取消", role: .cancel) {}
        }
        .appAlert("輸入群組代碼", isPresented: $joining) {
            TextField("例如 K7Q3-P9XM", text: $text).textInputAutocapitalization(.characters).autocorrectionDisabled()
            Button("加入") { if !text.trimmingCharacters(in: .whitespaces).isEmpty { enter("group_join", ["p_code": BattleLink.groupCode(in: text)]) } }
            Button("取消", role: .cancel) {}
        } message: { Text("向群組成員索取代碼，或直接貼上邀請訊息。") }
        .appAlert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) { Button("好") {} }
    }

    /// 建立或加入之後直接打開那個群組
    private func enter(_ name: String, _ args: [String: Any]) {
        Task {
            do {
                let d = try await groups.run(name, args)
                if let id = try? JSONSerialization.jsonObject(with: d, options: .fragmentsAllowed) as? String, groups.group(id) != nil { opened = id }
            } catch { notice = BattleModel.clean(error) }
        }
    }
}

// MARK: 一個群組

struct GroupView: View {
    let id: String
    @Environment(\.dismiss) private var dismiss
    @State private var notice: String?
    @State private var adding = false
    @State private var picking = false
    @State private var naming = false
    @State private var renaming = false
    @State private var leaving = false
    @State private var text = ""
    @State private var removing: GroupInfo.List?
    @State private var kicking: GroupInfo.Member?
    @State private var opened: GroupInfo.List?
    private var groups: Groups { .shared }

    var body: some View {
        let g = groups.group(id)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let g { content(g) } else { SectionBox { Note(text: "您已不在此群組。") } }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .systemSwipeContainer()
        .font(.app(.body))
        .themedBackground(title: g?.name ?? "群組")
        .navigationTitle(g?.name ?? "群組")
        .task {
            // 其他人加入或改清單時，開著的畫面也跟著更新
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                await groups.load()
            }
        }
        .navigationDestination(item: $opened) { GroupListView(list: $0.id, name: $0.name) }
        .sheet(isPresented: $picking) {
            OwnWordsSheet(title: "選擇要共用的清單") { name, words in run("group_list_add", ["p_group": id, "p_name": name, "p_words": words.map(\.json)]) }
        }
        .appAlert("新增共同清單", isPresented: $adding) {
            Button("從我的清單複製") { picking = true }
            Button("建立空白清單") { text = ""; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { naming = true } }
            Button("取消", role: .cancel) {}
        } message: { Text("群組成員都能看到清單，並可加入或移除單字。") }
        .appAlert("建立共同清單", isPresented: $naming) {
            TextField("清單名稱", text: $text)
            Button("建立") { let n = text.trimmingCharacters(in: .whitespaces); if !n.isEmpty { run("group_list_add", ["p_group": id, "p_name": n]) } }
            Button("取消", role: .cancel) {}
        }
        .appAlert("重新命名群組", isPresented: $renaming) {
            TextField("群組名稱", text: $text)
            Button("儲存") { let n = text.trimmingCharacters(in: .whitespaces); if !n.isEmpty { run("group_rename", ["p_group": id, "p_name": n]) } }
            Button("取消", role: .cancel) {}
        }
        .appAlert("刪除共同清單「\(removing?.name ?? "")」？", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { l in
            Button("刪除", role: .destructive) { run("group_list_remove", ["p_list": l.id]) }
            Button("取消", role: .cancel) {}
        } message: { _ in Text("所有成員都將無法再看到此清單，已存到自己字庫的單字不受影響。") }
        .appAlert("請 \(kicking?.name ?? "") 離開群組？", isPresented: Binding(get: { kicking != nil }, set: { if !$0 { kicking = nil } }), presenting: kicking) { m in
            Button("請他離開", role: .destructive) { run("group_kick", ["p_group": id, "p_pid": m.pid ?? ""]) }
            Button("取消", role: .cancel) {}
        } message: { _ in Text("群組代碼會一併更換，對方無法再以舊代碼加入。") }
        .appAlert("離開「\(g?.name ?? "")」？", isPresented: $leaving) {
            Button("離開", role: .destructive) {
                Task { do { try await groups.run("group_leave", ["p_group": id]); dismiss() } catch { notice = BattleModel.clean(error) } }
            }
            Button("取消", role: .cancel) {}
        } message: { Text(g?.members.count == 1 ? "您是最後一位成員，離開後群組和共同清單將一併刪除。" : "已存到自己字庫的單字不受影響。") }
        .appAlert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) { Button("好") {} }
    }

    @ViewBuilder private func content(_ g: GroupInfo) -> some View {
        let code = Cloud.pretty(g.code)
        SectionBox(footer: "掃描 QR code、點邀請連結或輸入代碼，即可加入此群組。") {
            VStack(spacing: 0) {
                Button { UIPasteboard.general.string = code; notice = "已拷貝群組代碼" } label: {
                    HStack {
                        Text("群組代碼").foregroundStyle(.primary)
                        Spacer()
                        Text(code).font(.app(.body, .semibold)).monospaced().foregroundStyle(.primary)
                    }
                    .sectionRow().contentShape(Rectangle())
                }
                .buttonStyle(.press)
                Divider()
                QRCodeView(text: BattleLink.groupURL(g.code), size: 150)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                Divider()
                ActionRow(title: "邀請成員", icon: "square.and.arrow.up") {
                    presentShareSheet(["加入我的捲字 JuanGo 群組「\(g.name)」\n群組代碼：\(code)\n\(BattleLink.groupURL(g.code))\n連結打不開的話，到捲字「好友與群組」貼上代碼。"])
                }
            }
        }
        SectionBox(header: "共同清單", footer: "群組成員都能加入或移除單字；存到「我的單字」後才會排入複習。", horizontalPadding: 0) {
            VStack(spacing: 0) {
                ForEach(g.lists) { l in
                    SwipeToDeleteRow(edgeInset: 16, onTap: { opened = l }, onDelete: { removing = l }) {
                        HStack {
                            Label { Text(l.name).foregroundStyle(.primary) } icon: { LIcon("list.bullet.rectangle").foregroundStyle(Color.themeAccent) }
                            Spacer()
                            Text("\(l.count)").foregroundStyle(.textSecondary).monospacedDigit()
                            LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                        }
                        .sectionRow()
                    }
                    Divider().padding(.horizontal, 16)
                }
                ActionRow(title: "新增共同清單", icon: "plus.circle.fill") { adding = true }.padding(.horizontal, 16)
            }
        }
        SectionBox(header: "群組積分榜・\(g.members.count) 人", footer: g.owner ? "依單字對戰積分排序。點選成員可請他離開群組。" : "依單字對戰積分排序。") {
            let rows = ranked(g.members.enumerated().map { i, m in
                RankSide(id: m.pid ?? "\(i)", name: m.name, rating: m.rating, tierText: tierText(m.tierName, m.tier), me: m.me, note: m.owner ? "管理者" : nil)
            })
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.side.id) { i, x in
                    if i > 0 { Divider() }
                    if g.owner, !x.side.me, let m = g.members.first(where: { $0.pid == x.side.id }) {
                        Button { kicking = m } label: { RankRow(rank: x.rank, side: x.side) }.buttonStyle(.press)
                    } else {
                        RankRow(rank: x.rank, side: x.side)
                    }
                }
            }
        }
        SectionBox {
            VStack(spacing: 0) {
                if g.owner {
                    Button { text = g.name; renaming = true } label: {
                        HStack { Text("重新命名").foregroundStyle(Color.themeAccent); Spacer() }.sectionRow().contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    Divider()
                }
                Button { leaving = true } label: {
                    HStack { Text("離開群組").foregroundStyle(.red); Spacer() }.sectionRow().contentShape(Rectangle())
                }
                .buttonStyle(.press)
            }
        }
    }

    private func run(_ name: String, _ args: [String: Any]) {
        Task { do { try await groups.run(name, args) } catch { notice = BattleModel.clean(error) } }
    }
}

// MARK: 共同清單

struct GroupListView: View {
    let list: Int
    let name: String
    @Environment(\.modelContext) private var ctx
    @AppStorage("ownBar") private var ownBar = true
    @State private var words: [SharedWord]?
    @State private var failed: String?
    @State private var notice: String?
    @State private var adding = false
    @State private var picking = false
    @State private var typing = false
    @State private var text = ""
    @State private var file: BackupFile?
    @State private var lookup: LookupTerm?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let words, !words.isEmpty {
                    SectionBox(footer: "將加入「我的單字」與同名清單，進度只屬於您。") {
                        ActionRow(title: "存到我的字庫（\(words.count) 個）", icon: "plus.circle") { file = SharedWord.file(name, words) }
                    }
                    SectionBox(header: "單字", horizontalPadding: 0) {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(words.enumerated()), id: \.element.id) { i, w in
                                if i > 0 { Divider().padding(.horizontal, 16) }
                                SwipeToDeleteRow(edgeInset: 16, onTap: { lookup = LookupTerm(term: w.w) },
                                                 onDelete: { change("group_words_remove", ["p_terms": [w.w]]) }) { SharedWordRow(word: w).sectionRow() }
                            }
                        }
                    }
                } else {
                    SectionBox {
                        if words != nil { Note(text: "尚無單字。點選右上角「＋」加入。") } else if let failed { Note(text: failed) } else { Waiting() }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .systemSwipeContainer()
        .font(.app(.body))
        .themedBackground(title: name)
        .navigationTitle(name)
        .ownBarItems([OwnBarButton(title: "加入單字", icon: "plus") { adding = true }])
        .toolbar { if !ownBar { ToolbarItem { Button("加入單字", pulso: "plus") { adding = true } } } }
        .task { await load() }
        .sheet(item: $lookup) { WordConfirmSheet(term: $0.term) }
        .sheet(isPresented: $picking) {
            OwnWordsSheet(title: "選擇要加入的清單") { _, w in change("group_words_add", ["p_words": w.map(\.json)]) }
        }
        .backupImport($file, ctx: ctx) { notice = $0 }
        .appAlert("加入單字到「\(name)」", isPresented: $adding) {
            Button("從我的清單加入") { picking = true }
            Button("輸入一個單字") { text = ""; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { typing = true } }
            Button("取消", role: .cancel) {}
        }
        .appAlert("加入單字", isPresented: $typing) {
            TextField("英文單字或片語", text: $text).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("加入") {
                let t = text.trimmingCharacters(in: .whitespaces)
                guard t.first?.isASCII == true, t.first?.isLetter == true else { return }
                let w = Library.word(t.lowercased(), in: ctx).map { SharedWord($0) }
                    ?? Dictionary_.lookup(t).map { SharedWord(w: $0.w, pos: $0.pos, zh: $0.zh) } ?? SharedWord(w: t)
                change("group_words_add", ["p_words": [w.json]])
            }
            Button("取消", role: .cancel) {}
        }
        .appAlert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) { Button("好") {} }
    }

    private func load() async {
        do { words = try await Groups.words(list); failed = nil } catch { failed = BattleModel.clean(error) }
    }

    private func change(_ name: String, _ args: [String: Any]) {
        Task {
            do {
                let d = try await Groups.shared.run(name, args.merging(["p_list": list]) { a, _ in a })
                await load()
                if name == "group_words_add", let n = try? JSONSerialization.jsonObject(with: d, options: .fragmentsAllowed) as? Int {
                    notice = n == 0 ? "這些單字都已在共同清單" : "已加入 \(n) 個單字"
                }
            } catch { notice = BattleModel.clean(error) }
        }
    }
}

// MARK: 分享代碼的期限

enum ShareHours {
    /// 「1 週」「3 天」「1 天 6 小時」「5 小時」
    static func text(_ h: Int) -> String {
        if h == 168 { return "1 週" }
        let d = h / 24, r = h % 24
        return [d > 0 ? "\(d) 天" : nil, r > 0 || d == 0 ? "\(r) 小時" : nil].compactMap { $0 }.joined(separator: " ")
    }
}

/// 幾天幾小時，最短 1 小時、最長 1 週。上次選的會記住
struct ShareHoursSheet: View {
    let onDone: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("shareHours") private var saved = 72
    @State private var days = 3
    @State private var hours = 0
    private var total: Int { min(168, max(1, days * 24 + hours)) }

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 4) {
                Text("分享期限").font(.app(.title3, .bold))
                Text("到期後代碼失效，已加入的人不受影響").font(.app(.footnote)).foregroundStyle(.textSecondary)
            }
            HStack(spacing: 8) {
                ForEach([1, 6, 24, 72, 168], id: \.self) { h in
                    Button { withAnimation(.snappy) { days = h / 24; hours = h % 24 } } label: {
                        Text(ShareHours.text(h)).font(.app(.subheadline, .semibold)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Color.themeAccent)
                            .padding(.horizontal, 10).padding(.vertical, 8)
                            .background(h == total ? AnyShapeStyle(Color.themeAccent.opacity(0.28)) : AnyShapeStyle(.quaternary), in: .capsule)
                    }
                    .buttonStyle(.press)
                }
            }
            HStack(spacing: 0) {
                Picker("天", selection: $days) { ForEach(0..<8, id: \.self) { Text("\($0) 天").font(.app(.title3, .semibold)).tag($0) } }
                Picker("小時", selection: $hours) { ForEach(0..<24, id: \.self) { Text("\($0) 小時").font(.app(.title3, .semibold)).tag($0) } }
            }
            .pickerStyle(.wheel).frame(maxHeight: 170)
            Button { saved = total; dismiss(); let h = total; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onDone(h) } } label: { Text("分享 \(ShareHours.text(total))") }
                .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
        }
        .padding(.horizontal, 22).padding(.top, 26).padding(.bottom, 16)
        .frame(maxHeight: .infinity, alignment: .top)
        .themedBackground(insetsScrollContent: false)
        .presentationDetents([.height(420)]).calmSheet()
        .presentationDragIndicator(.visible)
        .onAppear { let h = min(168, max(1, saved)); days = h / 24; hours = h % 24 }
    }
}
