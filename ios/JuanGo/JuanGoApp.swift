import SwiftUI
import SwiftData
import Translation

@main
struct JuanGoApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var settings = AppSettings.shared

    /// cloudKitDatabase 一定要是 .none：App 有 iCloud 權限（字典線上修正用）時，SwiftData 預設會自動開 CloudKit
    /// 同步，而 Word.term 的 unique 不支援，資料庫會打不開，單字看起來全部消失。
    private static let container: ModelContainer = {
        do {
            return try ModelContainer(for: Word.self, WordList.self, ReviewLog.self,
                                      configurations: ModelConfiguration(cloudKitDatabase: .none))
        } catch {
            fatalError("無法開啟單字資料庫：\(error)")   // 寧可閃退，也不要用空的資料庫蓋掉雲端備份
        }
    }()

    init() {
        LaunchClock.begin()
        DictionaryLoad.shared.start()
        if ChunkerMode.measure { DispatchQueue.main.async { FPSProbe.shared.start() } }
        AppFont.shared.applyAppearance()   // before the first screen, so its segmented controls pick it up
        #if DEBUG
        if ProcessInfo.processInfo.environment["JUANGO_BACKUP_SELFTEST"] != nil { Backup.selfTest() }
        #if targetEnvironment(simulator)
        Bundle(path: "/Applications/InjectionIII.app/Contents/Resources/iOSInjection.bundle")?.load()
        #endif
        #endif
    }

    #if DEBUG && targetEnvironment(simulator)
    @State private var injectionTick = 0
    #endif

    var body: some Scene {
        WindowGroup {
            ZStack {
                #if DEBUG
                if ProcessInfo.processInfo.environment["JUANGO_GLASSDEMO"] != nil { LiquidGlassDemo() } else { RootView() }
                #else
                RootView()
                #endif
                FontLoadingMask()
            }
                .dynamicTypeSize(...AppFont.largestSize)   // 字再大會擠壞固定高度的按鈕（Android 也設在 1.3 倍）
                #if DEBUG && targetEnvironment(simulator)
                .environment(\.injectionTick, injectionTick)
                .onReceive(NotificationCenter.default.publisher(for: Notification.Name("INJECTION_BUNDLE_NOTIFICATION"))) { _ in
                    injectionTick += 1
                }
                #endif
                .environment(settings)
                .tint(settings.theme.accent)
                .fontDesign(settings.fontDesign)
                .font(.app(.body))
                .task { AppFont.shared.prepare(); AppFont.shared.applyAppearance() }
                .onChange(of: settings.fontStyle) { AppFont.shared.styleChanged() }
                .onReceive(NotificationCenter.default.publisher(for: UIContentSizeCategory.didChangeNotification)) { _ in AppFont.shared.styleChanged() }
                .onChange(of: settings.themeID) { AppFont.shared.applyAppearance() }
                .preferredColorScheme(settings.colorScheme)
                .environment(\.locale, .zh)
        }
        .modelContainer(Self.container)
    }
}

struct RootView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var ctx
    @Environment(\.scenePhase) private var phase
    private var cloud: Cloud { .shared }
    /// juango://friend/…、room/… or group/… opened the app
    @State private var battleLink: BattleLink?
    @State private var friendLink: BattleLink?
    /// a friend's invite to their room (supabase/09_房間等候室.sql)
    @State private var invite: BattleInvite?
    /// 沒有 Apple Intelligence 的 Pro 用戶：送任何內容給第三方 AI 之前先問一次
    @AppStorage("cloudAIAsked") private var cloudAIAsked = false
    private var askCloudAI: Bool {
        settings.onboarded && !cloudAIAsked && !settings.cloudAI && CloudAI.eligible && !ExampleStore.onDevice
    }
    /// Debug hook: `SIMCTL_CHILD_JUANGO_ONBOARD=1` shows the onboarding again without resetting settings.
    static var forceOnboarding: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["JUANGO_ONBOARD"] != nil
        #else
        false
        #endif
    }

    /// 每年 8 月初單字程度提高一級，告訴使用者一聲
    private func raiseLevel() {
        guard let lv = settings.raiseLevelForNewYear() else { return }
        cloud.notice = "新學年開始，單字程度已提高至\(levelLabel(lv))。如需更改，請至「設定 › 每日計畫」。"
    }

    var body: some View {
        ZStack {
            settings.theme.background.ignoresSafeArea()
            PaperGrainView().ignoresSafeArea()
            if settings.onboarded && !Self.forceOnboarding {
                MainTabs().accessibilityHidden(Tour.shared.index != nil).transition(.opacity)
            } else {
                WelcomeGate().readableColumn().hingeCentered().transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: settings.onboarded)
        .overlay { TourOverlay() }   // 新手導覽
        #if DEBUG
        .task { if ProcessInfo.processInfo.environment["JUANGO_TOUR"] != nil { Tour.shared.start(after: 2) } }
        #endif
        .modifier(QuotaReminders())
        .modifier(UpdateNotices())
        .modifier(PushNotices())
        .modifier(EventBadgeCelebration())
        #if DEBUG
        .task { LocalBattle.resetDemoData(ctx) }
        #endif
        // the emailed sign-in link comes back as juango://login-callback#access_token=…
        .onOpenURL { url in
            if let l = BattleLink(url: url) { if l.kind == .room { battleLink = l } else { friendLink = l }; return }
            if cloud.handle(url), cloud.signedIn {
                Task { if (try? await cloud.sync(ctx)) != nil { cloud.notice = "已登入 \(cloud.session?.email ?? "")，已完成同步" } }
            }
        }
        .fullScreenCover(item: $battleLink) { BattleView(link: $0).environment(settings) }
        .fullScreenCover(item: $friendLink) { FriendsCover(link: $0).environment(settings) }
        // a friend tapped 邀請 in their room: check every 2 s while the app is open and no battle screen is up.
        // The same call also tells friends that I'm online.
        .task(id: phase) {
            while phase == .active, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                if invite == nil, battleLink == nil, let i = await Social.nextInvite() { invite = i }
            }
        }
        .appAlert("\(invite?.name ?? "") 邀請您對戰", isPresented: Binding(get: { invite != nil }, set: { if !$0 { invite = nil } }),
               presenting: invite) { i in
            Button("加入") { Social.answer(i, true); battleLink = BattleLink(room: i.code) }
            Button("拒絕", role: .cancel) { Social.answer(i, false) }
        } message: { i in
            Text("房間代碼 \(i.code)")
        }
        .appAlert("使用雲端 AI？", isPresented: Binding(get: { askCloudAI }, set: { if !$0 { cloudAIAsked = true } })) {
            Button("同意") { settings.cloudAI = true; cloudAIAsked = true }
            Button("不同意", role: .cancel) { cloudAIAsked = true }
        } message: {
            Text(CloudAI.disclosure)
        }
        .modifier(ReminderPrompt(wait: askCloudAI))
        .modifier(PasskeyOffer(wait: askCloudAI || (!settings.reminderAsked && !settings.reminderOn)))
        .task(id: phase) { if phase == .active { raiseLevel() } }
        .modifier(ContentPatchPrompt())
        .task {
            DevLog.add("app", "launch · \(DevLog.deviceSummary) · \(cloud.signedIn ? "signed in" : "signed out")")
            await DevLog.settings("開啟")
        }
        .onChange(of: phase) { _, p in
            if p != .inactive { DevLog.add("app", p == .active ? "foreground" : "background") }
            if p == .background {
                cloud.backgroundPush(ctx)
                // skip today's reminder when today's practice is already done
                let start = Calendar.current.startOfDay(for: .now)
                let n = (try? ctx.fetchCount(FetchDescriptor<ReviewLog>(predicate: #Predicate { $0.date >= start }))) ?? 0
                let due = ((try? ctx.fetch(FetchDescriptor<Word>(predicate: #Predicate { $0.dueDate != nil }))) ?? [])
                    .filter { $0.inMyWords || !$0.lists.isEmpty }.compactMap(\.dueDate)
                Reminders.sync(settings, studiedToday: n > 0, dueDates: due)
            }
            if p == .active {
                Task {
                    await cloud.recoverSession()   // 平常什麼都不做
                    if cloud.signedIn { await cloud.syncOnReturn(ctx) } else { await EventBadges.shared.refresh() }   // 登入的人同步完會問
                }
            }
            if p == .active { Task { await WordReport.flush() } }
        }
        .appAlert(cloud.notice ?? "", isPresented: Binding(get: { cloud.notice != nil }, set: { if !$0 { cloud.notice = nil } })) {
            Button("好") { cloud.notice = nil }
        }
    }
}

/// 登入後這個系統還沒有通行密鑰的人：提醒一次，之後登入就不用收信。和 Android 的 _askPasskey 同樣的條件
private struct PasskeyOffer: ViewModifier {
    @Environment(AppSettings.self) private var settings
    @Environment(\.authorizationController) private var authorization
    /// 別的詢問還沒回答完
    let wait: Bool
    @State private var show = false
    @State private var offer = ""
    @State private var message: String?

    private var user: String? { settings.onboarded && !wait ? Cloud.shared.session?.userID : nil }

    func body(content: Content) -> some View {
        content
            .task(id: user) {
                guard let user, await Cloud.shared.passkeyOffer() != nil else { return }
                // 比通知的詢問和徽章動畫多等一下，讓它們先跳
                var quiet = 0
                while quiet < 10 {
                    try? await Task.sleep(for: .milliseconds(500))
                    if Task.isCancelled { return }
                    let busy = ContentPatchPrompt.somethingPresented || TabBarSlide.shared.hidden || Tour.shared.index != nil
                        || UIApplication.shared.applicationState != .active
                    quiet = busy ? 0 : quiet + 1
                }
                // 等的時候可能已經自己到設定裡加了
                guard let text = await Cloud.shared.passkeyOffer(), !Task.isCancelled, Cloud.shared.session?.userID == user,
                      !ContentPatchPrompt.somethingPresented else { return }
                offer = text
                show = true
            }
            .appAlert("新增通行密鑰？", isPresented: $show) {
                Button("新增") { Cloud.shared.passkeyAsked(); Task { await add() } }
                Button("暫不", role: .cancel) { Cloud.shared.passkeyAsked() }
            } message: {
                Text(offer)
            }
            .appAlert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("好") { message = nil }
            }
    }

    private func add() async {
        do {
            try await Cloud.shared.addPasskey { try await PasskeyPrompt.create($0, using: authorization) }
            message = "已新增通行密鑰"
        } catch { message = PasskeyPrompt.message(error) }
    }
}

/// 通知預設開啟之前就在用、還沒問過的人：問一次。和 Android 的 _askReminders 同樣的條件
private struct ReminderPrompt: ViewModifier {
    @Environment(AppSettings.self) private var settings
    /// 別的詢問還沒回答完
    let wait: Bool
    @State private var show = false

    private var due: Bool { settings.onboarded && !settings.reminderAsked && !settings.reminderOn && !wait }

    func body(content: Content) -> some View {
        content
            .task(id: due) {
                guard due else { return }
                // 更新說明、新版提醒、導覽都要先走完：連續三秒沒有別的視窗才問
                var quiet = 0
                while quiet < 6 {
                    try? await Task.sleep(for: .milliseconds(500))
                    if Task.isCancelled { return }
                    quiet = ContentPatchPrompt.somethingPresented || TabBarSlide.shared.hidden || Tour.shared.index != nil ? 0 : quiet + 1
                }
                show = true
            }
            // 按了按鈕才算問過；被別的視窗擠掉的話下次再問
            .appAlert("開啟通知？", isPresented: $show) {
                Button("開啟") { settings.reminderAsked = true; settings.reminderOn = true }
                Button("暫不", role: .cancel) { settings.reminderAsked = true }
            } message: {
                Text("每天提醒您複習到期的單字。時間可在「設定 › 通知」調整。")
            }
    }
}

enum AppTab: Hashable { case importing, explore, study, words, profile }

struct MainTabs: View {
    @State private var tab: AppTab = MainTabs.debugTab ?? .study
    /// 系統 tab bar 底座的視窗位置，分頁列照它擺放（TabBar.swift）

    /// Debug hook: `SIMCTL_CHILD_JUANGO_TAB=study xcrun simctl launch …` opens that tab.
    static var debugTab: AppTab? {
        switch ProcessInfo.processInfo.environment["JUANGO_TAB"] {
        case "explore": .explore
        case "study": .study
        case "words": .words
        case "profile": .profile
        case "import": .importing
        default: ChunkerMode.on ? .importing : nil
        }
    }

    /// 換分頁：舊畫面淡出成新畫面（TabCrossfade）
    private func select(_ new: AppTab) {
        if new != tab { TabCrossfade.run() }
        tab = new
    }

    var body: some View {
        TabView(selection: $tab) {   // 點分頁列直接切換（不淡出：淡出的照片會連分頁列一起拍進去，殘影疊好幾秒）；程式換分頁才用 select()
            // 系統分頁列，只換圖示（TabBar.swift）
            Tab(value: AppTab.study) { StudyTab() } label: { TabIcons.image("juango.home").accessibilityLabel("主頁") }
            Tab(value: AppTab.explore) { ExploreTab() } label: { TabIcons.image("juango.cards").accessibilityLabel("探索") }
            Tab(value: AppTab.importing) { ImportTab() } label: { TabIcons.image("juango.add").accessibilityLabel("新增") }
            Tab(value: AppTab.words) { WordsTab() } label: { TabIcons.image("juango.book").accessibilityLabel("字庫") }
            Tab(value: AppTab.profile) { ProfileTab() } label: { TabIcons.image("juango.person").accessibilityLabel("我的") }
        }
        // 頁面直接切換，不淡入淡出：TabCrossfade 會把整個容器（連同分頁列）拍成照片再淡掉，所以分頁列上的點擊不用它
        // 只關「換分頁」這一下：不指定 value 會把五個分頁裡所有的動畫（徽章轉圈、展開收合）都關掉
        .transaction(value: tab) { $0.animation = nil }
        .background(TabBarStyler())
        .tint(Color.themeAccent)
        // 開始今日學習 from Siri / Spotlight / Shortcuts: the home tab takes it from here
        .onChange(of: Tour.shared.step?.tab) { _, t in if let t { tab = t } }
        .onChange(of: AppRouter.shared.startToday, initial: true) { _, go in if go { tab = .study } }
        .onChange(of: AppRouter.shared.findWords) { _, go in
            guard go else { return }
            AppRouter.shared.findWords = false
            select(.explore)
        }
        .task {
            await DictionaryLoad.shared.wait()
            LaunchClock.time("例句快取") { _ = ExampleStore.shared }
            ExampleStore.shared.container = ctx.container
            ExampleStore.shared.warmUp()   // load the model now, not when the first card asks for a sentence
            SenseStore.shared.refreshIfNeeded()   // 對照字與片語：本機有就用，超過 6 小時再向伺服器要
            await LaunchRepair.run(ctx)
            await BattleBalance.refresh()   // 對戰規則資源包：伺服器的新值，失敗就用本機或內建
            // saved words are filled in a moment later, so a card opened right away isn't queued behind them
            try? await Task.sleep(for: .seconds(3))
            ExampleStore.shared.backfill((try? ctx.fetch(FetchDescriptor<Word>(predicate: #Predicate { $0.example == "" }))) ?? [])
        }
    }

    @Environment(\.modelContext) private var ctx
}

/// The widest a column of content gets: iPhone Duo's inner screen is wider than this.
private let readableWidth: CGFloat = 640

/// Screen background with the theme tint; used by each tab's NavigationStack.
/// 輕量紙質磨砂紋理：程式啟動時生成一次 128×128 無縫微噪點圖並平鋪於底色上（不依賴 MetalToolchain）
struct PaperGrainView: View {
    @Environment(\.colorScheme) private var scheme
    #if DEBUG && targetEnvironment(simulator)
    @Environment(\.injectionTick) private var injectionTick
    #endif

    private static let tile: UIImage = {
        let size = 128
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        var state: UInt64 = 0x5DEECE66D
        for i in 0..<(size * size) {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let v = UInt8((state >> 56) & 0xFF)
            let p = i * 4
            pixels[p] = v
            pixels[p + 1] = v
            pixels[p + 2] = v
            pixels[p + 3] = 255
        }
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        let cg = CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32,
                         bytesPerRow: size * 4, space: CGColorSpaceCreateDeviceRGB(),
                         bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                         provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        return UIImage(cgImage: cg)
    }()

    var body: some View {
        #if DEBUG && targetEnvironment(simulator)
        let _ = injectionTick
        #endif
        Image(uiImage: Self.tile)
            .resizable(resizingMode: .tile)
            .blendMode(scheme == .dark ? .softLight : .multiply)
            .opacity(scheme == .dark ? 0.14 : 0.09)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

#if DEBUG && targetEnvironment(simulator)
extension EnvironmentValues {
    @Entry var injectionTick: Int = 0
}
#endif

/// On a wide window lists and scroll views keep their content in a centred column; the background still fills it.
struct ThemedBackground: ViewModifier {
    var insetsScrollContent = true
    /// the page's large title, to line it up with the column
    var title: String?
    /// 五個分頁的首頁：只有它們顯示分頁列，其他頁面一律收起來
    var tabRoot = false
    /// 套在 NavigationStack 外面、自己不捲的那一層傳 false（見 `TopBlurAfterScroll`）
    var scrolls = true
    @Environment(AppSettings.self) private var settings
    @State private var width: CGFloat = 0
    @ViewBuilder private func page(_ content: Content) -> some View {
        if tabRoot { content } else { content.hidesTabBar() }
    }
    @ViewBuilder private func topBlur(_ content: some View) -> some View {
        if scrolls { content.blursTopAfterScroll() } else { content }
    }
    /// nil leaves the system's own margins (every ordinary iPhone width)
    private var margin: CGFloat? {
        insetsScrollContent && width > readableWidth + 40 ? (width - readableWidth) / 2 : nil
    }
    func body(content: Content) -> some View {
        topBlur(page(content).scrollContentBackground(.hidden))
            .ownBackButton()
            .contentMargins(.horizontal, margin, for: .scrollContent)
            // 取整數：Duo 展開時量到的寬度會在 867 和 867.0000000000001 之間跳，原值拿來排版會無限重排
            .onGeometryChange(for: CGFloat.self) { $0.size.width.rounded() } action: { width = $0 }
            .background {
                ZStack {
                    settings.theme.background
                    PaperGrainView()
                }
                .ignoresSafeArea()
            }
            // the system's large title stays at the window's edge; in a centred column it moves in with the content
            .toolbar {
                if let title, let margin {
                    ToolbarItem(placement: .largeTitle) {
                        Text(title).font(.app(.largeTitle, .bold))
                            .accessibilityAddTraits(.isHeader)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, max(0, margin - 20))
                    }
                }
            }
    }
}
/// 停在最上面時不畫系統的頂部模糊和細線，捲動後才出現。
/// 只能套在自己會捲的頁面：包在 NavigationStack 外面讀不到裡面的捲動，會一直當成停在最上面，
/// 而且「藏起來」會傳給裡面每一頁和從那裡打開的 sheet，整串都沒有模糊
struct TopBlurAfterScroll: ViewModifier {
    @State private var atTop = true
    func body(content: Content) -> some View {
        content
            .scrollEdgeEffectHidden(atTop, for: .top)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top <= 4 } action: { _, top in atTop = top }
    }
}

struct OwnBarSpace: ViewModifier {
    @AppStorage("ownBar") private var ownBar = true
    func body(content: Content) -> some View {
        content.safeAreaBar(edge: .top, spacing: 0) {
            // 要有真的畫出來的東西，系統才會把這一排也模糊：放 Color.clear 只會糊到狀態列（實機比過）
            if ownBar {
                Text(verbatim: "JuanGo").opacity(0.011)
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .accessibilityHidden(true).allowsHitTesting(false)
            }
        }
    }
}

/// On the iPhone Duo the status column and tab bar take the right side only. Open, the same room is left
/// on the left so a page is centred on the screen's middle (the hinge); and with no top inset there, the
/// page is held off the top edge. For screens that aren't one scroll view: a List or ScrollView that runs
/// under the side bar already centres its own margins. Nothing changes where the side insets are even (every other iPhone).
struct HingeCentered: ViewModifier {
    private nonisolated struct Edges: Equatable { var lean: CGFloat = 0, top: CGFloat = 0 }
    @State private var edges = Edges()
    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.leading, edges.lean)
            .safeAreaPadding(.top, edges.top)
            .onGeometryChange(for: Edges.self) { g in
                let i = g.safeAreaInsets, side = i.trailing - i.leading
                guard side > 40 else { return Edges() }
                // the outer screen is too narrow to give the room up twice
                return Edges(lean: g.size.width > 600 ? side.rounded() : 0, top: max(0, 20 - i.top).rounded())
            } action: { edges = $0 }
    }
}

/// An inline title sits at the window's edge. On a wide window it's drawn in the content instead, level with
/// the column's edge. Goes on the page before `readableColumn()`.
struct ColumnTitle: ViewModifier {
    let title: String
    var subtitle = ""
    @Environment(\.horizontalSizeClass) private var sizeClass
    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            // drawn as a toolbar item: `navigationSubtitle` ignores the app's font
            .toolbar {
                if !subtitle.isEmpty, sizeClass != .regular {
                    ToolbarItem(placement: .subtitle) { Text(subtitle).font(.app(.caption)).foregroundStyle(.textSecondary) }
                }
            }
            .toolbar(removing: sizeClass == .regular ? .title : nil)
            .safeAreaInset(edge: .top, spacing: 8) {
                if sizeClass == .regular {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.app(.title2, .bold)).accessibilityAddTraits(.isHeader)
                        if !subtitle.isEmpty { Text(subtitle).font(.app(.subheadline)).foregroundStyle(.textSecondary) }
                    }
                    .padding(.horizontal, 20)
                    .frame(maxWidth: readableWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            }
    }
}

extension View {
    func columnTitle(_ title: String, subtitle: String = "") -> some View { modifier(ColumnTitle(title: title, subtitle: subtitle)) }

    func hingeCentered() -> some View { modifier(HingeCentered()) }

    /// 每一頁都要套：底色、返回鈕、收起分頁列都在這裡。分頁的首頁傳 `tabRoot: true`
    /// 包在 NavigationStack 外面時傳 `scrolls: false`，裡面會捲的頁面各自套 `blursTopAfterScroll()`
    func themedBackground(insetsScrollContent: Bool = true, title: String? = nil, tabRoot: Bool = false, scrolls: Bool = true) -> some View {
        modifier(ThemedBackground(insetsScrollContent: insetsScrollContent, title: title, tabRoot: tabRoot, scrolls: scrolls))
    }
    func blursTopAfterScroll() -> some View { modifier(TopBlurAfterScroll()) }
    /// 沒有標題的頁面：讓出自製按鈕那一排。用 safeAreaBar 不用 padding，捲動後的模糊才會蓋到按鈕那一排（只留 padding 的話只模糊到狀態列）
    func ownBarSpace() -> some View { modifier(OwnBarSpace()) }
    /// For screens that aren't one list: the whole screen becomes a centred column on a wide window.
    func readableColumn() -> some View { frame(maxWidth: readableWidth).frame(maxWidth: .infinity) }

    /// For a scroll view in a narrow column: cut at its top and bottom only, so a page or card sliding in
    /// sideways isn't sliced off at the column's hard edge.
    func clippedVertically() -> some View { scrollClipDisabled().mask { Rectangle().padding(.horizontal, -1000) } }
}


/// A short dissolve between tabs: a picture of the tab being left, laid under the tab bar, fades out over the new one.
/// A plain theme-coloured cover over the first screen while the Chinese face picked in 字體 loads, so the text doesn't
/// draw in 蘋方 and then jump. Gives up after a few seconds (no network on the first download) and fades out.
struct FontLoadingMask: View {
    @Environment(AppSettings.self) private var settings
    @State private var gone = false
    private var font: AppFont { .shared }

    var body: some View {
        ZStack {
            if !gone && !font.ready {
                settings.theme.background
                    .ignoresSafeArea()
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.35), value: font.ready)
        .animation(.easeOut(duration: 0.35), value: gone)
        .allowsHitTesting(!gone && !font.ready)
        .task {
            try? await Task.sleep(for: .seconds(4))
            gone = true
        }
    }
}

/// 離開中分頁的畫面截圖壓在分頁列下方，在新分頁上淡出（同零記 LinGo：整個畫面一起淡，只有分頁列不淡）。
@MainActor enum TabCrossfade {
    static func run() {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        // UIKit has already picked the new tab but not drawn it: the whole tab container as it looks now,
        // not just the page, so the bars and buttons around the page fade with it
        guard let tabs = windows.lazy.compactMap({ find($0.rootViewController) }).first,
              let picture = tabs.view.snapshotView(afterScreenUpdates: false) else { return }
        picture.isUserInteractionEnabled = false
        picture.frame = tabs.view.bounds
        if let bar = tabs.view.subviews.first(where: { tabs.tabBar.isDescendant(of: $0) }) {
            tabs.view.insertSubview(picture, belowSubview: bar)
        } else {
            tabs.view.addSubview(picture)
        }
        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) {
            picture.alpha = 0
        } completion: { _ in picture.removeFromSuperview() }
    }

    private static func find(_ vc: UIViewController?) -> UITabBarController? {
        guard let vc else { return nil }
        if let t = vc as? UITabBarController { return t }
        for c in vc.children { if let t = find(c) { return t } }
        return nil
    }
}
