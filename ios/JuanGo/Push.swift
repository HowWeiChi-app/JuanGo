import SwiftUI
import UserNotifications

/// 推播公告（supabase/46_推播公告.sql）：願意收的手機把裝置代碼登記到伺服器，關掉就刪除。
/// 自己安裝的 IPA 沒有推播權限，登記會失敗；那不是使用者能處理的事，只寫進記錄。
@MainActor @Observable
final class Push {
    static let shared = Push()

    struct Notice: Equatable { let title: String; let body: String; let url: URL? }
    /// 點了公告通知：打開 App 後顯示全文
    var notice: Notice?

    private var status: UNAuthorizationStatus = .notDetermined
    /// 使用者選的；nil 是還沒選過，跟著系統的通知權限走。只屬於這支手機，不跟著帳號設定同步
    private var choice = UserDefaults.standard.object(forKey: "announceOn") as? Bool

    private var allowed: Bool { [.authorized, .provisional, .ephemeral].contains(status) }
    var on: Bool { choice ?? allowed }
    /// 導覽裡的開關：還沒選過就當作要
    var wanted: Bool { choice ?? true }
    var denied: Bool { status == .denied }

    @ObservationIgnored private var token: String?
    /// 上次登記成功的「代碼|帳號|版本|日期」：同一天不重複登記，換帳號、更新 App 要重新登記
    @ObservationIgnored private var sent: String? {
        get { UserDefaults.standard.string(forKey: "pushSent") }
        set { UserDefaults.standard.set(newValue, forKey: "pushSent") }
    }
    @ObservationIgnored private var working: Task<Void, Never>?

    /// 開關：第一次打開時才會跳出系統的權限詢問
    func set(_ value: Bool) {
        choice = value
        UserDefaults.standard.set(value, forKey: "announceOn")
        Task {
            if value { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) }
            await refresh()
        }
    }

    /// 打開 App、改設定時：照目前的權限和開關登記或取消
    func refresh() async {
        status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        await NotificationAccess.shared.refresh()
        if on, allowed { UIApplication.shared.registerForRemoteNotifications() } else if !on { sync() }
    }

    func received(_ data: Data) {
        token = data.map { String(format: "%02x", $0) }.joined()
        sync()
    }

    /// 登入、登出後也要叫：伺服器用帳號分辨開發帳號
    func sync() {
        let before = working
        working = Task {
            await before?.value   // 一次一個，登記和取消才不會先後顛倒
            if on {
                guard allowed, let token else { return }
                let version = "\(WhatsNew.version) (\(WhatsNew.build))"   // 後台可以只發給某些版本
                let key = [token, Cloud.shared.session?.userID ?? "", version, Date.now.formatted(.iso8601.year().month().day())].joined(separator: "|")
                guard key != sent else { return }
                do {
                    try await Cloud.shared.push("juango_push_register", ["p_token": token, "p_platform": "ios",
                                                                         "p_bundle": Bundle.main.bundleIdentifier ?? "", "p_sandbox": Self.sandbox,
                                                                         "p_version": version])
                    sent = key
                } catch { DevLog.add("push", "register failed: \(error.localizedDescription)") }
            } else if let old = sent?.split(separator: "|").first {
                do {
                    try await Cloud.shared.push("juango_push_unregister", ["p_token": String(old)])
                    sent = nil
                } catch { DevLog.add("push", "unregister failed: \(error.localizedDescription)") }   // 下次打開 App 再試
            }
        }
    }

    /// 開發簽名的 App（tools/裝開發版到手機.sh 也是）拿到的代碼屬於 Apple 的測試環境，要看描述檔才準；上架版沒有描述檔
    private static let sandbox: Bool = {
        #if targetEnvironment(simulator)
        return true
        #else
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let raw = try? Data(contentsOf: url), let text = String(data: raw, encoding: .isoLatin1),
              let key = text.range(of: "<key>aps-environment</key>") else { return false }
        return text[key.upperBound...].prefix(60).contains("development")
        #endif
    }()
}

/// 系統的推播回呼只能從 AppDelegate 拿到
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self   // 點通知打開 App 時也收得到，所以要在這裡設定
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        Push.shared.received(token)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        DevLog.add("push", "no token: \(error.localizedDescription)")
    }

    /// App 開著的時候只顯示公告；每日提醒照舊不跳出來
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done(notification.request.content.userInfo["announcement"] == nil ? [] : [.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler done: @escaping () -> Void) {
        let c = response.notification.request.content
        if c.userInfo["announcement"] != nil, response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            let link = (c.userInfo["url"] as? String).flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
            let notice = Push.Notice(title: c.title, body: c.body, url: link)
            Task { @MainActor in Push.shared.notice = notice }
        }
        done()
    }
}

/// 打開 App 時登記，並顯示點進來的公告
struct PushNotices: ViewModifier {
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    private var push: Push { .shared }

    func body(content: Content) -> some View {
        content
            .onChange(of: phase, initial: true) { _, p in if p == .active { Task { await push.refresh() } } }
            .appAlert(push.notice?.title ?? "", isPresented: Binding(get: { push.notice != nil }, set: { if !$0 { push.notice = nil } }),
                      presenting: push.notice) { n in
                if let url = n.url {
                    Button("查看") { openURL(url) }
                    Button("關閉", role: .cancel) {}
                } else {
                    Button("好") {}
                }
            } message: { n in
                Text(n.body)
            }
    }
}
