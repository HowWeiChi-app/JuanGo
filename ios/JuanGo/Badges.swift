import SwiftUI

// 成就徽章。圖在 badges.json（tools/badges/build.py 產生，和 Android 共用）：100×100 的格子，
// 每一層是 [填色, 線色, 線寬, 路徑]，路徑只有絕對座標的 M L C Z。

struct BadgeKind: Identifiable {
    let id: String
    let title: String
    /// 點徽章時顯示的說明：這枚怎麼算
    let note: String
    /// 數字後面的單位：個單字、天、次；窄的地方只寫第一個字
    let unit: String
    var shortUnit: String { String(unit.prefix(1)) }
    let tiers: [Int]
    /// 不分等級的徽章（火星贊助者、活動徽章）固定用第幾級的外框；背面寫 `back`，不寫數字
    var look: Int? = nil
    var back = ""
    /// 活動徽章的圖和慶祝畫面是伺服器傳來的；其他徽章照 id 從 badges.json 找
    var face: BadgeArt.Face? = nil
    var party: Party? = nil
    /// 開跑了、還沒拿到的活動是 false：顯示灰色圖示，活動結束（ended）後還在
    var got = true, ended = false

    /// 拿到活動徽章時的慶祝畫面，後台設定的；沒有就安靜地發
    struct Party {
        let title: String, sub: String, confetti: [UInt32], enter: String, turns: Double
        /// 換了就再播一次（後台按「先發給自己」）
        let rev: String
    }
    func next(for value: Int) -> Int { tiers.first { $0 > value } ?? tiers.last! }
    func earned(for value: Int) -> Int { tiers.filter { value >= $0 }.count }

    /// 前四枚是練習結束頁顯示的
    static let all: [BadgeKind] = [
        .init(id: "streak", title: "連續天數", note: "連續練習的天數", unit: "天", tiers: [3, 7, 30, 100, 365]),
        .init(id: "imported", title: "匯入單字", note: "字庫裡的單字數", unit: "個單字", tiers: [100, 500, 1000, 3000, 6000]),
        .init(id: "learned", title: "學過單字", note: "至少答對過一次的單字數", unit: "個單字", tiers: [100, 500, 1000, 3000, 6000]),
        .init(id: "mastered", title: "學會單字", note: "達到「精通」的單字數", unit: "個單字", tiers: [10, 50, 200, 1000, 3000]),
        .init(id: "days", title: "學習天數", note: "有練習的天數，不必連續", unit: "天", tiers: [7, 30, 100, 200, 365]),
        .init(id: "best", title: "單日最多", note: "一天內練習最多的單字數", unit: "個單字", tiers: [20, 50, 100, 200, 300]),
        .init(id: "reviews", title: "累積作答", note: "所有練習的作答次數", unit: "次", tiers: [100, 1000, 5000, 10000, 30000]),
        .init(id: "favorites", title: "喜歡單字", note: "按過愛心的單字數", unit: "個單字", tiers: [10, 50, 100, 200, 500]),
        .init(id: "night", title: "夜貓子", note: "晚上 10 點到凌晨 4 點練習的天數", unit: "天", tiers: [3, 10, 30, 60, 100]),
        .init(id: "early", title: "早起鳥", note: "早上 5 點到 8 點練習的天數", unit: "天", tiers: [3, 10, 30, 60, 100]),
        .init(id: "perfect", title: "全對日", note: "練習至少 10 個單字且全部答「會」的天數", unit: "天", tiers: [1, 5, 20, 50, 100]),
        .init(id: "weekend", title: "週末練習", note: "週六、週日有練習的天數", unit: "天", tiers: [4, 12, 26, 52, 104]),
    ]

    /// 火星贊助者：贊助過才出現，沒贊助的人在任何地方都看不到，總數也不算它；不和學習成就比等級，所以不進 `all`
    static let mars = BadgeKind(id: "mars", title: "火星贊助者", note: "感謝您贊助捲字", unit: "", tiers: [1], look: 3, back: "火星")

    /// 畫面上看得到的全部徽章。活動徽章在活動開始後才出現，和火星贊助者一樣不進 `all`
    @MainActor static var visible: [BadgeKind] { all + EventBadges.shared.shown + (ProStore.shared.supporter ? [mars] : []) }

    static func value(_ id: String, stats: Stats) -> Int {
        if id == mars.id { return 1 }
        if id.hasPrefix(EventBadges.prefix) { return EventBadges.shared.shown.contains { $0.id == id && $0.got } ? 1 : 0 }
        // 開發者選項的示範
        let dev = ProStore.shared
        if dev.dev(.badgesNone) { return 0 }
        if let i = all.firstIndex(where: { $0.id == id }) {
            if dev.dev(.badgesMixed) { return all[i].tiers[i % 5] }
            if dev.dev(.badgesTop) { return all[i].tiers.last! }
        }
        return switch id {
        case "streak": stats.streak
        case "imported": stats.words.count
        case "learned": stats.learnedTotal
        case "mastered": stats.masteredTotal
        case "days": stats.activeDays.count
        case "best": stats.habits.best
        case "reviews": stats.logs.count
        case "favorites": stats.favorites
        case "night": stats.habits.night
        case "early": stats.habits.early
        case "perfect": stats.habits.perfect
        case "weekend": stats.habits.weekend
        default: 0
        }
    }

    /// 限時動態圖放的四枚：等級最高的優先，同級照原本順序
    static func best(_ count: Int, stats: Stats) -> [BadgeKind] {
        let ranked = all.enumerated().sorted {
            let a = $0.element.earned(for: value($0.element.id, stats: stats)), b = $1.element.earned(for: value($1.element.id, stats: stats))
            return a != b ? a > b : $0.offset < $1.offset
        }
        return ranked.prefix(count).map(\.element)
    }
}

/// 從練習紀錄的日期算出來的習慣（夜貓子、早起鳥…）
struct Habits {
    var best = 0, night = 0, early = 0, perfect = 0, weekend = 0

    init() {}
    init(_ logs: [ReviewLog], perDay: [Date: Int], calendar cal: Calendar = .current) {
        var night = Set<Date>(), early = Set<Date>(), missed = Set<Date>()
        for l in logs {
            let day = cal.startOfDay(for: l.date), hour = cal.component(.hour, from: l.date)
            // 過了午夜還在練，算前一天晚上
            if hour >= 22 { night.insert(day) } else if hour < 4 { night.insert(cal.date(byAdding: .day, value: -1, to: day)!) }
            if (5..<8).contains(hour) { early.insert(day) }
            if l.result != 2 { missed.insert(day) }
        }
        best = perDay.values.max() ?? 0
        self.night = night.count
        self.early = early.count
        perfect = perDay.filter { $0.value >= 10 && !missed.contains($0.key) }.count
        weekend = perDay.keys.filter { cal.isDateInWeekend($0) }.count
    }
}

// MARK: - 圖

enum BadgeArt {
    struct Layer { let fill: Paint?, stroke: Paint?, width: CGFloat, path: Path }
    enum Paint {
        case metal, light, dark
        case hex(UInt32)
        init?(_ s: String) {
            switch s {
            case "": return nil
            case "m": self = .metal
            case "l": self = .light
            case "d": self = .dark
            default: self = .hex(UInt32(s.dropFirst(), radix: 16) ?? 0)
            }
        }
    }
    struct Face { let color: UInt32, art: [Layer] }
    struct Book { let metal: [[UInt32]], frames: [[Layer]], tops: [[Layer]], faces: [String: Face], disc: Path, center: CGPoint }

    static let book: Book = {
        guard let url = Bundle.main.url(forResource: "badges", withExtension: "json"), let data = try? Data(contentsOf: url),
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { fatalError("badges.json 讀不到") }
        let f = (j["face"] as? [NSNumber] ?? []).map { CGFloat($0.doubleValue) }
        return Book(metal: (j["metal"] as? [[Any]] ?? []).map { $0.map(hex) },
                    frames: (j["frames"] as? [Any] ?? []).map(layers), tops: (j["tops"] as? [Any] ?? []).map(layers),
                    faces: (j["faces"] as? [String: [String: Any]] ?? [:]).mapValues { Face(color: hex($0["color"] ?? ""), art: layers($0["art"])) },
                    disc: Path(ellipseIn: CGRect(x: f[0] - f[2], y: f[1] - f[2], width: f[2] * 2, height: f[2] * 2)),
                    center: CGPoint(x: f[0], y: f[1]))
    }()

    static func hex(_ s: Any?) -> UInt32 { UInt32((s as? String ?? "").dropFirst(), radix: 16) ?? 0 }
    /// 格式不對的圖層略過：活動徽章的圖是網路來的
    static func layers(_ a: Any?) -> [Layer] {
        (a as? [Any] ?? []).compactMap { l in
            guard let l = l as? [Any], l.count == 4, let fill = l[0] as? String, let stroke = l[1] as? String, let width = l[2] as? NSNumber, let d = l[3] as? String else { return nil }
            return Layer(fill: Paint(fill), stroke: Paint(stroke), width: CGFloat(width.doubleValue), path: path(d))
        }
    }

    private static func path(_ d: String) -> Path {
        var p = Path(), op: Character = "M", num = "", v: [CGFloat] = []
        func push() { if let x = Double(num) { v.append(x) }; num = "" }
        func flush() {
            push()
            switch op {
            case "M": if v.count >= 2 { p.move(to: CGPoint(x: v[0], y: v[1])) }
            case "L": if v.count >= 2 { p.addLine(to: CGPoint(x: v[0], y: v[1])) }
            case "C": if v.count >= 6 { p.addCurve(to: CGPoint(x: v[4], y: v[5]), control1: CGPoint(x: v[0], y: v[1]), control2: CGPoint(x: v[2], y: v[3])) }
            default: break
            }
            v = []
        }
        for c in d {
            switch c {
            case "M", "L", "C": flush(); op = c
            case "Z": flush(); p.closeSubpath(); op = "Z"
            case " ": push()
            default: num.append(c)
            }
        }
        flush()
        return p
    }
}

/// 徽章的一面。tier 0 是還沒拿到：同一張圖只留淡淡的輪廓
private struct MedalSide: View {
    let kind: BadgeKind
    let tier: Int
    let size: CGFloat
    var back = false

    /// 背面的字最多寬 50（圓內徑 58）：中文算一個字寬，英文數字算 0.6。後台可以寫 4 個中文字
    private static func backSize(_ s: String) -> CGFloat {
        min(20, 50 / max(1, s.unicodeScalars.reduce(0) { $0 + ($1.isASCII ? 0.6 : 1) }))
    }

    var body: some View {
        let goal = kind.look == nil ? String(kind.tiers[max(tier, 1) - 1]) : kind.back
        let level = kind.look ?? tier
        // 畫布的閉包不在主執行緒，字體先取好
        let digits = Font.app(size: kind.look != nil ? Self.backSize(goal) : [30, 30, 30, 24, 19, 15][min(goal.count, 5)], .bold)
        Canvas { ctx, _ in
            let book = BadgeArt.book
            guard let face = kind.face ?? book.faces[kind.id] else { return }
            // 皇冠、緞帶和陰影會稍微超出 100×100，縮一點才不會被切掉
            ctx.scaleBy(x: size / 106, y: size / 106)
            ctx.translateBy(x: 2, y: 2.5)
            let ink = Color(hex: 0x2B2024)
            let metal = book.metal[min(max(level, 1), 5) - 1]
            func color(_ p: BadgeArt.Paint) -> Color {
                switch p {
                case .metal: Color(hex: metal[0])
                case .light: Color(hex: metal[1])
                case .dark: Color(hex: metal[2])
                case .hex(let h): Color(hex: h)
                }
            }
            func pen(_ w: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round) }
            func draw(_ layers: [BadgeArt.Layer]) {
                for l in layers {
                    if let f = l.fill { ctx.fill(l.path, with: .color(color(f))) }
                    if let s = l.stroke { ctx.stroke(l.path, with: .color(color(s)), style: pen(l.width)) }
                }
            }
            func number(_ c: Color) {
                ctx.draw(Text(verbatim: goal).font(digits).foregroundStyle(c), at: book.center)
            }
            guard tier > 0 else {
                let line = Color.secondary
                ctx.fill(book.frames[0][0].path, with: .color(line.opacity(0.10)))
                ctx.stroke(book.frames[0][0].path, with: .color(line.opacity(0.45)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, dash: [6, 6]))
                if back { number(line); return }
                for l in face.art where l.stroke != nil {
                    if l.fill != nil { ctx.fill(l.path, with: .color(line.opacity(0.14))) }
                    ctx.stroke(l.path, with: .color(line.opacity(0.55)), style: pen(min(l.width, 2.4)))
                }
                return
            }
            let frame = book.frames[min(level, 5) - 1], tops = book.tops[min(level, 5) - 1]
            ctx.drawLayer { shadow in
                shadow.translateBy(x: 2.6, y: 3.4)
                for l in frame + tops where l.fill != nil && l.stroke != nil {
                    shadow.fill(l.path, with: .color(.inkShadow))
                    shadow.stroke(l.path, with: .color(.inkShadow), style: pen(l.width))
                }
            }
            draw(frame)
            ctx.fill(book.disc, with: .color(back ? Color(hex: metal[1]) : Color(hex: face.color)))
            if back { number(ink) } else { draw(face.art) }
            ctx.stroke(book.disc, with: .color(ink), style: pen(3))
            draw(tops)
        }
        .frame(width: size, height: size)
    }
}

/// 轉到背面時換成刻著數字的那面
private struct SpinningMedal: View, Animatable {
    let kind: BadgeKind
    let tier: Int
    let size: CGFloat
    var angle: Double
    var animatableData: Double { get { angle } set { angle = newValue } }

    var body: some View {
        let back = cos(angle * .pi / 180) < 0
        MedalSide(kind: kind, tier: tier, size: size, back: back)
            .scaleEffect(x: back ? -1 : 1)   // 背面跟著轉過來，數字才不會左右相反
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
    }
}

/// 一枚徽章，點了轉一圈
struct MedalCoin: View {
    let kind: BadgeKind
    let tier: Int
    var size: CGFloat = 64
    var onTap: () -> Void = {}
    @State private var angle = 0.0

    var body: some View {
        SpinningMedal(kind: kind, tier: tier, size: size, angle: angle)
            .contentShape(Circle())
            .onTapGesture {
                LiquidHaptic.press()
                onTap()
                // 點了才轉的小圖，「減少動態效果」開著也照轉
                withAnimation(.smooth(duration: 1)) { angle += 360 }
            }
    }
}

struct BadgeMedal: View {
    let kind: BadgeKind
    let value: Int
    var size: CGFloat = 64
    var onTap: () -> Void = {}

    var body: some View {
        let tier = kind.earned(for: value)
        VStack(spacing: 4) {
            MedalCoin(kind: kind, tier: tier, size: size, onTap: onTap)
            Text(kind.title).font(.app(.caption, .semibold)).foregroundStyle(tier > 0 ? Color.primary : .textSecondary).lineLimit(1).minimumScaleFactor(0.8)
            Text(verbatim: kind.look != nil ? (tier > 0 ? "已取得" : kind.ended ? "已結束" : "尚未取得") : "\(value) / \(kind.next(for: value)) \(kind.shortUnit)").font(.app(.caption2, .semibold)).foregroundStyle(.textSecondary)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kind.look != nil ? "\(kind.title)，\(tier > 0 ? "已取得" : kind.ended ? "活動已結束" : "尚未取得")" : "\(kind.title)，\(tier > 0 ? "第 \(tier) 級（共 \(kind.tiers.count) 級）" : "還沒達成")，\(value) / \(kind.next(for: value)) \(kind.unit)")
        .accessibilityHint(kind.note)
    }
}

/// 「我的」的成就卡：左右滑看已經拿到的和活動，點標題進全部徽章的頁面
struct BadgeShelf<Share: View>: View {
    let stats: Stats
    @ViewBuilder let share: () -> Share

    var body: some View {
        let all = BadgeKind.visible
        // 正在進行、還沒拿到的活動排最前面，再來是活動徽章和火星贊助者，其餘等級高的在前；結束了沒拿到的在最後
        let running = all.filter { !$0.got && !$0.ended }, missed = all.filter { !$0.got && $0.ended }
        let earned = all.filter { $0.look != nil && $0.got }
            + BadgeKind.best(BadgeKind.all.count, stats: stats).filter { $0.earned(for: BadgeKind.value($0.id, stats: stats)) > 0 }
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                NavigationLink { BadgesPage(stats: stats) } label: {
                    HStack(spacing: 6) {
                        Text("成就").font(.app(.headline, .bold))
                        Spacer()
                        Text("已取得 \(earned.count) / \(all.count)").font(.app(.caption, .semibold)).foregroundStyle(.textSecondary)
                        LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                    }
                    .frame(minHeight: 32).contentShape(Rectangle())
                }
                .buttonStyle(.press).accessibilityHint("查看全部徽章")
                share()
            }
            .padding(.vertical, -5)   // 按鈕要 32 高才好按，但標題要和日曆、熟練階梯兩張卡片同高
            if running.isEmpty && earned.isEmpty && missed.isEmpty {
                NavigationLink { BadgesPage(stats: stats) } label: {
                    Text("尚未取得徽章，點這裡看有哪些").font(.app(.subheadline)).foregroundStyle(.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.press)
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(running + earned + missed) { k in
                            BadgeMedal(kind: k, value: BadgeKind.value(k.id, stats: stats), size: 70)
                                // 一排四枚完整的（寬螢幕放得下就多幾枚）
                                .containerRelativeFrame(.horizontal) { w, _ in w / max(4, (w / 88).rounded(.down)) }
                        }
                    }
                    .scrollTargetLayout()
                }
                // 寬度和標題對齊，滑動時不會蓋到卡片的邊框；停下來時一定是完整的徽章
                .scrollTargetBehavior(.viewAligned)
                .scrollIndicators(.hidden)
            }
        }
    }
}

/// 全部徽章：上面放大看選到的那枚（五個等級、還差多少），下面是全部，點了會轉
struct BadgesPage: View {
    let stats: Stats
    @State private var picked: String?

    private func value(_ k: BadgeKind) -> Int { BadgeKind.value(k.id, stats: stats) }

    var body: some View {
        let kind = BadgeKind.visible.first { $0.id == picked } ?? BadgeKind.best(1, stats: stats)[0]
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionBox(verticalPadding: 18) { detail(kind) }
                SectionBox(header: "全部徽章", verticalPadding: 16, horizontalPadding: 10) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: 4), spacing: 16) {
                        ForEach(BadgeKind.visible) { k in
                            BadgeMedal(kind: k, value: value(k), size: 68) { withAnimation(.snappy) { picked = k.id } }
                        }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28)
            .hingeCentered()
        }
        .navigationTitle("成就")
        .themedBackground(title: "成就")
    }

    private func detail(_ k: BadgeKind) -> some View {
        let v = value(k), tier = k.earned(for: v), top = tier >= k.tiers.count, next = k.next(for: v)
        return VStack(spacing: 10) {
            MedalCoin(kind: k, tier: tier, size: 148)
            Text(k.title).font(.app(.title2, .bold))
            Text(k.note).font(.app(.subheadline)).foregroundStyle(.textSecondary).multilineTextAlignment(.center)
            if !k.got, k.ended || !Cloud.shared.signedIn {
                Text(k.ended ? "活動已結束" : "登入並同步後才能取得").font(.app(.footnote, .semibold)).foregroundStyle(.textSecondary)
            }
            if k.look == nil { steps(k, v, tier: tier, top: top, next: next) }
        }
        .frame(maxWidth: .infinity)
    }

    /// 五個等級、離下一級還差多少
    @ViewBuilder private func steps(_ k: BadgeKind, _ v: Int, tier: Int, top: Bool, next: Int) -> some View {
            HStack(alignment: .top, spacing: 0) {
                ForEach(1...k.tiers.count, id: \.self) { t in
                    VStack(spacing: 4) {
                        MedalCoin(kind: k, tier: t, size: 46).compositingGroup().opacity(t <= tier ? 1 : 0.35)
                        Text(verbatim: "\(k.tiers[t - 1]) \(k.shortUnit)").font(.app(.caption, .semibold)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(t <= tier ? Color.primary : .textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("第 \(t) 級，\(k.tiers[t - 1]) \(k.unit)，\(t <= tier ? "已取得" : "尚未取得")")
                }
            }
            .padding(.top, 6)
            ProgressView(value: top ? 1 : Double(v) / Double(next)).tint(Color.themeAccent)
            Text(top ? "目前 \(v) \(k.unit)，已達最高級" : "目前 \(v) \(k.unit)，再 \(next - v) \(k.unit)升到第 \(tier + 1) 級")
                .font(.app(.footnote, .semibold)).foregroundStyle(.textSecondary).monospacedDigit()
    }
}

// MARK: - 活動徽章

/// 這個帳號拿到的活動徽章，和開跑了、還沒拿到的（沒登入也看得到）。名稱、圖案、條件和慶祝畫面都在後台設定，伺服器判斷誰拿得到（supabase/59_活動徽章.sql），
/// 這裡只負責畫，所以新活動不用改 App。整份存在手機上，離線也看得到；換帳號就不算。
@MainActor @Observable final class EventBadges {
    static let shared = EventBadges()
    nonisolated static let prefix = "event-"
    @ObservationIgnored private let d: UserDefaults
    /// 沒登入是空字串
    private var owner: String?
    private var badges: [BadgeKind]
    /// 這支手機播過慶祝動畫的（帳號|徽章|第幾次）。伺服器也記一份，重裝或換手機才不會再播
    private var celebrated: [String]

    init(_ d: UserDefaults = .standard) {
        self.d = d
        owner = d.string(forKey: "events.owner")
        badges = Self.parse(d.data(forKey: "events.badges") ?? Data()) ?? []
        celebrated = d.stringArray(forKey: "events.celebrated") ?? []
    }

    private var account: String { Cloud.shared.session?.userID ?? "" }
    /// 剛換帳號、還沒問到時，只留沒拿到的：別人拿到的不能帶過來
    var shown: [BadgeKind] { owner == account ? badges : badges.filter { !$0.got } }
    /// 剛拿到、還沒慶祝的
    var fresh: BadgeKind? { shown.first { $0.got && $0.party != nil && !celebrated.contains(key($0)) } }

    func key(_ k: BadgeKind) -> String { "\(owner ?? "")|\(k.id)|\(k.party?.rev ?? "")" }

    /// 每次同步完、登出、沒登入的人回到 App 時問一次；伺服器還沒開通或沒網路就下次再說
    func refresh() async {
        let user = account
        guard let data = try? await Cloud.shared.rpc("my_badges", auth: !user.isEmpty, timeout: 10), let got = Self.parse(data), user == account else { return }
        owner = user; badges = got
        d.set(user, forKey: "events.owner")
        d.set(data, forKey: "events.badges")
        // 播過了伺服器還不知道（那時沒網路）：再報一次
        for k in got where k.got && k.party != nil && celebrated.contains(key(k)) { await report(k) }
    }

    func celebrate(_ k: BadgeKind) {
        celebrated.append(key(k))
        d.set(celebrated, forKey: "events.celebrated")
        Task { await report(k) }
    }

    /// 草稿（後台按「先發給自己」）可以一直重看，不用記
    private func report(_ k: BadgeKind) async {
        guard k.party?.rev == "live" else { return }
        _ = try? await Cloud.shared.rpc("badge_played", ["p_id": k.id], timeout: 10)
    }

    /// 一枚一枚看，壞掉的略過；整份不是陣列才算失敗
    static func parse(_ data: Data) -> [BadgeKind]? {
        guard let list = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return nil }
        return list.compactMap { x in
            guard let j = x as? [String: Any], let id = j["id"] as? String, id.hasPrefix(prefix), let title = j["title"] as? String,
                  let color = j["color"] as? String, color.wholeMatch(of: /#[0-9A-Fa-f]{6}/) != nil else { return nil }
            let art = BadgeArt.layers(j["art"])
            guard !art.isEmpty, art.count == (j["art"] as? [Any])?.count else { return nil }   // 少一層就不像原本的圖，整枚略過
            var party: BadgeKind.Party?
            if let p = j["party"] as? [String: Any], let head = p["title"] as? String {
                let colors = (p["confetti"] as? [String] ?? []).map(BadgeArt.hex)
                party = .init(title: head, sub: p["sub"] as? String ?? "", confetti: colors.isEmpty ? [0xE5485D, 0xFFF8EA, 0xFFD257] : colors,
                              enter: p["enter"] as? String ?? "", turns: (p["turns"] as? NSNumber)?.doubleValue ?? 1, rev: p["rev"] as? String ?? "")
            }
            return BadgeKind(id: id, title: title, note: j["note"] as? String ?? "", unit: "", tiers: [1], look: min(max((j["look"] as? NSNumber)?.intValue ?? 3, 1), 5),
                             back: j["back"] as? String ?? "", face: .init(color: BadgeArt.hex(color), art: art), party: party,
                             got: j["earned"] as? Bool ?? true, ended: j["ended"] as? Bool ?? false)
        }
    }
}

/// 拿到活動徽章時播一次慶祝動畫。等更新導覽、提醒、練習和對戰都關掉、也不在子頁（單字詳情、課文）裡才播，不打斷人
struct EventBadgeCelebration: ViewModifier {
    @Environment(\.scenePhase) private var phase
    @State private var showing: ProPurchase?

    private struct Wait: Equatable { var badge: String?; var active: Bool }

    func body(content: Content) -> some View {
        let badges = EventBadges.shared
        content
            .task(id: Wait(badge: badges.fresh.map(badges.key), active: phase == .active)) {
                guard phase == .active, badges.fresh != nil else { return }
                // 連續兩秒沒有別的視窗才播：視窗一個關掉、下一個還沒跳出來的空檔不算
                var quiet = 0
                while quiet < 4 {
                    try? await Task.sleep(for: .milliseconds(500))
                    if Task.isCancelled { return }
                    quiet = ContentPatchPrompt.somethingPresented || TabBarSlide.shared.hidden || Tour.shared.index != nil || !AppSettings.shared.onboarded ? 0 : quiet + 1
                }
                if let k = badges.fresh { showing = ProPurchase(kind: .event, badge: k) }
            }
            .fullScreenCover(item: $showing) { p in
                ProCelebrationView(purchase: p).onAppear {
                    // 真的出現了才記，被別的視窗擋掉的話下次再播
                    if let k = p.badge { badges.celebrate(k) }
                }
            }
    }
}
