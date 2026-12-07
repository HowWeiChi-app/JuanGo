import Foundation
import SwiftData
import Security
import UIKit

/// JuanGo's Supabase project. The publishable key is meant to ship inside apps: what it can reach is limited by
/// the row-level security in supabase/01_基礎資料表.sql (each account sees only its own backup; shared lists only by code).
enum CloudConfig {
    static let url = URL(string: "https://zqvxfundqjegjveifqus.supabase.co")!
    static let key = "sb_publishable_gUOXTGlBLJQPrfEE1edEag_NAo5mI68"
    static let redirect = "juango://login-callback"
    static var configured: Bool { !url.absoluteString.contains("PROJECT") }
}

/// JuanGo's cloud AI for Pro (supabase/functions/ai): an OpenAI-compatible endpoint that forwards to Anthropic (Claude) with the
/// key kept on the server, within a monthly quota. Used when the iPhone has no Apple Intelligence.
enum CloudAI {
    static let baseURL = CloudConfig.url.appendingPathComponent("functions/v1/ai").absoluteString
    /// the server picks the model; sent only because the API shape expects one
    static let model = "claude-haiku-5-5"
    /// 可以用雲端 AI 的帳號（還要使用者同意才會送出任何內容）
    static var eligible: Bool { ProStore.shared.isPro && Cloud.shared.signedIn }
    static var available: Bool { eligible && AppSettings.shared.cloudAI }
    static let disclosure = "字典未收錄的單字及需要例句的單字（含詞性、意思）會經由捲字伺服器傳送至 Anthropic 公司的 Claude AI 產生翻譯與例句，不會附上您的姓名或 Email。產生的解釋與例句會儲存於捲字資料庫供其他使用者共用，且不記錄查詢者。您可隨時於設定中關閉。"
}

/// Account (email sign-in link), backup sync and share codes, talking to Supabase's REST API directly.
@MainActor @Observable
final class Cloud {
    static let shared = Cloud()

    struct Session: Codable {
        var accessToken: String
        var refreshToken: String
        var expiresAt: Date
        var userID: String
        var email: String
    }
    struct Failure: LocalizedError {
        let message: String
        /// HTTP status when the server answered; nil when the request never got a reply
        var status: Int? = nil
        var errorDescription: String? { message }
    }
    struct SharedList: Decodable, Identifiable {
        var code: String
        var name: String
        var word_count: Int
        var updated_at: String?
        var expires_at: String?
        var id: String { code }
        /// Whole hours left before the code stops working (0 once it has expired).
        var hoursLeft: Int {
            guard let s = expires_at else { return 72 }
            let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            guard let d = f.date(from: s) ?? ISO8601DateFormatter().date(from: s) else { return 72 }
            return max(0, Int((d.timeIntervalSinceNow / 3600).rounded(.up)))
        }
    }

    private(set) var session: Session?
    /// What supabase/02_帳號資訊.sql `my_account()` says about the signed-in account; nil until it answers.
    struct Account: Decodable {
        /// 10-character user ID (the battle friend code)
        var id: String
        /// listed in dev_testers: the account gets the dev build's GOs PRO and 開發者選項
        var tester: Bool
        /// the level the 18-question test placed this account at, kept on the server
        var placed_level: Int?
        /// "juango" or "gos" from entitlements (redeem codes, promos, purchases)
        var plan: String?
        var expires_at: String?
    }
    private(set) var account: Account?
    private(set) var syncing = false
    private(set) var lastSync: Date?
    /// `updated_at` of the cloud backup this phone wrote last, in this sign-in. The background push only replaces
    /// that very backup, so it can't overwrite one that was never merged here or that another device wrote since.
    private var cloudStamp: String?
    private var syncTask: Task<String, Error>?
    private var signingOut = false
    private var refreshing: Task<String, Error>?
    /// set when a sign-in link comes back, so the UI can show what happened
    var notice: String?

    var signedIn: Bool { session != nil }

    #if DEBUG
    /// `-demoAccount YES` (Debug builds only): looks signed in as a made-up account and never talks to the server.
    static let demoAccount = UserDefaults.standard.bool(forKey: "demoAccount")
    #endif

    private init() {
        #if DEBUG
        if Self.demoAccount {
            session = Session(accessToken: "demo", refreshToken: "demo", expiresAt: .distantFuture,
                              userID: "demo", email: "demo@howweichi.me")
            // JUANGO_DEMOPLAN=free: not subscribed, so the paywall offers both plans (for screenshots)
            let free = ProcessInfo.processInfo.environment["JUANGO_DEMOPLAN"] == "free"
            account = Account(id: "HOWWEICHI1", tester: false, placed_level: nil, plan: free ? nil : "juango", expires_at: nil)
            return
        }
        #endif
        #if DEBUG
        if ProcessInfo.processInfo.environment["JUANGO_SIGNOUT"] != nil { Keychain.delete("session") }   // 清掉模擬器上卡住的登入
        #endif
        session = Keychain.read("session").flatMap { try? JSONDecoder().decode(Session.self, from: $0) }
        lastSync = UserDefaults.standard.object(forKey: "cloud.lastSync") as? Date
        cloudStamp = UserDefaults.standard.string(forKey: "cloud.stamp")
    }

    // MARK: Sign in

    /// The App Store / Google Play reviewers' account: no mail is sent, and the six digits they type are the password
    /// set for it in Supabase (never stored in the app). An ordinary account.
    static let reviewEmail = "appreview@howweichi.me"

    /// Emails a 6-digit sign-in code (the Supabase email template shows {{ .Token }}). A code works on any device and
    /// any Wi-Fi, unlike a link that has to open back into the app.
    func sendCode(to email: String) async throws {
        let email = email.trimmingCharacters(in: .whitespaces).lowercased()
        if email == Self.reviewEmail { return }
        _ = try await send(CloudConfig.url.appendingPathComponent("auth/v1/otp"), method: "POST",
                           json: ["email": email, "create_user": true], auth: false)
    }

    /// Signs in with the emailed code.
    func verify(email: String, code: String) async throws {
        let address = email.trimmingCharacters(in: .whitespaces).lowercased()
        let review = address == Self.reviewEmail
        let body: [String: Any] = review
            ? ["email": address, "password": code.filter(\.isNumber)]
            : ["type": "email", "email": address, "token": code.filter(\.isNumber)]
        var url = CloudConfig.url.appendingPathComponent(review ? "auth/v1/token" : "auth/v1/verify")
        if review { url.append(queryItems: [URLQueryItem(name: "grant_type", value: "password")]) }
        let d: Data
        do { d = try await send(url, method: "POST", json: body, auth: false) }
        catch let f as Failure where f.status == 400 || f.status == 401 || f.status == 403 {
            throw Failure(message: "驗證碼錯誤或已過期，請重新寄一次", status: f.status)
        }
        try adopt(d, email: email)
    }

    /// Stores the session a sign-in answered with.
    private func adopt(_ d: Data, email: String) throws {
        guard let o = try JSONSerialization.jsonObject(with: d) as? [String: Any],
              let access = o["access_token"] as? String, let refresh = o["refresh_token"] as? String,
              let claims = Self.claims(access), let sub = claims["sub"] as? String
        else { throw Failure(message: "登入失敗：看不懂登入資料") }
        store(Session(accessToken: access, refreshToken: refresh,
                      expiresAt: .now.addingTimeInterval((o["expires_in"] as? Double ?? 3600) - 60),
                      userID: sub, email: claims["email"] as? String ?? email))
    }

    // MARK: Passkeys

    struct PasskeyItem: Decodable, Identifiable {
        var id: String
        var friendly_name: String?
        var created_at: String
        var name: String { friendly_name.flatMap { $0.isEmpty ? nil : $0 } ?? "通行密鑰" }
    }
    /// Shows the system passkey sheet for the server's WebAuthn options and returns the credential to send back.
    typealias PasskeyAnswer = @MainActor (_ options: [String: Any]) async throws -> [String: Any]

    /// Whether Supabase has passkeys switched on; the buttons stay hidden until it does.
    private(set) var passkeysEnabled = UserDefaults.standard.bool(forKey: "cloud.passkeys")

    func loadPasskeysEnabled() async {
        guard let d = try? await send(authURL("settings"), method: "GET", auth: false, timeout: 10),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return }
        passkeysEnabled = o["passkeys_enabled"] as? Bool ?? false
        UserDefaults.standard.set(passkeysEnabled, forKey: "cloud.passkeys")
    }

    func signInWithPasskey(_ answer: PasskeyAnswer) async throws {
        try adopt(try await passkeyCeremony("authentication", auth: false, answer), email: "")
    }

    func addPasskey(_ answer: PasskeyAnswer) async throws {
        _ = try await passkeyCeremony("registration", auth: true, answer)
    }

    /// Both WebAuthn flows: ask the server for a challenge, let the device sign it, send the result back.
    private func passkeyCeremony(_ kind: String, auth: Bool, _ answer: PasskeyAnswer) async throws -> Data {
        let d = try await send(authURL("passkeys/\(kind)/options"), method: "POST", json: [:], auth: auth)
        guard let o = try JSONSerialization.jsonObject(with: d) as? [String: Any],
              let challenge = o["challenge_id"] as? String, let options = o["options"] as? [String: Any]
        else { throw Failure(message: "看不懂伺服器的回應") }
        let credential = try await answer(options)
        return try await send(authURL("passkeys/\(kind)/verify"), method: "POST",
                              json: ["challenge_id": challenge, "credential": credential], auth: auth)
    }

    func passkeys() async throws -> [PasskeyItem] {
        try JSONDecoder().decode([PasskeyItem].self, from: try await send(authURL("passkeys"), method: "GET"))
    }

    func deletePasskey(_ id: String) async throws {
        _ = try await send(authURL("passkeys/\(id)"), method: "DELETE")
    }

    private func authURL(_ path: String) -> URL { CloudConfig.url.appendingPathComponent("auth/v1/" + path) }

    private static func passkeyMessage(_ code: String?) -> String? {
        switch code {
        case "passkey_disabled": "通行密鑰尚未開放"
        case "too_many_passkeys": "通行密鑰數量已達上限，請先刪除不用的"
        case "webauthn_credential_exists": "這把通行密鑰已經加過了"
        case "webauthn_challenge_expired", "webauthn_challenge_not_found": "操作逾時，請再試一次"
        case "webauthn_credential_not_found", "webauthn_verification_failed": "通行密鑰驗證失敗，請再試一次或改用 Email 登入"
        default: nil
        }
    }

    /// Links from older sign-in emails: juango://login-callback#access_token=…&refresh_token=…&expires_in=…
    @discardableResult
    func handle(_ url: URL) -> Bool {
        guard url.scheme == "juango" else { return false }
        let raw = url.fragment ?? URLComponents(url: url, resolvingAgainstBaseURL: false)?.query ?? ""
        var p: [String: String] = [:]
        for pair in raw.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1).map { String($0).removingPercentEncoding?.replacingOccurrences(of: "+", with: " ") ?? String($0) }
            if kv.count == 2 { p[kv[0]] = kv[1] }
        }
        if let err = p["error_description"] ?? p["error"] {
            notice = err.contains("expired") ? "登入連結已過期，請重新寄一次" : "登入失敗：\(err)"
            return true
        }
        guard let access = p["access_token"], let refresh = p["refresh_token"] else { return true }
        let expires = Double(p["expires_in"] ?? "") ?? 3600
        guard let claims = Self.claims(access), let sub = claims["sub"] as? String else { notice = "登入失敗：看不懂登入資料"; return true }
        store(Session(accessToken: access, refreshToken: refresh, expiresAt: .now.addingTimeInterval(expires - 60),
                      userID: sub, email: claims["email"] as? String ?? ""))
        notice = "已登入 \(session?.email ?? "")"
        return true
    }

    /// Loads `account` and takes the server's level test result, so a new phone or a reinstall skips the test.
    func loadAccount() async {
        guard signedIn, let d = try? await rpc("my_account", timeout: 10),
              let a = try? JSONDecoder().decode(Account.self, from: d), signedIn else { return }
        account = a
        DevLog.on = DevFlags.gosPro || a.tester
        let s = AppSettings.shared
        if let placed = a.placed_level, !s.levelTested {
            s.level = String(placed)
            s.levelTested = true
        }
    }

    /// Uploads everything first, then removes this account's words, lists, records and settings from the phone,
    /// so the next person who signs in starts clean. Throws (and stays signed in) when the upload fails.
    func signOut(_ ctx: ModelContext) async throws {
        // nothing else syncs from here on: one that ran after the wipe would put the words back
        signingOut = true
        defer { signingOut = false }
        if signedIn {
            // a sync already running may have read the phone before the latest changes: let it finish, then sync again
            if let syncTask { _ = try? await syncTask.value }
            do { _ = try await runSync(ctx) }
            catch { throw Failure(message: "尚未登出：資料尚未上傳至雲端（\(error.localizedDescription)）。請連接網路後再試一次。") }
        }
        Library.deleteEverything(in: ctx)
        SyncRecords.clear()
        AppSettings.shared.resetAccount()
        endSession()
    }

    private func endSession() {
        if let token = session?.accessToken {
            var req = URLRequest(url: CloudConfig.url.appendingPathComponent("auth/v1/logout"))
            req.httpMethod = "POST"
            req.setValue(CloudConfig.key, forHTTPHeaderField: "apikey")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            Task { _ = try? await URLSession.shared.data(for: req) }
        }
        store(nil)
        account = nil
        DevLog.on = DevFlags.gosPro
        forgetSync()
        QuotaGrace.shared.reset()
    }

    /// Deletes JuanGo's data in the cloud (the shared sign-in stays, so other apps are untouched); this device's words stay.
    func deleteAccount() async throws {
        _ = try await send(rest("rpc/delete_my_app_data"), method: "POST", json: ["p_app": "juango"])
        store(nil)
        account = nil
        DevLog.on = DevFlags.gosPro
        forgetSync()
        SyncRecords.clear()
    }

    private func forgetSync() {
        lastSync = nil
        cloudStamp = nil
        UserDefaults.standard.removeObject(forKey: "cloud.lastSync")
        UserDefaults.standard.removeObject(forKey: "cloud.stamp")
    }

    private func markSynced(_ stamp: String) {
        lastSync = .now
        cloudStamp = stamp
        UserDefaults.standard.set(lastSync, forKey: "cloud.lastSync")
        UserDefaults.standard.set(stamp, forKey: "cloud.stamp")
    }

    private func store(_ s: Session?) {
        if (s == nil) != (session == nil) { DevLog.add("cloud", s == nil ? "signed out" : "signed in") }
        let signingIn = session == nil && s != nil
        // a new sign-in (not a token refresh), even after an expired one, must sync before the background push
        if let s, s.userID != session?.userID {
            let switched = session != nil
            if SyncRecords.attach(s.userID) || switched {
                lastSync = nil
                UserDefaults.standard.removeObject(forKey: "cloud.lastSync")
            }
            cloudStamp = nil
            UserDefaults.standard.removeObject(forKey: "cloud.stamp")
        }
        session = s
        Task { await ProStore.shared.syncStore() }
        if signingIn { Task { await loadAccount() } }
        if let s, let d = try? JSONEncoder().encode(s) { Keychain.write("session", d) } else { Keychain.delete("session") }
    }

    private static func claims(_ jwt: String) -> [String: Any]? {
        let parts = jwt.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var b = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard let d = Data(base64Encoded: b) else { return nil }
        return try? JSONSerialization.jsonObject(with: d) as? [String: Any]
    }

    /// The signed-in access token (refreshed when needed), for calling JuanGo's cloud AI.
    func bearer() async throws -> String { try await accessToken() }

    private func accessToken() async throws -> String {
        guard let s = session else { throw Failure(message: "請先登入") }
        if s.expiresAt > .now { return s.accessToken }
        // A refresh token works only once, so requests that arrive together share one refresh.
        if let refreshing { return try await refreshing.value }
        let task = Task { try await refresh(s) }
        refreshing = task
        defer { refreshing = nil }
        return try await task.value
    }

    private func refresh(_ old: Session) async throws -> String {
        // The server replaces the token as soon as it gets this request, so the reply must not be lost
        // if the app leaves the screen.
        let background = UIApplication.shared.beginBackgroundTask(withName: "JuanGo.refresh", expirationHandler: nil)
        defer { if background != .invalid { UIApplication.shared.endBackgroundTask(background) } }
        var c = URLComponents(url: CloudConfig.url.appendingPathComponent("auth/v1/token"), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "grant_type", value: "refresh_token")]
        let url = c.url!
        let body: [String: Any] = ["refresh_token": old.refreshToken]
        do {
            let d: Data
            do { d = try await send(url, method: "POST", json: body, auth: false) }
            catch let f as Failure where f.status == nil {
                // No reply: the server still accepts this token for a few seconds, so ask again right away.
                d = try await send(url, method: "POST", json: body, auth: false)
            }
            guard let o = try JSONSerialization.jsonObject(with: d) as? [String: Any],
                  let access = o["access_token"] as? String, let refresh = o["refresh_token"] as? String
            else { throw Failure(message: "登入資料更新失敗") }
            var s = old
            s.accessToken = access; s.refreshToken = refresh
            s.expiresAt = .now.addingTimeInterval((o["expires_in"] as? Double ?? 3600) - 60)
            if session?.refreshToken == old.refreshToken { store(s) }
            return access
        } catch let f as Failure where f.status == 400 || f.status == 401 {
            if session?.refreshToken == old.refreshToken { store(nil) }
            throw Failure(message: "登入已過期，請重新登入")
        }
    }

    // MARK: Backup sync

    /// Pulls the cloud backup into this device (merge; only what was deleted somewhere is deleted), then pushes
    /// the merged result back. Asking while one is running waits for that one.
    @discardableResult
    func sync(_ ctx: ModelContext) async throws -> String {
        guard signedIn, !signingOut else { return "" }
        return try await runSync(ctx)
    }

    private func runSync(_ ctx: ModelContext) async throws -> String {
        if let syncTask { return try await syncTask.value }
        syncing = true
        let task = Task {
            defer { syncTask = nil; syncing = false }
            return try await mergeAndUpload(ctx)
        }
        syncTask = task
        return try await task.value
    }

    private func mergeAndUpload(_ ctx: ModelContext) async throws -> String {
        guard let owner = session?.userID else { throw Failure(message: "請先登入") }
        var result = "已上傳"
        if let remote = try await download() {
            // signed out or switched accounts while waiting: this backup no longer belongs on the phone
            try stillSignedIn(owner)
            // the first sync after signing in takes the account's settings; later ones keep this phone's
            let r = Backup.restore(remote, into: ctx, settings: lastSync == nil, sync: true)
            result = "已同步（\(r)）"
        }
        try stillSignedIn(owner)
        let stamp = Self.stamp()
        try await upload(Backup.full(ctx), owner: owner, stamp: stamp)
        try stillSignedIn(owner)
        if account == nil { Task { await loadAccount() } }
        SyncRecords.claim(owner)
        markSynced(stamp)
        return result
    }

    private func stillSignedIn(_ owner: String) throws {
        guard session?.userID == owner else { throw Failure(message: "登入狀態已變更，本次未同步") }
    }

    /// Quiet push when the app goes to the background. It replaces only the backup this phone wrote last: before the
    /// first successful sync, or after another device uploaded, it does nothing and the next sync merges instead.
    /// An expired token also waits for the next launch, because iOS may suspend the app before the new one arrives.
    func backgroundPush(_ ctx: ModelContext) {
        guard let s = session, s.expiresAt > .now, !syncing, !signingOut, let seen = cloudStamp else { return }
        let file = Backup.full(ctx)
        Task {
            var c = URLComponents(url: rest("juango_user_backups"), resolvingAgainstBaseURL: false)!
            c.queryItems = [URLQueryItem(name: "user_id", value: "eq.\(s.userID)"),
                            URLQueryItem(name: "updated_at", value: "eq.\(seen)"),
                            URLQueryItem(name: "select", value: "user_id")]
            let stamp = Self.stamp()
            guard let data = try? Self.json(file),
                  let d = try? await send(c.url!, method: "PATCH", json: ["data": data, "updated_at": stamp],
                                          prefer: "return=representation"),
                  let rows = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]], !rows.isEmpty,
                  session?.userID == s.userID, cloudStamp == seen else { return }
            markSynced(stamp)
        }
    }

    private static func stamp() -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: .now)
    }

    private func upload(_ f: BackupFile, owner: String, stamp: String) async throws {
        _ = try await send(rest("juango_user_backups"), method: "POST",
                           json: ["user_id": owner, "data": try Self.json(f), "updated_at": stamp],
                           prefer: "resolution=merge-duplicates,return=minimal")
    }

    private func download() async throws -> BackupFile? {
        var c = URLComponents(url: rest("juango_user_backups"), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "select", value: "data")]
        let d = try await send(c.url!, method: "GET")
        guard let rows = try JSONSerialization.jsonObject(with: d) as? [[String: Any]], let data = rows.first?["data"] else { return nil }
        return try Self.decode(data)
    }

    // MARK: Share codes

    /// Uploads a list and returns its code; sharing the same list again updates it under the same code
    /// and gives it another 72 hours (the server sets the expiry).
    func share(_ f: BackupFile, key: String) async throws -> String {
        let name = String((f.lists.first?.name ?? "清單").prefix(60))
        let body: [String: Any] = ["name": name, "data": try Self.json(f), "word_count": f.words.count,
                                   "updated_at": ISO8601DateFormatter().string(from: .now)]
        let codes = UserDefaults.standard.dictionary(forKey: "cloud.shareCodes") as? [String: String] ?? [:]
        if let code = codes[key] {
            var c = URLComponents(url: rest("juango_shared_lists"), resolvingAgainstBaseURL: false)!
            c.queryItems = [URLQueryItem(name: "code", value: "eq.\(code)")]
            let d = try await send(c.url!, method: "PATCH", json: body, prefer: "return=representation")
            if let rows = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]], !rows.isEmpty { return code }
        }
        let d = try await send(rest("juango_shared_lists"), method: "POST", json: body, prefer: "return=representation")
        guard let rows = try JSONSerialization.jsonObject(with: d) as? [[String: Any]], let code = rows.first?["code"] as? String
        else { throw Failure(message: "建立分享代碼失敗") }
        var updated = codes; updated[key] = code
        UserDefaults.standard.set(updated, forKey: "cloud.shareCodes")
        return code
    }

    /// Anyone (signed in or not) can fetch a list by its code.
    func fetch(code: String) async throws -> BackupFile {
        let d = try await send(rest("rpc/get_shared_list"), method: "POST", json: ["p_code": code], auth: session != nil)
        guard let rows = try JSONSerialization.jsonObject(with: d) as? [[String: Any]], let data = rows.first?["data"] else {
            throw Failure(message: "找不到代碼「\(Self.pretty(code))」的清單，代碼可能有誤，或已超過 72 小時")
        }
        return try Self.decode(data)
    }

    /// 回報單字問題: anyone can send one. Returns "ok" or "duplicate" (already in, or already reported today).
    func reportWord(_ args: [String: Any]) async throws -> String {
        let d = try await send(rest("rpc/report_word"), method: "POST", json: args, auth: session != nil)
        return (try? JSONSerialization.jsonObject(with: d, options: .fragmentsAllowed) as? String) ?? "ok"
    }

    func myLists() async throws -> [SharedList] {
        var c = URLComponents(url: rest("juango_shared_lists"), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "select", value: "code,name,word_count,updated_at,expires_at"),
                        URLQueryItem(name: "order", value: "updated_at.desc")]
        return try JSONDecoder().decode([SharedList].self, from: try await send(c.url!, method: "GET"))
    }

    func deleteList(_ code: String) async throws {
        var c = URLComponents(url: rest("juango_shared_lists"), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "code", value: "eq.\(code)")]
        _ = try await send(c.url!, method: "DELETE")
        var codes = UserDefaults.standard.dictionary(forKey: "cloud.shareCodes") as? [String: String] ?? [:]
        codes = codes.filter { $0.value != code }
        UserDefaults.standard.set(codes, forKey: "cloud.shareCodes")
    }

    /// "K7Q3P9XM" → "K7Q3-P9XM"
    static func pretty(_ code: String) -> String {
        let c = code.uppercased().filter { $0.isLetter || $0.isNumber }
        return c.count == 8 ? "\(c.prefix(4))-\(c.suffix(4))" : c
    }

    // MARK: Word limit

    /// supabase/24_單字上限提醒.sql: tells the server how many counted words this account has while over the limit
    /// (for the reminder emails) and returns when it went over, the same on every device. nil when the server
    /// has nothing to say: not over, Pro, offline, or not set up yet.
    func reportQuota(used: Int, since: Date?) async -> Date? {
        var args: [String: Any] = ["p_used": used]
        if let since { args["p_since"] = ISO8601DateFormatter().string(from: since) }
        guard let d = try? await rpc("quota_report", args, timeout: 10),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let seconds = o["over_since"] as? Double else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    // MARK: Battles

    /// Calls one of the battle_* functions in supabase/05_對戰基礎.sql.
    func rpc(_ name: String, _ args: [String: Any] = [:], timeout: TimeInterval = 30) async throws -> Data {
        do {
            return try await send(rest("rpc/" + name), method: "POST", json: args, timeout: timeout)
        } catch let f as Failure where f.message.contains("Could not find the function") {
            throw Failure(message: "對戰伺服器尚未開通")
        }
    }

    // MARK: HTTP

    private func rest(_ path: String) -> URL { CloudConfig.url.appendingPathComponent("rest/v1/" + path) }

    private func send(_ url: URL, method: String, json: [String: Any]? = nil, prefer: String? = nil, auth: Bool = true,
                      timeout: TimeInterval = 30) async throws -> Data {
        try await sendRaw(url, method: method, body: json.map { try JSONSerialization.data(withJSONObject: $0) },
                          prefer: prefer, auth: auth, timeout: timeout)
    }

    /// Any signed-in request with a ready-made body: JSON arrays for the textbook tables, JPEG bytes for Storage.
    func sendRaw(_ url: URL, method: String, body: Data? = nil, contentType: String = "application/json",
                 prefer: String? = nil, headers: [String: String] = [:], auth: Bool = true,
                 timeout: TimeInterval = 30) async throws -> Data {
        guard CloudConfig.configured else { throw Failure(message: "雲端尚未完成設定") }
        #if DEBUG
        if Self.demoAccount { throw Failure(message: "示範帳號不會連到伺服器") }
        #endif
        var req = URLRequest(url: url, timeoutInterval: timeout)
        req.httpMethod = method
        req.setValue(CloudConfig.key, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(auth ? try await accessToken() : CloudConfig.key)", forHTTPHeaderField: "Authorization")
        req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        req.httpBody = body
        let data: Data, resp: URLResponse
        do { (data, resp) = try await URLSession.shared.data(for: req) }
        catch {
            DevLog.add("cloud", "\(method) \(url.path) → no reply: \(error.localizedDescription)")
            throw Failure(message: "連不上伺服器，請重試")
        }
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let msg = (o?["msg"] ?? o?["message"] ?? o?["error_description"] ?? o?["error"]) as? String
            DevLog.add("cloud", "\(method) \(url.path) → \(status) \(msg ?? "")")
            if status == 429 { throw Failure(message: "操作過於頻繁，請稍後再試", status: status) }
            if let m = Self.passkeyMessage(o?["error_code"] as? String) { throw Failure(message: m, status: status) }
            throw Failure(message: "\(msg ?? "伺服器錯誤")（\(status)）", status: status)
        }
        return data
    }

    private static func json(_ f: BackupFile) throws -> Any {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        return try JSONSerialization.jsonObject(with: e.encode(f))
    }

    private static func decode(_ any: Any) throws -> BackupFile {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        guard let f = try? d.decode(BackupFile.self, from: JSONSerialization.data(withJSONObject: any)), f.app == "JuanGo"
        else { throw Failure(message: "雲端資料格式不對") }
        guard f.format <= 2 else { throw Failure(message: "雲端的備份來自較新版的 JuanGo，請先更新 App") }
        return f
    }
}

/// Small Keychain wrapper for the sign-in session.
nonisolated enum Keychain {
    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "JuanGo.cloud", kSecAttrAccount as String: account]
    }
    static func read(_ account: String) -> Data? {
        var q = query(account); q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess ? item as? Data : nil
    }
    static func write(_ account: String, _ data: Data) {
        // Update in place, so being killed halfway never leaves the item missing.
        let change = [kSecValueData as String: data]
        if SecItemUpdate(query(account) as CFDictionary, change as CFDictionary) == errSecSuccess { return }
        delete(account)
        var q = query(account); q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
    }
    static func delete(_ account: String) { SecItemDelete(query(account) as CFDictionary) }
}
