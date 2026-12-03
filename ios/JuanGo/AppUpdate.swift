import SwiftUI

/// The sideloaded build no longer updates itself: JuanGo moved to TestFlight. A TestFlight / App Store build has no
/// embedded.mobileprovision, so it shows none of this (no update prompt, no SideInstaller, no signature refresh).
///
/// What is left for sideloaded builds: `release/latest.json` (rewritten by tools/發版.sh) still names the newest
/// IPA, which "刷新簽名" hands to SideInstaller (`sideinstaller://install`, else its web page) to renew the 7-day
/// free-account profile.
enum AppUpdate {
    static let manifest = URL(string: "https://raw.githubusercontent.com/HowWeiChi-app/JuanGo/main/release/latest.json")!

    struct Latest: Equatable {
        let version: String
        let build: Int
        let notes: String
        let ipa: URL
    }

    /// Installed through SideInstaller or Xcode (a signing profile is embedded); false for TestFlight and the App Store
    static let isSideloaded = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision") != nil

    static let movedNotice = "捲字已移到 TestFlight，這個版本不再提供更新。請到 TestFlight 下載新版；換之前先在「我的 › 設定」匯出備份，或登入雲端備份，學習紀錄就不會不見。"

    static var currentBuild: Int {
        Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0
    }

    static func latest() async -> Latest? {
        var req = URLRequest(url: manifest, timeoutInterval: 10)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let v = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = v["version"] as? String,
              let build = v["build"] as? Int,
              let s = v["ipa"] as? String, let ipa = URL(string: s), ipa.scheme == "https"
        else { return nil }
        return Latest(version: version, build: build, notes: v["notes"] as? String ?? "", ipa: ipa)
    }

    /// When the signing profile runs out (embedded.mobileprovision); nil for App Store / Xcode builds without one
    static let signatureExpiry: Date? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: data[start.lowerBound..<end.upperBound], format: nil) as? [String: Any]
        else { return nil }
        return plist["ExpirationDate"] as? Date
    }()

    static var daysLeft: Int? {
        signatureExpiry.map { Calendar.current.dateComponents([.day], from: .now, to: $0).day ?? 0 }
    }

    /// Hand the IPA to SideInstaller, else SideInstaller's web page (which shows where it downloads from)
    @MainActor static func install(_ ipa: URL) {
        let q = ipa.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        let links = ["sideinstaller://install?url=\(q)", "https://sideinstaller.net/open.html?url=\(q)"]
            .compactMap(URL.init(string:))
        func open(_ i: Int) {
            guard i < links.count else { return }
            UIApplication.shared.open(links[i]) { ok in if !ok { open(i + 1) } }
        }
        open(0)
    }

    /// Re-install the newest build (refreshes the signature too); the direct release link when the manifest can't be read
    @MainActor static func installLatest() async {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let fallback = URL(string: "https://github.com/HowWeiChi-app/JuanGo/releases/download/v\(v)/JuanGo-\(v).ipa")!
        install(await latest()?.ipa ?? fallback)
    }
}

/// On launch (sideloaded builds only): say updates moved to TestFlight, and warn when the signature has two days or less left.
struct UpdateReminders: ViewModifier {
    @State private var moved = false
    @State private var expiring = false
    /// once per launch
    @State private var checked = false

    func body(content: Content) -> some View {
        content
            .task {
                guard !checked, AppUpdate.isSideloaded else { return }
                checked = true
                moved = true
            }
            .appAlert("不再提供更新", isPresented: $moved) {
                Button("好") { if let d = AppUpdate.daysLeft, d <= 2 { expiring = true } }
            } message: {
                Text(AppUpdate.movedNotice)
            }
            .appAlert("簽名快到期了", isPresented: $expiring) {
                Button("刷新簽名") { Task { await AppUpdate.installLatest() } }
                Button("稍後", role: .cancel) {}
            } message: {
                Text(expiryText + "。到期後 App 會打不開，刷新簽名就是重新安裝一次，學習紀錄都會留著。")
            }
    }

    private var expiryText: String {
        guard let d = AppUpdate.daysLeft else { return "" }
        return d <= 0 ? "簽名今天到期" : "簽名還剩 \(d) 天"
    }
}

/// Settings rows for sideloaded builds: signature expiry, refresh, and the TestFlight notice. Nothing on TestFlight / App Store.
struct UpdateSection: View {
    var body: some View {
        if AppUpdate.isSideloaded {
            Section {
                if let e = AppUpdate.signatureExpiry {
                    LabeledContent("簽名到期", value: "\(e.formatted(date: .abbreviated, time: .omitted))，剩 \(max(AppUpdate.daysLeft ?? 0, 0)) 天")
                }
                Button("刷新簽名") { Task { await AppUpdate.installLatest() } }
            } header: { Text("更新") } footer: {
                Text(AppUpdate.movedNotice)
            }
        }
    }
}
