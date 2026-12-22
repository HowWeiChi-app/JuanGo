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
    /// 不分等級的徽章（火星贊助者）固定用第幾級的外框；背面寫 `back`，不寫數字
    var look: Int? = nil
    var back = ""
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

    /// 畫面上看得到的全部徽章
    @MainActor static var visible: [BadgeKind] { ProStore.shared.supporter ? all + [mars] : all }

    static func value(_ id: String, stats: Stats) -> Int {
        if id == mars.id { return 1 }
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
        func hex(_ s: Any) -> UInt32 { UInt32((s as? String ?? "").dropFirst(), radix: 16) ?? 0 }
        func layers(_ a: Any?) -> [Layer] {
            (a as? [[Any]] ?? []).map { l in
                Layer(fill: Paint(l[0] as? String ?? ""), stroke: Paint(l[1] as? String ?? ""),
                      width: CGFloat((l[2] as? NSNumber)?.doubleValue ?? 0), path: path(l[3] as? String ?? ""))
            }
        }
        let f = (j["face"] as? [NSNumber] ?? []).map { CGFloat($0.doubleValue) }
        return Book(metal: (j["metal"] as? [[Any]] ?? []).map { $0.map(hex) },
                    frames: (j["frames"] as? [Any] ?? []).map(layers), tops: (j["tops"] as? [Any] ?? []).map(layers),
                    faces: (j["faces"] as? [String: [String: Any]] ?? [:]).mapValues { Face(color: hex($0["color"] ?? ""), art: layers($0["art"])) },
                    disc: Path(ellipseIn: CGRect(x: f[0] - f[2], y: f[1] - f[2], width: f[2] * 2, height: f[2] * 2)),
                    center: CGPoint(x: f[0], y: f[1]))
    }()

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

    var body: some View {
        let goal = kind.look == nil ? String(kind.tiers[max(tier, 1) - 1]) : kind.back
        let level = kind.look ?? tier
        // 畫布的閉包不在主執行緒，字體先取好
        let digits = Font.app(size: kind.look != nil ? 20 : [30, 30, 30, 24, 19, 15][min(goal.count, 5)], .bold)
        Canvas { ctx, _ in
            let book = BadgeArt.book
            guard let face = book.faces[kind.id] else { return }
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
            Text(verbatim: kind.look != nil ? "已取得" : "\(value) / \(kind.next(for: value)) \(kind.shortUnit)").font(.app(.caption2, .semibold)).foregroundStyle(.textSecondary)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kind.look != nil ? "\(kind.title)，已取得" : "\(kind.title)，\(tier > 0 ? "第 \(tier) 級（共 \(kind.tiers.count) 級）" : "還沒達成")，\(value) / \(kind.next(for: value)) \(kind.unit)")
        .accessibilityHint(kind.note)
    }
}

/// 「我的」的成就卡：左右滑看已經拿到的，點標題進全部徽章的頁面
struct BadgeShelf<Share: View>: View {
    let stats: Stats
    @ViewBuilder let share: () -> Share

    var body: some View {
        let all = BadgeKind.visible
        // 火星贊助者排最前面，其餘等級高的在前
        let earned = all.filter { $0.look != nil }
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
            if earned.isEmpty {
                NavigationLink { BadgesPage(stats: stats) } label: {
                    Text("尚未取得徽章，點這裡看有哪些").font(.app(.subheadline)).foregroundStyle(.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.press)
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(earned) { k in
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
