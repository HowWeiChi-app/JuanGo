import SwiftData
import SwiftUI

/// 字庫戰爭（開發中，只在 Debug 版出現）。直向：上方狀態與關卡、中間戰場、下方商店。
struct WordWarView: View {
    @State private var run: WordWarRun? = Self.load()
    @State private var asking: Asking?
    @State private var frames: [WWDrop: CGRect] = [:]
    @State private var boardOrigin = CGPoint.zero
    @Environment(AppSettings.self) private var settings
    private struct MergeFx { var id: UUID; var term: String; var from, to: Int }
    @State private var mergeFx: MergeFx?
    @State private var clock: ServerClock?
    @State private var clockFailed = false
    @AppStorage("ownBar") private var ownBar = true
    @State private var starting = false
    @State private var startError: String?
    @State private var paywall = false
    @State private var dragSize = CGSize(width: 76, height: 50)
    @State private var drag: (name: String, at: CGPoint)?
    @State private var replay: Replay?
    @State private var quiz: Quiz?
    @State private var asked = Date.now
    @AppStorage("wordwar.review") private var reviewDeck = false
    @Environment(\.modelContext) private var ctx
    @AppStorage("wordwar.progress") private var progress = 0
    @State private var quitting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shopOpen = true
    @State private var offline = false   // 連不上伺服器時選的離線模式：不驗時間、不耗場次、不記進度
    @AppStorage("wordwar.lessonDone") private var lessonDone = false   // 教學關打完就不再出現
    @AppStorage("wordwar.tutorialDone") private var tutorialDone = false
    @State private var helpAlert = false
    @State private var helpPage = 0
    @State private var announcing = false
    @State private var menuStep: Int?   // 說明選單晚一點開，等上一個選單收完
    @State private var tutorialSession = UUID().uuidString
    @State private var seenTips: Set<String> = []   // 教學關已經講過的東西
    @State private var tutorial: Int?          // 聚光燈教學目前第幾步
    @State private var spots: [String: CGRect] = [:]
    @State private var tutorialHeight: CGFloat = 0
    /// iPhone Duo 右側欄的寬度（一般 iPhone 是 0）：有側欄時血量、金幣、等級、位面直排在欄裡，高度留給棋盤
    @State private var sideInset: CGFloat = 0
    @Environment(\.dismiss) private var dismiss

    static var rules: WWRules { WWBalance.pack?.rules ?? builtInRules }
    private static let builtInRules: WWRules = {
        let url = Bundle.main.url(forResource: "wordwar_rules", withExtension: "json")!
        return try! JSONDecoder().decode(WWRules.self, from: Data(contentsOf: url))
    }()
    private var r: WWRules { Self.rules }
    private static let file = URL.applicationSupportDirectory.appending(path: "wordwar_run3.json")
    private static let practiceFile = URL.applicationSupportDirectory.appending(path: "wordwar_practice.json")   // 離線練習的局另存，不碰連線的局
    private var runFile: URL { offline ? Self.practiceFile : Self.file }
    private static func load() -> WordWarRun? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(WordWarRun.self, from: $0) }.map { var r = $0; r.purgeUnknown(); return r }
    }
    /// 賽季：每四個月一季（1、5、9 月起），照台灣時間；結算前停開新局的時間和單字對戰一樣（最後一天 23:30）
    private struct Season {
        var key: String, last: Date, closing: Bool
        init(_ now: Date) {
            var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Taipei")!
            let d = c.dateComponents([.year, .month], from: now)
            let q = (d.month! - 1) / 4
            let next = c.date(from: DateComponents(year: d.year!, month: q * 4 + 5, day: 1))!
            key = "\(d.year!)-T\(q + 1)"
            last = next.addingTimeInterval(-86400)
            closing = now >= next.addingTimeInterval(-1800)
        }
        var lastDay: String {
            var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Taipei")!
            return "\(c.component(.month, from: last))/\(c.component(.day, from: last))"
        }
        /// "2026-T3" → "2026 S3"
        var name: String { key.replacingOccurrences(of: "-T", with: " S") }
    }

    /// 伺服器時間加上開機以來經過的秒數，改手機時間沒有用
    private struct ServerClock {
        var server: Date, uptime = ProcessInfo.processInfo.systemUptime
        var now: Date { server.addingTimeInterval(ProcessInfo.processInfo.systemUptime - uptime) }

        /// 讀伺服器回應的 Date 標頭（不用登入）
        static func fetch() async -> ServerClock? {
            var req = URLRequest(url: CloudConfig.url.appendingPathComponent("rest/v1/"), cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 10)
            req.httpMethod = "HEAD"
            req.setValue(CloudConfig.key, forHTTPHeaderField: "apikey")
            guard let (_, reply) = try? await URLSession.shared.data(for: req),
                  let text = (reply as? HTTPURLResponse)?.value(forHTTPHeaderField: "Date") else { return nil }
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "GMT")
            f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
            return f.date(from: text).map { ServerClock(server: $0) }
        }
    }
    private func verifyClock() async {
        clockFailed = false
        clock = await ServerClock.fetch()
        if clock == nil { clockFailed = true } else { rollSeason(); await syncNow(adoptRun: true) }
    }
    /// 離線模式：用手機的時間先放行；這樣開的局只是練習
    private func goOffline() {
        offline = true; clockFailed = false
        // 連線的局先收起來（檔案不動），離線只接自己的練習局
        run = (try? Data(contentsOf: Self.practiceFile)).flatMap { try? JSONDecoder().decode(WordWarRun.self, from: $0) }
        replay = nil; announced = nil; briefing = false
        clock = ServerClock(server: .now)
    }
    /// 打完一場就再連一次伺服器：連不上就擋下來，跟開局一樣要重試
    private func recheckClock() async {
        if offline { return }
        if let c = await ServerClock.fetch() { clock = c } else { clockFailed = true; clock = nil }
    }
    /// 驗證過才會用到
    private var season: Season { Season(clock?.now ?? .distantPast) }

    /// 要登入才能玩；連不上伺服器時的離線練習除外
    private var needsLogin: Bool { !offline && !Cloud.shared.signedIn }
    @State private var signingIn = false
    private var loginGate: some View {
        VStack(spacing: 16) {
            Text("登入後即可遊玩").font(.app(.headline))
            Button("登入") { signingIn = true }.buttonStyle(CompactPillButtonStyle(prominent: true))
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 連伺服器的遮罩：跟節點過場同一張全螢幕背景
    private var clockCheck: some View {
        WWClockMask(failed: clockFailed, retry: { Task { await verifyClock() } }, offline: goOffline)
    }

    /// 換季：關卡進度歸零、進行中的局作廢（圖鑑和答題紀錄保留）。第一次只記下目前這季
    private func rollSeason() {
        guard clock != nil else { return }
        let now = season.key, old = UserDefaults.standard.string(forKey: "wordwar.season")
        WWStage.season = now
        WWStage.today = WWStage.day(clock!.now)
        guard old != now else { return }
        UserDefaults.standard.set(now, forKey: "wordwar.season")
        if old?.contains("-T") == true {
            // 換季退三個大階，從那一階第一關開始
            WWStage.season = old!   // 用上一季的大階算目前在哪一階
            let tier = WWStage.at(progress).tier
            WWStage.season = now
            progress = WWStage.all.firstIndex { $0.tier == max(1, tier - 3) } ?? 0
            run = nil; replay = nil; save()
        }
    }

    /// 打完一步 5 秒後把進度同步到帳號（連續操作只送最後一次）
    @State private var advancing = false
    @State private var syncTask: Task<Void, Never>?
    private func scheduleSync() {
        syncTask?.cancel()
        let delay: Double = run == nil ? 0 : 5   // 放棄或結束馬上送，下一次開局才不會接回舊局
        syncTask = Task {
            try? await Task.sleep(for: .seconds(delay))
            if !Task.isCancelled { await syncNow(adoptRun: false) }
        }
    }
    /// adoptRun：剛開 App 時，帳號上比較新的局（同平台）直接接過來
    private func syncNow(adoptRun: Bool) async {
        guard !offline, clock != nil, Cloud.shared.signedIn, run?.practice != true, run?.lesson != true else { return }
        guard let r = try? await WWSync.sync(season: season.key, progress: progress, run: run) else { return }
        if r.season == season.key { progress = max(progress, r.progress) }
        WWRecord.replace(r.dex)
        if adoptRun, r.runAt > WWSync.runAt, let remote = r.run, run == nil || r.runAt > WWSync.runAt {
            run = remote
            WWSync.runAt = r.runAt
            if let run { try? JSONEncoder().encode(run).write(to: runFile, options: .atomic) }
        }
    }

    private func save() {
        WWSync.touch()
        scheduleSync()
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        if let run { try? JSONEncoder().encode(run).write(to: runFile, options: .atomic) }
        else { try? FileManager.default.removeItem(at: runFile) }
    }

    /// 升星演出（照安卓版）：兩張字卡從兩側相撞，細環擴散、光掃過卡片、新的一顆星落下
    private func playMerge(_ term: String, from: Int, to: Int) {
        let id = UUID()
        mergeFx = MergeFx(id: id, term: term, from: from, to: to)
        Task {
            try? await Task.sleep(for: .milliseconds(1900))
            if mergeFx?.id == id { mergeFx = nil }
        }
    }

    private struct Replay {
        var team, foes, back: [WWUnit]
        var result: WWBattle.Result
        var run: WordWarRun   // 開打前的狀態，給詳情頁
        var title: String
        var affixes: [String]
    }

    private var screen: String {
        if replay != nil { return "battle" }
        return run.map { pending($0) ?? "\($0.node)-\($0.cleared != nil)" } ?? "start"
    }
    /// 新頁從右邊滑進來，舊頁往左淡出；開「減少動態效果」時只淡入淡出
    private var page: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                              removal: .move(edge: .leading).combined(with: .opacity))
    }

    var body: some View {
        ZStack {
            if clock == nil {
                clockCheck
            } else if let update, replay == nil {
                WWUpdateGate(offer: update) { self.update = nil }
            } else if needsLogin {
                loginGate
            } else if let replay {
                WWReplayView(team: replay.team, foes: replay.foes, back: replay.back, result: replay.result, run: replay.run, title: replay.title, affixes: replay.affixes, rules: r) { self.replay = nil; Task { await recheckClock() } }
                    .transition(page)
            } else if let run {
                // 換節點、進結算也算換頁
                if let key = pending(run) {
                    choicePage(run).id(key).transition(page)
                } else {
                    game(run).id("\(run.node)-\(run.cleared != nil)").transition(.opacity)
                }
            } else {
                start.transition(page)
            }
        }
        .animation(.smooth(duration: 0.35), value: screen)
        // 目的地掛在外層：登入成功、遮罩消失時帳號頁才不會被一起收掉
        .navigationDestination(isPresented: $signingIn) { AccountView() }
        .onChange(of: Cloud.shared.signedIn) { _, on in if on { Task { await syncNow(adoptRun: true) } } }
        .onChange(of: screen) { chosen = nil }
        // 進到新節點時全螢幕過場：放在最外層，選策略、裝備箱、遭遇事件的頁面前也會先出現
        .overlay { if let banner { WWNodeSplash(title: banner).ignoresSafeArea().transition(.opacity) } }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midY } action: { tutorialHeight = $0 * 2 }
        .environment(\.wwTutorial, WWTutorial(steps: Self.tutorialSteps, index: menuStep, session: tutorialSession, height: tutorialHeight) { next in
            if let next {
                guard tutorial == next - 1 else { return }
                if next < Self.tutorialSteps.count { tutorial = next } else { tutorial = nil; tutorialDone = true; seenTips.insert("intro") }
            } else { tutorial = nil; tutorialDone = true; seenTips.insert("intro") }
        })
        .overlay { if let m = mergeFx { WWMergeFxView(term: m.term, from: m.from, to: m.to).id(m.id).ignoresSafeArea().allowsHitTesting(false) } }
        .overlay {
            if let i = tutorial, Self.tutorialSteps.indices.contains(i) {
                WWDim(hole: spots[Self.tutorialSteps[i].id]).ignoresSafeArea().transition(.opacity)
                    .task(id: i) {   // 找不到位置的步驟（例如商店收起來）直接跳過
                        try? await Task.sleep(for: .seconds(0.5))
                        if tutorial == i, spots[Self.tutorialSteps[i].id] == nil { tutorial = i + 1 < Self.tutorialSteps.count ? i + 1 : nil }
                    }
            }
        }
        .animation(.smooth(duration: 0.25), value: tutorial)
        .onChange(of: tutorial) { _, n in
            menuStep = nil
            guard let n else { return }
            Task { try? await Task.sleep(for: .seconds(0.55)); if tutorial == n { menuStep = n } }
        }
        .appAlert(Self.tutorialSteps[helpPage].title, isPresented: $helpAlert) {
            if helpPage < Self.tutorialSteps.count - 1 {
                Button("下一頁（\(helpPage + 1)/\(Self.tutorialSteps.count)）") {
                    helpPage += 1
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { helpAlert = true }
                }
            }
            Button(helpPage < Self.tutorialSteps.count - 1 ? "關閉" : "好", role: .cancel) {}
        } message: { Text(Self.tutorialSteps[helpPage].text) }
        .appAlert(tip?.title ?? "", isPresented: Binding(get: { tip != nil }, set: { if !$0, let t = tip { seenTips.insert(t.id) } })) {
            Button("知道了", role: .cancel) {}
        } message: { Text(tip?.text ?? "") }
        // 第一次進到對局（過場、選擇頁都結束後）自動跑一次教學
        .task(id: tutorialReady) {
            guard tutorialReady else { return }
            try? await Task.sleep(for: .seconds(0.7))
            if tutorialReady { tutorialSession = UUID().uuidString; tutorial = 0 }
        }
        .task(id: splashKey) {
            guard let key = splashKey, key != announced, let x = run else { return }
            announced = key
            await announce(x)
        }
        .appAlert("開局詞條", isPresented: $briefing) {
            Button("開始") {}
        } message: { Text((run.map(affixLines) ?? []).joined(separator: "\n")) }
        .task {
            // 先查更新再放行（查不到就照現有數值玩）
            guard clock == nil else { return }
            update = await WWUpdate.check()
            #if DEBUG
            // 錄宣傳片用：JUANGO_WORDWAR_OFFLINE=1 直接進離線模式，示範帳號（不連伺服器）也能開局
            if ProcessInfo.processInfo.environment["JUANGO_WORDWAR_OFFLINE"] == "1" {
                goOffline()
                // JUANGO_WORDWAR_DEMO=3-5：不接之前存的練習局，按「開始闖關」直接開到指定節點
                if ProcessInfo.processInfo.environment["JUANGO_WORDWAR_DEMO"] != nil { run = nil }
                return
            }
            #endif
            await verifyClock()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // 比照單字對戰：自繪的靠左大標題，關閉鈕在右上角（對戰中沒有大標題，交給系統的小標題）
        .themedBackground(insetsScrollContent: false, title: run == nil && replay == nil ? "字庫戰爭" : nil)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.trailing } action: { sideInset = $0 }
        .overlay { if let x = sideRun { sideStatus(x) } }
        .navigationTitle("字庫戰爭")
        // 右上角：和單字對戰一樣用自製的墨線硬陰影膠囊（關掉 ownBar 時才用系統按鈕）。對戰中「放棄」就是離開
        .ownBarItems(run != nil && clock != nil && !needsLogin ? [
            OwnBarButton(title: "放棄", icon: "flag") { quitting = true },
            OwnBarButton(title: "教學", icon: "questionmark") { helpPage = 0; helpAlert = true },
        ] : [OwnBarButton(title: "關閉", icon: "xmark") { dismiss() }], back: false)
        .toolbar {
            if !ownBar { ToolbarItem(placement: .topBarLeading) { Button("離開", systemImage: "xmark") { dismiss() } } }
            if !ownBar && run != nil && clock != nil && !needsLogin { ToolbarItem(placement: .topBarTrailing) { Button("放棄") { quitting = true } } }
            if !ownBar && run != nil && clock != nil && !needsLogin { ToolbarItem(placement: .topBarTrailing) { Button("教學", systemImage: "questionmark.circle") { helpPage = 0; helpAlert = true } } }
        }
        .appAlert("放棄此局？", isPresented: $quitting) {
            Button("放棄", role: .destructive) { if run?.lesson == true { lessonDone = true }; run = nil; replay = nil; save() }
            Button("取消", role: .cancel) {}
        }
        .sheet(item: $asking) { question($0).interactiveDismissDisabled().presentationBackground(settings.theme.background) }
        .sheet(item: $quiz) { q in
            if let e = Dictionary_.lookup(q.term) {
                SpellingQuestion(word: Word(entry: e), listen: false) { q.finish($0 != .again); quiz = nil }
                    .padding(.horizontal).environment(\.quietWhenRight, true).environment(\.hideUndo, true).interactiveDismissDisabled()
                    .presentationBackground(settings.theme.background)
            }
        }
    }

    // 版面比照單字對戰首頁：大標題、SectionBox 分區
    private var start: some View {
        let all = WWStage.all, next = all[min(progress, all.count - 1)]
        let tier = all.indices.filter { all[$0].tier == next.tier }
        let done = tier.filter { $0 < progress }.count
        let footer = "本季到 \(season.lastDay)，換季後退三個大階。\n"
            + (ProStore.shared.isPro ? "GOs PRO 不限場次。" : "免費版每天 1 場，升級 Pro 不限。")
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionBox(header: "\(season.name) 闖關", footer: footer) {
                    VStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(progress < all.count ? next.title : "全部通過").font(.app(size: 44, .bold))
                            ProgressView(value: Double(done), total: Double(tier.count)).tint(Color.themeAccent)
                            Text("J\(next.tier) 還剩 \(tier.count - done) 關・已通過 \(progress) 關")
                                .font(.app(.caption)).foregroundStyle(.textSecondary)
                        }
                        .padding(.vertical, 8)
                        Divider()
                        Button { startRun(min(progress, all.count - 1)) } label: { Label("開始闖關", pulso: "bolt.fill") }
                            .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
                            .disabled(starting)
                            .padding(.vertical, 10)
                        Divider()
                        NavigationLink { WWBoard() } label: {
                            HStack {
                                Label { Text("賽季排行").foregroundStyle(.primary) } icon: { LIcon("list.number").foregroundStyle(Color.themeAccent) }
                                Spacer()
                                LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                            }
                            .sectionRow().contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                SectionBox(header: "牌庫") {
                    VStack(spacing: 0) {
                        NavigationLink { WWDex() } label: {
                            HStack {
                                Label { Text("單字圖鑑").foregroundStyle(.primary) } icon: { LIcon("book.closed.fill").foregroundStyle(Color.themeAccent) }
                                Spacer()
                                LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                            }
                            .sectionRow().contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider()
                        Toggle(isOn: $reviewDeck) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("個人複習牌庫")
                                    Text("待複習、答錯過的字優先").font(.app(.caption)).foregroundStyle(.textSecondary)
                                }
                            } icon: { LIcon("rectangle.stack.fill").foregroundStyle(Color.themeAccent) }
                        }
                        .sectionRow()
                    }
                }
                WWStagePicker(start: { i in startRun(i) }, practice: offline)
                    .disabled(starting)
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .font(.app(.body))
        // 第一次玩：直接進教學關
        .task { if !lessonDone, progress == 0, run == nil { newRun(0, lesson: true) } }
        .appAlert("無法開始", isPresented: Binding(get: { startError != nil }, set: { if !$0 { startError = nil } })) {
            Button("好", role: .cancel) {}
        } message: { Text(startError ?? "") }
        .sheet(isPresented: $paywall) { ProPaywall() }
    }

    /// 連線開局由伺服器決定：兩台同時開始只會有一局，免費版的每日場次也在那裡扣
    private func startRun(_ i: Int) {
        if offline { return newRun(i) }
        rollSeason()
        if season.closing { startError = "本季即將結算，00:00 後再開新局"; return }
        guard !starting else { return }
        let new = makeRun(i)
        starting = true
        Task {
            defer { starting = false }
            await syncTask?.value
            do {
                if let r = try await WWSync.open(season: season.key, run: new) { show(r) } else { paywall = true }
            } catch {
                startError = "無法連線至伺服器，請重試"
            }
        }
    }

    private func newRun(_ i: Int, lesson: Bool = false) { show(makeRun(i, lesson: lesson)) }
    private func show(_ new: WordWarRun) {
        run = new; save()
        announced = nil
        briefing = new.lesson != true && new.node == 0 && !(new.affixes ?? []).isEmpty
    }
    private func makeRun(_ i: Int, lesson: Bool = false) -> WordWarRun {
        let stage = WWStage.at(i)
        let words = Dictionary_.all.filter { stage.levels.contains($0.lv) && !$0.w.contains(" ") && !$0.zh.isEmpty }
            .map { WWWord(term: $0.w, pos: $0.pos, level: Int($0.lv)!) }
        var new = WordWarRun(rules: r, difficulty: stage.difficulty, words: words, seed: .random(in: .min ... .max))
        if reviewDeck {
            let due = Set(((try? ctx.fetch(FetchDescriptor<Word>())) ?? []).filter(\.isDue).map(\.term))
                .union(WWRecord.all.filter { $0.value.wrong > 0 }.keys)
            // 每一費先放要複習的字，不夠的用其他字補
            let first = words.filter { due.contains($0.term) }
            new.prefer(first, from: words, rules: r)
        }
        new.setUp(stage: i)
        #if DEBUG
        if let label = ProcessInfo.processInfo.environment["JUANGO_WORDWAR_DEMO"] { new.demoJump(label, rules: r) }
        #endif
        if offline && !lesson { new.practice = true }
        if lesson { new.lesson = true; new.affixes = nil; new.gold = max(new.gold, 20) }
        new.deal(r)
        return new
    }

    @State private var shelfHeight: CGFloat = 170
    @State private var foeWave = 0   // 敵人那一排現在看第幾波
    @State private var zonesOverhead: CGFloat = 110   // 分隔線、區塊標題、間距加起來的高度（量出來的）
    @State private var gearDrag: (index: Int, item: WWItem, at: CGPoint)?
    @State private var update: ContentPatch.Offer?   // 有新版：下載完才能玩
    @State private var briefing = false   // 開局詞條視窗
    @State private var chosen: Int?   // 選擇頁目前點中的選項（按確認才生效）
    @State private var announced: String?   // 已經過場過的節點
    /// 現在該不該過場：進行中、沒在看戰鬥、沒有彈窗擋著；換節點時鍵值才會變
    private var splashKey: String? {
        guard clock != nil, update == nil, replay == nil, !briefing, let x = run, x.cleared == nil else { return nil }
        return "\(x.stage ?? -1)-\(x.node)-\(phase(x))"
    }
    /// 遭遇節點前的兩段：投資策略、補給（各自有過場）
    /// 教學關：第一次遇到的東西各講一次（過場結束、聚光燈走完後）
    private struct LessonTip { var id, title, text: String }
    private var tip: LessonTip? {
        guard let x = run, x.lesson == true, x.cleared == nil, tutorial == nil, banner == nil, (seenTips.contains("intro") || x.picksLeft > 0),
              clock != nil, update == nil, replay == nil, !briefing, announced == splashKey, !announcing else { return nil }
        let kind = [0: "reward", 3: "reward", 7: "reward", 11: "reward", 1: "battle", 5: "battle", 9: "battle",
                    2: "event", 6: "event", 10: "event", 4: "boss", 8: "boss", 12: "boss"][x.node] ?? "battle"
        let all: [(String, String, String)] = [
            (x.picksLeft > 0 ? "pick" : "", "投資環境", "每個階段開始時選擇投資環境，它會改變整個階段的規則，例如敵人更強但獎勵更多。選定後無法更換，高階需選擇兩項。"),
            (x.tacticOffer != nil ? "tactic" : "", "投資策略", "遭遇節點前可三選一：部分選項立即提供金幣或回復生命，部分選項強化後續戰鬥。"),
            (x.supplyOffer != nil ? "supply" : "", "補給 3 選 1", "每次選擇一組，可同時取得角色與裝備。重複取得已有的角色會升星，刷新可更換選項。"),
            (x.supplyOffer == nil && x.tacticOffer == nil && x.picksLeft == 0 && kind == "reward" ? "reward" : "", "獎勵關", "此關需進行一場戰鬥，落敗不扣生命，獲勝可得額外金幣。可利用此時購買角色、升星與整理隊伍。"),
            (x.supplyOffer == nil && x.tacticOffer == nil && x.picksLeft == 0 && kind == "battle" ? "battle" : "", "戰鬥", "按下開戰後自動戰鬥，每回合依行動條出手。獲勝可得金幣，落敗扣除生命。部分戰鬥分為兩波。"),
            (x.supplyOffer == nil && x.tacticOffer == nil && x.picksLeft == 0 && kind == "event" ? "event" : "", "遭遇事件", "擊倒足夠數量的敵人即為達標，未達標扣除生命。標準可點右上角 i 查看。此處敵人比一般戰鬥更強。"),
            (x.supplyOffer == nil && x.tacticOffer == nil && x.picksLeft == 0 && kind == "boss" ? "boss" : "", "頭目", "每個位面的最後一關，敵人血量與傷害較高，並會分擔傷害。獲勝後方可進入下一個位面。"),
        ]
        return all.first { !$0.0.isEmpty && !seenTips.contains($0.0) }.map { LessonTip(id: $0.0, title: $0.1, text: $0.2) }
    }
    private var tutorialReady: Bool {
        guard let l = run?.lesson, l, !seenTips.contains("intro"), tutorial == nil, clock != nil, update == nil, replay == nil, !briefing, banner == nil,
              let x = run, x.cleared == nil, pending(x) == nil else { return false }
        return true
    }

    private static let tutorialSteps: [WWSpotStep] = [
        .init(id: "hud", title: "生命・金幣・商店等級", text: "生命歸零即失敗。金幣用於購買角色、裝備與刷新，括號內為下一關可得的利息。"),
        .init(id: "track", title: "節點", text: "每個位面包含獎勵、戰鬥、補給、遭遇與最後的頭目，亮起處為您目前的位置。"),
        .init(id: "field", title: "場上・後台・備戰席", text: "將單字拖至格子中：場上為出戰、後台為支援、備戰席為待命。點選單字可查看詳情。"),
        .init(id: "traits", title: "詞性羈絆", text: "場上同詞性的單字越多，該詞性的加成越強。"),
        .init(id: "shop", title: "商店", text: "可購買新角色、將重複角色升星，亦可刷新、鎖定貨架或升級商店。"),
        .init(id: "gear", title: "裝備", text: "購得的裝備會放入背包，向上拖至角色即可裝備；點選可查看加成。"),
        .init(id: "go", title: "開戰", text: "準備完成後按開戰，戰鬥結束後結算金幣與生命。"),
    ]

    private func phase(_ x: WordWarRun) -> String { x.tacticOffer != nil ? "tactic" : x.supplyOffer != nil ? "supply" : "" }
    @State private var banner: String?
    private struct Quiz: Identifiable { var id = UUID(); var term: String; var finish: (Bool) -> Void }

    private func startQuiz(_ finish: @escaping (Bool) -> Void) {
        guard let term = run?.pool.map(\.term).filter({ Dictionary_.lookup($0) != nil }).randomElement() else { return }
        quiz = Quiz(term: term, finish: finish)
    }

    /// 有還沒做的選擇（開局策略、裝備箱、遭遇事件）就整頁蓋住對局
    private func pending(_ x: WordWarRun) -> String? {
        guard x.cleared == nil else { return nil }
        if x.picksLeft > 0 { return "pick-\(x.picksLeft)" }
        if x.box != nil { return "box-\(x.node)" }
        if x.tacticOffer != nil { return "tactic-\(x.node)" }
        if x.supplyOffer != nil { return "supply-\(x.node)" }
        if r.nodes[x.node] == "encounter" && x.visited != x.node { return "event-\(x.node)" }
        return nil
    }

    private func choicePage(_ x: WordWarRun) -> some View {
        let key = pending(x) ?? ""
        let title = x.picksLeft > 0 ? "投資環境・3 選 1" : x.box != nil ? "裝備箱 3 選 1"
            : x.tacticOffer != nil ? "投資策略・3 選 1" : x.supplyOffer != nil ? "補給 3 選 1" : "遭遇事件"
        // 選項先排好：點一下只是選中，按下方「確認」才生效
        var hint: String?
        var options: [(text: String, off: Bool, go: () -> Void)] = []
        var arts: [AnyView?] = []
        if x.picksLeft > 0 {
            // 固定的三個：照字庫旋轉，同一局不會每次重算就換；刷新換下一組
            let all = WWStrategy.allCases.filter { !x.took($0) }
            let start = x.pool.first.map { $0.term.unicodeScalars.reduce(0) { $0 + Int($1.value) } } ?? 0
            options = (0..<3).map { k in
                let s = all[(start + k + (x.rerolled == key ? 3 : 0)) % all.count]
                return (s.title, false, { act { $0.choose(s, rules: r) } })
            }
            hint = x.picksLeft > 1 ? "提供本局增益・還要選 \(x.picksLeft) 個" : "提供本局增益"
        } else if let offer = x.tacticOffer, x.box == nil {
            hint = "立即加成，或指定節點的增益"
            options = offer.map { t in (t.text(from: x.node), false, { act { $0.takeTactic(t) } }) }
        } else if let offer = x.supplyOffer, x.box == nil {
            hint = "同時獲得角色與裝備"
            arts = offer.map { s in
                AnyView(WWSupplyArt(unit: x.unit(s.term, r) ?? WWUnit(name: s.term, atk: 1, spd: 1, hp: 1), owned: s.owned, item: s.item))
            }
            options = offer.map { s in
                let e = Dictionary_.lookup(s.term)
                return ("\(s.term)　\(e?.pos ?? "") \(e?.zh.first ?? "")\(s.owned ? "　（已有，多一張）" : "")\n＋ \(s.item.name)：\(s.item.effect)", false, { act { $0.takeSupply(s, rules: r) } })
            }
        } else if let box = x.box {
            arts = box.map { AnyView(WWGearArt(item: $0)) }
            options = box.map { i in ("\(i.name)：\(i.effect)", false, { act { $0.take(i) } }) }
        } else {
            hint = "每個節點只能選一次"
            options = WWEncounter.options(run: x, act: act, quiz: startQuiz, rules: r)
        }
        return VStack(spacing: 12) {
            Text(title).font(.app(.headline))
            if let hint { Text(hint).font(.app(.caption)).foregroundStyle(.textSecondary) }
            ForEach(options.indices, id: \.self) { k in
                WWOption(text: options[k].text, off: options[k].off, selected: chosen == k, art: arts.indices.contains(k) ? arts[k] : nil) { chosen = k }
                    .modifier(StaggerIn(index: k, key: x.rerolled == key ? 1 : 0))
            }
            Button {
                chosen = nil
                act {
                    $0.rerolled = key
                    if $0.box != nil && $0.picksLeft == 0 { $0.offerBox(from: WWItem.normal) }
                    else if $0.picksLeft == 0 && $0.tacticOffer != nil { $0.rerollTactic() }
                    else if $0.picksLeft == 0 && $0.supplyOffer != nil { $0.offerSupply(r) }
                }
            } label: {
                Label("刷新一次", systemImage: "arrow.clockwise")
            }
            .buttonStyle(PillButtonStyle(fill: .cardFill, foreground: .primary, height: 50, glass: true))
            .font(.app(.headline))
            .disabled(x.rerolled == key).opacity(x.rerolled == key ? 0.5 : 1)
            let ready = chosen.map { options.indices.contains($0) && !options[$0].off } ?? false
            bigButton("確認") {
                guard let k = chosen, options.indices.contains(k) else { return }
                chosen = nil
                options[k].go()
            }
            .disabled(!ready)
            .opacity(ready ? 1 : 0.5)
        }
        .padding(.horizontal, 20).padding(.bottom, 12)
        .safeAreaInset(edge: .top) { if sideInset <= 60 { hud(x).padding(.horizontal, 20).padding(.vertical, 8) } }
    }

    private func bigButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, height: 50, glass: true))
            .font(.app(.headline))
    }

    private func act(_ change: (inout WordWarRun) -> Void) {
        guard var x = run else { return }
        change(&x); run = x; save()
    }

    // MARK: 對局畫面

    private func game(_ x: WordWarRun) -> some View {
        VStack(spacing: 10) {
            if sideInset <= 60 || x.cleared != nil {
                hud(x).modifier(WWSpotFrame(id: "hud", spots: $spots))
                track(x).modifier(WWSpotFrame(id: "track", spots: $spots))
            }
            if x.cleared == nil {
                VStack(spacing: 2) {
                    Text(nodeTitle(x)).font(.app(.subheadline, .bold))
                    ForEach(affixLines(x), id: \.self) { Text($0).font(.app(.caption2)).foregroundStyle(.orange) }
                    ForEach(planLines(x), id: \.self) { Text($0).font(.app(.caption2)).foregroundStyle(Color.themeAccent) }
                }
                .multilineTextAlignment(.center)
            }
            if let cleared = x.cleared {
                Spacer()
                // 結果整個包成一張 section 卡片
                VStack(spacing: 24) {
                    Text(x.lesson == true ? "教學完成" : x.practice == true ? (cleared ? "練習完成" : "練習失敗") : cleared ? "通關！" : "挑戰失敗").font(.app(size: 40, .bold)).foregroundStyle(cleared ? Color.themeAccent : .red)
                    let grade = WWStage.grade(health: x.health, cleared: cleared)
                    Text("評級 \(grade.name)").font(.app(size: 56, .bold)).foregroundStyle(cleared ? Color.themeAccent : .red)
                    if cleared, x.lesson != true, x.practice != true, let i = x.stage {
                        let next = WWStage.unlocked(after: i, steps: grade.steps)
                        if next > i, next < WWStage.all.count {
                            WWRankUp(from: WWStage.at(i).title, to: WWStage.all[next].title, steps: next - i, tierUp: WWStage.all[next].tier > WWStage.at(i).tier)
                        } else {
                            Text(next < WWStage.all.count ? "留在 \(WWStage.all[next].title)" : "全部通過").font(.app(.headline))
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32).padding(.horizontal, 16)
                .background(Color.cardFill, in: .rect(cornerRadius: Radius.section))
                Spacer()
                bigButton("返回開始畫面") {
                    if cleared, x.lesson != true, x.practice != true, let i = x.stage { progress = max(progress, WWStage.unlocked(after: i, steps: WWStage.grade(health: x.health, cleared: cleared).steps)) }
                    if x.lesson == true { lessonDone = true }
                    run = nil; save()
                }
            } else {
                // 戰場拿剩下的高度，格子跟著縮放；放不下時會頂到導覽列下面
                GeometryReader { g in
                    // 商店展開時敵人往上推出去，高度全部讓給自己的格子；收合照原本
                    let rows = fieldRows(x)
                    // 固定的部分直接量出來（分隔線、區塊標題、間距），不用估
                    let fixed = zonesOverhead
                    let foe = shopOpen ? 0 : foeBlockHeight(x) + 10
                    field(x, slot: max(30, min(90, (g.size.height - fixed - foe) / rows)), hidden: shopOpen)
                }
                .modifier(WWSpotFrame(id: "field", spots: $spots))
            }
        }
        .padding(.horizontal, 12).padding(.bottom, 8)
        // 商店、裝備、開戰：比照辨識文字畫面的底部卡片，浮在螢幕最底，離左右下各 8
        .safeAreaInset(edge: .bottom, spacing: 8) { if x.cleared == nil { shop(x) } }
        .ignoresSafeArea(.container, edges: x.cleared == nil ? .bottom : [])
        // 拖著走的裝備
        .overlay {
            GeometryReader { g in
                if let d = gearDrag {
                    let o = g.frame(in: .global).origin
                    Text(d.item.name).font(.app(.subheadline, .bold)).foregroundStyle(Color.onAccent)
                        .padding(.horizontal, 12).padding(.vertical, 8).background(Color.themeAccent, in: .capsule)
                        .position(x: d.at.x - o.x, y: d.at.y - o.y - 30)
                }
            }
            .allowsHitTesting(false)
        }
    }

    private func announce(_ x: WordWarRun) async {
        announcing = true
        withAnimation(.snappy) { banner = nodeTitle(x, phase: phase(x)) }
        try? await Task.sleep(for: .seconds(1.8))
        withAnimation(.easeOut(duration: 0.3)) { banner = nil }
        try? await Task.sleep(for: .seconds(0.5))   // 過場淡出完才可以跳教學說明
        announcing = false
    }

    /// 「J1-3・2-4 節點・戰鬥」
    private func nodeTitle(_ x: WordWarRun, phase: String = "") -> String {
        let kind = ["tactic": "投資策略", "supply": "補給"][phase] ?? ["reward": "獎勵關", "battle": [4, 8, 12].contains(x.node) ? "頭目" : "戰鬥", "encounter": "遭遇事件"][r.nodes[x.node], default: ""]
        let stage = x.stage.map { WWStage.at($0).title + "・" } ?? ""
        return "\(stage)\(wwNodeLabel(x.node, supply: !phase.isEmpty)) 節點・\(kind)"
    }

    /// 還沒到的投資策略
    private func planLines(_ x: WordWarRun) -> [String] {
        (x.plans ?? []).filter { $0.node >= x.node }.map { "投資策略　" + $0.tactic.text(from: $0.node - ($0.tactic.target(from: 0) ?? 0)) }
    }

    private func affixLines(_ x: WordWarRun) -> [String] {
        (x.affixes ?? []).map { a in
            a == .picky ? a.title + (x.resist.map { "（\(WWStyle.name($0))詞）" } ?? "") : a.title
        }
    }

    private func hud(_ x: WordWarRun) -> some View {
        HStack {
            Label("\(x.health)", systemImage: "heart.fill").foregroundStyle(Color.themeAccent)
            Spacer()
            Label("\(x.gold)", systemImage: "dollarsign.circle.fill").foregroundStyle(Color.coinGold)
            Text("(+\(r.interest(on: x.gold)))").font(.app(.subheadline)).foregroundStyle(Color.coinGold.opacity(0.7))
            Spacer()
            Label("Lv.\(x.level)", systemImage: "storefront.fill").foregroundStyle(Color.themeAccent)
        }
        .font(.app(.headline)).monospacedDigit()
    }

    /// 還在投資策略／補給階段（還沒輪到這格的遭遇事件）
    private func supplyPhase(_ x: WordWarRun) -> Bool { x.tacticOffer != nil || x.supplyOffer != nil }

    /// Duo（有右側欄）對局中：hud 和位面在右下角空白處直排成兩列，不佔棋盤的高度
    private var sideRun: WordWarRun? {
        guard sideInset > 60, let x = run, x.cleared == nil, replay == nil, clock != nil, !needsLogin else { return nil }
        return x
    }

    private func sideStatus(_ x: WordWarRun) -> some View {
        GeometryReader { g in
            HStack(alignment: .bottom, spacing: 4) {
                VStack(spacing: 14) {
                    sideStat("heart.fill", "\(x.health)", .themeAccent)
                    sideStat("dollarsign.circle.fill", "\(x.gold)", .coinGold, note: "+\(r.interest(on: x.gold))")
                    sideStat("storefront.fill", "Lv.\(x.level)", .themeAccent)
                }
                .frame(width: 46)
                .modifier(WWSpotFrame(id: "hud", spots: $spots))
                track(x, vertical: true)
                    .frame(width: 38)
                    .modifier(WWSpotFrame(id: "track", spots: $spots))
            }
            .frame(width: g.size.width - 12, height: g.size.height - 28, alignment: .bottomTrailing)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func sideStat(_ icon: String, _ value: String, _ color: Color, note: String? = nil) -> some View {
        VStack(spacing: 2) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold))
            Text(value).font(.app(.subheadline, .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            if let note { Text(note).font(.app(.caption2)).opacity(0.7).lineLimit(1).minimumScaleFactor(0.6) }
        }
        .foregroundStyle(color)
    }

    private func track(_ x: WordWarRun, vertical: Bool = false) -> some View {
        let plane = x.node < 5 ? 0..<5 : x.node < 9 ? 5..<9 : 9..<13
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            Text(vertical ? "位面\n\(x.node < 5 ? 1 : x.node < 9 ? 2 : 3)" : "位面 \(x.node < 5 ? 1 : x.node < 9 ? 2 : 3)").font(.app(.caption, .bold)).multilineTextAlignment(.center)
            ForEach(Array(plane), id: \.self) { i in
                // 補給：排在遭遇事件前面，和節點一樣有自己的格子
                if WordWarRun.eventNodes.contains(i) {
                    let live = i == x.node && (x.tacticOffer != nil || x.supplyOffer != nil)
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: 11, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 24, maxHeight: vertical ? 24 : nil)
                        .foregroundStyle(live ? Color.onAccent : i < x.node || (i == x.node && !live) ? Color.secondary : .primary)
                        .background(live ? Color.themeAccent : .cardFill, in: .capsule)
                }
                Image(systemName: ["reward": "gift.fill", "battle": [4, 8, 12].contains(i) ? "crown.fill" : "bolt.fill", "encounter": "questionmark"][r.nodes[i], default: "circle"])
                    .font(.system(size: 11, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 24, maxHeight: vertical ? 24 : nil)
                    .foregroundStyle(i == x.node && !supplyPhase(x) ? Color.onAccent : i < x.node || (i == x.node && supplyPhase(x) == false) ? Color.secondary : .primary)
                    .background(i == x.node && !supplyPhase(x) ? Color.themeAccent : .cardFill, in: .capsule)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("目前第 \(x.node - plane.lowerBound + 1) 個節點，這個位面共 \(plane.count) 個")
    }

    /// 敵人那一塊（含「遭遇戰」小標）的高度
    private func foeBlockHeight(_ x: WordWarRun) -> CGFloat {
        x.foes().isEmpty ? 44 : 42 + 56
    }

    private func fieldRows(_ x: WordWarRun) -> CGFloat { CGFloat((0..<3).reduce(0) { $0 + (x.capacity($1, r) + 3) / 4 }) }

    private func field(_ x: WordWarRun, slot: CGFloat, hidden: Bool = false) -> some View {
        let team = x.team(r) + x.units(1, r)
        let foes = x.foes()
        return HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 10) {
                // 整塊裝在一個會縮高的框裡，展開商店時往上推出去（不是淡出）
                VStack(spacing: 10) {
                if foes.isEmpty {
                    Text("遭遇節點").font(.app(.headline)).foregroundStyle(.textSecondary)
                        .frame(height: 44)
                } else {
                    do {
                        let kind = r.nodes[x.node]
                        let reward = kind == "reward"
                        let name = reward ? "獎勵關" : kind == "encounter" ? "遭遇戰" : [4, 8, 12].contains(x.node) ? "頭目" : "戰鬥"
                        AppPopMenu(width: 200, centered: true) {
                            AppMenuHeader(name)
                            WWMenuPair("敵人難度", "\(x.enemyDifficulty)")
                            WWMenuPair("基礎獲利", "+\(kind == "battle" ? r.nodeGold : WWBattle.rewardGold)")
                            WWMenuPair("基礎傷害", reward ? "0" : "-\(WWBattle.damage[kind == "battle" ? x.node : x.node - 1] ?? 0)")
                            if kind == "encounter" {
                                WWMenuPair("打倒標準", "\(Int(WWBalance.v("encounterNeed") * 100))%")
                                WWMenuPair("未達標額外", "-\(WWBalance.i("encounterLoss"))")
                            }
                        } label: {
                            Label(name, systemImage: "info.circle").font(.app(.subheadline, .bold)).frame(minHeight: 32)
                        }
                    }
                    HStack(spacing: 6) {
                        let last = foes.map(\.wave).max() ?? 0
                        let shown = min(foeWave, last)
                        ForEach(Array(foes.filter { $0.wave == shown }.enumerated()), id: \.offset) { _, f in
                            WWFoeToken(foe: f).frame(maxWidth: 64)
                        }
                        if last > 0 {
                            Label("第 \(shown + 1)／\(last + 1) 波", systemImage: "arrow.left.arrow.right")
                                .font(.app(.caption, .bold)).foregroundStyle(.textSecondary)
                        }
                    }
                    // 有兩波以上：點一下切換看另一波敵人的屬性
                    .contentShape(Rectangle())
                    .onTapGesture {
                        let last = foes.map(\.wave).max() ?? 0
                        if last > 0 { withAnimation(.snappy) { foeWave = (min(foeWave, last) + 1) % (last + 1) } }
                    }
                    .frame(height: 56)
                }
                }
                .frame(height: foeBlockHeight(x), alignment: .top)
                .offset(y: hidden ? -foeBlockHeight(x) : 0)
                .frame(height: hidden ? 0 : foeBlockHeight(x), alignment: .top)
                .clipped()
                .padding(.bottom, hidden ? -10 : 0)
                VStack(spacing: 10) {
                    Divider().overlay(.secondary.opacity(0.3))
                    zone(0, "場上", x, height: slot)
                    zone(1, "後台", x, height: slot)
                    zone(2, "備戰席", x, height: slot)
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in
                    let o = h - fieldRows(x) * slot
                    if abs(o - zonesOverhead) > 0.5 { zonesOverhead = o }
                }
            }
        traits(team).modifier(WWSpotFrame(id: "traits", spots: $spots))
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .onChange(of: x.node) { foeWave = 0 }
        .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { boardOrigin = $0 }
        .overlay(alignment: .topLeading) {
            if let drag, let u = (x.units(0, r) + x.units(1, r) + x.units(2, r)).first(where: { $0.name == drag.name }) {
                WWUnitToken(unit: u, minHeight: dragSize.height).frame(width: dragSize.width, height: dragSize.height)
                    .shadow(radius: 8).position(x: drag.at.x - boardOrigin.x, y: drag.at.y - boardOrigin.y).allowsHitTesting(false)
            }
        }
    }

    /// 自己做拖動：任何一格都能放（可以跳格），有人就互換；點一下看數值
    private func zone(_ z: Int, _ title: String, _ x: WordWarRun, height: CGFloat) -> some View {
        let slots = x.capacity(z, r)
        // 備戰席的空格先擺還沒合成的重複卡
        let spare = z == 2 ? x.recruited.flatMap { Array(repeating: $0, count: x.spares($0, r)) } : []
        let empty = (0..<slots).filter { x.occupant(z, $0) == nil }
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(title) \(x.count(z) + spare.count)／\(slots)").font(.app(.caption, .bold)).foregroundStyle(.textSecondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 4) {
                ForEach(0..<slots, id: \.self) { s in
                    ZStack {
                        if let name = x.occupant(z, s), let u = x.unit(name, r) {
                            // 合成演出期間先顯示舊星級
                            let shown = mergeFx?.term == name ? { var old = u; old.star = mergeFx!.from; return old }() : u
                            AppPopMenu(width: 190) {
                                unitMenu(u, x)
                            } label: {
                                WWUnitToken(unit: shown, minHeight: height)
                            }
                                .buttonStyle(.plain)
                                .opacity(drag?.name == name ? 0.3 : 1)
                                .highPriorityGesture(DragGesture(minimumDistance: 6, coordinateSpace: .global)
                                    .onChanged {
                                        if drag == nil { dragSize = frames[.slot(z, s)]?.size ?? dragSize }
                                        drag = (name, $0.location)
                                    }
                                    .onEnded { drop(name, at: $0.location) })
                                // VoiceOver 不方便拖
                                .accessibilityActions {
                                    ForEach([(0, "場上"), (1, "後台"), (2, "備戰席")].filter { $0.0 != z }, id: \.0) { to, label in
                                        Button("移到\(label)") {
                                            act { run in
                                                if let free = (0..<run.capacity(to, r)).first(where: { run.occupant(to, $0) == nil }) {
                                                    run.place(name, zone: to, slot: free, rules: r)
                                                }
                                            }
                                        }
                                    }
                                }
                        } else if let k = empty.firstIndex(of: s), k < spare.count, let w = x.word(spare[k]) {
                            let name = spare[k]
                            AppPopMenu(width: 190) {
                                AppMenuHeader("\(name) 重複卡　\(Dictionary_.lookup(name)?.zh.first ?? "")")
                                WWMenuField("張數", "\(x.copies[name] ?? 0)")
                                AppMenuRow(title: "賣出這張　+\(x.sparePrice(name, r)) 金幣", icon: "trash", destructive: true, bare: true) { act { $0.sellSpare(name, rules: r) } }
                            } label: {
                                WWUnitToken(unit: WWUnit(word: w, star: 1), minHeight: height)
                            }
                            .buttonStyle(.plain)
                            .opacity(0.45)
                            .accessibilityLabel("\(name)，重複卡，湊齊自動升星")
                        } else {
                            RoundedRectangle(cornerRadius: Radius.section).strokeBorder(.secondary.opacity(0.3), style: .init(dash: [5]))
                                .overlay { Text("\(s + 1)").font(.app(.caption2)).foregroundStyle(.textTertiary) }
                        }
                    }
                    .frame(height: height)
                    .overlay {
                        if (drag.map { target($0.at) == .slot(z, s) } ?? false) || (gearDrag != nil && x.occupant(z, s) != nil && dropUnit(gearDrag!.at) == x.occupant(z, s)) {
                            RoundedRectangle(cornerRadius: Radius.section).strokeBorder(.white, lineWidth: 3)
                        }
                    }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames[.slot(z, s)] = $0 }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 點角色：數值和賣出
    @ViewBuilder private func unitMenu(_ u: WWUnit, _ x: WordWarRun) -> some View {
        AppMenuHeader("\(u.name) \(String(repeating: "★", count: u.star))　\(Dictionary_.lookup(u.name)?.zh.first ?? "")")
        WWMenuField("攻擊", "\(Int(u.atk))")
        WWMenuField("速度", "\(Int(u.spd))")
        WWMenuField("生命", "\(Int(u.hp))")
        WWMenuField("羈絆", WWStyle.name(u.pos))
        WWMenuField("目標", u.pos == "a" ? "群攻" : "單體")
        WWMenuField("站位", WWPost(u.name).rawValue)
        WWMenuGear(gear: x.gear(u.name))
        if !x.gear(u.name).isEmpty {
            // J5 起裝備綁定，只有賣掉才退回
            if x.stage.map({ WWStage.at($0).tier >= WWBalance.i("lateTier") }) ?? false { WWMenuLine("J5 起裝備綁定角色", on: false) }
            else { AppMenuRow(title: "卸下裝備（全部）", icon: "arrow.uturn.backward", bare: true) { act { $0.unequip(u.name) } } }
        }
        AppMenuRow(title: "賣出　+\(x.sellPrice(u.name, r)) 金幣", icon: "trash", destructive: true, bare: true) { act { $0.sell(u.name, rules: r) } }
    }

    private func drop(_ name: String, at p: CGPoint) {
        let to = target(p)    // 要在清掉 drag 之前判斷
        drag = nil
        if case let .slot(z, s) = to { act { $0.place(name, zone: z, slot: s, rules: r) } }
    }

    /// 放開會落在哪一格；框框和實際放下用同一個判斷（容量外的舊格子不算）
    private func target(_ p: CGPoint) -> WWDrop? {
        frames.first { key, rect in
            if case let .slot(z, s) = key, let x = run, s < x.capacity(z, r), drag.map({ x.canPlace($0.name, zone: z, slot: s) }) ?? true { return rect.contains(p) }
            return false
        }?.key
    }

    private func traits(_ team: [WWUnit]) -> some View {
        VStack(spacing: 8) {
            ForEach(["v", "n", "a", "d"], id: \.self) { p in
                let n = team.filter { $0.counts(p) }.count
                AppPopMenu {
                    AppMenuHeader("\(WWStyle.name(p))詞羈絆　目前 \(n) 人")
                    ForEach(Array(WWStyle.effects(p).enumerated()), id: \.offset) { k, text in
                        WWMenuLine("\((k + 1) * 2) 人：\(text)", on: min(3, n / 2) == k + 1)
                    }
                } label: {
                VStack(spacing: 0) {
                    Text(WWStyle.name(p)).font(.app(.caption, .bold))
                    // 2／4／6 人分別是 1／2／3 級；下面是「目前人數／下一級要的人數」
                    Text(n >= 2 ? "Lv.\(min(3, n / 2))" : "—").font(.app(.caption2, .bold))
                    Text(n >= 6 ? "\(n)" : "\(n)/\((n / 2 + 1) * 2)").font(.app(.caption2)).monospacedDigit()
                }
                .frame(width: 36, height: 52)
                .background(WWStyle.color(p).opacity(n >= 2 ? 0.55 : 0.12), in: .rect(cornerRadius: Radius.section))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func shop(_ x: WordWarRun) -> some View {
        VStack(spacing: 8) {
            Button { withAnimation(.snappy) { shopOpen.toggle() } } label: {
                Label("商店", systemImage: shopOpen ? "chevron.down" : "chevron.up")
                    .font(.app(.subheadline, .bold)).frame(maxWidth: .infinity, minHeight: 32)
            }
            VStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(0..<r.slots, id: \.self) { i in
                    if i < x.shelf.count && x.shelf[i].sold != true { offerCard(x.shelf[i], gold: x.gold) }
                    else { RoundedRectangle(cornerRadius: Radius.section).fill(Color.cardFill).frame(height: 84) }
                }
            }
            HStack(spacing: 8) {
                tool("arrow.clockwise", x.freeRefresh ? "免費" : "\(x.refreshPrice(r))", off: x.locked || x.gold < x.refreshPrice(r)) {
                    act { $0.refresh(r) }
                }
                tool(x.locked ? "lock.fill" : "lock.open", x.locked ? "已鎖" : "鎖定", off: false) { act { $0.locked.toggle() } }
                tool("arrow.up.circle", x.upgradeCost(r).map { "\(x.xp ?? 0)/\(x.xpNeed(r) ?? 0) $\($0)" } ?? "滿級", off: x.upgradeCost(r).map { x.gold < $0 } ?? true) {
                    act { $0.upgrade(r) }
                }
            }
            }
            // 貨架一直在，只改高度：收合時裁掉，下面的背包列才不會因為視圖增減而亂跳
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shelfHeight = $0 }
            .frame(height: shopOpen ? shelfHeight : 0, alignment: .top)
            .clipped().opacity(shopOpen ? 1 : 0)
            .padding(.bottom, shopOpen ? 0 : -8)
            .allowsHitTesting(shopOpen)
            gearRow(x).frame(height: 46).modifier(WWSpotFrame(id: "gear", spots: $spots))
            let empty = x.count(0) == 0
            Button { advance(x) } label: { Text(empty ? "場上需有角色才能前進" : "開戰") }
            // 和「開始今日學習」同一套主按鈕：主題色、墨線外框、硬陰影
            .buttonStyle(PillButtonStyle(glass: true))
            .disabled(empty)
            .opacity(empty ? 0.5 : 1)
            .modifier(WWSpotFrame(id: "go", spots: $spots))
        }
        // 圓角跟著螢幕、離每個邊一樣遠（和辨識文字畫面同一套寫法）：四個角一樣大，都和螢幕同心
        .padding([.horizontal, .top], 18)
        .padding(.bottom, 22)
        .outlinedHardShadow(ConcentricRectangle(corners: .concentric(minimum: 26), isUniform: true), fill: .cardFill)
        .padding([.horizontal, .bottom], 8)
        .frame(maxWidth: 640)
        .modifier(WWSpotFrame(id: "shop", spots: $spots))
    }

    /// 背包裝備排在商店後面：拖到角色上裝備；點一下看效果
    private func gearRow(_ x: WordWarRun) -> some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    AppPopMenu(width: 220) {
                        if let i = x.shopItem {
                            AppMenuHeader(i.name)
                            WWMenuLine(i.effect, on: true)
                            if x.gold >= i.price { AppMenuRow(title: "購買　$\(i.price)", icon: "bag", bare: true) { act { $0.buyItem(rules: r) } } }
                            else { WWMenuLine("金幣不足，需要 $\(i.price)", on: false) }
                        } else {
                            AppMenuHeader("本次已購買")
                        }
                    } label: {
                        // 跟背包裡的裝備標籤同一套寫法，只是不能拖
                        Label("購買裝備", systemImage: "bag.fill").font(.app(.caption, .bold))
                            .padding(.horizontal, 10).frame(minHeight: 36).foregroundStyle(Color.themeAccent)
                            .background(Color.primary.opacity(0.09), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .opacity(x.shopItem == nil ? 0.4 : 1)
                    Divider().frame(height: 24)
                    ForEach(Array(x.bag.enumerated()), id: \.offset) { k, item in
                        AppPopMenu(width: 190, suppress: gearDrag != nil) {
                            AppMenuHeader(item.name)
                            WWMenuLine(item.effect, on: true)
                        } label: {
                            Label(item.name, systemImage: "backpack.fill").font(.app(.caption, .bold))
                                .padding(.horizontal, 10).frame(minHeight: 36).foregroundStyle(Color.themeAccent)
                                .background(Color.primary.opacity(0.09), in: .capsule)
                        }
                        .buttonStyle(.plain)
                        .opacity(gearDrag?.index == k ? 0.3 : 1)
                        // 往上（或往下）拉才是拖裝備：橫向的 pan 不會成立，背包照常捲動
                        .gesture(GearPan(changed: { gearDrag = (k, item, $0) }, ended: { p, ok in
                            if ok { equip(item, at: p) }
                            gearDrag = nil
                        }))
                        .accessibilityActions {
                            ForEach(x.recruited.filter { x.gear($0).count < x.slots($0, r) }, id: \.self) { t in
                                Button("裝給 \(t)") { act { $0.equip(item, to: t, rules: r) } }
                            }
                        }
                    }
                    // 空格：至少看得到三格
                    ForEach(0..<max(0, 3 - x.bag.count), id: \.self) { _ in
                        Capsule().strokeBorder(.secondary.opacity(0.3), style: .init(dash: [5])).frame(width: 76, height: 36)
                    }
                }
            }
            .scrollIndicators(.hidden)
            // 超出的裝備要裁掉，不然會畫到右邊的「購買裝備」上面；裝備少時也要能左右拉動（會彈回）
            .scrollBounceBehavior(.always, axes: .horizontal)
        }
    }

    private func unitName(at p: CGPoint) -> String? {
        guard let x = run else { return nil }
        // 邊緣多留一點容許，手指不用剛好壓在格子裡
        for (key, rect) in frames { if case let .slot(z, s) = key, rect.insetBy(dx: -6, dy: -6).contains(p), s < x.capacity(z, r), let name = x.occupant(z, s) { return name } }
        return nil
    }

    /// 拖著裝備時，畫面上的標籤浮在手指上方 30：標籤壓到的角色優先，沒有才看手指壓到的
    private func dropUnit(_ finger: CGPoint) -> String? {
        unitName(at: CGPoint(x: finger.x, y: finger.y - 30)) ?? unitName(at: finger)
    }

    private func equip(_ item: WWItem, at p: CGPoint) {
        let name = dropUnit(p)
        gearDrag = nil
        if let name { act { $0.equip(item, to: name, rules: r) } }
    }

    private func offerCard(_ o: WWOffer, gold: Int) -> some View {
        let card = r.cards[o.cost - 1]
        let blocked = gold < card.price || (run.map { $0.needsRoom(o, r) && !$0.hasRoom(r) } ?? false)
        let tint = WWStyle.cost(o.cost)
        return Button {
            var ok = false
            act { ok = $0.buy(o, rules: r) }
            if ok { ask(o) }
        } label: {
            // 買之前不顯示單字
            VStack(spacing: 3) {
                Image(systemName: o.isNew ? "person.fill.questionmark" : "arrow.up.forward.circle.fill").font(.system(size: 22))
                Text(o.isNew ? "新角色" : "升星").font(.app(.caption2))
                Label("\(card.price)", systemImage: "dollarsign.circle.fill").font(.app(.caption, .bold)).foregroundStyle(.orange)
            }
            .frame(maxWidth: .infinity, minHeight: 84)
            .overlay(alignment: .leading) { WWTraitBadge(pos: run?.word(o.term).map { WWUnit(word: $0, star: 1).pos } ?? "").padding(.leading, 7) }
            .overlay(alignment: .trailing) { WWPostDots(post: WWPost(o.term)).padding(.trailing, 9) }
            // 墨線外框＋硬陰影：1 費的底色和商店卡同色，沒有外框會看不到邊
            .outlinedHardShadow(radius: Radius.section, fill: tint)
        }
        .buttonStyle(.plain)
        .disabled(blocked)
        .opacity(blocked ? 0.4 : 1)
    }

    private func tool(_ icon: String, _ text: String, off: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(text, systemImage: icon).font(.app(.subheadline, .bold)).foregroundStyle(Color.themeAccent)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.primary.opacity(0.09), in: .capsule)
        }
        .buttonStyle(.plain)
        .disabled(off)
        .opacity(off ? 0.4 : 1)
    }

    /// 進對局前先連一次伺服器：連不上就換成連線遮罩（局還在，重試或選離線再繼續）
    private func advance(_ x: WordWarRun) {
        if offline { return fight(x) }
        guard !advancing else { return }
        advancing = true
        Task {
            defer { advancing = false }
            if let c = await ServerClock.fetch() { clock = c; fight(x) } else { clockFailed = true; clock = nil }
        }
    }

    private func fight(_ x: WordWarRun) {
        let team = x.team(r), back = x.units(1, r)
        for t in x.recruited where !x.gear(t).isEmpty { WWRecord.update(t) { $0.gear.formUnion(x.gear(t).map(\.rawValue)) } }
        let foes = x.foes()
        var result: WWBattle.Result?
        act { result = $0.advance(r) }
        if let result { replay = Replay(team: team, foes: foes, back: back, result: result, run: x, title: nodeTitle(x), affixes: affixLines(x)) }
    }

    private struct Asking: Identifiable {
        var offer: WWOffer
        var type: Int     // 0 看英選中、1 看中選英、2 挖空、3 拼字
        var id: Int { offer.id }
    }

    private func ask(_ o: WWOffer) {
        let e = Dictionary_.lookup(o.term)
        // 例句少於 8 個字容易有第二個答案，不出挖空
        let cloze = e.map { Word(entry: $0) }.map { $0.example.split(separator: " ").count >= 8 && $0.clozeSentence != nil } ?? false
        let types = [[0, 1], [1, 2, 0], [2, 3], [3, 2]][o.difficulty].filter { cloze || $0 != 2 }
        if cloze, let e { Task { await WWSentences.shared.prefetch(e, key: ExampleStore.key(term: e.w, meanings: e.zh), base: Word(entry: e).example) } }
        var type = types[0]
        act { type = $0.pickType(o.term, from: types) }
        asked = .now
        asking = Asking(offer: o, type: type)
    }

    /// 沿用 App 的題目畫面
    @ViewBuilder private func question(_ a: Asking) -> some View {
        if let e = Dictionary_.lookup(a.offer.term) {
            let word = Word(entry: e)
            let team = run?.recruited ?? []   // 場上、後台、備戰席的角色
            // 同一個字第二次起問挖空，換一句（有備用句才換）
            let _: Void = {
                let n = (run?.askLog?[a.offer.term] ?? []).filter { $0 == 2 }.count - 1
                guard a.type == 2, n > 0 else { return }
                let list = [ExampleStore.Example(en: word.example, zh: word.exampleZh)] + WWSentences.shared.sentences(ExampleStore.key(term: e.w, meanings: e.zh))
                let pick = list[n % list.count]
                word.example = pick.en; word.exampleZh = pick.zh
            }()
            let finish: (Bool) -> Void = { right in
                let before = run.map { (star: $0.stars($0.copies[a.offer.term] ?? 0, r), spares: $0.spares(a.offer.term, r)) }
                let quick = Date.now.timeIntervalSince(asked) <= WWBalance.v("bountySeconds")
                act {
                    $0.answer(a.offer, right: right, rules: r)
                    if right && quick && $0.took(.bounty) { $0.gold += Int(Double(r.cards[a.offer.cost - 1].price) * WWBalance.v("bountyRefund")) }
                }
                if let before, before.star > 0, let x = run, x.stars(x.copies[a.offer.term] ?? 0, r) > before.star {
                    playMerge(a.offer.term, from: before.star, to: x.stars(x.copies[a.offer.term] ?? 0, r))
                }
                let star = run.map { $0.stars($0.copies[a.offer.term] ?? 0, r) } ?? 0
                WWRecord.update(a.offer.term) { if right { $0.right += 1; $0.star = max($0.star, star) } else { $0.wrong += 1 } }
                if !right { WWRecord.mistake(a.offer.term, in: ctx) }
                asking = nil
            }
            Group {
                switch a.type {
                case 0: ChoiceQuestion(word: word, type: .enToZh, team: team) { finish($0 == .good) }
                case 1: ChoiceQuestion(word: word, type: .zhToEn, team: team) { finish($0 == .good) }
                case 2: ChoiceQuestion(word: word, type: .cloze, team: team) { finish($0 == .good) }
                // 專家：用提示不算對
                default: SpellingQuestion(word: word, listen: false) { finish(a.offer.difficulty == 3 ? $0 == .good : $0 != .again) }
                }
            }
            .padding(.horizontal)
            .environment(\.quietWhenRight, true).environment(\.hideUndo, true)
            .environment(\.maxMeanings, 2)
        }
    }
}

enum WWDrop: Hashable { case slot(Int, Int) }

/// App menu 裡的一行說明
/// menu 裡的「項目 …… 數值」，左右兩欄對齊
struct WWMenuField: View {
    var label, value: String
    init(_ label: String, _ value: String) { (self.label, self.value) = (label, value) }
    var body: some View {
        HStack(spacing: 4) {
            Text(label).foregroundStyle(.textSecondary)
            Spacer(minLength: 16)
            Text(value).monospacedDigit().multilineTextAlignment(.trailing)
        }
        .font(.app(.subheadline))
        .padding(.horizontal, 16).padding(.vertical, 5)
        .accessibilityElement(children: .combine)
    }
}

/// 羈絆：詞性字首（副詞用 d，和形容詞的 a 分開）
struct WWTraitBadge: View {
    var pos: String
    var body: some View {
        if !pos.isEmpty {
            Text(pos).font(.app(size: 10, .bold))
                .frame(width: 15, height: 15)
                .overlay { Circle().strokeBorder(Color.primary.opacity(0.7), lineWidth: 1) }
                .accessibilityLabel(WWStyle.name(pos) + "詞羈絆")
        }
    }
}

/// 上下兩個圓點：上＝場上、下＝後台，亮的才能放
struct WWPostDots: View {
    var post: WWPost
    var body: some View {
        VStack(spacing: 3) {
            ForEach(0..<2, id: \.self) { i in
                let on = i == 0 ? post != .back : post != .field
                Circle().fill(on ? Color.primary : .clear)
                    .overlay { if !on { Circle().strokeBorder(Color.primary.opacity(0.7), lineWidth: 1) } }
                    .frame(width: 6, height: 6)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("可放\(post.rawValue)")
    }
}

/// 「裝備　　裝備名」：名字靠右一行一件，點名字展開加成
struct WWMenuGear: View {
    var gear: [WWItem]
    @State private var open: Int?
    var body: some View {
        VStack(spacing: 2) {
            HStack(alignment: .top, spacing: 4) {
                Text("裝備").foregroundStyle(.textSecondary)
                Spacer(minLength: 16)
                VStack(alignment: .trailing, spacing: 6) {
                    if gear.isEmpty { Text("無").foregroundStyle(.textSecondary) }
                    ForEach(Array(gear.enumerated()), id: \.offset) { k, i in
                        Button { withAnimation(.snappy) { open = open == k ? nil : k } } label: {
                            Text(i.name).font(.app(.subheadline, .bold)).foregroundStyle(Color.themeAccent)
                        }.buttonStyle(.plain)
                    }
                }
            }
            if let k = open, gear.indices.contains(k) {
                Text(gear[k].effect).font(.app(.footnote)).foregroundStyle(.textSecondary)
                    .multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .font(.app(.subheadline))
        .padding(.horizontal, 16).padding(.vertical, 5)
    }
}

/// 左邊名稱、右邊數值
struct WWMenuPair: View {
    var title: String
    var value: String
    init(_ title: String, _ value: String) { self.title = title; self.value = value }
    var body: some View {
        HStack {
            Text(title).foregroundStyle(.textSecondary)
            Spacer(minLength: 16)
            Text(value).font(.app(.subheadline, .bold)).foregroundStyle(Color.themeAccent).monospacedDigit()
        }
        .font(.app(.subheadline))
        .padding(.horizontal, 16).padding(.vertical, 5)
    }
}

struct WWMenuLine: View {
    var text: String
    var on = false
    init(_ text: String, on: Bool = false) { self.text = text; self.on = on }
    var body: some View {
        Text(text).font(.app(.subheadline, on ? .bold : .regular)).foregroundStyle(on ? Color.themeAccent : .primary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 5)
    }
}

enum WWStyle {
    /// 1～6 費的顏色（商店和角色共用）
    static func cost(_ c: Int) -> Color { [Color.cardFill, .knowGreen, .hsnuSkyFill, .hsnuMagentaFill, .unsureYellow, .againPink][min(6, max(1, c)) - 1] }
    static func color(_ pos: String) -> Color { ["v": .hsnuMagenta, "n": .hsnuNavy, "a": .themeAccent, "d": .hsnuSky][pos] ?? .gray }
    /// 1～3 級的效果（和 WWBattle.fight 對應）
    static func effects(_ pos: String) -> [String] {
        let p = { (k: String, i: Int) in "\(Int((WWBalance.list(k)[i] * 100).rounded()))%" }
        return switch pos {
        case "v": ["攻擊 +15%；行動打全部敵人", "攻擊 +35%、連擊 30%；羈絆傷害加倍", "攻擊 +60%、連擊 60%、破盾 1.5 倍；羈絆傷害三倍"]
        case "n": ["護盾；行動破盾並給傷害最高者攻擊 +\(p("traitBuff", 0))", "護盾加厚、減傷 20%；攻擊 +\(p("traitBuff", 1))", "護盾更厚、反傷 30%；攻擊 +\(p("traitBuff", 2))"]
        case "a": ["暴擊 20%；行動重擊並給傷害最高者速度 +\(p("traitHaste", 0))", "暴擊 40%；速度 +\(p("traitHaste", 1))", "暴擊 65%、暴擊回血；速度 +\(p("traitHaste", 2))"]
        default: ["速度 +15%；行動追擊三下並拉條傷害最高者 \(p("traitPull", 0))", "速度 +30%、行動後拉條 10%；拉條 \(p("traitPull", 1))", "速度 +50%、定期推敵人；行動讓全員立刻行動"]
        }
    }
    static func name(_ pos: String) -> String { ["v": "動", "n": "名", "a": "形", "d": "副"][pos] ?? "他" }
}

/// 通關後段位往上走：舊段位換成新段位，標幾段；跨大段位時多一頂皇冠
private struct WWRankUp: View {
    var from: String, to: String, steps: Int, tierUp: Bool
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 12) {
            if tierUp {
                Image(systemName: "crown.fill").font(.system(size: 46)).foregroundStyle(Color.unsureYellow)
                    .scaleEffect(shown || reduceMotion ? 1 : 0.2).rotationEffect(.degrees(shown || reduceMotion ? 0 : -30))
                    .opacity(shown ? 1 : 0)
            }
            HStack(spacing: 14) {
                Text(from).foregroundStyle(.textSecondary)
                Image(systemName: "chevron.right.2").foregroundStyle(Color.themeAccent)
                    .offset(x: shown || reduceMotion ? 0 : -12).opacity(shown ? 1 : 0)
                Text(to).foregroundStyle(Color.themeAccent)
                    .scaleEffect(shown || reduceMotion ? 1 : 0.4).opacity(shown ? 1 : 0)
            }
            .font(.app(size: 32, .bold))
            Text(tierUp ? "晉升 +\(steps) 段" : "+\(steps) 段").font(.app(.headline)).foregroundStyle(Color.onAccent)
                .padding(.horizontal, 14).padding(.vertical, 6).background(Color.themeAccent, in: .capsule)
                .scaleEffect(shown || reduceMotion ? 1 : 0.6).opacity(shown ? 1 : 0)
        }
        .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.55).delay(0.35)) { shown = true } }
        .sensoryFeedback(.success, trigger: shown)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(from) 晉升到 \(to)，\(steps) 段")
    }
}

/// 連伺服器的遮罩：就是節點過場第一幀的樣子（淺色的頁面底色），連不上才出現提示
private struct WWClockMask: View {
    var failed: Bool
    var retry: () -> Void
    var offline: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            if failed {
                Text("無法連線至伺服器").font(.app(.headline))
                Text("是否開始離線模式？離線對局僅供練習：不計通關進度、不消耗每日場次、不列入排行。")
                    .font(.app(.subheadline)).foregroundStyle(.textSecondary).multilineTextAlignment(.center)
                Button("開始離線模式", action: offline).buttonStyle(CompactPillButtonStyle(prominent: true))
                Button("重試", action: retry).font(.app(.headline))
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct WWNodeSplash: View {
    var title: String
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let parts = title.split(separator: "・").map(String.init)
        ZStack {
            Color.themeAccent.ignoresSafeArea()
            VStack(spacing: 16) {
                Rectangle().frame(width: shown ? 260 : 0, height: 3)
                Text(parts.last ?? title).font(.app(size: 52, .bold))
                Text(parts.dropLast().joined(separator: "・")).font(.app(.headline))
                Rectangle().frame(width: shown ? 260 : 0, height: 3)
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.onAccent)
            .scaleEffect(shown || reduceMotion ? 1 : 1.6)
            .opacity(shown ? 1 : 0)
        }
        .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { shown = true } }
        .accessibilityElement(children: .combine)
    }
}

/// 護盾：卡外多一圈藍框，下緣標剩多少
private struct WWShield: ViewModifier {
    var value: Double
    func body(content: Content) -> some View {
        content.overlay {
            if value > 0.5 {
                RoundedRectangle(cornerRadius: Radius.section + 3).strokeBorder(Color.hsnuSky, lineWidth: 2).padding(-3)
            }
        }
        .overlay(alignment: .bottom) {
            if value > 0.5 {
                Label("\(Int(value.rounded(.up)))", systemImage: "shield.fill")
                    .font(.system(size: 10, weight: .bold)).monospacedDigit().foregroundStyle(.white)
                    .padding(.horizontal, 4).background(Color.hsnuSky, in: .capsule)
                    .offset(y: 8)
            }
        }
    }
}

private struct WWHealthFrame: ViewModifier {
    var ratio: Double?
    func body(content: Content) -> some View {
        content.overlay {
            if let ratio {
                RoundedRectangle(cornerRadius: Radius.section).strokeBorder(Color.themeAccent, lineWidth: 3)
                    .mask(alignment: .bottom) {
                        GeometryReader { g in
                            Rectangle().frame(height: g.size.height * max(0, min(1, ratio)))
                                .frame(maxHeight: .infinity, alignment: .bottom)
                        }
                    }
                    .animation(.snappy(duration: 0.2), value: ratio)
            }
        }
    }
}

/// hp 是 nil 就是備戰中，不顯示血量
struct WWUnitToken: View {
    var unit: WWUnit
    var hp: Double?
    var minHeight: CGFloat = 70
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                Text(String(repeating: "★", count: unit.star)).foregroundStyle(.orange)
                if WWPuller(unit.name) { Image(systemName: "forward.fill").accessibilityLabel("拉條手") }
            }
            .font(.system(size: 10))
            // 左右留一樣寬，單字才會置中
            Text(unit.name).font(.app(.subheadline, .bold)).lineLimit(1).minimumScaleFactor(0.5)
                .padding(.horizontal, 17)
        }
        .padding(4)
        .frame(maxWidth: .infinity, minHeight: minHeight)
        // 左邊羈絆、右邊站位
        .overlay(alignment: .leading) { WWTraitBadge(pos: unit.pos).padding(.leading, 5) }
        .overlay(alignment: .trailing) { WWPostDots(post: WWPost(unit.name)).padding(.trailing, 8) }
        // 墨線外框＋硬陰影：1 費的底色和卡片同色，沒有外框會看不到邊
        .outlinedHardShadow(radius: Radius.section, fill: WWStyle.cost(unit.level ?? 1))
        .modifier(WWHealthFrame(ratio: hp.map { $0 / unit.hp }))
        .opacity((hp ?? 1) <= 0 ? 0.25 : 1)
    }
}

struct WWFoeToken: View {
    var foe: WWUnit
    var hp: Double?
    var minHeight: CGFloat = 56
    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: foe.name == "頭目" ? "crown.fill" : "atom").font(.system(size: foe.name == "頭目" ? 22 : 16))
            // ↓ 打了延後、↑ 打了提前
            if let weak = foe.weak, let eager = foe.eager {
                Text("↓\(weak) ↑\(eager)").font(.app(size: 10, .bold)).lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityLabel("怕\(WWStyle.name(weak))詞，\(WWStyle.name(eager))詞會讓它提前")
            }
        }
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background(.red.opacity(0.35), in: .rect(cornerRadius: Radius.section))
            .modifier(WWHealthFrame(ratio: hp.map { $0 / foe.hp }))
            .opacity((hp ?? 1) <= 0 ? 0.25 : 1)
    }
}

/// 照戰鬥紀錄一下一下播
private struct WWReplayView: View {
    var team, foes, back: [WWUnit]
    var result: WWBattle.Result
    var run: WordWarRun
    var title: String
    var affixes: [String]
    var rules: WWRules
    var done: () -> Void
    @State private var paused = false   // 看詳情時暫停
    @AppStorage("ownBar") private var ownBar = true
    @State private var hp: [Double] = []
    @State private var step = 0
    @State private var showResult = false   // 最後一下播完停一下才換結算
    @State private var inserted = -1   // 插隊的人已經插進行動條的那一步
    @AppStorage("wordwarFast") private var fast = false   // 記住玩家調的速度
    @State private var width: CGFloat = 370

    private var over: Bool { step >= result.hits.count }
    /// 剛播完的那一回合（群攻、連擊會有好幾下）
    private var current: [WWBattle.Hit] {
        guard step > 0 else { return [] }   // 最後一擊也要跳數字
        return result.hits[..<step].filter { $0.turn == result.hits[step - 1].turn }
    }
    private var initialHP: [Double] { (team + foes + back).map(\.hp) + result.traits.map { _ in 1 } }
    private func now(_ i: Int) -> Double { i < hp.count ? hp[i] : initialHP[i] }

    var body: some View {
        VStack(spacing: 12) {
            if showResult {
                settlement
            } else {
                progress
                timeline
                Spacer()
                // 敵人一律排成一排，多了就縮窄
                row(foes.indices.filter { foes[$0].wave == wave }) { i in
                    WWFoeToken(foe: foes[i], hp: now(team.count + i)).frame(maxWidth: cell)
                        .modifier(WWShield(value: shield(team.count + i))).modifier(mark(team.count + i))
                }
                Group {
                    if step == 0 { Text("開戰").font(.app(size: 32, .bold)) }
                }
                .frame(height: 48)
                rows(Array(team.indices)) { i in
                    WWUnitToken(unit: team[i], hp: now(i)).frame(width: cell).modifier(WWShield(value: shield(i)))
                        .overlay(alignment: .bottom) { charge(i) }.modifier(mark(i))
                }
                if !back.isEmpty {
                    row(Array(back.indices)) { j in
                        let i = team.count + foes.count + j
                        WWUnitToken(unit: back[j], minHeight: 52).frame(maxWidth: cell).modifier(mark(i)).opacity(current.first?.src == i ? 1 : 0.55)
                    }
                }
                Spacer(minLength: 0)
                // 人多時排行用捲的，不把上面擠出畫面
                ScrollView { ranking }.scrollBounceBehavior(.basedOnSize).frame(maxHeight: 150)
            }
            HStack {
                if showResult {
                    Button("繼續挑戰", action: done)
                        .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, height: 50, glass: true))
                } else if !over {
                    Button(fast ? "2×" : "1×") { fast.toggle() }.buttonStyle(CompactPillButtonStyle())
                    Button("跳過") { finish() }.buttonStyle(CompactPillButtonStyle())
                    Button("詳情") { paused = true }.buttonStyle(CompactPillButtonStyle())
                }
            }
            .font(.app(.headline))
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .sheet(isPresented: $paused) { detail.presentationDetents([.large]) }
        .task(id: over) {
            guard over else { return }
            try? await Task.sleep(for: .seconds(1))
            withAnimation { showResult = true }
        }
        .padding(12)
        .task {
            if hp.isEmpty { hp = initialHP }
            // 整場拉長到一分鐘以內
            let turns = Set(result.hits.map(\.turn)).count
            let base = min(WWBalance.i("playMaxMs"), max(WWBalance.i("playMinMs"), WWBalance.i("playTotalMs") / max(1, turns) - 100))
            let each = WWBalance.i("playExtraMs")
            while step < result.hits.count {
                // 段數多的回合停久一點，讓最後一段看得到
                let extra = min(8, current.count)   // 段數多的要播完
                try? await Task.sleep(for: .milliseconds(fast ? Int(Double(base + extra * each) / WWBalance.v("playFast")) : base + extra * each))
                while paused && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(200)) }
                if Task.isCancelled || step >= result.hits.count { return }
                let turn = result.hits[step].turn
                while step < result.hits.count, result.hits[step].turn == turn { apply(result.hits[step]); step += 1 }
                // 先讓行動條往前移，再把插隊的人插到最前面
                if step > 0, result.hits[step - 1].queued != nil {
                    try? await Task.sleep(for: .milliseconds(fast ? 120 : 250))
                    inserted = step
                }
            }
        }
    }

    /// 四個剛好占滿寬度，超過就換行
    private var cell: CGFloat { max(40, (width - 3 * 6) / 4) }

    private func rows(_ ids: [Int], @ViewBuilder token: @escaping (Int) -> some View) -> some View {
        VStack(spacing: 10) {
            ForEach(Array(stride(from: 0, to: ids.count, by: 4)), id: \.self) { start in
                HStack(spacing: 6) {
                    ForEach(ids[start..<min(start + 4, ids.count)], id: \.self) { token($0) }
                }
                .zIndex(1)
            }
        }
    }

    private func row(_ ids: [Int], @ViewBuilder token: @escaping (Int) -> some View) -> some View {
        HStack(spacing: 4) { ForEach(ids, id: \.self) { token($0) } }.zIndex(1)
    }

    /// 目前第幾波：上一波打完才換
    private var wave: Int {
        let last = foes.map(\.wave).max() ?? 0
        return (0...last).first { w in foes.indices.contains { foes[$0].wave == w && now(team.count + $0) > 0 } } ?? last
    }

    /// 有頭目看頭目血量，沒有就數打倒幾個
    private var progress: some View {
        let boss = foes.indices.first { foes[$0].name == "頭目" }
        let killed = foes.indices.filter { now(team.count + $0) <= 0 }.count
        let value: Double = if let boss { 1 - max(0, now(team.count + boss)) / foes[boss].hp }
                            else { Double(killed) / Double(max(1, foes.count)) }
        let label = "\(boss != nil ? "頭目" : "進度") \(Int(min(1, max(0, value)) * 100))%"
        let last = foes.map(\.wave).max() ?? 0
        return VStack(spacing: 4) {
            HStack {
                Text(label).monospacedDigit()
                Spacer()
                if last > 0 { Text("第 \(wave + 1)／\(last + 1) 波") }
                Text("本次傷害 \(dealt)").monospacedDigit().foregroundStyle(Color.themeAccent).contentTransition(.numericText())
            }
            .font(.app(.caption, .bold))
            ProgressView(value: min(1, max(0, value))).tint(Color.themeAccent)
        }
    }

    /// 這一次行動打出的傷害
    private var dealt: Int {
        current.filter { !isFoe($0.src) }.reduce(0) { $0 + $1.amount } + current.reduce(0) { $0 + $1.reflected }
    }
    private func isFoe(_ i: Int) -> Bool { i >= team.count && i < team.count + foes.count }

    /// 戰鬥中詳情：關卡、陣容和裝備、羈絆、傷害分布、敵人屬性
    private var detail: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SectionBox(header: title) {
                        VStack(spacing: 0) {
                            LabeledContent("生命", value: "\(run.health)").sectionRow()
                            Divider()
                            LabeledContent("金幣", value: "\(run.gold)").sectionRow()
                            Divider()
                            LabeledContent("商店等級", value: "Lv.\(run.level)").sectionRow()
                            ForEach(affixes, id: \.self) {
                                Divider()
                                Text($0).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading).sectionRow()
                            }
                        }
                    }
                    lineup("場上", team)
                    if !back.isEmpty { lineup("後台", back) }
                    if !result.traits.isEmpty {
                        SectionBox(header: "羈絆") {
                            VStack(spacing: 0) {
                                ForEach(Array(result.traits.enumerated()), id: \.element.pos) { i, t in
                                    if i > 0 { Divider() }
                                    let n = (team + back).filter { $0.counts(t.pos) }.count
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(t.name) \(n)").foregroundStyle(WWStyle.color(t.pos)).font(.app(.headline))
                                        Text(WWStyle.effects(t.pos)[min(3, max(1, n / 2)) - 1]).font(.app(.caption)).foregroundStyle(.textSecondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .sectionRow()
                                }
                            }
                        }
                    }
                    SectionBox(header: "傷害分布") { ranking.sectionRow() }
                    SectionBox(header: "敵人") {
                        VStack(spacing: 0) {
                            let activeFoes = foes.indices.filter { foes[$0].wave == wave }
                            ForEach(Array(activeFoes.enumerated()), id: \.element) { idx, i in
                                if idx > 0 { Divider() }
                                let f = foes[i]
                                LabeledContent("\(f.name)　\(Int(max(0, now(team.count + i))))／\(Int(f.hp))",
                                               value: f.weak.map { "怕\(WWStyle.name($0))詞・\(WWStyle.name(f.eager ?? ""))詞提前" } ?? "")
                                    .monospacedDigit()
                                    .sectionRow()
                            }
                        }
                    }
                    if let s = run.strategies, !s.isEmpty {
                        SectionBox(header: "投資策略") {
                            VStack(spacing: 0) {
                                ForEach(Array(s.enumerated()), id: \.element) { i, item in
                                    if i > 0 { Divider() }
                                    Text(item.title).frame(maxWidth: .infinity, alignment: .leading).sectionRow()
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
            }
            .themedBackground(title: "戰鬥暫停")
            .font(.app(.body))
            .navigationTitle("戰鬥暫停")
            .navigationBarTitleDisplayMode(.inline)
            .ownBarItems([OwnBarButton(title: "繼續", icon: "play.fill", showsTitle: true) { paused = false }], back: false)
            .toolbar { if !ownBar { ToolbarItem(placement: .confirmationAction) { Button("繼續") { paused = false } } } }
        }
    }

    private func lineup(_ name: String, _ units: [WWUnit]) -> some View {
        SectionBox(header: name) {
            VStack(spacing: 0) {
                ForEach(Array(units.enumerated()), id: \.offset) { i, u in
                    if i > 0 { Divider() }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(u.name).font(.app(.headline))
                            Text(String(repeating: "★", count: u.star)).font(.caption).foregroundStyle(.orange)
                            Spacer()
                            Text("\(WWStyle.name(u.pos))詞" + (u.extra ?? []).map { "＋\(WWStyle.name($0))" }.joined() + (u.puller == true ? "・拉條手" : "")).foregroundStyle(WWStyle.color(u.pos))
                        }
                        Text("攻 \(Int(u.atk))　血 \(Int(u.hp))　速 \(Int(u.spd))").font(.app(.caption)).foregroundStyle(.textSecondary).monospacedDigit()
                        let gear = run.gear(u.name)
                        if !gear.isEmpty { Text("裝備：" + gear.map(\.name).joined(separator: "、")).font(.app(.caption)) }
                    }
                    .sectionRow()
                }
            }
        }
    }

    /// 打完的結算：生命、金幣收入、傷害統計
    private var settlement: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text(result.win ? "挑戰成功" : "挑戰失敗").font(.app(size: 40, .bold)).foregroundStyle(result.win ? Color.themeAccent : .red)
                HStack(spacing: 32) {
                    VStack(spacing: 2) {
                        Label("\(result.health)", systemImage: "heart.fill").font(.app(.title, .bold)).foregroundStyle(.pink)
                        Text(result.healthChange == 0 ? "生命不變" : String(format: "%+d", result.healthChange)).font(.app(.caption)).foregroundStyle(.textSecondary)
                    }
                    VStack(spacing: 2) {
                        Text("Lv.\(result.level)").font(.app(.title, .bold)).foregroundStyle(.cyan)
                        Text("商店等級").font(.app(.caption)).foregroundStyle(.textSecondary)
                    }
                }
                .monospacedDigit()
                if !result.income.isEmpty {
                    card {
                        line("金幣收入總覽", result.income.reduce(0) { $0 + $1.gold }).font(.app(.headline))
                        ForEach(result.income, id: \.name) { Divider(); line($0.name, $0.gold) }
                    }
                }
                card { ranking }
            }
            .padding(.vertical, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func line(_ name: String, _ gold: Int) -> some View {
        HStack { Text(name); Spacer(); Label("\(gold)", systemImage: "dollarsign.circle.fill").monospacedDigit() }
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.cardFill, in: .rect(cornerRadius: Radius.section))
    }

    /// 大招充能條
    private func charge(_ i: Int) -> some View {
        let value = (step > 0 ? result.hits[step - 1].energy[i] : nil) ?? 0
        return ProgressView(value: min(1, value)).tint(value >= 1 ? Color.orange : .hsnuSky)
            .padding(.horizontal, 14).offset(y: -8)
            .accessibilityLabel("大招充能 \(Int(value * 100))%")
    }

    private func shield(_ i: Int) -> Double { (step > 0 ? result.hits[step - 1].shields : result.shields)[i] ?? 0 }

    private func fighter(_ i: Int) -> (name: String, color: Color) {
        let base = team.count + foes.count + back.count
        if i >= base { let t = result.traits[i - base]; return (t.name, WWStyle.color(t.pos)) }
        let u = (team + foes + back)[i]
        let foe = i >= team.count && i < team.count + foes.count
        return (u.name, foe ? .red : WWStyle.cost(u.level ?? 1))
    }

    /// 接下來依序誰出手（同一人可以出現多次），播過的從左邊滑出；右邊是分段倒數
    private var timeline: some View {
        let shown = step > 0 ? result.hits[step - 1] : nil
        let now = shown?.clock ?? 0
        var next = upcoming(shown?.av ?? result.start)
        if inserted == step, let q = shown?.queued { next.insert(("x-\(step)", q, 0), at: 0) }
        let left = Int(max(0, (shown?.limit ?? result.limit) - now).rounded(.up))
        // 整百寫成 0+100 而不是 1+0：450 是 4+50，400 是 3+100
        let cycles = max(0, left - 1) / 100
        // 倒數照剩下的行動值插在行動條裡；排在後面太遠就停在最右邊
        let visible = Array(next.prefix(result.limit < WWBattle.noLimit ? 6 : 7))   // 連倒數共 7 格
        let cut = visible.firstIndex { Int($0.av.rounded(.up)) > left - cycles * 100 } ?? visible.count
        return HStack(spacing: 2) {
            ForEach(visible[..<cut], id: \.id) { chip($0, first: $0.id == next.first?.id) }
            if result.limit < WWBattle.noLimit { VStack(spacing: 0) {
                Image(systemName: "timer").font(.system(size: 11))
                Text("\(cycles)+\(left - cycles * 100)").font(.app(.subheadline, .bold)).monospacedDigit()
            }
            .frame(maxWidth: .infinity).frame(height: 40)
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.themeAccent, lineWidth: 2) }
            .id("timer")
            .accessibilityElement()
            .accessibilityLabel("剩 \(cycles) 輪又 \(left - cycles * 100)")
            }
            ForEach(visible[cut...], id: \.id) { chip($0, first: $0.id == next.first?.id).opacity(cycles == 0 ? 0.4 : 1) }
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .clipped()
        .animation(.snappy(duration: fast ? 0.1 : 0.22), value: step)
        .animation(.snappy(duration: fast ? 0.1 : 0.22), value: inserted)
        .frame(height: 40)
    }

    private func chip(_ item: (id: String, unit: Int, av: Double), first: Bool) -> some View {
        let f = fighter(item.unit)
        // 這一下被延後（紅、往後）或提前（綠、往前）
        let moves = current.filter { $0.dst == item.unit }.compactMap { $0.shift ?? $0.note }
        let late = moves.contains("延後"), early = moves.contains { $0 == "提前" || $0 == "立刻行動" || $0.hasPrefix("拉條") }
        return VStack(spacing: 0) {
            Text(f.name).font(.app(.caption2, .bold)).lineLimit(1).minimumScaleFactor(0.5)
            Text(item.id.hasPrefix("x") ? (step > 0 ? result.hits[step - 1].queuedNote ?? "" : "") : "\(Int(item.av.rounded(.up)))")
                .font(.app(.subheadline, .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity).frame(height: 40)
        .background(f.color.opacity(first ? 0.6 : 0.2), in: .rect(cornerRadius: 6))
        .overlay {
            if late || early { RoundedRectangle(cornerRadius: 6).strokeBorder(late ? Color.red : .green, lineWidth: 2) }
        }
        .overlay(alignment: .topTrailing) {
            if late || early {
                Image(systemName: late ? "chevron.right.2" : "chevron.left.2")
                    .font(.system(size: 10, weight: .heavy)).foregroundStyle(late ? Color.red : .green)
                    .padding(1).transition(.move(edge: late ? .leading : .trailing).combined(with: .opacity))
                    .accessibilityLabel(late ? "行動延後" : "行動提前")
            }
        }
        .geometryGroup()   // 名字、行動值和底框一起移動
        .transition(.asymmetric(insertion: item.id.hasPrefix("x") ? .move(edge: .top).combined(with: .opacity) : .opacity, removal: .move(edge: .leading).combined(with: .opacity)))
    }

    /// 只照目前的行動值和速度往後推，不偷看結果：被打死之後才會從行動條消失
    private func upcoming(_ gauge: [Int: Double]) -> [(id: String, unit: Int, av: Double)] {
        var gauge = gauge, out: [(String, Int, Double)] = []
        // 每個單位已經出手幾次，讓同一格在往前移時保持同一個身分
        var taken: [Int: Int] = [:], turn = -1
        // 插隊的行動不算，原本那幾格的身分才不會跳掉
        for h in result.hits.prefix(step) where h.turn != turn { turn = h.turn; if h.note != "大招" && h.note != "連擊" { taken[h.src, default: 0] += 1 } }
        while out.count < 8, let i = gauge.keys.min(by: { (gauge[$0]!, $0) < (gauge[$1]!, $1) }) {
            out.append(("\(i)-\(taken[i, default: 0])", i, gauge[i]!))
            taken[i, default: 0] += 1
            if i >= team.count + foes.count && i < team.count + foes.count + back.count { gauge[i] = nil }   // 後台打一次就退場重新蓄
            else { gauge[i]! += 10000 / result.speed[i]! }
        }
        return out
    }

    /// 傷害顏色看詞性屬性
    private func color(of i: Int) -> Color {
        let base = team.count + foes.count + back.count
        if i >= base { return WWStyle.color(result.traits[i - base].pos) }
        return isFoe(i) ? .red : WWStyle.color((team + foes + back)[i].pos)
    }

    private var ranking: some View {
        let ours = Array(team.indices) + back.indices.map { team.count + foes.count + $0 }
        let base = team.count + foes.count + back.count
        // 每個羈絆各自一列（排在單位後面）；名詞的反傷算名詞羈絆
        var total = [Int](repeating: 0, count: base + result.traits.count)
        let noun = result.traits.firstIndex { $0.pos == "n" }.map { base + $0 }
        for h in result.hits.prefix(step) {
            total[h.src] += h.amount
            if let noun { total[noun] += h.reflected }
        }
        let rows = ours + (base..<total.count).filter { total[$0] > 0 }
        let top = max(1, rows.map { total[$0] }.max() ?? 1)
        return VStack(alignment: .leading, spacing: 4) {
            Text("傷害排行").font(.app(.caption, .bold)).foregroundStyle(.textSecondary)
            ForEach(rows.sorted { total[$0] > total[$1] }, id: \.self) { i in
                HStack(spacing: 8) {
                    Text(fighter(i).name).lineLimit(1).frame(width: 90, alignment: .leading)
                    GeometryReader { g in
                        Capsule().fill(color(of: i)).frame(width: g.size.width * Double(total[i]) / Double(top))
                    }
                    .frame(height: 6)
                    Text("\(total[i])").monospacedDigit().frame(width: 64, alignment: .trailing)
                    Text("\(total[i] * 100 / max(1, rows.reduce(0) { $0 + total[$1] }))%").monospacedDigit().foregroundStyle(.textSecondary).frame(width: 36, alignment: .trailing)
                }
                .font(.app(.caption))
            }
        }
    }

    private func apply(_ h: WWBattle.Hit) { hp[h.src] = h.srcHP; hp[h.dst] = h.dstHP }
    private func finish() {
        for h in result.hits.dropFirst(step) { apply(h) }
        step = result.hits.count
    }
    /// 出手的放大、挨打的跳傷害數字
    private func mark(_ i: Int) -> Mark {
        let hits = current.filter { $0.dst == i }
        // 敵人打我們只顯示一個；我們打敵人每一段一個
        let ours = i < team.count || i >= team.count + foes.count
        // 「大招」「連擊」標在出手的人身上，羈絆給的效果標在受益的人身上
        let own = current.first.flatMap { $0.src == i && ($0.note == "大招" || $0.note == "連擊") ? $0.note : nil }
        let note = own ?? hits.compactMap(\.note).first { $0 != "大招" && $0 != "連擊" && $0 != "立刻行動" && !$0.hasPrefix("拉條") } ?? hits.compactMap(\.shift).first { !["延後", "提前"].contains($0) && !$0.hasPrefix("拉條") }
        // 挨打顯示完整傷害（護盾擋掉的也算在內，另外標出擋了多少）
        let parts: [(damage: Int, color: Color, crit: Bool, lucky: Bool)] = ours
            ? (hits.isEmpty ? [] : [(hits.reduce(0) { $0 + $1.amount }, Color.red, false, false)])
            : hits.map { ($0.amount, color(of: $0.src), $0.crit, $0.lucky) }
        return Mark(attacking: current.first?.src == i, note: note,
                    numbers: parts.filter { $0.damage > 0 }.enumerated().map { .init(id: $0.offset, damage: $0.element.damage, color: $0.element.color, crit: $0.element.crit, lucky: $0.element.lucky, delay: Double($0.offset) * 0.09) }, tick: step)
    }
    private struct Mark: ViewModifier {
        struct Number: Identifiable { var id, damage: Int; var color: Color; var crit: Bool; var lucky: Bool; var delay: Double }
        var attacking: Bool
        var note: String?
        var numbers: [Number]
        var tick: Int
        func body(content: Content) -> some View {
            content.scaleEffect(attacking ? 1.12 : 1)
                .overlay {
                    ZStack {
                        // 一個接一個砸下來，位置錯開疊在一起
                        ForEach(numbers) { n in
                            WWDamageNumber(damage: n.damage, color: n.color, crit: n.crit, lucky: n.lucky, delay: n.delay,
                                            lastDelay: numbers.map(\.delay).max() ?? n.delay)
                                // 像貨幣戰爭那樣互相疊住、散在目標周圍；後面的蓋在上面
                                .offset(x: numbers.count == 1 ? 0 : [-22, 18, -4, 30, -30, 6, 22, -14][n.id % 8],
                                        y: numbers.count == 1 ? 0 : [-6, 8, 18, -16, 12, -24, 26, 0][n.id % 8])
                        }
                    }
                    .id(tick)
                }
                .overlay(alignment: .top) {
                    if let note {
                        Text(note).font(.app(.subheadline, .bold)).fixedSize()
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(Color.themeAccent, in: .capsule).foregroundStyle(Color.onAccent)
                            .offset(y: -14).transition(.scale.combined(with: .opacity))
                    }
                }
                .animation(.snappy(duration: 0.15), value: tick)
                .zIndex(numbers.isEmpty && note == nil ? 0 : 1)   // 數字蓋在隔壁卡上面
        }
    }
}

/// 先放得很大、淡入，再重重縮回原大小
private struct WWDamageNumber: View {
    var damage: Int
    var color: Color
    var crit: Bool
    var lucky: Bool
    var delay: Double
    var lastDelay: Double   // 這一回合最後一段落下的時間
    @State private var landed = false
    @State private var gone = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: -4) {
            if crit || lucky { Text(crit && lucky ? "幸運暴擊" : crit ? "暴擊" : "幸運").font(.app(size: 13, .bold)) }
            Text("\(damage)").font(.app(size: crit && lucky ? 36 : crit ? 32 : lucky ? 27 : 23, .bold)).monospacedDigit()
        }
            .fixedSize()   // 照自己的長度排，可以超出卡片
            .foregroundStyle(color)
            .shadow(color: Color(.systemBackground), radius: 1)
            .shadow(color: Color(.systemBackground), radius: 1)
            .shadow(color: color.opacity(landed ? 0.3 : 0.9), radius: landed ? 2 : 10)
            .scaleEffect(landed || reduceMotion ? 1 : 2.8)
            .opacity(landed && !gone ? 1 : 0)
            .onAppear {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.62).delay(delay)) { landed = true }
            }
            // 最後一段落下後固定 0.5 秒，這一回合的數字一起淡出，不管 1× 或 2×
            .task {
                try? await Task.sleep(for: .seconds(lastDelay + 0.5))
                withAnimation(.easeOut(duration: 0.15)) { gone = true }
            }
    }
}

/// 只在垂直方向起手才成立的 pan：橫向滑動讓給捲動
private struct GearPan: UIGestureRecognizerRepresentable {
    let changed: (CGPoint) -> Void
    let ended: (CGPoint, Bool) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let r = UIPanGestureRecognizer()
        r.delegate = context.coordinator
        return r
    }

    func handleUIGestureRecognizerAction(_ r: UIPanGestureRecognizer, context: Context) {
        let p = context.converter.location(in: .global)
        switch r.state {
        case .began, .changed: changed(p)
        case .ended: ended(p, true)
        case .cancelled, .failed: ended(p, false)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return true }
            let t = pan.translation(in: g.view), v = pan.velocity(in: g.view)
            return abs(t.y) + abs(v.y) * 0.01 > abs(t.x) + abs(v.x) * 0.01
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}

// MARK: - 聚光燈教學

/// 把自己的畫面位置（全螢幕座標）記到 spots 裡，讓教學知道要打亮哪裡
struct WWTutorial {
    var steps: [WWSpotStep] = []
    var index: Int?
    var session = ""
    var height: CGFloat = 0
    var go: (Int?) -> Void = { _ in }
}
private struct WWTutorialKey: EnvironmentKey { static let defaultValue = WWTutorial() }
extension EnvironmentValues { var wwTutorial: WWTutorial { get { self[WWTutorialKey.self] } set { self[WWTutorialKey.self] = newValue } } }

struct WWSpotFrame: ViewModifier {
    let id: String
    @Binding var spots: [String: CGRect]
    @Environment(\.wwTutorial) private var tut
    func body(content: Content) -> some View {
        let here = tut.index.flatMap { tut.steps.indices.contains($0) && tut.steps[$0].id == id ? $0 : nil }
        let below = (spots[id]?.midY ?? 0) < tut.height / 2
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { spots[id] = $0 }
            // 選單掛在區塊外側的一條細線上，才不會蓋住被打亮的東西
            .overlay(alignment: below ? .bottom : .top) {
                Color.clear.frame(height: 1).offset(y: below ? 6 : -6)
                    .appMenuOpen(Binding(get: { here != nil }, set: { if !$0, let i = here { tut.go(i + 1) } }), width: 280, side: below ? 1 : -1) {
                        if let i = here {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("\(i + 1) / \(tut.steps.count)　\(tut.steps[i].title)").font(.app(.headline, .bold))
                                Text(tut.steps[i].text).font(.app(.subheadline))
                            }
                            .padding(.horizontal, 16).padding(.vertical, 8)
                            AppMenuRow(title: i == tut.steps.count - 1 ? "完成" : "下一步", icon: "chevron.right") {}
                            AppMenuRow(title: "跳過教學", icon: "xmark") { tut.go(nil) }
                        }
                    }
            }
    }
}

/// 全螢幕壓暗，只留一個圓角的洞；擋住底下的操作
struct WWDim: View {
    var hole: CGRect?
    private struct Cut: Shape {
        var hole: CGRect?
        func path(in rect: CGRect) -> Path {
            var p = Path(rect)
            if let hole { p.addRoundedRect(in: hole, cornerSize: CGSize(width: 18, height: 18), style: .continuous) }
            return p
        }
    }
    var body: some View {
        GeometryReader { g in
            let o = g.frame(in: .global).origin
            Cut(hole: hole.map { $0.offsetBy(dx: -o.x, dy: -o.y).insetBy(dx: -6, dy: -6) })
                .fill(Color.black.opacity(0.62), style: FillStyle(eoFill: true))
                .contentShape(Rectangle())
                .animation(.smooth(duration: 0.3), value: hole)
        }
    }
}

struct WWSpotStep { var id: String; var title: String; var text: String }



/// 升星演出：兩張字卡從兩側滑向中間相撞，一圈細環擴散、卡片被光掃過，新的一顆星落下（照安卓版，1.8 秒）
struct WWMergeFxView: View {
    var term: String
    var from: Int
    var to: Int
    @State private var start = Date()
    @State private var hit = false
    private let duration = 1.8

    private func seg(_ t: Double, _ a: Double, _ b: Double, _ k: (Double) -> Double = { $0 }) -> Double { k(min(1, max(0, (t - a) / (b - a)))) }
    private func easeIn(_ x: Double) -> Double { x * x * x }
    private func easeOut(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
    private func inOut(_ x: Double) -> Double { x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }
    private func back(_ x: Double) -> Double { let c1 = 1.70158, c3 = c1 + 1; return 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2) }
    private func elastic(_ x: Double) -> Double { x == 0 || x == 1 ? x : pow(2, -10 * x) * sin((x * 10 - 0.75) * (2 * .pi / 3)) + 1 }
    private let gold = Color(red: 0.88, green: 0.63, blue: 0)

    private func star(_ s: Double) -> some View {
        Image(systemName: "star.fill").font(.system(size: 19)).foregroundStyle(gold).scaleEffect(s)
    }

    private func card(stars: [Double], glow: Double = 0, shine: Double = -1) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.section, style: .continuous)
        return VStack(spacing: 4) {
            HStack(spacing: 3) { ForEach(stars.indices, id: \.self) { star(stars[$0]) } }.frame(height: 22)
            Text(term).font(.app(size: 26, .bold)).minimumScaleFactor(0.5).lineLimit(1).padding(.horizontal, 12)
        }
        .frame(width: 150, height: 104)
        .background(Color.cardFill, in: shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.12 * (1 - glow)).opacity(1).blendMode(.normal), lineWidth: 1))
        .overlay(shape.strokeBorder(gold.opacity(glow), lineWidth: 1 + glow * 1.5))
        .shadow(color: gold.opacity(0.35 * glow), radius: 14)
        .overlay {
            if shine >= 0 && shine <= 1 {
                LinearGradient(colors: [.white.opacity(0), .white.opacity(0.45), .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 46).transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.45, d: 1, tx: 0, ty: 0))
                    .offset(x: -150 + 300 * shine)
                    .clipShape(shape)
            }
        }
    }

    var body: some View {
        TimelineView(.animation) { ctx in
            let t = min(1, ctx.date.timeIntervalSince(start) / duration)
            let fade = 1 - seg(t, 0.82, 1), dim = seg(t, 0, 0.12)
            let approach = seg(t, 0.08, 0.36, easeIn)
            let impact = seg(t, 0.36, 0.62, easeOut)
            let merged = t >= 0.36
            let settle = seg(t, 0.36, 0.6, elastic)
            let newStar = seg(t, 0.5, 0.72, back)
            ZStack {
                Color(.systemBackground).opacity(0.66 * dim)
                if merged {
                    ForEach(Array([0.0, 0.12].enumerated()), id: \.offset) { i, d in
                        let r = seg(t, 0.36 + d, 0.78, easeOut)
                        Circle().strokeBorder((i == 0 ? gold : Color.themeAccent).opacity(0.7 * (1 - r)), lineWidth: 2.2 - r * 1.6)
                            .frame(width: 90 + 380 * r, height: 90 + 380 * r)
                    }
                    card(stars: (0..<to).map { $0 < from ? 1 : newStar * (1 + 0.35 * sin(newStar * .pi)) },
                         glow: seg(t, 0.36, 0.55) * (1 - seg(t, 0.7, 0.85)) * 0.8 + 0.2 * seg(t, 0.55, 0.7),
                         shine: seg(t, 0.46, 0.74, inOut))
                        .scaleEffect(1.14 - 0.14 * settle)
                    Text("升星").font(.app(size: 15, .bold)).tracking(6).foregroundStyle(gold)
                        .opacity(seg(t, 0.56, 0.72)).offset(y: 80 + 8 * (1 - seg(t, 0.56, 0.72)))
                } else {
                    card(stars: Array(repeating: 1, count: from)).opacity(0.55 + 0.45 * approach)
                        .rotationEffect(.radians(-0.05 * (1 - approach))).offset(x: -(1 - approach) * 190 - 8, y: -(1 - approach) * 8)
                    card(stars: Array(repeating: 1, count: from)).opacity(0.55 + 0.45 * approach)
                        .rotationEffect(.radians(0.05 * (1 - approach))).offset(x: (1 - approach) * 190 + 8, y: (1 - approach) * 8)
                }
                if impact > 0 && impact < 1 {
                    RoundedRectangle(cornerRadius: Radius.section, style: .continuous).fill(.white.opacity(0.28 * (1 - impact))).frame(width: 150, height: 104)
                }
            }
            .opacity(fade)
            .onChange(of: merged) { _, now in if now && !hit { hit = true; UIImpactFeedbackGenerator(style: .medium).impactOccurred() } }
        }
        .onAppear { start = Date() }
    }
}

#if DEBUG
extension WordWarRun {
    /// 錄宣傳片用（JUANGO_WORDWAR_DEMO=3-5）：直接跳到那個節點，商店 Lv.5，
    /// 場上和後台照人口上限排滿（費用 1～4 混著放、一半兩星），備戰席放兩隻，最後重抽貨架
    mutating func demoJump(_ label: String, rules r: WWRules) {
        guard let n = (0..<40).first(where: { wwNodeLabel($0) == label }) else { return }
        node = n
        visited = n
        level = 5
        gold = 30
        var used = Set<String>()
        let wants = [2, 1, 3, 4, 2, 3, 1, 4, 3, 2]
        var k = 0
        for z in [0, 1, 2] {
            for s in 0..<(z == 2 ? 2 : capacity(z, r)) {
                let want = wants[k % wants.count]; k += 1
                // 場上不放「只能後台」的字，後台不放「只能場上」的字；費用盡量貼近 want
                let ok = pool.filter { !used.contains($0.term) && $0.term.count <= 8
                    && (z == 2 || WWPost($0.term) != (z == 0 ? .back : .field)) }
                guard let w = ok.min(by: { (abs($0.level - want), $0.term) < (abs($1.level - want), $1.term) }) else { break }
                used.insert(w.term)
                recruited.append(w.term)
                spots[w.term] = z * 10 + s
                copies[w.term] = s % 2 == 0 ? r.starCopies[1] : r.starCopies[0]
                undrawn.remove(w.term)
            }
        }
    }
}
#endif
