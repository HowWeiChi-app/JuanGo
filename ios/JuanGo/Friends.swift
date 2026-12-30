// 好友和公開房間：好友代碼（就是對戰的 pid）、連結、QR code、Instagram 限時動態圖片。和 Android 版 android/lib/friends.dart 相同。
// 伺服器端在 supabase/08_對戰社交.sql、47_好友上線與邀請.sql。連結格式：juango://friend/<好友代碼>、juango://room/<房間代碼>、juango://group/<群組代碼>。

import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

struct BattleLink: Identifiable, Hashable {
    enum Kind: Hashable { case friend, room, group }
    let kind: Kind
    let code: String
    var id: String { "\(kind)-\(code)" }

    init?(url: URL) {
        guard url.scheme == "juango", let host = url.host() else { return nil }
        let raw = url.pathComponents.dropFirst().first ?? ""
        let c = raw.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        guard !c.isEmpty else { return nil }
        switch host {
        case "friend": kind = .friend
        case "room": kind = .room
        case "group": kind = .group
        default: return nil
        }
        code = c
    }

    static func friendURL(_ c: String) -> String { "juango://friend/\(c.uppercased())" }
    static func roomURL(_ c: String) -> String { "juango://room/\(c.uppercased())" }
    static func groupURL(_ c: String) -> String { "juango://group/\(c.uppercased())" }

    /// 貼上整段邀請訊息、連結或只有代碼都可以。群組代碼 8 碼、沒有 0 1 I L O
    static func groupCode(in text: String) -> String {
        let t = text.uppercased()
        let a = "[2-9A-HJKMNP-Z]"
        for pattern in ["(?<=GROUP/)\(a){8}", "(?<![A-Z0-9])\(a){4}-?\(a){4}(?![A-Z0-9])"] {
            if let r = t.range(of: pattern, options: .regularExpression) { return String(t[r]) }
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// a room to join, e.g. from a friend's invite
    init(room code: String) { kind = .room; self.code = code.uppercased() }
}

/// A friend invited me to their room (battle_my_invites)
struct BattleInvite: Decodable, Identifiable {
    var id: Int
    var name: String
    var code: String
}

struct Friend: Decodable, Identifiable, Hashable {
    var name: String, rating: Int, tier: Int
    var pid: String? = nil
    var tierName: String? = nil
    /// the room this friend has open and is waiting in
    var room: String? = nil
    /// online 開著 App、playing 正在對戰、offline 不在；伺服器還沒更新時是 nil（不知道）
    var status: String? = nil
    var id: String { pid ?? name }
    var tierText: String { tierName ?? "等級 \(tier)" }

    /// 不在線上或正在對戰就不能邀請；不知道的話照樣可以按，由伺服器決定
    var canInvite: Bool { status == nil || status == "online" }
    var statusText: String? {
        if room != nil { return "在房間等待" }
        return switch status { case "online": "在線上"; case "playing": "對戰中"; case "offline": "離線"; default: nil }
    }
}

struct PublicRoom: Decodable, Identifiable, Hashable {
    var name: String, rating: Int, tier: Int, code: String
    var tierName: String? = nil
    var id: String { code }
    var tierText: String { tierName ?? "等級 \(tier)" }
}

@MainActor
enum Social {
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    static func friends() async throws -> [Friend] {
        if demo(.friends) { return demoFriends }
        return try decoder.decode([Friend].self, from: await Cloud.shared.rpc("battle_friend_list", [:], timeout: 10))
    }

    /// 用示範資料，不連伺服器：開發者選項，或模擬器的 JUANGO_SOCIAL=1
    static func demo(_ s: DevSwitch) -> Bool {
        #if DEBUG
        if ProcessInfo.processInfo.environment["JUANGO_SOCIAL"] != nil { return true }
        #endif
        return ProStore.shared.dev(s)
    }
    static let demoFriends = [
        Friend(name: "柚子", rating: 1342, tier: 3, pid: "p1", tierName: "至尊星耀", status: "online"),
        Friend(name: "單字狂人", rating: 1684, tier: 5, pid: "p2", tierName: "璀璨卷王", status: "playing"),
        Friend(name: "小海", rating: 1100, tier: 2, pid: "p3", tierName: "尊貴鉑金", status: "offline"),
        Friend(name: "阿光", rating: 1250, tier: 3, pid: "p4", tierName: "至尊星耀", room: "AB12", status: "online"),
    ]
    static let demoMe = BattlePlayer(name: "HowWeiChi", rating: 1342, tier: 3, games: 21, wins: 12, losses: 8, draws: 1, pid: "a1b2c3d4e5", tierName: "至尊星耀")

    static func add(_ code: String) async throws -> Friend {
        try decoder.decode(Friend.self, from: await Cloud.shared.rpc("battle_add_friend", ["p_code": code], timeout: 10))
    }

    static func remove(_ pid: String) async throws {
        _ = try await Cloud.shared.rpc("battle_remove_friend", ["p_pid": pid], timeout: 10)
    }

    static func publicRooms() async throws -> [PublicRoom] {
        try decoder.decode([PublicRoom].self, from: await Cloud.shared.rpc("battle_public_rooms", [:], timeout: 10))
    }

    /// battle screens open right now: the app-wide check skips while one is up (the battle home checks on its own)
    static var battleOpen = 0

    /// The newest invite from a friend, taken off the server so it shows only once; nil if none.
    /// fromBattleHome: asked by an open battle screen sitting on its home page; otherwise nil while a battle screen is open
    static func nextInvite(fromBattleHome: Bool = false) async -> BattleInvite? {
        guard Cloud.shared.signedIn, fromBattleHome || battleOpen == 0,
              let data = try? await Cloud.shared.rpc("battle_my_invites", [:], timeout: 8),
              let first = (try? decoder.decode([BattleInvite].self, from: data))?.first else { return nil }
        _ = try? await Cloud.shared.rpc("battle_invite_dismiss", ["p_id": first.id], timeout: 8)   // 對方看到「已看到邀請」
        return fromBattleHome || battleOpen == 0 ? first : nil
    }

    /// 加入或拒絕邀請，房主的畫面會跟著更新（supabase/47_好友上線與邀請.sql）；舊伺服器沒有就算了
    static func answer(_ i: BattleInvite, _ accept: Bool) {
        Task { _ = try? await Cloud.shared.rpc("battle_invite_answer", ["p_id": i.id, "p_accept": accept], timeout: 8) }
    }

    /// 自己的對戰資料（個人資料卡、好友代碼）
    static func me() async throws -> BattlePlayer {
        if demo(.friends) { return demoMe }
        return try decoder.decode(BattlePlayer.self, from: await Cloud.shared.rpc("battle_me", ["p_level": NSNull()], timeout: 10))
    }

    /// 改對戰名稱（好友、對戰、排行榜都看到這個名字）；回傳改好的資料
    static func rename(_ name: String) async throws -> BattlePlayer {
        if demo(.friends) { var p = demoMe; p.name = name; return p }
        return try decoder.decode(BattlePlayer.self, from: await Cloud.shared.rpc("battle_set_name", ["p_name": name, "p_level": NSNull()], timeout: 10))
    }
}

// MARK: QR code

/// 捲字風格的 QR code：圓點、圓角定位框、中間一個小卷軸。Android 的在 friends.dart 的 paintQr，兩邊要一樣。
/// 糾錯用最高級（可以遮掉三成），中間蓋掉的不到 5%；一律深色畫在白底上，相機才掃得到。
enum QR {
    /// 每一格是不是深色
    private static func matrix(_ s: String) -> [[Bool]]? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(s.utf8)
        f.correctionLevel = "H"
        guard let out = f.outputImage else { return nil }
        let w = Int(out.extent.width)
        var px = [UInt8](repeating: 0, count: w * w * 4)
        CIContext(options: [.workingColorSpace: NSNull()])
            .render(out, toBitmap: &px, rowBytes: w * 4, bounds: out.extent, format: .RGBA8, colorSpace: nil)
        let dark = (0..<w).map { y in (0..<w).map { x in px[(y * w + x) * 4] < 128 } }
        // 去掉外圍的留白
        guard let top = dark.firstIndex(where: { $0.contains(true) }), w - top * 2 >= 21 else { return nil }
        return dark[top..<(w - top)].map { Array($0[top..<(w - top)]) }
    }

    @MainActor static func image(_ s: String, scale: CGFloat = 24) -> UIImage? {
        guard let m = matrix(s) else { return nil }
        let n = m.count, mid = n / 2
        let ink = UIColor(Color(hex: 0x2B2024))
        // 主題色固定用淺色模式的（比較深），深色模式下白底一樣掃得到
        let accent = UIColor(AppSettings.shared.theme.accent).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: CGFloat(n) * scale, height: CGFloat(n) * scale), format: format).image { r in
            let ctx = r.cgContext
            ctx.scaleBy(x: scale, y: scale)
            ink.setFill()
            for y in 0..<n {
                for x in 0..<n where m[y][x] {
                    let eye = (x < 7 || x >= n - 7) && y < 7 || x < 7 && y >= n - 7
                    if eye || abs(x - mid) <= 3 && abs(y - mid) <= 3 { continue }
                    ctx.fillEllipse(in: CGRect(x: CGFloat(x) + 0.04, y: CGFloat(y) + 0.04, width: 0.92, height: 0.92))
                }
            }
            func round(_ rect: CGRect, _ radius: CGFloat, fill: UIColor?, line: CGFloat = 0) {
                let p = UIBezierPath(cgPath: CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
                if let fill { fill.setFill(); p.fill() }
                if line > 0 { ink.setStroke(); p.lineWidth = line; p.lineJoinStyle = .round; p.stroke() }
            }
            for (x, y) in [(0, 0), (n - 7, 0), (0, n - 7)].map({ (CGFloat($0.0), CGFloat($0.1)) }) {
                round(CGRect(x: x + 0.5, y: y + 0.5, width: 6, height: 6), 1.8, fill: nil, line: 1)
                round(CGRect(x: x + 2, y: y + 2, width: 3, height: 3), 1, fill: accent)
            }
            // 小卷軸：紙和上下兩根軸
            let c = CGFloat(n) / 2
            round(CGRect(x: c - 2, y: c - 2, width: 4, height: 4), 0, fill: UIColor(Color(hex: 0xFFF8EA)), line: 0.45)
            let star = UIBezierPath()
            for k in 0..<10 {
                let l: CGFloat = k % 2 == 0 ? 1.15 : 0.5, a = CGFloat(k) * .pi / 5
                let v = CGPoint(x: c + sin(a) * l, y: c - cos(a) * l)
                if k == 0 { star.move(to: v) } else { star.addLine(to: v) }
            }
            star.close(); accent.setFill(); star.fill()
            for y in [c - 2.7, c + 1.3] { round(CGRect(x: c - 2.8, y: y, width: 5.6, height: 1.4), 0.7, fill: UIColor(Color(hex: 0xF0DAB2)), line: 0.45) }
        }
    }
}

struct QRCodeView: View {
    let text: String
    var size: CGFloat = 160
    var body: some View {
        Group {
            if let ui = QR.image(text) {
                Image(uiImage: ui).interpolation(.high).resizable().scaledToFit()
            }
        }
        .frame(width: size, height: size)
        .padding(size > 300 ? 40 : 12)
        .background(.white, in: .rect(cornerRadius: size > 300 ? 56 : 16))
        .accessibilityLabel("QR code")
    }
}

/// 從畫面最上層跳出系統分享選單（選單項目不能直接放 ShareLink）
@MainActor
func presentShareSheet(_ items: [Any]) {
    Task { @MainActor in
        // 等選單收起來再跳，不然會被擋下
        try? await Task.sleep(for: .milliseconds(350))
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }),
              var top = scene.keyWindow?.rootViewController else { return }
        while let p = top.presentedViewController, !p.isBeingDismissed { top = p }
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let pop = vc.popoverPresentationController {
            pop.sourceView = top.view
            pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
        }
        top.present(vc, animated: true)
    }
}

/// 直接打開 Instagram 限時動態編輯畫面（Meta「分享到限時動態」）：
/// 圖片放剪貼簿 com.instagram.sharedSticker.backgroundImage，再開 instagram-stories://share。
/// 2023 年起一定要帶 source_application＝Meta App ID，沒帶 Instagram 會說「不支援分享到限時動態」；
/// App ID 填在 Info.plist 的 FacebookAppID。
enum InstagramStory {
    enum Result { case opened, notInstalled, noAppID }

    static var appID: String {
        ((Bundle.main.object(forInfoDictionaryKey: "FacebookAppID") as? String) ?? "").trimmingCharacters(in: .whitespaces)
    }

    @MainActor
    static func share(_ image: UIImage) -> Result {
        guard let probe = URL(string: "instagram-stories://share"), UIApplication.shared.canOpenURL(probe) else { return .notInstalled }
        guard !appID.isEmpty, let png = image.pngData(),
              let url = URL(string: "instagram-stories://share?source_application=\(appID)") else { return .noAppID }
        // Instagram 只讓 Meta 的合作夥伴帶可以點的連結，加好友靠圖上的 QR code
        UIPasteboard.general.setItems([["com.instagram.sharedSticker.backgroundImage": png]], options: [.expirationDate: Date().addingTimeInterval(300)])
        // Instagram 沒接住就改跳系統分享選單
        UIApplication.shared.open(url) { ok in if !ok { presentShareSheet([image]) } }
        return .opened
    }
}

// MARK: 積分榜

/// 積分榜的一列：好友、群組成員或自己
struct RankSide: Identifiable {
    var id: String
    var name: String, rating: Int, tierText: String
    var me = false
    /// 接在段位後面的字：在線上、管理者
    var note: String? = nil
    var online = false
}

/// 依積分排名次，同分同名次（好友積分榜、群組積分榜）
func ranked(_ sides: [RankSide]) -> [(rank: Int, side: RankSide)] {
    let list = sides.enumerated().sorted { ($1.element.rating, $0.offset) < ($0.element.rating, $1.offset) }.map(\.element)
    return list.map { s in (list.firstIndex { $0.rating == s.rating }! + 1, s) }
}

/// 名次、頭像、名字、段位（和狀態）、積分；和賽季排行同一個樣子
struct RankRow: View {
    let rank: Int
    let side: RankSide

    var body: some View {
        HStack(spacing: 12) {
            Text("\(rank)").font(.app(.headline, .bold)).foregroundStyle(rank <= 3 ? Color.themeAccent : .primary).frame(width: 26, alignment: .leading)
            Circle().fill(side.me ? Color.themeAccent : Color.secondary.opacity(0.3)).frame(width: 34, height: 34)
                .overlay { Text(String(side.name.prefix(1))).font(.app(.subheadline, .bold)).foregroundStyle(side.me ? Color.onAccent : .primary) }   // Color.primary：在選單按鈕裡 .primary 會變成主題色
            VStack(alignment: .leading, spacing: 2) {
                Text(side.me ? "\(side.name)（您）" : side.name).font(.app(.subheadline, .semibold)).foregroundStyle(Color.primary).lineLimit(1)
                HStack(spacing: 0) {
                    Text(side.tierText).foregroundStyle(.textSecondary)
                    if let n = side.note { Text("・\(n)").foregroundStyle(side.online ? AnyShapeStyle(Color.themeAccent) : AnyShapeStyle(.textSecondary)) }
                }
                .font(.app(.caption)).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(verbatim: String(side.rating)).font(.app(.headline, .bold)).foregroundStyle(Color.primary)
        }
        .sectionRow().contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: 好友頁

/// 設定 › 好友與群組：個人資料卡、好友積分榜、群組、加好友
struct FriendsView: View {
    /// opened from a friend link or QR code: add this code right away
    var addCode: String? = nil
    /// 從群組邀請連結打開：先問再加入
    var groupCode: String? = nil
    /// 從單字對戰首頁打開：加入好友的房間就在原本的對戰畫面，不再疊一個
    var join: ((String) -> Void)? = nil
    @Environment(AppSettings.self) private var settings
    @State private var me: BattlePlayer?
    @State private var meFailed = false
    @State private var friends: [Friend]?
    @State private var failed: String?
    @State private var code = ""
    @State private var busy = false
    @State private var notice: String?
    @State private var card: UIImage?
    @State private var story: StoryRequest?
    @State private var room: BattleLink?
    @State private var removing: Friend?
    @State private var renaming = false
    @State private var invited: String?
    @State private var groupText = ""
    @State private var openedGroup: String?
    private var cloud: Cloud { .shared }
    private var myCode: String? { me?.pid.map { $0.uppercased() } }
    private var cleanCode: String { code.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) } }
    private static let hint = "以相機掃描 QR code，\n或於捲字「好友與群組」輸入代碼"
    private var signedIn: Bool {
        cloud.signedIn || Social.demo(.friends)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !signedIn {
                    SectionBox { Text(groupCode == nil ? "登入後即可新增好友、查看好友積分榜，並與群組共用單字清單。" : "請先到「我的 › 設定」登入，再打開一次邀請連結加入群組。").foregroundStyle(.textSecondary).sectionRow() }
                } else {
                    profile
                    board
                    SectionBox(header: "群組", footer: "與同學、朋友建立群組，查看群組積分榜並共用單字清單。") {
                        VStack(spacing: 0) {
                        NavigationLink { GroupsView() } label: {
                            HStack {
                                Label { Text("我的群組").foregroundStyle(.primary) } icon: { LIcon("person.3.fill").foregroundStyle(Color.themeAccent) }
                                Spacer()
                                LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                            }
                            .sectionRow().contentShape(Rectangle())
                        }
                        .buttonStyle(.press)
                        Divider()
                        HStack {
                            TextField("貼上群組代碼或邀請訊息", text: $groupText)
                                .textInputAutocapitalization(.characters).autocorrectionDisabled()
                                .onSubmit { join(groupText) }
                            Button("加入群組") { join(groupText) }
                                .buttonStyle(.press).foregroundStyle(Color.themeAccent)
                                .disabled(groupText.trimmingCharacters(in: .whitespaces).isEmpty || busy)
                        }
                        .sectionRow()
                        }
                    }
                    addFriend
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .font(.app(.body))
        .scrollDismissesKeyboard(.immediately)
        .themedBackground(title: "好友與群組")
        .navigationTitle("好友與群組")
        .task { await start() }
        .task {
            // 好友上線、開房間時要及時更新
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(8))
                if signedIn { await loadFriends() }
            }
        }
        .fullScreenCover(item: $room) { BattleView(link: $0).environment(settings) }
        .navigationDestination(item: $openedGroup) { GroupView(id: $0) }
        .appAlert("加入群組？", isPresented: Binding(get: { invited != nil }, set: { if !$0 { invited = nil } }), presenting: invited) { c in
            Button("加入") { join(c) }
            Button("取消", role: .cancel) {}
        } message: { c in Text("群組代碼 \(Cloud.pretty(c))。加入後，成員看得到您的對戰名稱與積分。") }
        .appAlert("刪除好友「\(removing?.name ?? "")」？", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { f in
            Button("刪除", role: .destructive) { remove(f) }
            Button("取消", role: .cancel) {}
        } message: { _ in Text("對方的好友列表也會移除您。") }
        .storySharing($story)
        .sheet(isPresented: $renaming) {
            BattleRename(name: me?.name ?? "") { name in
                do { me = try await Social.rename(name); return nil } catch { return BattleModel.clean(error) }
            }
        }
        .appAlert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("好") {}
        }
    }

    /// 個人資料卡：和單字對戰首頁的戰績相同
    @ViewBuilder private var profile: some View {
        SectionBox {
            if let p = me {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(p.name).font(.app(.headline))
                        Button { renaming = true } label: { LIcon("pencil").font(.app(.subheadline)).foregroundStyle(Color.themeAccent).padding(8).contentShape(Rectangle()).padding(-8) }
                            .buttonStyle(.press).accessibilityLabel("修改對戰名稱")
                        Spacer()
                        Text(tierText(p.tierName, p.tier)).font(.app(.subheadline, .semibold)).foregroundStyle(Color.themeAccent)
                    }
                    Text(verbatim: String(p.rating)).font(.app(size: 44, .bold))
                    Text("\(p.wins) 勝　\(p.losses) 敗　\(p.draws) 和").font(.app(.subheadline)).foregroundStyle(.textSecondary)
                }
                .padding(.vertical, 8)
                .accessibilityElement(children: .contain)
            } else if meFailed {
                Button { Task { await loadMe() } } label: {
                    HStack { Text("無法讀取個人資料，請再試一次").foregroundStyle(Color.themeAccent); Spacer() }
                        .sectionRow().contentShape(Rectangle())
                }
                .buttonStyle(.press)
            } else {
                HStack { Spacer(); ProgressView(); Spacer() }.padding(.vertical, 24)
            }
        }
    }

    /// 好友積分榜：自己和好友依積分排，點好友可以加入房間或刪除
    @ViewBuilder private var board: some View {
        let items = friends ?? []
        SectionBox(header: "好友積分榜", footer: items.isEmpty ? nil : "依單字對戰積分排序。點選好友可加入房間或刪除。") {
            VStack(spacing: 0) {
                if friends == nil && failed == nil {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 16)
                } else if items.isEmpty {
                    Text(failed ?? "尚無好友。輸入好友代碼即可新增。").foregroundStyle(.textSecondary).sectionRow()
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    let rows = ranked((me.map { [RankSide(id: "me", name: $0.name, rating: $0.rating, tierText: tierText($0.tierName, $0.tier), me: true)] } ?? [])
                        + items.map { RankSide(id: $0.id, name: $0.name, rating: $0.rating, tierText: $0.tierText, note: $0.statusText, online: $0.room != nil || $0.status == "online") })
                    ForEach(Array(rows.enumerated()), id: \.element.side.id) { i, x in
                        if i > 0 { Divider() }
                        if let f = items.first(where: { $0.id == x.side.id }), !x.side.me {
                            AppPopMenu {
                                AppMenuHeader("\(f.name)　\(f.tierText)・\(f.rating)")
                                if let r = f.room { AppMenuRow(title: "加入房間", icon: "play.fill") { if let join { join(r) } else { room = BattleLink(room: r) } } }
                                AppMenuRow(title: "刪除好友", icon: "person.badge.minus", destructive: true) { removing = f }
                            } label: { RankRow(rank: x.rank, side: x.side) }
                            .buttonStyle(.press)
                        } else {
                            RankRow(rank: x.rank, side: x.side)
                        }
                    }
                }
            }
        }
    }

    /// 加好友：輸入朋友的代碼，或把自己的 QR code／代碼分享出去
    @ViewBuilder private var addFriend: some View {
        SectionBox(header: "加好友") {
            VStack(spacing: 0) {
                HStack {
                    TextField("輸入朋友的好友代碼", text: $code)
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .onSubmit { if cleanCode.count >= 6 { add(cleanCode) } }
                    Button("加好友") { add(cleanCode) }
                        .buttonStyle(.press).foregroundStyle(Color.themeAccent)
                        .disabled(cleanCode.count < 6 || busy)
                }
                .sectionRow()
                Divider()
                if let c = myCode {
                    VStack(spacing: 12) {
                        QRCodeView(text: BattleLink.friendURL(c), size: 150)
                        Text(c).font(.app(size: 26, .bold)).monospaced().kerning(3).textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    Divider()
                    AppPopMenu {
                        AppMenuHeader("分享好友代碼")
                        AppMenuRow(title: "複製代碼", icon: "doc.on.doc") { UIPasteboard.general.string = c; notice = "已複製好友代碼" }
                        AppMenuRow(title: "分享連結", icon: "link") {
                            presentShareSheet(["加我捲字 JuanGo 好友，一起背單字！\n好友代碼：\(c)\n\(BattleLink.friendURL(c))"])
                        }
                        if let card {
                            AppMenuRow(title: "分享 QR code 圖片", icon: "qrcode") {
                                presentShareSheet([card, "加我捲字 JuanGo 好友：\(c)\n\(BattleLink.friendURL(c))"])
                            }
                            AppMenuRow(title: "分享到 Instagram 限時動態", icon: "camera") { story = StoryRequest(card) }
                        }
                    } label: {
                        HStack {
                            Label("分享我的好友代碼", systemImage: "square.and.arrow.up").foregroundStyle(Color.themeAccent)
                            Spacer()
                        }
                        .sectionRow().contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 16)
                }
            }
        }
    }

    private func start() async {
        guard signedIn else { return }
        async let mine: Void = loadMe()
        await loadFriends()
        await mine
        if let a = addCode, !a.isEmpty { add(a) }
        if let g = groupCode, !g.isEmpty { invited = g }
    }

    private func join(_ text: String) {
        let c = BattleLink.groupCode(in: text)
        guard !c.isEmpty, !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let d = try await Groups.shared.run("group_join", ["p_code": c])
                groupText = ""
                if let id = try? JSONSerialization.jsonObject(with: d, options: .fragmentsAllowed) as? String, Groups.shared.group(id) != nil { openedGroup = id }
            } catch { notice = BattleModel.clean(error) }
        }
    }

    private func loadMe() async {
        meFailed = false
        do { me = try await Social.me() } catch { meFailed = true; return }
        if let c = myCode {
            card = renderShareCard(title: "加我好友", code: c, link: BattleLink.friendURL(c), hint: Self.hint)
        }
    }

    private func loadFriends() async {
        do {
            friends = try await Social.friends()
            failed = nil
        } catch {
            failed = BattleModel.clean(error)
        }
    }

    private func add(_ c: String) {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let f = try await Social.add(c)
                code = ""
                await loadFriends()
                notice = "已將 \(f.name) 加為好友"
            } catch {
                // the server's own message may already say 無法新增好友; don't show it twice
                let m = BattleModel.clean(error)
                notice = m.hasPrefix("無法新增好友") ? m : "無法新增好友：\(m)"
            }
        }
    }

    private func remove(_ f: Friend) {
        guard let p = f.pid else { return }
        Task {
            do { try await Social.remove(p) } catch { notice = "無法刪除好友：\(BattleModel.clean(error))" }
            await loadFriends()
        }
    }
}

/// 從好友連結或 QR code 打開：蓋一頁在 App 上面，關掉回到原本的地方
struct FriendsCover: View {
    let link: BattleLink
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ownBar") private var ownBar = true
    var body: some View {
        NavigationStack {
            FriendsView(addCode: link.kind == .friend ? link.code : nil, groupCode: link.kind == .group ? link.code : nil)
                .ownLeadingButton(icon: "xmark", label: "關閉") { dismiss() }
                .toolbar { if !ownBar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } } } }
        }
    }
}

// MARK: 公開房間

struct PublicRoomsView: View {
    let model: BattleModel
    @State private var rooms: [PublicRoom]?
    @State private var failed: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                let items = rooms ?? []
                SectionBox(footer: items.isEmpty ? nil : "房間對戰不影響積分。") {
                    VStack(spacing: 0) {
                        if rooms == nil && failed == nil {
                            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 16)
                        } else if items.isEmpty {
                            Text(failed ?? "目前沒有公開房間。").foregroundStyle(.textSecondary).sectionRow()
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            ForEach(Array(items.enumerated()), id: \.element.id) { i, r in
                                if i > 0 { Divider() }
                                Button { model.join(r.code, fromPublic: true) } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(r.name).foregroundStyle(.primary)
                                            Text("\(r.tierText)・\(r.rating)").font(.app(.footnote)).foregroundStyle(.textSecondary)
                                        }
                                        Spacer()
                                        Text("加入").font(.app(.body, .semibold)).foregroundStyle(Color.themeAccent)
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
        .themedBackground(title: "公開房間")
        .navigationTitle("公開房間")
        .task {
            while !Task.isCancelled {
                do {
                    rooms = try await Social.publicRooms()
                    failed = nil
                } catch {
                    failed = BattleModel.clean(error)
                }
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }
}

