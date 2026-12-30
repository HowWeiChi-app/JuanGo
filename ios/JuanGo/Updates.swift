import SwiftUI
import StoreKit

/// 更新提醒（App Store 或 TestFlight 有新版）和更新後的導覽。
/// 項目全放在 Supabase 的 juango_whats_new（supabase/51_更新導覽.sql），出新版時加一列即可，App 裡沒有內建；讀不到（離線）就不跳導覽。導覽只在版號或 build 號變了的時候出現一次，全新安裝不出現。
enum WhatsNew {
    struct Item { let build: Int; var version = "1.0.0"; let icon: String; let title: String; let body: String }
    @MainActor static var items: [Item] = []
    /// 從 Supabase 讀最新的項目（只取 all／ios）；讀不到就維持原樣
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

/// 這支 App 從哪裡裝的，後台看大家的下載來源用。跟著每個請求的 User-Agent 送出，登入工作階段會記下來
@MainActor enum InstallSource {
    /// appstore、testflight，或 sideload（自己簽名安裝的，才會帶描述檔）
    private static var name = named(beta: sandboxReceipt)
    private static var sandboxReceipt: Bool { Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" }
    private static func named(beta: Bool) -> String {
        Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision") != nil ? "sideload" : beta ? "testflight" : "appstore"
    }

    /// AppTransaction 驗證失敗時（離線、剛開機）改看收據：TestFlight 的收據檔名是 sandboxReceipt
    static func beta() async -> Bool {
        var beta = sandboxReceipt
        if case .verified(let t) = try? await AppTransaction.shared { beta = t.environment != .production }
        name = named(beta: beta)
        return beta
    }

    /// 前半段維持系統原本的樣子（JuanGo/16 CFNetwork），後台舊的查詢才讀得到；後半段才是完整版本和來源
    static var userAgent: String {
        let app = Bundle.main.bundleIdentifier?.hasSuffix(".dev") == true ? "JuanGo Dev" : "JuanGo"
        return "\(app)/\(WhatsNew.build) CFNetwork JuanGo-iOS/\(WhatsNew.version) (\(WhatsNew.build)) \(name)"
    }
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
        // 送審的版本也跑在 sandbox，但還沒登記在表裡：不在表裡就不提示，審查員才不會被叫去裝 TestFlight
        guard await isListed() else { return nil }
        let all = await rows()
        guard let r = all.first else { return nil }
        return StoreRelease(version: "\(r.version) (\(r.build))", releaseNotes: joined(all),
                            trackViewUrl: URL(string: "https://testflight.apple.com/join/Wwah5fEA")!)
    }

    private static func isListed() async -> Bool {
        var c = URLComponents(url: CloudConfig.url.appendingPathComponent("rest/v1/juango_testflight"), resolvingAgainstBaseURL: false)!
        c.query = "select=build&version=eq.\(WhatsNew.version)&build=eq.\(WhatsNew.build)&limit=1"
        guard let url = c.url else { return false }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue(CloudConfig.key, forHTTPHeaderField: "apikey")
        struct Hit: Decodable { let build: Int }
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let hits = try? JSONDecoder().decode([Hit].self, from: data) else { return false }
        return !hits.isEmpty
    }

    /// TestFlight installs (and Xcode runs) buy in the sandbox; the App Store's don't.
    static func latest() async -> StoreRelease? {
        await InstallSource.beta() ? await newerBeta() : await newer()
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
    /// 片語模型（Chunker）有新版：同一版一天最多提醒一次
    @AppStorage("chunkerShownDay") private var chunkerDay = ""
    @State private var chunkerAlert = false

    func body(content: Content) -> some View {
        content
            .appAlert("片語模型有新版本", isPresented: $chunkerAlert) {
                Button("更新") {
                    Task {
                        await ChunkerModel.shared.download()
                        Cloud.shared.notice = ChunkerModel.shared.failure == nil ? "片語模型已更新" : "片語模型更新失敗，原本的模型仍可使用。請至「設定 › AI 功能」重試。"
                    }
                }
                Button("稍後", role: .cancel) {}
            } message: {
                Text("HWC Chunker 有新版模型，下載大小約 \(ChunkerModel.size.formatted(.byteCount(style: .file)))。更新期間可以繼續使用 App。")
            }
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
        guard release == nil else { return }
        guard let r = await StoreRelease.latest() else { return await remindChunker() }
        // a second release on the same day still gets its own reminder
        let key = "\(Calendar.current.startOfDay(for: .now).timeIntervalSince1970)|\(r.version)"
        guard shownDay != key else { return await remindChunker() }
        shownDay = key
        release = r
    }

    /// App 本身的更新先提醒；沒有要提醒的才看模型。導覽和對戰中不打斷，下次回到 App 再看
    private func remindChunker() async {
        let model = ChunkerModel.shared
        await model.checkUpdate()
        guard model.hasUpdate, model.progress == nil, !chunkerAlert, Tour.shared.index == nil, Social.battleOpen == 0 else { return }
        let key = "\(Calendar.current.startOfDay(for: .now).timeIntervalSince1970)|\(model.latest)"
        guard chunkerDay != key else { return }
        chunkerDay = key
        chunkerAlert = true
    }
}

struct WhatsNewTour: View {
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
                        Text(item.body).font(.app(.body)).foregroundStyle(.textSecondary).multilineTextAlignment(.center)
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
        .presentationDetents([.height(440)]).calmSheet()
    }
}

struct UpdateSheet: View {
    let release: StoreRelease
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 16) {
            Text("有新版本 \(release.version)").font(.app(.title2, .bold)).padding(.top, 28)
            ScrollView {
                Text(release.releaseNotes ?? "修正問題並改善使用體驗。")
                    .font(.app(.body)).frame(maxWidth: .infinity, alignment: .leading)
            }
            Button { openURL(release.trackViewUrl); dismiss() } label: { Text("前往更新") }
                .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
            Button { dismiss() } label: { Text("暫不更新") }
                .buttonStyle(PillButtonStyle())
        }
        .padding(.horizontal, 22).padding(.bottom, 16)
        .presentationDetents([.medium, .large]).calmSheet()
    }
}
