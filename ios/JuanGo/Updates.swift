import SwiftUI
import StoreKit

/// 更新提醒（App Store 或 TestFlight 有新版）和更新後的導覽。
/// 出新版時改 `WhatsNew.items`；導覽只在 build 號變了的時候出現一次，全新安裝不出現。
enum WhatsNew {
    struct Item { let icon: String; let title: String; let body: String }
    static let items: [Item] = [
        Item(icon: "doc.text.viewfinder", title: "課文辨識更準確",
             body: "側欄、插圖版面與鉛筆筆記不再混入課文，放大首字的段落也能完整辨識。"),
        Item(icon: "textformat", title: "課次自動命名",
             body: "新增課次時標題可留白，將以拍攝頁面上的標題命名。"),
        Item(icon: "sparkles", title: "解釋更一致",
             body: "雲端 AI 和 Apple Intelligence 用同一套規則，不再附音標和括號補充。非英文單字不提供解釋。"),
        Item(icon: "rectangle.bottomhalf.filled", title: "確認單字回到半屏",
             body: "查詢單字時，仍可看到下方的課文與清單。"),
        Item(icon: "hand.tap.fill", title: "開場觸覺回饋",
             body: "首次開啟捲字時，開場動畫會搭配觸覺回饋。"),
        Item(icon: "books.vertical", title: "課文書架併入字庫",
             body: "閱讀課文請由「字庫」的「課文」分頁進入；新增課文位於「新增」的「加入課文」。"),
        Item(icon: "arrow.down.circle.fill", title: "更新提醒",
             body: "有新版本時將顯示更新內容。"),
    ]
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "" }
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
}

/// What the App Store says is newest. Only the app's bundle id is sent.
struct StoreRelease: Identifiable, Decodable {
    let version: String
    let releaseNotes: String?
    let trackViewUrl: URL
    var id: String { version }

    /// TestFlight builds get theirs from supabase/32_TestFlight版本.sql: Apple has no way to ask.
    static func newerBeta() async -> StoreRelease? {
        struct Row: Decodable { let build: Int; let version: String; let notes: String }
        var c = URLComponents(url: CloudConfig.url.appendingPathComponent("rest/v1/juango_testflight"), resolvingAgainstBaseURL: false)!
        c.query = "select=build,version,notes&order=build.desc&limit=1"
        var req = URLRequest(url: c.url!, timeoutInterval: 10)
        req.setValue(CloudConfig.key, forHTTPHeaderField: "apikey")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let r = try? JSONDecoder().decode([Row].self, from: data).first,
              r.build > (Int(WhatsNew.build) ?? .max) else { return nil }
        return StoreRelease(version: "\(r.version) (\(r.build))", releaseNotes: r.notes.isEmpty ? nil : r.notes,
                            trackViewUrl: URL(string: "itms-beta://")!)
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
        return r
    }
}

struct UpdateNotices: ViewModifier {
    @Environment(AppSettings.self) private var settings
    @AppStorage("whatsNewBuild") private var seenBuild = ""
    @AppStorage("updateDismissed") private var dismissed = ""
    @State private var tour = false
    @State private var release: StoreRelease?

    func body(content: Content) -> some View {
        content
            .task {
                // a fresh install has nothing "new": remember this build and stay quiet
                guard settings.onboarded else { seenBuild = WhatsNew.build; return }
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
                if force || seenBuild != WhatsNew.build { tour = true; return }
                if let r = await StoreRelease.latest(), r.version != dismissed { release = r }
            }
            .sheet(isPresented: $tour, onDismiss: { seenBuild = WhatsNew.build }) { WhatsNewTour() }
            .sheet(item: $release) { r in UpdateSheet(release: r).onDisappear { dismissed = r.version } }
    }
}

private struct WhatsNewTour: View {
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    var body: some View {
        VStack(spacing: 16) {
            Text("本次更新內容").font(.app(.title2, .bold)).padding(.top, 28)
            TabView(selection: $page) {
                ForEach(Array(WhatsNew.items.enumerated()), id: \.offset) { i, item in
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
                if page < WhatsNew.items.count - 1 { withAnimation { page += 1 } } else { dismiss() }
            } label: { Text(page < WhatsNew.items.count - 1 ? "下一步" : "開始使用") }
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
