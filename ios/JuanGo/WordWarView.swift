import SwiftData
import SwiftUI

/// 字庫戰爭（開發中，只在 Debug 版出現）。直向：上方狀態與關卡、中間戰場、下方商店。
struct WordWarView: View {
    @State private var run: WordWarRun? = Self.load()
    @State private var asking: Asking?
    @State private var frames: [WWDrop: CGRect] = [:]
    @State private var boardOrigin = CGPoint.zero
    @State private var merge: Merge?
    @State private var clock: ServerClock?
    @State private var clockFailed = false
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
    @Environment(\.dismiss) private var dismiss

    static var rules: WWRules { WWBalance.pack?.rules ?? builtInRules }
    private static let builtInRules: WWRules = {
        let url = Bundle.main.url(forResource: "wordwar_rules", withExtension: "json")!
        return try! JSONDecoder().decode(WWRules.self, from: Data(contentsOf: url))
    }()
    private var r: WWRules { Self.rules }
    private static let file = URL.applicationSupportDirectory.appending(path: "wordwar_run3.json")
    private static func load() -> WordWarRun? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(WordWarRun.self, from: $0) }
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
        if clock == nil { clockFailed = true } else { rollSeason() }
    }
    /// 驗證過才會用到
    private var season: Season { Season(clock?.now ?? .distantPast) }

    private var clockCheck: some View {
        VStack(spacing: 16) {
            if clockFailed {
                Text("連不上伺服器，無法確認時間").font(.app(.headline))
                Button("重試") { Task { await verifyClock() } }.buttonStyle(.borderedProminent).font(.app(.headline))
            } else {
                ProgressView()
                Text("正在確認伺服器時間").font(.app(.subheadline)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 換季：關卡進度歸零、進行中的局作廢（圖鑑和答題紀錄保留）。第一次只記下目前這季
    private func rollSeason() {
        guard clock != nil else { return }
        let now = season.key, old = UserDefaults.standard.string(forKey: "wordwar.season")
        guard old != now else { return }
        UserDefaults.standard.set(now, forKey: "wordwar.season")
        if old?.contains("-T") == true {
            // 換季退三個大階，從那一階第一關開始
            let all = WWStage.all, tier = all[min(progress, all.count - 1)].tier
            progress = all.firstIndex { $0.tier == max(1, tier - 3) } ?? 0
            run = nil; replay = nil; save()
        }
    }

    private func save() {
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        if let run { try? JSONEncoder().encode(run).write(to: Self.file, options: .atomic) }
        else { try? FileManager.default.removeItem(at: Self.file) }
    }

    /// 升星演出：新卡（和之前的重複卡）先在備戰席出現，再飛進本尊
    private struct Merge {
        var term: String, oldStar: Int
        var from: [Int]            // 備戰席的格子
        var flying = false, burst = false
    }

    private func playMerge(_ term: String, oldStar: Int, spares: Int) {
        guard let x = run else { return }
        let empty = (0..<WordWarRun.benchSlots).filter { x.occupant(2, $0) == nil }
        let from = Array(empty.prefix(spares + 1))
        merge = Merge(term: term, oldStar: oldStar, from: from)
        Task {
            try? await Task.sleep(for: .milliseconds(900))   // 等題目面板收掉、看得到備戰席
            withAnimation(.easeIn(duration: 0.4)) { merge?.flying = true }
            try? await Task.sleep(for: .milliseconds(400))
            withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { merge?.burst = true }
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation(.snappy) { merge = nil }
        }
    }

    @ViewBuilder private func mergeGhosts(_ x: WordWarRun) -> some View {
        if let m = merge, !m.burst, let w = x.word(m.term), let z = x.spots[m.term], let to = frames[.slot(z / 10, z % 10)] {
            ForEach(m.from, id: \.self) { s in
                if let start = frames[.slot(2, s)] {
                    let at = m.flying ? to : start
                    WWUnitToken(unit: WWUnit(word: w, star: m.oldStar), minHeight: start.height)
                        .frame(width: start.width, height: start.height)
                        .scaleEffect(m.flying ? 0.6 : 1)
                        .position(x: at.midX - boardOrigin.x, y: at.midY - boardOrigin.y)
                        .transition(.scale.combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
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
            } else if let replay {
                WWReplayView(team: replay.team, foes: replay.foes, back: replay.back, result: replay.result, run: replay.run, title: replay.title, affixes: replay.affixes, rules: r) { self.replay = nil }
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
        .task {
            // 先查更新再放行（查不到就照現有數值玩）
            guard clock == nil else { return }
            update = await WWUpdate.check()
            await verifyClock()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themedBackground(insetsScrollContent: false)
        .navigationTitle("字庫戰爭")
        .navigationBarTitleDisplayMode(run == nil && replay == nil && clock != nil ? .large : .inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { Button("離開", systemImage: "xmark") { dismiss() } }
            if run != nil && clock != nil { ToolbarItem(placement: .topBarTrailing) { Button("放棄") { quitting = true } } }
        }
        .appAlert("放棄這一局？", isPresented: $quitting) {
            Button("放棄", role: .destructive) { run = nil; replay = nil; save() }
            Button("取消", role: .cancel) {}
        }
        .sheet(item: $asking) { question($0).interactiveDismissDisabled() }
        .sheet(item: $quiz) { q in
            if let e = Dictionary_.lookup(q.term) {
                SpellingQuestion(word: Word(entry: e), listen: false) { q.finish($0 != .again); quiz = nil }
                    .padding(.horizontal).environment(\.quietWhenRight, true).interactiveDismissDisabled()
            }
        }
    }

    // 版面比照單字對戰首頁：大標題、清單分區
    private var start: some View {
        let all = WWStage.all, next = all[min(progress, all.count - 1)]
        let tier = all.indices.filter { all[$0].tier == next.tier }
        let done = tier.filter { $0 < progress }.count
        return List { Group {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text(progress < all.count ? next.title : "全部通過").font(.app(size: 44, .bold)).monospacedDigit()
                    ProgressView(value: Double(done), total: Double(tier.count)).tint(Color.themeAccent)
                    Text("J\(next.tier) 還剩 \(tier.count - done) 關・已通過 \(progress) 關")
                        .font(.app(.caption)).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                Button { allowStart { newRun(min(progress, all.count - 1)) } } label: { Label("開始闖關", pulso: "bolt.fill") }
                    .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
                    .disabled(starting)
                    .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                NavigationLink { WWBoard() } label: { Label("賽季排行", pulso: "list.number") }
            } header: {
                Text("\(season.name) 闖關")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("本季到 \(season.lastDay)，換季後退三個大階。")
                    Text(ProStore.shared.isPro ? "GOs PRO 不限場次。" : "免費版每天 1 場，升級 Pro 不限。")
                }
            }
            Section("牌庫") {
                NavigationLink { WWDex() } label: { Label("單字圖鑑", systemImage: "book.closed.fill") }
                Toggle(isOn: $reviewDeck) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("個人複習牌庫")
                            Text("待複習、答錯過的字優先").font(.app(.caption)).foregroundStyle(.secondary)
                        }
                    } icon: { Image(systemName: "rectangle.stack.fill") }
                }
            }
            WWStagePicker { i in allowStart { newRun(i) } }
                .disabled(starting)
        }.listRowBackground(Color.cardFill) }
        .font(.app(.body))
        .scrollContentBackground(.hidden)
        .appAlert("沒辦法開始", isPresented: Binding(get: { startError != nil }, set: { if !$0 { startError = nil } })) {
            Button("好", role: .cancel) {}
        } message: { Text(startError ?? "") }
        .sheet(isPresented: $paywall) { ProPaywall() }
    }

    /// 免費版開新局要向伺服器拿今天的場次（supabase/35_字庫戰爭.sql）；接著玩舊的局不算
    private func allowStart(_ go: @escaping () -> Void) {
        rollSeason()
        if season.closing { startError = "本季即將結算，00:00 後再開新局"; return }
        if ProStore.shared.isPro { return go() }
        guard Cloud.shared.signedIn else { startError = "請先登入，才能開每天的免費場"; return }
        starting = true
        Task {
            defer { starting = false }
            do {
                struct Reply: Decodable { var ok: Bool }
                let data = try await Cloud.shared.rpc("wordwar_start", timeout: 10)
                if try JSONDecoder().decode(Reply.self, from: data).ok { go() } else { paywall = true }
            } catch {
                startError = "連不上伺服器，請稍後再試"
            }
        }
    }

    private func newRun(_ i: Int) {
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
        new.deal(r)
        run = new; save()
        briefing = !(new.affixes ?? []).isEmpty
    }

    @State private var gearDrag: (index: Int, item: WWItem, at: CGPoint)?
    @State private var update: ContentPatch.Offer?   // 有新版：下載完才能玩
    @State private var briefing = false   // 開局詞條視窗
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
        if r.nodes[x.node] == "encounter" && x.visited != x.node { return "event-\(x.node)" }
        return nil
    }

    private func choicePage(_ x: WordWarRun) -> some View {
        let key = pending(x) ?? ""
        let event = x.picksLeft == 0 && x.box == nil
        let title = x.picksLeft > 0 ? "選投資策略・還要選 \(x.picksLeft) 個" : x.box != nil ? "裝備箱 3 選 1" : "遭遇事件"
        return VStack(spacing: 12) {
            Text(title).font(.app(.headline))
            if x.picksLeft > 0 {
                // 固定的三個：照字庫旋轉，同一局不會每次重算就換；刷新換下一組
                let all = WWStrategy.allCases.filter { !x.took($0) }
                let start = x.pool.first.map { $0.term.unicodeScalars.reduce(0) { $0 + Int($1.value) } } ?? 0
                ForEach(0..<3, id: \.self) { k in
                    let s = all[(start + k + (x.rerolled == key ? 3 : 0)) % all.count]
                    WWOption(text: s.title) { act { $0.choose(s, rules: r) } }
                }
            } else if let box = x.box {
                ForEach(box, id: \.self) { i in
                    WWOption(text: "\(i.name)：\(i.effect)") { act { $0.take(i) } }
                }
                if x.node == 8 { WWOption(text: "回復生命：不拿裝備") { act { $0.take(nil) } } }
            } else {
                WWEncounter(run: x, act: act, quiz: startQuiz, rules: r)
            }
            HStack(spacing: 12) {
                tool("arrow.clockwise", "刷新一次", off: x.rerolled == key) {
                    act {
                        $0.rerolled = key
                        if $0.box != nil && $0.picksLeft == 0 { $0.offerBox(from: WWItem.normal) }
                    }
                }
                if event { tool("forward.fill", "略過", off: false) { act { $0.skipEncounter() } } }
            }
        }
        .padding(.horizontal, 20).padding(.bottom, 12)
        .safeAreaInset(edge: .top) { hud(x).padding(.horizontal, 20).padding(.vertical, 8) }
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
            hud(x)
            track(x)
            if x.cleared == nil {
                VStack(spacing: 2) {
                    Text(nodeTitle(x)).font(.app(.subheadline, .bold))
                    ForEach(affixLines(x), id: \.self) { Text($0).font(.app(.caption2)).foregroundStyle(.orange) }
                }
                .multilineTextAlignment(.center)
            }
            if let cleared = x.cleared {
                Spacer()
                Text(cleared ? "通關！" : "挑戰失敗").font(.app(size: 40, .bold)).foregroundStyle(cleared ? Color.themeAccent : .red)
                Spacer()
                let grade = WWStage.grade(health: x.health, cleared: cleared)
                Text("評級 \(grade.name)").font(.app(size: 56, .bold)).foregroundStyle(cleared ? Color.themeAccent : .red)
                if cleared, let i = x.stage {
                    let next = WWStage.unlocked(after: i, steps: grade.steps)
                    Text(next < WWStage.all.count ? "前進到 \(WWStage.all[next].title)" : "全部通過").font(.app(.headline))
                }
                Spacer()
                bigButton("回開始畫面") {
                    if cleared, let i = x.stage { progress = max(progress, WWStage.unlocked(after: i, steps: grade.steps)) }
                    run = nil; save()
                }
            } else {
                // 戰場拿剩下的高度，格子跟著縮放；放不下時會頂到導覽列下面
                GeometryReader { g in
                    field(x, slot: max(30, min(70, (g.size.height - 200) / (x.capacity(1, r) > 4 ? 5 : 4))))
                }
                shop(x)
            }
        }
        .padding(.horizontal, 12).padding(.bottom, 8)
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
        // 進到新節點時全螢幕過場
        .overlay { if let banner { WWNodeSplash(title: banner).transition(.opacity) } }
        .task(id: x.node) {
            guard x.cleared == nil, !briefing else { return }
            await announce(x)
        }
        .onChange(of: briefing) { _, on in if !on { Task { await announce(x) } } }
        .appAlert("開局詞條", isPresented: $briefing) {
            Button("開始") {}
        } message: { Text(affixLines(x).joined(separator: "\n")) }
    }

    private func announce(_ x: WordWarRun) async {
        withAnimation(.snappy) { banner = nodeTitle(x) }
        try? await Task.sleep(for: .seconds(1.8))
        withAnimation(.easeOut(duration: 0.3)) { banner = nil }
    }

    /// 「J1-3・位面一 第 2／5 節點・戰鬥」
    private func nodeTitle(_ x: WordWarRun) -> String {
        let plane = x.node < 5 ? 0..<5 : x.node < 9 ? 5..<9 : 9..<13
        let kind = ["reward": "獎勵關", "battle": "戰鬥", "encounter": "遭遇事件"][r.nodes[x.node], default: ""]
        let stage = x.stage.map { WWStage.at($0).title + "・" } ?? ""
        return "\(stage)位面 \(x.node < 5 ? 1 : x.node < 9 ? 2 : 3) 第 \(x.node - plane.lowerBound + 1)／\(plane.count) 節點・\(kind)"
    }

    private func affixLines(_ x: WordWarRun) -> [String] {
        (x.affixes ?? []).map { a in
            a == .picky ? a.title + (x.resist.map { "（\(WWStyle.name($0))詞）" } ?? "") : a.title
        }
    }

    private func hud(_ x: WordWarRun) -> some View {
        HStack {
            Label("\(x.health)", systemImage: "heart.fill").foregroundStyle(.pink)
            Spacer()
            Label("\(x.gold)", systemImage: "dollarsign.circle.fill").foregroundStyle(.orange)
            Text("利息 +\(r.interest(on: x.gold))").font(.app(.caption)).foregroundStyle(.secondary)
            Spacer()
            Label("Lv.\(x.level)", systemImage: "storefront.fill").foregroundStyle(.cyan)
        }
        .font(.app(.headline)).monospacedDigit()
    }

    private func track(_ x: WordWarRun) -> some View {
        let plane = x.node < 5 ? 0..<5 : x.node < 9 ? 5..<9 : 9..<13
        return HStack(spacing: 6) {
            Text("位面 \(x.node < 5 ? 1 : x.node < 9 ? 2 : 3)").font(.app(.caption, .bold))
            ForEach(Array(plane), id: \.self) { i in
                Image(systemName: ["reward": "gift.fill", "battle": "bolt.fill", "encounter": "questionmark"][r.nodes[i], default: "circle"])
                    .font(.system(size: 11, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 24)
                    .foregroundStyle(i == x.node ? Color.onAccent : i < x.node ? Color.secondary : .primary)
                    .background(i == x.node ? Color.themeAccent : .cardFill, in: .rect(cornerRadius: 8))
            }
        }
        .accessibilityElement()
        .accessibilityLabel("目前第 \(x.node - plane.lowerBound + 1) 個節點，這個位面共 \(plane.count) 個")
    }

    private func field(_ x: WordWarRun, slot: CGFloat) -> some View {
        let team = x.team(r) + x.units(1, r)
        let foes = x.foes()
        return HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 10) {
                if foes.isEmpty {
                    Text(r.nodes[x.node] == "reward" ? "獎勵關" : "遭遇節點").font(.app(.headline)).foregroundStyle(.secondary)
                        .frame(height: 44)
                } else {
                    if r.nodes[x.node] == "reward" {
                        AppPopMenu {
                            AppMenuHeader("獎勵關")
                            WWMenuLine("打完 +\(WWBattle.rewardGold) 金幣", on: true)
                            WWMenuLine("打不完不扣生命", on: true)
                        } label: {
                            Label("獎勵關", systemImage: "info.circle").font(.app(.subheadline, .bold)).frame(minHeight: 32)
                        }
                    }
                    HStack(spacing: 6) {
                        ForEach(Array(foes.filter { $0.wave == 0 }.enumerated()), id: \.offset) { _, f in WWFoeToken(foe: f).frame(maxWidth: 64) }
                        if let last = foes.map(\.wave).max(), last > 0 {
                            Text("共 \(last + 1) 波").font(.app(.caption, .bold)).foregroundStyle(.secondary)
                        }
                    }
                    .frame(height: 56)
                }
                Divider().overlay(.secondary.opacity(0.3))
                zone(0, "場上", x, height: slot)
                zone(1, "後台", x, height: slot)
                zone(2, "備戰席", x, height: slot)
            }
        traits(team)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { boardOrigin = $0 }
        .overlay(alignment: .topLeading) { ZStack(alignment: .topLeading) { mergeGhosts(x) } }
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
            Text("\(title) \(x.count(z) + spare.count)／\(slots)").font(.app(.caption, .bold)).foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 4) {
                ForEach(0..<slots, id: \.self) { s in
                    ZStack {
                        if let name = x.occupant(z, s), let u = x.unit(name, r) {
                            let merging = merge?.term == name ? merge : nil
                            // 合成完成前先顯示舊星級
                            let shown = merging.map { m -> WWUnit in var old = u; if !m.burst { old.star = m.oldStar }; return old } ?? u
                            AppPopMenu(width: 190) {
                                unitMenu(u, x)
                            } label: {
                                WWUnitToken(unit: shown, minHeight: height)
                            }
                                .scaleEffect(merging?.burst == true ? 1.3 : 1)
                                .shadow(color: .orange.opacity(merging?.burst == true ? 1 : 0), radius: 14)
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
                                .overlay { Text("\(s + 1)").font(.app(.caption2)).foregroundStyle(.tertiary) }
                        }
                    }
                    .frame(height: height)
                    .overlay {
                        if (drag.map { target($0.at) == .slot(z, s) } ?? false) || (gearDrag != nil && x.occupant(z, s) != nil && unitName(at: gearDrag!.at) == x.occupant(z, s)) {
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
        WWMenuField("張數", "\(x.copies[u.name] ?? 0)")
        WWMenuField("站位", WWPost(u.name).rawValue)
        WWMenuField("裝備", "\(x.gear(u.name).count)／\(x.slots(u.name, r))")
        ForEach(Array(x.gear(u.name).enumerated()), id: \.offset) { _, i in WWMenuLine("\(i.name)：\(i.effect)", on: true) }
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
            if shopOpen {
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
            gearRow(x)
            let empty = x.count(0) == 0
            bigButton(empty ? "場上要有角色才能前進" : r.nodes[x.node] == "encounter" ? "前往下一關" : "開戰") { advance(x) }
                .disabled(empty)
        }
    }

    /// 背包裝備排在商店後面：拖到角色上裝備；點一下看效果
    private func gearRow(_ x: WordWarRun) -> some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Array(x.bag.enumerated()), id: \.offset) { k, item in
                        AppPopMenu(width: 190) {
                            AppMenuHeader(item.name)
                            WWMenuLine(item.effect, on: true)
                        } label: {
                            Label(item.name, systemImage: "backpack.fill").font(.app(.caption, .bold))
                                .padding(.horizontal, 10).frame(minHeight: 36)
                                .background(Color.cardFill, in: .capsule)
                        }
                        .buttonStyle(.plain)
                        .opacity(gearDrag?.index == k ? 0.3 : 1)
                        .highPriorityGesture(DragGesture(minimumDistance: 6, coordinateSpace: .global)
                            .onChanged { gearDrag = (k, item, $0.location) }
                            .onEnded { equip(item, at: $0.location) })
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
            // 拖動時不能裁掉，也不讓橫向捲動搶手勢
            .scrollClipDisabled()
            .scrollDisabled(x.bag.count <= 3)
            Divider().frame(height: 36)
            AppPopMenu(width: 220) {
                if let i = x.shopItem {
                    AppMenuHeader(i.name)
                    WWMenuLine(i.effect, on: true)
                    if x.gold >= i.price { AppMenuRow(title: "購買　$\(i.price)", icon: "bag", bare: true) { act { $0.buyItem(rules: r) } } }
                    else { WWMenuLine("金幣不足，要 $\(i.price)", on: false) }
                } else {
                    AppMenuHeader("這次已經買過了")
                }
            } label: {
                Label("購買裝備", systemImage: "bag.fill").font(.app(.subheadline, .bold))
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .background(Color.cardFill, in: .rect(cornerRadius: Radius.section))
            }
            .buttonStyle(.plain)
            .opacity(x.shopItem == nil ? 0.4 : 1)
        }
    }

    private func unitName(at p: CGPoint) -> String? {
        guard let x = run else { return nil }
        for (key, rect) in frames { if case let .slot(z, s) = key, rect.contains(p), s < x.capacity(z, r), let name = x.occupant(z, s) { return name } }
        return nil
    }

    private func equip(_ item: WWItem, at p: CGPoint) {
        let name = unitName(at: p)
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
            .background(tint, in: .rect(cornerRadius: Radius.section))
        }
        .buttonStyle(.plain)
        .disabled(blocked)
        .opacity(blocked ? 0.4 : 1)
    }

    private func tool(_ icon: String, _ text: String, off: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(text, systemImage: icon).font(.app(.subheadline, .bold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.cardFill, in: .rect(cornerRadius: Radius.section))
        }
        .buttonStyle(.plain)
        .disabled(off)
        .opacity(off ? 0.4 : 1)
    }

    private func advance(_ x: WordWarRun) {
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
        var type = types[0]
        act { type = $0.pickType(o.term, from: types) }
        asked = .now
        asking = Asking(offer: o, type: type)
    }

    /// 沿用 App 的題目畫面
    @ViewBuilder private func question(_ a: Asking) -> some View {
        if let e = Dictionary_.lookup(a.offer.term) {
            let word = Word(entry: e)
            let finish: (Bool) -> Void = { right in
                let before = run.map { (star: $0.stars($0.copies[a.offer.term] ?? 0, r), spares: $0.spares(a.offer.term, r)) }
                let quick = Date.now.timeIntervalSince(asked) <= WWBalance.v("bountySeconds")
                act {
                    $0.answer(a.offer, right: right, rules: r)
                    if right && quick && $0.took(.bounty) { $0.gold += Int(Double(r.cards[a.offer.cost - 1].price) * WWBalance.v("bountyRefund")) }
                }
                if let before, before.star > 0, let x = run, x.stars(x.copies[a.offer.term] ?? 0, r) > before.star {
                    playMerge(a.offer.term, oldStar: before.star, spares: before.spares)
                }
                let star = run.map { $0.stars($0.copies[a.offer.term] ?? 0, r) } ?? 0
                WWRecord.update(a.offer.term) { if right { $0.right += 1; $0.star = max($0.star, star) } else { $0.wrong += 1 } }
                if !right { WWRecord.mistake(a.offer.term, in: ctx) }
                asking = nil
            }
            Group {
                switch a.type {
                case 0: ChoiceQuestion(word: word, type: .enToZh) { finish($0 == .good) }
                case 1: ChoiceQuestion(word: word, type: .zhToEn) { finish($0 == .good) }
                case 2: ChoiceQuestion(word: word, type: .cloze) { finish($0 == .good) }
                // 專家：用提示不算對
                default: SpellingQuestion(word: word, listen: false) { finish(a.offer.difficulty == 3 ? $0 == .good : $0 != .again) }
                }
            }
            .padding(.horizontal)
            .environment(\.quietWhenRight, true)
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
            Text(label).foregroundStyle(.secondary)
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
            Text(pos).font(.system(size: 10, weight: .bold))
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
        .background(WWStyle.cost(unit.level ?? 1), in: .rect(cornerRadius: Radius.section))
        .modifier(WWHealthFrame(ratio: hp.map { $0 / unit.hp }))
        .opacity((hp ?? 1) <= 0 ? 0.25 : 1)
    }
}

struct WWFoeToken: View {
    var foe: WWUnit
    var hp: Double?
    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: foe.name == "魔王" ? "crown.fill" : "ant.fill").font(.system(size: foe.name == "魔王" ? 22 : 16))
            // ↓ 打了延後、↑ 打了提前
            if let weak = foe.weak, let eager = foe.eager {
                Text("↓\(weak) ↑\(eager)").font(.system(size: 10, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityLabel("怕\(WWStyle.name(weak))詞，\(WWStyle.name(eager))詞會讓它提前")
            }
        }
            .frame(maxWidth: .infinity, minHeight: 56)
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
    @State private var hp: [Double] = []
    @State private var step = 0
    @State private var showResult = false   // 最後一下播完停一下才換結算
    @State private var inserted = -1   // 插隊的人已經插進行動條的那一步
    @State private var fast = false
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
                    Button(fast ? "2×" : "1×") { fast.toggle() }.buttonStyle(.bordered)
                    Button("跳過") { finish() }.buttonStyle(.bordered)
                    Button("詳情") { paused = true }.buttonStyle(.bordered)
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

    /// 有魔王看魔王血量，沒有就數打倒幾個
    private var progress: some View {
        let boss = foes.indices.first { foes[$0].name == "魔王" }
        let killed = foes.indices.filter { now(team.count + $0) <= 0 }.count
        let value: Double = if let boss { 1 - max(0, now(team.count + boss)) / foes[boss].hp }
                            else { Double(killed) / Double(max(1, foes.count)) }
        let label = "\(boss != nil ? "魔王" : "進度") \(Int(min(1, max(0, value)) * 100))%"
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
            List { Group {
                Section(title) {
                    LabeledContent("生命", value: "\(run.health)")
                    LabeledContent("金幣", value: "\(run.gold)")
                    LabeledContent("商店等級", value: "Lv.\(run.level)")
                    ForEach(affixes, id: \.self) { Text($0).foregroundStyle(.orange) }
                }
                lineup("場上", team)
                if !back.isEmpty { lineup("後台", back) }
                if !result.traits.isEmpty {
                    Section("羈絆") {
                        ForEach(result.traits, id: \.pos) { t in
                            let n = (team + back).filter { $0.counts(t.pos) }.count
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(t.name) \(n)").foregroundStyle(WWStyle.color(t.pos)).font(.app(.headline))
                                Text(WWStyle.effects(t.pos)[min(3, max(1, n / 2)) - 1]).font(.app(.caption)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section("傷害分布") { ranking }
                Section("敵人") {
                    ForEach(foes.indices.filter { foes[$0].wave == wave }, id: \.self) { i in
                        let f = foes[i]
                        LabeledContent("\(f.name)　\(Int(max(0, now(team.count + i))))／\(Int(f.hp))",
                                       value: f.weak.map { "怕\(WWStyle.name($0))詞・\(WWStyle.name(f.eager ?? ""))詞提前" } ?? "")
                            .monospacedDigit()
                    }
                }
                if let s = run.strategies, !s.isEmpty {
                    Section("投資策略") { ForEach(s, id: \.self) { Text($0.title) } }
                }
            }.listRowBackground(Color.cardFill) }
            .font(.app(.body))
            .navigationTitle("戰鬥暫停")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("繼續") { paused = false } } }
        }
    }

    private func lineup(_ name: String, _ units: [WWUnit]) -> some View {
        Section(name) {
            ForEach(Array(units.enumerated()), id: \.offset) { _, u in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(u.name).font(.app(.headline))
                        Text(String(repeating: "★", count: u.star)).font(.caption).foregroundStyle(.orange)
                        Spacer()
                        Text("\(WWStyle.name(u.pos))詞" + (u.extra ?? []).map { "＋\(WWStyle.name($0))" }.joined() + (u.puller == true ? "・拉條手" : "")).foregroundStyle(WWStyle.color(u.pos))
                    }
                    Text("攻 \(Int(u.atk))　血 \(Int(u.hp))　速 \(Int(u.spd))").font(.app(.caption)).foregroundStyle(.secondary).monospacedDigit()
                    let gear = run.gear(u.name)
                    if !gear.isEmpty { Text("裝備：" + gear.map(\.name).joined(separator: "、")).font(.app(.caption)) }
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
                        Text(result.healthChange == 0 ? "生命不變" : String(format: "%+d", result.healthChange)).font(.app(.caption)).foregroundStyle(.secondary)
                    }
                    VStack(spacing: 2) {
                        Text("Lv.\(result.level)").font(.app(.title, .bold)).foregroundStyle(.cyan)
                        Text("商店等級").font(.app(.caption)).foregroundStyle(.secondary)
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
            Text("傷害排行").font(.app(.caption, .bold)).foregroundStyle(.secondary)
            ForEach(rows.sorted { total[$0] > total[$1] }, id: \.self) { i in
                HStack(spacing: 8) {
                    Text(fighter(i).name).lineLimit(1).frame(width: 90, alignment: .leading)
                    GeometryReader { g in
                        Capsule().fill(color(of: i)).frame(width: g.size.width * Double(total[i]) / Double(top))
                    }
                    .frame(height: 6)
                    Text("\(total[i])").monospacedDigit().frame(width: 64, alignment: .trailing)
                    Text("\(total[i] * 100 / max(1, rows.reduce(0) { $0 + total[$1] }))%").monospacedDigit().foregroundStyle(.secondary).frame(width: 36, alignment: .trailing)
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
                            WWDamageNumber(damage: n.damage, color: n.color, crit: n.crit, lucky: n.lucky, delay: n.delay)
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
    @State private var landed = false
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
            .opacity(landed ? 1 : 0)
            .onAppear {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.62).delay(delay)) { landed = true }
            }
    }
}
