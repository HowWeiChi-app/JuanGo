import SwiftUI
import StoreKit
import RevenueCat

// MARK: - Build flags

// MARK: - Plans

/// 捲字 Pro unlocks this app; GOs PRO unlocks every HowWeiChi app, including ones released later.
enum ProPlan: String, CaseIterable, Identifiable {
    case juango, gos
    var id: String { rawValue }
    var name: String { self == .gos ? "GOs PRO" : "捲字 Pro" }
    var blurb: String { self == .gos ? "捲字與 GOs PRO 合作服務" : "只有捲字" }
    /// the store product ID (the same on the App Store and Google Play)
    func productID(_ p: ProPeriod) -> String { "\(self == .gos ? "gos" : "juango").pro_\(p.rawValue)" }
}

enum ProPeriod: String, CaseIterable, Identifiable {
    case monthly, yearly
    var id: String { rawValue }
    var unit: String { self == .yearly ? "年" : "月" }
}

/// The plans folded under 更多方案: they don't renew.
enum ProExtra: String, CaseIterable, Identifiable {
    /// 180 天考前衝刺包: a non-renewing subscription on iOS (a prepaid plan on Google Play); bought again, the days add up
    case pass180
    /// 火星贊助者: a consumable tip that unlocks nothing but the badge, and can be bought again
    case tipMars
    var id: String { rawValue }
    var productID: String { self == .pass180 ? "juango.pass_180" : "juango.tip.mars" }
    var name: String { self == .pass180 ? "180 天考前衝刺包" : "火星贊助者" }
    var blurb: String {
        self == .pass180 ? "捲字 Pro 180 天，不自動續訂，無試用期。再次購買時天數累加。"
                         : "單次贊助，不解鎖功能，可獲得「火星贊助者」徽章，並可重複贊助。"
    }
}

// MARK: - Status

/// The paid features that already exist, each of which the dev build can switch off (開發者選項).
enum ProFeature: String, CaseIterable, Identifiable {
    case words, battles, textbook, bookWords, aiFix, cloudAI, stats
    var id: String { rawValue }
    var title: String {
        switch self {
        case .words: "「我的單字」不限數量"
        case .battles: "單字對戰不限場次"
        case .textbook: "課文書架不限課數"
        case .bookWords: "課本單字不限課數"
        case .aiFix: "課文 AI 修正"
        case .cloudAI: "雲端 AI 翻譯與例句"
        case .stats: "進階分析"
        }
    }
}

/// What the player owns. Purchases go through RevenueCat. Signed out, they stay under an anonymous ID tied to
/// this phone's Apple Account; signed in, the App User ID is the Supabase user id, and the app asks before moving
/// anonymous purchases into the account. The server's records are written by RevenueCat's webhook (supabase/functions/revenuecat-webhook). While `apiKey` is empty,
/// buying and restoring report that the store isn't open yet.
@MainActor @Observable
final class ProStore {
    static let shared = ProStore()

    /// RevenueCat › Project settings › API keys: the **App Store public key** (starts with appl_, safe to ship;
    /// never an sk_ secret). Empty = the store isn't open yet.
    static let apiKey = "appl_EOgQHpPVHviZMHutlVUOgmXcRFE"

    /// the subscription the store says is active; the server's webhook lands a few seconds later
    private var bought: ProPlan?
    /// what the account has: a dev account's GOs PRO, else the server (subscriptions, 衝刺包, codes, promos) and
    /// the store, GOs PRO winning
    var plan: ProPlan? {
        if devUnlocked { return devPro ? .gos : nil }
        if serverPlan == .gos || bought == .gos { return .gos }
        return serverPlan ?? bought
    }
    private var serverPlan: ProPlan? {
        switch Cloud.shared.account?.plan { case "gos": .gos; case "juango": .juango; default: nil }
    }
    var expires: Date? { serverExpires ?? localExpires }
    private var serverExpires: Date? {
        Cloud.shared.account?.expires_at.flatMap {
            let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return f.date(from: $0) ?? ISO8601DateFormatter().date(from: $0)
        }
    }
    /// 開發版的 GOs PRO 和開發者選項：要「捲字 Dev」（bundle id）而且登入開發者帳號（伺服器的 juango_dev_testers），
    /// 只有其中一項就和一般使用者一樣
    var devUnlocked: Bool { DevPhrases.isDevBuild && Cloud.shared.signedIn && Cloud.shared.account?.tester == true }

    var isPro: Bool { plan != nil }

    /// 贊助過火星贊助者：這支手機的商店紀錄，或帳號在伺服器上的紀錄（存著帳號 ID，離線也看得到，換帳號就不算）
    private var tipInStore = UserDefaults.standard.bool(forKey: "pro.tip") {
        didSet { if tipInStore != oldValue { UserDefaults.standard.set(tipInStore, forKey: "pro.tip") } }
    }
    private var tipOwner = UserDefaults.standard.string(forKey: "pro.tipOwner")
    var supporter: Bool {
        dev(.marsBadge) || tipInStore || (tipOwner != nil && tipOwner == Cloud.shared.session?.userID.lowercased())
    }

    private func loadSupporter(_ user: String) async {
        struct Reply: Decodable { var supporter: Bool? }
        guard let d = try? await Cloud.shared.rpc("my_subscription", timeout: 10), let r = try? JSONDecoder().decode(Reply.self, from: d) else { return }
        if r.supporter == true { tipOwner = user } else if tipOwner == user { tipOwner = nil }
        UserDefaults.standard.set(tipOwner, forKey: "pro.tipOwner")
    }

    /// features switched off in 開發者選項, to try the free version without leaving the dev build
    private(set) var devOff: Set<ProFeature> = Set((UserDefaults.standard.stringArray(forKey: "dev.proOff") ?? []).compactMap(ProFeature.init))

    func has(_ f: ProFeature) -> Bool { isPro && !(devUnlocked && devOff.contains(f)) }

    /// 開發者選項打開的測試功能
    private(set) var devOn: Set<DevSwitch> = Set((UserDefaults.standard.stringArray(forKey: "dev.on") ?? []).compactMap(DevSwitch.init))

    func dev(_ s: DevSwitch) -> Bool { devUnlocked && devOn.contains(s) }

    func setDev(_ s: DevSwitch, on: Bool) {
        // 同一組只能擇一的（額度、徽章、單字上限），開一個就關掉其他的
        if on, s.group.exclusive { devOn = devOn.filter { $0.group != s.group } }
        if on { devOn.insert(s) } else { devOn.remove(s) }
        UserDefaults.standard.set(devOn.map(\.rawValue), forKey: "dev.on")
        if s.group == .marks { Shelf.shared.clearMarks() }
    }

    func setDev(_ f: ProFeature, on: Bool) {
        if on { devOff.remove(f) } else { devOff.insert(f) }
        UserDefaults.standard.set(devOff.map(\.rawValue), forKey: "dev.proOff")
        if f == .battles { pauseBattles(!has(f)) }
    }

    /// 開發者選項的 Pro 總開關：關掉就整個變成免費版
    var devPro = UserDefaults.standard.object(forKey: "dev.pro") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(devPro, forKey: "dev.pro")
            pauseBattles(!has(.battles))
        }
    }

    /// the daily battle limit is counted on the server, for test accounts listed in battle_unlimited
    private func pauseBattles(_ paused: Bool) {
        Task { _ = try? await Cloud.shared.rpc("battle_dev_limit", ["p_paused": paused], timeout: 10) }
    }

    struct NotOpen: LocalizedError {
        var errorDescription: String? { "目前無法取得訂閱方案，請稍後再試。" }
    }
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private init() { Task { await syncStore() } }

    // MARK: RevenueCat

    /// the account RevenueCat is logged in as (the Supabase user id); nil while it is anonymous or not set up
    private var storeUser: String?
    private var syncing: Task<Void, Never>?
    private var updates: Task<Void, Never>?
    /// signed in, and this phone has purchases made signed out: ask before moving them into the account
    var mergeOffer = false
    /// signed in, said no (or not yet) to merging: Pro settings keeps a button for it
    private(set) var canMerge = false
    /// signed out purchases unlock until here (衝刺包 has no store expiry, so it is added up like the server does)
    private var localExpires: Date?
    /// store products by ID, for the localized prices
    private(set) var products: [String: StoreProduct] = [:]

    /// Keeps RevenueCat on the app's account. Queued, so a sign-out and a sign-in can't cross.
    func syncStore() async {
        let previous = syncing
        let task = Task { await previous?.value; await applySession() }
        syncing = task
        await task.value
    }

    /// a demo account's id isn't a UUID: it never reaches the store
    private var sessionUser: String? {
        Cloud.shared.session.flatMap { UUID(uuidString: $0.userID) == nil ? nil : $0.userID.lowercased() }
    }

    private func applySession() async {
        guard !Self.apiKey.isEmpty else { return }
        if !Purchases.isConfigured {
            // without an App User ID the SDK keeps the one it had last time, anonymous or not
            Purchases.configure(withAPIKey: Self.apiKey)
            updates = Task { for await info in Purchases.shared.customerInfoStream { apply(info) } }
        }
        let user = sessionUser
        if let user { Task { await loadSupporter(user) } }
        do {
            if let user {
                if !Purchases.shared.isAnonymous {
                    if Purchases.shared.appUserID != user { apply(try await Purchases.shared.logIn(user).customerInfo) }
                    signedInStore(user)
                } else if hasPurchases(try await Purchases.shared.customerInfo()) {
                    storeUser = nil
                    if !canMerge {
                        canMerge = true
                        mergeOffer = UserDefaults.standard.string(forKey: "pro.keepLocal") != user
                    }
                } else {
                    apply(try await Purchases.shared.logIn(user).customerInfo)
                    signedInStore(user)
                }
                await claim(user)
            } else {
                storeUser = nil
                canMerge = false
                mergeOffer = false
                if !Purchases.shared.isAnonymous { apply(try await Purchases.shared.logOut()) }
                else { apply(try await Purchases.shared.customerInfo()) }
            }
        } catch {
            DevLog.add("cloud", "RevenueCat: \(error.localizedDescription)")
        }
    }

    private func signedInStore(_ user: String) {
        storeUser = user
        canMerge = false
        mergeOffer = false
        localExpires = nil
    }

    private func hasPurchases(_ info: CustomerInfo) -> Bool {
        !info.activeSubscriptions.isEmpty || info.nonSubscriptions.contains {
            $0.productIdentifier == ProExtra.tipMars.productID
                || ($0.productIdentifier == ProExtra.pass180.productID && (passEnd(info) ?? .distantPast) > .now)
        }
    }

    /// when the 衝刺包s run out, counted like the server does (supabase/12_訂閱.sql)
    private func passEnd(_ info: CustomerInfo) -> Date? {
        let passes = info.nonSubscriptions.filter { $0.productIdentifier == ProExtra.pass180.productID }
        guard !passes.isEmpty else { return nil }
        let subscribed = info.allPurchasedProductIdentifiers.filter { $0.contains(".pro_") }
            .compactMap { info.expirationDate(forProductIdentifier: $0) }.max()
        return Self.passEnd(passes.map { ($0.purchaseDate, $0.isSandbox) }, after: subscribed ?? .distantPast)
    }

    /// Each pass adds 180 days after the later of its purchase and what was already there. TestFlight and App Review
    /// purchases are free and can be repeated without end, so each gives one day and they never add up.
    private static func passEnd(_ passes: [(at: Date, sandbox: Bool)], after subscribed: Date) -> Date {
        var end = subscribed, test = Date.distantPast
        for p in passes.sorted(by: { $0.at < $1.at }) {
            if p.sandbox { test = p.at.addingTimeInterval(86400) }
            else { end = max(end, p.at).addingTimeInterval(180 * 86400) }
        }
        return max(end, test)
    }

    private func apply(_ info: CustomerInfo) {
        let ids = info.activeSubscriptions
        let sub: ProPlan? = ids.contains { $0.hasPrefix("gos.pro_") } ? .gos : ids.contains { $0.hasPrefix("juango.pro_") } ? .juango : nil
        // signed in, the server counts the 衝刺包 (it knows about refunds)
        let pass = Purchases.shared.isAnonymous ? passEnd(info).flatMap { $0 > .now ? $0 : nil } : nil
        bought = sub ?? (pass != nil ? .juango : nil)
        tipInStore = info.nonSubscriptions.contains { $0.productIdentifier == ProExtra.tipMars.productID }
        localExpires = [pass, ids.compactMap { info.expirationDate(forProductIdentifier: $0) }.max()].compactMap { $0 }.max()
    }

    /// Moves what this phone bought signed out into the account. The server learns of it through juango_store_claim.
    func merge() async throws {
        mergeOffer = false
        guard let user = sessionUser, Purchases.isConfigured, Purchases.shared.isAnonymous else { return }
        let anonymous = Purchases.shared.appUserID
        var claims = UserDefaults.standard.stringArray(forKey: "pro.claim.\(user)") ?? []
        if !claims.contains(anonymous) { claims.append(anonymous) }
        UserDefaults.standard.set(claims, forKey: "pro.claim.\(user)")
        do {
            apply(try await Purchases.shared.logIn(user).customerInfo)
            // an account RevenueCat already knew isn't aliased by logIn: send the receipt so the purchases move over
            apply(try await Purchases.shared.syncPurchases())
        } catch { throw Failure(message: "合併未完成：\(error.localizedDescription)") }
        UserDefaults.standard.removeObject(forKey: "pro.keepLocal")
        signedInStore(user)
        await claim(user)
        await Cloud.shared.loadAccount()
    }

    func keepLocal() {
        mergeOffer = false
        if let user = sessionUser { UserDefaults.standard.set(user, forKey: "pro.keepLocal") }
    }

    /// asked again on later launches too: the webhook can arrive after the merge
    private func claim(_ user: String) async {
        for anonymous in UserDefaults.standard.stringArray(forKey: "pro.claim.\(user)") ?? [] {
            _ = try? await Cloud.shared.rpc("juango_store_claim", ["p_anon": anonymous], timeout: 10)
        }
    }

    private func ready() async throws {
        await syncStore()
        guard Purchases.isConfigured else { throw NotOpen() }
    }

    func loadProducts() async {
        await syncStore()
        guard Purchases.isConfigured else { return }
        let ids = ProPlan.allCases.flatMap { p in ProPeriod.allCases.map { p.productID($0) } } + ProExtra.allCases.map(\.productID)
        for p in await Purchases.shared.products(ids) { products[p.productIdentifier] = p }
    }

    /// the store's localized price; "—" until the store answers
    func price(_ id: String) -> String { products[id]?.localizedPriceString ?? "—" }

    /// whether this product already gives an active entitlement (sandbox then shows 「你已訂閱過此內容」)
    private func owns(_ id: String, _ info: CustomerInfo) -> Bool {
        if id == ProExtra.pass180.productID { return (passEnd(info) ?? .distantPast) > .now }
        return info.activeSubscriptions.contains(id)
    }

    /// 這支 Apple 帳號本身是否已有這個自動續訂。跟捲字帳號無關：登出或換帳號後，RevenueCat 那邊會是空的
    private func appleAccountSubscribes(_ id: String) async -> Bool {
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let t) = result, t.productID == id, t.productType == .autoRenewable { return true }
        }
        return false
    }

    /// false when the user cancelled
    private func buy(_ id: String) async throws -> Bool {
        try await ready()
        // 已經有效的訂閱不再開購買畫面（否則 Apple 會跳出「你已訂閱過此內容」，取消後變成錯誤）。
        // 180 天衝刺包是非續訂，可以再買（天數累加），所以不擋。
        if id != ProExtra.pass180.productID,
           let info = try? await Purchases.shared.customerInfo(),
           info.activeSubscriptions.contains(id) {
            throw Failure(message: "您已訂閱此方案。如需更換或取消，請至 iPhone「設定 > Apple 帳號 > 訂閱項目」。")
        }
        guard let product = await Purchases.shared.products([id]).first else { throw NotOpen() }
        do {
            let result = try await Purchases.shared.purchase(product: product)
            if result.userCancelled { return false }
            apply(result.customerInfo)
            return true
        } catch ErrorCode.purchaseCancelledError {
            return false
        } catch ErrorCode.storeProblemError {
            // 在「你已訂閱過此內容」畫面按取消時，Apple 也回這個錯誤（審查 2.1(b)）。
            // 這個商品在捲字帳號或這支 Apple 帳號上已經有效，就當作取消靜默處理，否則才是真的失敗。
            DevLog.add("store", "storeProblemError for \(id)")
            if await appleAccountSubscribes(id) { return false }
            if let info = try? await Purchases.shared.customerInfo() {
                apply(info)
                if owns(id, info) { return false }
            }
            throw Failure(message: "App Store 暫時無法完成此次購買，請稍後再試。")
        } catch ErrorCode.paymentPendingError {
            throw Failure(message: "付款處理中，完成後將自動開通 Pro。")
        } catch {
            throw Failure(message: "購買未完成：\(error.localizedDescription)")
        }
    }

    /// The webhook usually takes seconds up to a minute: asks the server a few times until `done`.
    private func waitServer(_ done: () -> Bool) async -> Bool {
        for _ in 0..<6 {
            await Cloud.shared.loadAccount()
            if done() { return true }
            try? await Task.sleep(for: .seconds(3))
        }
        return false
    }

    /// Whether this Apple Account can still get the 7-day free trial. One trial per subscription group for life,
    /// so the paywall shows 免費試用 only when StoreKit says yes (App Store Guideline 3.1.2); while the products
    /// aren't in App Store Connect yet this stays false.
    private(set) var introEligible = false

    func checkIntroEligibility() async {
        let ids = ProPlan.allCases.flatMap { p in ProPeriod.allCases.map { p.productID($0) } }
        guard let products = try? await Product.products(for: ids), !products.isEmpty else { introEligible = false; return }
        var eligible = false
        for p in products where p.subscription?.introductoryOffer != nil {
            if await p.subscription?.isEligibleForIntroOffer == true { eligible = true; break }
        }
        introEligible = eligible
    }

    /// Changing plans inside the subscription group is handled by the App Store. nil when they cancelled.
    func purchase(_ plan: ProPlan, _ period: ProPeriod) async throws -> ProPurchase? {
        guard try await buy(plan.productID(period)) else { return nil }
        if storeUser != nil { Task { await Cloud.shared.loadAccount() } }
        return ProPurchase(kind: plan == .gos ? .gos : .juango, note: storeUser == nil ? Self.localDone : nil)
    }

    private static let localDone = "購買完成。購買紀錄儲存於此裝置的 Apple 帳號；如需於其他裝置使用，登入後可合併至捲字帳號。"

    /// nil when they cancelled.
    func purchase(_ extra: ProExtra) async throws -> ProPurchase? {
        let before = expires
        guard try await buy(extra.productID) else { return nil }
        if extra == .tipMars { return ProPurchase(kind: .mars) }
        if storeUser == nil { return ProPurchase(kind: .pass180, note: Self.localDone) }
        // 不等伺服器：慶祝畫面先出來，天數晚幾秒到
        Task { _ = await waitServer { expires != before } }
        return ProPurchase(kind: .pass180, note: "付款已完成，捲字 Pro 通常於數分鐘內開通。")
    }

    func restore() async throws -> String {
        try await ready()
        do { apply(try await Purchases.shared.restorePurchases()) }
        catch { throw Failure(message: "恢復購買未完成：\(error.localizedDescription)") }
        // the store may know nothing about it: a 衝刺包 or a transferred record is only on the server
        if plan != nil { return "已恢復購買。" }
        if storeUser == nil { return "查無可恢復的購買項目。若以 Email 購買，請先登入。" }
        return await waitServer { plan != nil } ? "已恢復購買。" : "查無可恢復的購買項目。"
    }

    /// what signing in adds; buying works without it
    static let signInReason = "未登入亦可購買，紀錄儲存於此裝置的 Apple 帳號。登入後可合併至捲字帳號，以便更換手機或在其他裝置使用；AI 與對戰等雲端功能亦需登入。"

    static let termsURL = URL(string: "https://howweichi.me/terms/")!
    static let privacyURL = URL(string: "https://howweichi.me/privacy/")!
}

// MARK: - Paywall

struct ProPaywall: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ownBar") private var ownBar = true
    @State private var plan = ProPlan.gos
    @State private var period = ProPeriod.yearly
    @State private var busy = false
    @State private var message: String?
    /// what a finished purchase or restore has to say
    @State private var done: String?
    /// 買成功了：蓋上慶祝畫面，關掉時付費頁一起關
    @State private var celebration: ProPurchase?
    @State private var redeeming = false
    @State private var moreOpen = false
    @State private var signingIn = false
    /// 大標題捲走了：導覽列浮出小標題
    @State private var scrolled = false
    private var pro: ProStore { .shared }
    /// the plan bought; the dev build's unlock is left out so the paywall shows in full for demos
    private var held: ProPlan? { pro.devUnlocked ? nil : pro.plan }
    private var trial: Bool { pro.introEligible && held == nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    header
                    if held == .gos {
                        owned
                    } else {
                        OutlinedSegmentedPicker(selection: $period, options: [(.monthly, "月繳"), (.yearly, "年繳")])
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(ProPlan.allCases) { card($0) }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Text("解鎖捲字 Pro 與 GOs PRO 合作服務完整功能。")
                            .font(.app(.footnote)).foregroundStyle(.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    features
                    if !Cloud.shared.signedIn { signInNote }
                    if held != .gos { buyBox }
                    more
                    extras
                    legal
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
                .padding(.top, ownBar ? 4 : 20)
            }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 90 } action: { _, v in
                withAnimation(.easeInOut(duration: 0.2)) { scrolled = v }
            }
            .themedBackground()
            // 導覽列上要有標題，系統才會畫跟設定頁一樣的頂部模糊
            .navigationTitle("捲字 Pro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("捲字 Pro").font(.app(.headline, .semibold)).opacity(scrolled ? 1 : 0)
                        .accessibilityHidden(!scrolled)
                }
            }
            .ownLeadingButton(icon: "xmark", label: "關閉") { dismiss() }
            .toolbar { if !ownBar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } } } }
            .appAlert("無法完成", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("好") {}
            } message: { Text(message ?? "") }
            .appAlert(done ?? "", isPresented: Binding(get: { done != nil }, set: { if !$0 { done = nil } })) {
                Button("好") {}
            }
            .fullScreenCover(item: $celebration, onDismiss: { dismiss() }) { ProCelebrationView(purchase: $0) }
            .sheet(isPresented: $signingIn) { NavigationStack { AccountView() } }
            .offerCodeRedemption(isPresented: $redeeming) { _ in Task { await Cloud.shared.loadAccount() } }
            .onAppear { if held == .juango { plan = .gos } else if held == .gos { moreOpen = true } }
            .task { await pro.loadProducts() }
            .task { await pro.checkIntroEligibility() }
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            LIcon("sparkles").font(.app(size: 40, .bold)).foregroundStyle(Color.themeAccent)
            Text(held == .gos ? "捲字 Pro" : held == .juango ? "升級到 GOs PRO" : "解鎖捲字 Pro").font(.app(.title, .bold))
            Text("大考詞彙與考古題永久免費，捲字 Pro 提供額外進階功能。")
                .font(.app(.subheadline)).foregroundStyle(.textSecondary).multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }

    private var owned: some View {
        VStack(spacing: 6) {
            Text("您已擁有 GOs PRO").font(.app(.headline))
            Text(pro.devUnlocked ? "開發版已解鎖所有 Pro 功能。" : "可使用捲字 Pro 與 GOs PRO 合作服務的完整功能。")
                .font(.app(.subheadline)).foregroundStyle(.textSecondary)
        }
        .frame(maxWidth: .infinity).padding(18)
        .outlinedHardShadow()
    }

    private func card(_ p: ProPlan) -> some View {
        let selected = plan == p
        let current = held == p
        let product = pro.products[p.productID(period)]
        return Button { if !current { plan = p } } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(p.name).font(.app(.headline))
                    Spacer(minLength: 4)
                    if p == .gos && !current {
                        Text("推薦").font(.app(.caption2, .bold)).foregroundStyle(Color.onAccent)
                            .padding(.horizontal, 7).padding(.vertical, 3).background(Capsule().fill(Color.themeAccent))
                    }
                }
                Text(p.blurb).font(.app(.caption)).foregroundStyle(.textSecondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                Text(pro.price(p.productID(period))).font(.app(size: 26, .bold))
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(period == .monthly ? "每月" : product?.localizedPricePerMonth.map { "每年・約 \($0) / 月" } ?? "每年").font(.app(.caption)).foregroundStyle(.textSecondary)
                if current {
                    Text("目前方案").font(.app(.caption, .bold)).foregroundStyle(Color.themeAccent)
                } else if trial {
                    Text("7 天免費試用").font(.app(.caption, .bold)).foregroundStyle(Color.themeAccent)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(14)
            .outlinedHardShadow(border: selected ? Color.themeAccent : nil, lineWidth: selected ? 2.5 : 1.5)
            .opacity(current ? 0.6 : 1)
        }
        .buttonStyle(.pressCard)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var features: some View {
        VStack(alignment: .leading, spacing: 12) {
            feature("infinity", "「我的單字」不限數量", "免費版最多 1000 個")
            feature("character.bubble", "AI 智慧引擎", "智慧例句、掃描校對與免填 Key 翻譯")
            feature("bolt.fill", "單字對戰不限場次", "免費版每天 10 場")
            feature("books.vertical.fill", "課文書架與課本單字不限課數", "免費版各可試用 1 課（課文 3 頁）")
            feature("chart.bar.xaxis", "進階分析", "考試進度預估、弱點分析、每週報告")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .outlinedHardShadow()
    }

    private func feature(_ icon: String, _ title: String, _ sub: String) -> some View {
        HStack(alignment: .center, spacing: 12) {
            LIcon(icon).font(.app(.body, .semibold)).foregroundStyle(Color.themeAccent).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.app(.subheadline, .semibold)).lineLimit(1)
                if !sub.isEmpty {
                    Text(sub).font(.app(.caption)).foregroundStyle(.textSecondary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
        }
    }

    private var signInNote: some View {
        VStack(spacing: 8) {
            Text("未登入亦可購買").font(.app(.subheadline, .semibold))
            Text(ProStore.signInReason)
                .font(.app(.caption)).foregroundStyle(.textSecondary).multilineTextAlignment(.center)
            Button("登入 Email") { signingIn = true }
                .buttonStyle(CompactPillButtonStyle())
        }
        .frame(maxWidth: .infinity).padding(16)
        .outlinedHardShadow()
    }

    private func run(_ f: @escaping () async throws -> String?) {
        busy = true
        Task {
            do { done = try await f() } catch { message = error.localizedDescription }
            busy = false
        }
    }

    private func buy(_ f: @escaping () async throws -> ProPurchase?) {
        busy = true
        Task {
            do { celebration = try await f() } catch { message = error.localizedDescription }
            busy = false
        }
    }

    private var buyBox: some View {
        VStack(spacing: 8) {
            Button { buy { try await pro.purchase(plan, period) } } label: {
                Text(held == .juango ? "升級到 GOs PRO" : trial ? "免費試用 7 天" : "訂閱 \(plan.name)")
            }
            .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
            .disabled(busy)
            let price = pro.price(plan.productID(period))
            Text(held == .juango ? "改為 \(price) / \(period.unit)，捲字 Pro 剩餘費用由 App Store 按比例退還。"
                 : trial ? "試用 7 天後 \(price) / \(period.unit)，自動續訂。"
                 : "\(price) / \(period.unit)，自動續訂。")
                .font(.app(.footnote)).foregroundStyle(.textSecondary).multilineTextAlignment(.center)
        }
    }

    /// 更多方案, folded by default so the paywall stays two choices. GOs PRO already covers 衝刺包, so its owners
    /// only see the tip, unfolded
    private var more: some View {
        DisclosureGroup(isExpanded: $moreOpen) {
            VStack(spacing: 12) {
                ForEach(ProExtra.allCases.filter { held != .gos || $0 == .tipMars }) { e in
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(e.name).font(.app(.subheadline, .semibold))
                            Text(e.blurb).font(.app(.caption)).foregroundStyle(.textSecondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        Button(pro.price(e.productID)) { buy { try await pro.purchase(e) } }
                            .buttonStyle(CompactPillButtonStyle())
                            .disabled(busy)
                    }
                }
            }
            .padding(.top, 10)
        } label: {
            Text(held == .gos ? "贊助捲字" : "更多方案").font(.app(.subheadline, .semibold))
        }
        .tint(.primary)
        .padding(16)
        .outlinedHardShadow()
    }

    private var extras: some View {
        HStack(spacing: 22) {
            Button("恢復購買") { run { try await pro.restore() } }
            Button("有兌換碼？") { redeeming = true }
        }
        .buttonStyle(.press).foregroundStyle(Color.themeAccent)
        .font(.app(.subheadline, .semibold))
    }

    private var legal: some View {
        VStack(spacing: 8) {
            Text((trial ? "首次訂閱可免費試用 7 天，試用結束後方開始扣款。" : "")
                 + "月繳與年繳會自動續訂：目前期間結束前 24 小時內自動扣款續訂，可隨時在 iPhone 的「設定 › Apple 帳號 › 訂閱項目」取消。180 天考前衝刺包與火星贊助者不會自動扣款。")
            Text("Pro 到期後不會刪除任何單字：超過 1000 個時暫停新增，原有單字仍可瀏覽與複習。")
            HStack(spacing: 16) {
                Link("服務條款", destination: ProStore.termsURL)
                Link("隱私權政策", destination: ProStore.privacyURL)
            }
            .buttonStyle(.press).foregroundStyle(Color.themeAccent)
            .font(.app(.footnote, .semibold))
        }
        .font(.app(.caption)).foregroundStyle(.textSecondary).multilineTextAlignment(.center)
    }
}

// MARK: - Settings › Pro

struct ProSettingsView: View {
    @State private var paywall = false
    @State private var managing = false
    private var pro: ProStore { .shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionBox {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(pro.plan?.name ?? "免費版").font(.app(.title2, .bold))
                        Text(status).font(.app(.subheadline)).foregroundStyle(.textSecondary)
                    }
                    .padding(.vertical, 8)
                }
                SectionBox(footer: "大考詞彙與考古題永久免費。") {
                    VStack(spacing: 0) {
                        // GOs PRO 也要能進付費牆：火星贊助者只在那裡
                        Button { paywall = true } label: {
                            HStack {
                                Text(pro.devUnlocked ? "查看付費牆（展示用）" : pro.plan == .gos ? "贊助捲字" : pro.plan == .juango ? "升級到 GOs PRO" : "查看 Pro 方案")
                                    .foregroundStyle(Color.themeAccent)
                                Spacer()
                            }
                            .sectionRow().contentShape(Rectangle())
                        }
                        .buttonStyle(.press)
                        if pro.isPro && !pro.devUnlocked {
                            Divider()
                            Button { managing = true } label: {
                                HStack { Text("管理訂閱").foregroundStyle(Color.themeAccent); Spacer() }
                                    .sectionRow().contentShape(Rectangle())
                            }
                            .buttonStyle(.press)
                        }
                        if pro.canMerge {
                            Divider()
                            Button { pro.mergeOffer = true } label: {
                                HStack { Text("將此裝置的購買合併至帳號").foregroundStyle(Color.themeAccent); Spacer() }
                                    .sectionRow().contentShape(Rectangle())
                            }
                            .buttonStyle(.press)
                        }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .themedBackground(title: "捲字 Pro")
        .navigationTitle("捲字 Pro")
        .sheet(isPresented: $paywall) { ProPaywall() }
        .manageSubscriptionsSheet(isPresented: $managing)
        .proMergePrompt()
    }

    private var status: String {
        if pro.devUnlocked, pro.devPro { return "開發版：已解鎖所有 Pro 功能" }
        guard let plan = pro.plan else { return "「我的單字」最多 1000 個，大考詞彙不計入" }
        // 訂閱、兌換和送的都是同一個日期，不一定會續訂
        let until = pro.expires.map { "・有效至 \($0.formatted(.dateTime.year().month().day().locale(.zh)))" } ?? ""
        return "\(plan.blurb)\(until)"
    }
}

// MARK: - Merging signed-out purchases

private struct ProMergePrompt: ViewModifier {
    @State private var failed: String?

    func body(content: Content) -> some View {
        content
            .appAlert("將購買合併至帳號？", isPresented: Binding(get: { ProStore.shared.mergeOffer }, set: { ProStore.shared.mergeOffer = $0 })) {
                Button("合併") { Task { do { try await ProStore.shared.merge() } catch { failed = error.localizedDescription } } }
                Button("暫不", role: .cancel) { ProStore.shared.keepLocal() }
            } message: {
                Text("此裝置有登入前的購買紀錄。合併至 \(Cloud.shared.session?.email ?? "這個帳號") 後，更換手機仍可使用。")
            }
            .appAlert("無法完成", isPresented: Binding(get: { failed != nil }, set: { if !$0 { failed = nil } })) {
                Button("好") {}
            } message: { Text(failed ?? "") }
    }
}

extension View {
    /// asks whether to move purchases made signed out into the account that just signed in
    func proMergePrompt() -> some View { modifier(ProMergePrompt()) }
}
