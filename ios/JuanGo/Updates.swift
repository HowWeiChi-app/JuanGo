import SwiftUI
import StoreKit

/// 更新提醒（App Store 或 TestFlight 有新版）和更新後的導覽。
/// 項目放在 Supabase 的 juango_whats_new（supabase/38_更新導覽.sql），出新版時加一列即可；`bundled` 是離線時用的內建一份，也要同步加上。導覽只在版號或 build 號變了的時候出現一次，全新安裝不出現。
enum WhatsNew {
    struct Item { let build: Int; var version = "1.0.0"; let icon: String; let title: String; let body: String }
    /// App 內建的一份：雲端讀不到（離線）時用。平常用 `refresh()` 從 Supabase 的 juango_whats_new 讀（supabase/38_更新導覽.sql）
    static let bundled: [Item] = [
        Item(build: 6, version: "1.1.0", icon: "bolt.trianglebadge.exclamationmark", title: "敵人傷害浮動與致命突襲",
             body: "敵人每一下傷害在範圍內抽取；新詞條「致命突襲」讓敵人可能暴擊。"),
        Item(build: 5, version: "1.1.0", icon: "graduationcap", title: "教學關",
             body: "第一次玩字庫戰爭會先走一場教學，每樣新東西第一次遇到都有說明；對局裡也能隨時看玩法。"),
        Item(build: 5, version: "1.1.0", icon: "arrow.triangle.2.circlepath", title: "補給與遭遇",
             body: "補給三選一同時拿角色和裝備；遭遇事件新增野外休息、路邊拾荒，戰鬥敵人可點擊看各波屬性。"),
        Item(build: 5, version: "1.1.0", icon: "square.and.arrow.down", title: "更多內容可下載",
             body: "裝備、投資策略與戰鬥數值日後可直接線上更新。"),
        Item(build: 4, version: "1.1.0", icon: "arrow.down.circle", title: "遊戲更新下載",
             body: "字庫戰爭有新數值時會詢問，下載完才能玩。"),
        Item(build: 4, version: "1.1.0", icon: "hand.tap", title: "備戰畫面調整",
             body: "裝備列可左右捲動，旁邊直接購買裝備。"),
        Item(build: 4, version: "1.1.0", icon: "burst", title: "更多段攻擊",
             body: "一次出手打 6 到 8 段。"),
        Item(build: 3, version: "1.1.0", icon: "backpack", title: "裝備改版",
             body: "每個角色三件，拖到角色上裝備；新增疊層裝備和詞性徽章。"),
        Item(build: 3, version: "1.1.0", icon: "burst", title: "傷害改版",
             body: "多段攻擊、幸運與暴擊，各羈絆打不同傷害，魔王分擔給小怪。"),
        Item(build: 3, version: "1.1.0", icon: "forward", title: "行動條與詞條",
             body: "延後和提前在行動條標示；每一階都有詞條。"),
        Item(build: 2, version: "1.1.0", icon: "arrow.left.arrow.right", title: "敵人屬性與拉條手",
             body: "打中弱點讓敵人延後，有些單字能拉隊友提前行動。"),
        Item(build: 2, version: "1.1.0", icon: "list.bullet.clipboard", title: "戰鬥詳情與結算",
             body: "戰鬥中可看陣容和傷害分布，打完看金幣明細。"),
        Item(build: 2, version: "1.1.0", icon: "exclamationmark.triangle", title: "詞條提示與裝備綁定",
             body: "開局列出詞條；J5 起裝備綁定角色。"),
        Item(build: 2, version: "1.1.0", icon: "calendar", title: "換季改成退階",
             body: "換季退三個大階，不再歸零。"),
        Item(build: 1, version: "1.1.0", icon: "gamecontroller", title: "字庫戰爭",
             body: "招募單字組隊闖關，回合制，免費版每天 1 場。"),
        Item(build: 1, version: "1.1.0", icon: "list.number", title: "字庫戰爭排行",
             body: "每四個月一季，可以看本季和上季排名。"),
        Item(build: 1, version: "1.1.0", icon: "rectangle.stack", title: "單字遊戲",
             body: "單字對戰和字庫戰爭放在首頁同一區。"),
        Item(build: 14, icon: "text.quote", title: "例句重新編寫",
             body: "依單字級別與大考程度調整難度。"),
        Item(build: 14, icon: "arrow.triangle.2.circlepath", title: "換一句改善",
             body: "換出的句子不再重複，難度符合字級。"),
        Item(build: 14, icon: "arrow.down.circle", title: "線上內容更新",
             body: "單字和考古題的修正可以直接下載。"),
        Item(build: 14, icon: "flag.checkered", title: "對戰照段位出題",
             body: "段位越高，單字級別越高。"),
        Item(build: 13, icon: "hand.draw", title: "課文翻頁改版",
             body: "改善左右滑動時的停頓。"),
        Item(build: 13, icon: "list.bullet.rectangle", title: "單字表置中",
             body: "修正單字表偏向一側的問題。"),
        Item(build: 13, icon: "textformat", title: "頁數套用自訂字體",
             body: "課名下方的小標題與內文字體一致。"),
        Item(build: 13, icon: "iphone", title: "iPhone Duo 版面",
             body: "修正課文頁側邊露出下一頁的問題。"),
    ]
    @MainActor static var items: [Item] = bundled
    /// 從 Supabase 讀最新的項目（只取 all／ios）；讀不到就維持內建的
    @MainActor static func refresh() async {
        struct Row: Decodable { let version: String; let build: Int; let icon: String; let title: String; let body: String }
        var c = URLComponents(url: CloudConfig.url.appendingPathComponent("rest/v1/juango_whats_new"), resolvingAgainstBaseURL: false)!
        c.query = "select=version,build,icon,title,body&platform=in.(all,ios)&order=sort.desc&limit=200"
        var req = URLRequest(url: c.url!, timeoutInterval: 8)
        req.setValue(CloudConfig.key, forHTTPHeaderField: "apikey")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let rows = try? JSONDecoder().decode([Row].self, from: data), !rows.isEmpty else { return }
        items = rows.map { Item(build: $0.build, version: $0.version, icon: $0.icon, title: $0.title, body: $0.body) }
    }
    /// 上次看過的版本之後的所有項目
    @MainActor static func items(since seen: String) -> [Item] {
        // 舊版只記 build 號（1.0.0）或「版號 build」的 App 版本；現在記看過的最新一項，格式同樣是「版號 build」
        let parts = seen.split(separator: " ").map(String.init)
        let old = parts.count == 2 ? (parts[0], Int(parts[1]) ?? 0) : (seen.isEmpty ? "0" : "1.0.0", Int(seen) ?? 0)
        // 還沒發的版本不顯示
        return items.filter { isNewer($0.version, $0.build, than: old.0, old.1) && !isNewer($0.version, $0.build, than: version, Int(build) ?? 0) }
    }
    /// 最新的一項（版號、build 最大）：看過導覽就記它，之後雲端補了新項目才會再跳
    @MainActor static var newestKey: String {
        guard let n = items.max(by: { isNewer($1.version, $1.build, than: $0.version, $0.build) }) else { return "" }
        return "\(n.version) \(n.build)"
    }
    /// 先比版號，同版號才比 build：build 每個新版都從 1 開始
    static func isNewer(_ v: String, _ b: Int, than other: String, _ otherBuild: Int) -> Bool {
        switch v.compare(other, options: .numeric) {
        case .orderedDescending: true
        case .orderedSame: b > otherBuild
        case .orderedAscending: false
        }
    }
    static var stamp: String { "\(version) \(build)" }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "" }
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
}

/// What the App Store says is newest. Only the app's bundle id is sent.
struct StoreRelease: Identifiable, Decodable {
    let version: String
    let releaseNotes: String?
    let trackViewUrl: URL
    var id: String { version }

    /// 更新說明放在 supabase/32_TestFlight版本.sql 的資料表：比這支 App 新的每一版都要，跳版的人才看得到中間的更新。
    private struct Row: Decodable { let build: Int; let version: String; let notes: String }

    private static func rows(_ filter: String = "") async -> [Row] {
        guard let current = Int(WhatsNew.build) else { return [] }
        var c = URLComponents(url: CloudConfig.url.appendingPathComponent("rest/v1/juango_testflight"), resolvingAgainstBaseURL: false)!
        c.query = "select=build,version,notes&order=created_at.desc&limit=30" + filter
        var req = URLRequest(url: c.url!, timeoutInterval: 10)
        req.setValue(CloudConfig.key, forHTTPHeaderField: "apikey")
        guard let (data, _) = try? await URLSession.shared.data(for: req) else { return [] }
        return ((try? JSONDecoder().decode([Row].self, from: data)) ?? [])
            .filter { WhatsNew.isNewer($0.version, $0.build, than: WhatsNew.version, current) }
            .sorted { WhatsNew.isNewer($0.version, $0.build, than: $1.version, $1.build) }
    }

    private static func joined(_ rows: [Row]) -> String? {
        let noted = rows.filter { !$0.notes.isEmpty }
        return noted.count > 1 ? noted.map { "\($0.version) (\($0.build))\n\($0.notes)" }.joined(separator: "\n\n")
                               : noted.first?.notes
    }

    /// TestFlight: Apple has no way to ask, so the table also says which build is newest.
    static func newerBeta() async -> StoreRelease? {
        let all = await rows()
        guard let r = all.first else { return nil }
        return StoreRelease(version: "\(r.version) (\(r.build))", releaseNotes: joined(all),
                            trackViewUrl: URL(string: "https://testflight.apple.com/join/Wwah5fEA")!)
    }

    /// TestFlight installs (and Xcode runs) buy in the sandbox; the App Store's don't.
    static func latest() async -> StoreRelease? {
        if case .verified(let t) = try? await AppTransaction.shared, t.environment != .production { return await newerBeta() }
        return await newer()
    }

    static func newer() async -> StoreRelease? {
        struct Reply: Decodable { let results: [StoreRelease] }
        guard let bundle = Bundle.main.bundleIdentifier,
              let url = URL(string: "https://itunes.apple.com/lookup?country=tw&bundleId=\(bundle)"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let r = try? JSONDecoder().decode(Reply.self, from: data).results.first,
              r.version.compare(WhatsNew.version, options: .numeric) == .orderedDescending else { return nil }
        // 上架過的版本（store = true）累積顯示；表裡沒有就用 App Store 上寫的最新版說明
        let released = await rows("&store=is.true").filter { $0.version.compare(r.version, options: .numeric) != .orderedDescending }
        return StoreRelease(version: r.version, releaseNotes: joined(released) ?? r.releaseNotes, trackViewUrl: r.trackViewUrl)
    }
}

struct UpdateNotices: ViewModifier {
    @Environment(AppSettings.self) private var settings
    @AppStorage("whatsNewBuild") private var seenBuild = ""   // 舊版記的 App 版本，只用來接續
    @AppStorage("whatsNewSeen") private var seenItem = ""
    /// 同一個新版一天最多提醒一次：上次跳出的日期和版號。
    @AppStorage("updateShownDay") private var shownDay = ""
    @Environment(\.scenePhase) private var phase
    @State private var tour = false
    @State private var items: [WhatsNew.Item] = []
    @State private var release: StoreRelease?

    func body(content: Content) -> some View {
        content
            .task {
                // a fresh install has nothing "new": remember this build and stay quiet
                guard settings.onboarded else { seenItem = WhatsNew.newestKey; seenBuild = WhatsNew.stamp; return }
                await WhatsNew.refresh()
                var force = false
                #if DEBUG
                let env = ProcessInfo.processInfo.environment
                force = env["JUANGO_WHATSNEW"] != nil
                if env["JUANGO_UPDATE"] != nil {
                    release = StoreRelease(version: "9.9.9", releaseNotes: "・示範用的更新項目\n・另一個項目",
                                           trackViewUrl: URL(string: "https://apps.apple.com")!)
                    return
                }
                #endif
                items = force ? WhatsNew.items : WhatsNew.items(since: seenItem.isEmpty ? seenBuild : seenItem)
                if !items.isEmpty { tour = true; return }
                seenItem = WhatsNew.newestKey
                await remind()
            }
            // 隔天從背景回來也要提醒
            .onChange(of: phase) { if phase == .active, settings.onboarded, !tour { Task { await remind() } } }
            .sheet(isPresented: $tour, onDismiss: { seenItem = WhatsNew.newestKey }) { WhatsNewTour(items: items) }
            .sheet(item: $release) { r in UpdateSheet(release: r) }
    }

    private func remind() async {
        guard release == nil, let r = await StoreRelease.latest() else { return }
        // a second release on the same day still gets its own reminder
        let key = "\(Calendar.current.startOfDay(for: .now).timeIntervalSince1970)|\(r.version)"
        guard shownDay != key else { return }
        shownDay = key
        release = r
    }
}

private struct WhatsNewTour: View {
    let items: [WhatsNew.Item]
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    var body: some View {
        VStack(spacing: 16) {
            Text("本次更新內容").font(.app(.title2, .bold)).padding(.top, 28)
            TabView(selection: $page) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                    VStack(spacing: 14) {
                        Image(systemName: item.icon).font(.system(size: 52)).foregroundStyle(Color.themeAccent)
                        Text(item.title).font(.app(.title3, .semibold))
                        Text(item.body).font(.app(.body)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 32).padding(.bottom, 36)
                    .tag(i)
                }
            }
            .tabViewStyle(.page)
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            Button {
                if page < items.count - 1 { withAnimation { page += 1 } } else { dismiss() }
            } label: { Text(page < items.count - 1 ? "下一步" : "開始使用") }
                .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
                .padding(.horizontal, 22).padding(.bottom, 16)
        }
        .presentationDetents([.height(440)])
    }
}

private struct UpdateSheet: View {
    let release: StoreRelease
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 16) {
            Text("有新版本 \(release.version)").font(.app(.title2, .bold)).padding(.top, 28)
            ScrollView {
                Text(release.releaseNotes ?? "修正問題、改善體驗。")
                    .font(.app(.body)).frame(maxWidth: .infinity, alignment: .leading)
            }
            Button { openURL(release.trackViewUrl); dismiss() } label: { Text("前往更新") }
                .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
            Button { dismiss() } label: { Text("暫不更新") }
                .buttonStyle(PillButtonStyle(foreground: .secondary))
        }
        .padding(.horizontal, 22).padding(.bottom, 16)
        .presentationDetents([.medium, .large])
    }
}
