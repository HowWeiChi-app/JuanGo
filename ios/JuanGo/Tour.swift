import SwiftUI

/// 新手導覽：介紹主推功能。介紹到的那一塊真的浮起來、其他變暗（和長按選單同一種效果），旁邊放一張說明卡。
/// 初始設定完成後第一次進主頁跑一次；設定 › 說明 可以重看。步驟和文字要和 Android 的 tour.dart 一致。
@MainActor @Observable final class Tour {
    static let shared = Tour()

    struct Step { let id: String; let tab: AppTab; let title: String; let text: String }
    static let steps = [
        Step(id: "today", tab: .study, title: "今日學習", text: "每天從這裡開始。捲字依間隔複習安排單字，在快忘記時再次出現，從「初見」練到「精通」。"),
        Step(id: "battle", tab: .study, title: "單字對戰", text: "和積分相近的玩家即時對戰，一局 10 題，答對越快分數越高。也能用房間代碼邀請朋友。"),
        Step(id: "exams", tab: .study, title: "考古題", text: "111 到 115 年的學測、統測和會考英文選擇題，可以整份作答或依題型練習，答錯的單字能一次加入複習。"),
        Step(id: "explore", tab: .explore, title: "探索新單字", text: "左右滑動認識新單字，附發音、例句和相似字詞，想學的就點「加入我的單字」。"),
        Step(id: "ways", tab: .importing, title: "拍照加入單字", text: "拍下課本的單字表，選好就能一次加入。也可以匯入檔案或貼上清單。"),
        Step(id: "shelf", tab: .importing, title: "課本專區", text: "拍下課文，變成點任何一個字都能查意思的電子書；也能直接加入課本每一課的單字。免費版各可試用 1 課。"),
        Step(id: "ai", tab: .profile, title: "AI 功能", text: "AI 會翻譯字典沒有的單字，也會幫單字寫例句，"
             + (ExampleStore.onDevice ? "在這支 iPhone 上就能使用" : "需要 Pro") + "。點「看 AI 功能」就能查看和開關。想再看一次導覽，請至設定的「說明」。"),
    ]

    /// 目前第幾步；nil 是沒有在導覽
    private(set) var index: Int?
    /// 亮起的那一塊（視窗座標）；換頁、還在找位置時是 nil
    private(set) var frame: CGRect?
    /// 分頁列上目前這一頁的那一顆（視窗座標），一起亮起，使用者才知道在哪一頁
    private(set) var tabFrame: CGRect?
    var step: Step? { index.map { Self.steps[$0] } }
    /// 浮起來的那一塊
    var lit: String? { frame == nil ? nil : step?.id }

    @ObservationIgnored fileprivate var probes: [String: TourProbe.Weak] = [:]
    @ObservationIgnored private var finding: Task<Void, Never>?
    /// 為了介紹而捲動過的頁面，離開時捲回頂端
    @ObservationIgnored private weak var scrolled: UIScrollView?

    /// 初始設定剛完成：只自動跑一次
    func startOnce() {
        guard !UserDefaults.standard.bool(forKey: "tourSeen") else { return }
        start(after: 1.2)
    }

    /// 等設定頁收起來、主頁淡入之後才開始
    func start(after delay: Double) {
        finding?.cancel()
        finding = Task {
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            UserDefaults.standard.set(true, forKey: "tourSeen")
            go(0)
        }
    }

    func next() { if let i = index { go(i + 1) } }

    /// 最後一步按了「看 AI 功能」：「我的」分頁看到就打開設定裡的那一頁
    var opensAI = false

    func end() {
        finding?.cancel()
        index = nil; frame = nil; tabFrame = nil
        backToTop()
    }

    private func backToTop() {
        if let s = scrolled { s.setContentOffset(CGPoint(x: s.contentOffset.x, y: -s.adjustedContentInset.top), animated: false) }
        scrolled = nil
    }

    private func go(_ i: Int) {
        guard Self.steps.indices.contains(i) else { end(); return }
        finding?.cancel()
        frame = nil
        if let old = step, old.tab != Self.steps[i].tab { backToTop() }
        index = i
        let id = Self.steps[i].id, tab = Self.steps[i].tab
        finding = Task {
            var last: CGRect?
            for _ in 0..<25 {   // 最多等 2.5 秒：分頁第一次打開要時間排版
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                tabFrame = Self.tabButton(tab)   // 分頁先亮起來，再亮內容
                guard let v = probes[id]?.view, v.window != nil, v.bounds.width > 0, v.bounds.height > 0 else { last = nil; continue }
                reveal(v)
                let f = v.convert(v.bounds, to: nil)
                if f == last { frame = f; return }   // 位置不再變動才亮起
                last = f
            }
            go(i + 1)   // 找不到（該分頁停在子頁面裡）就跳過這一步
        }
    }

    /// 系統分頁列上那一顆的位置；找不到（分頁列沒顯示）就只在說明卡上寫分頁名稱
    private static func tabButton(_ tab: AppTab) -> CGRect? {
        guard let at = AppTab.order.firstIndex(of: tab) else { return nil }
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        for w in windows {
            guard let bar = bar(in: w), bar.window != nil, !bar.isHidden, bar.bounds.width > 0 else { continue }
            var found: [CGRect] = []
            func visit(_ v: UIView) {
                if v is UIControl, v.bounds.width > 20, !v.isHidden {
                    let r = v.convert(v.bounds, to: nil)
                    // 選取的那顆會另外疊一份，同一個位置只算一次
                    if !found.contains(where: { abs($0.midX - r.midX) < 10 }) { found.append(r) }
                    return
                }
                v.subviews.forEach(visit)
            }
            visit(bar)
            guard found.count == AppTab.order.count else { continue }
            return found.sorted { $0.midX < $1.midX }[at]
        }
        return nil
    }

    private static func bar(in v: UIView) -> UITabBar? {
        if let b = v as? UITabBar { return b }
        for s in v.subviews { if let b = bar(in: s) { return b } }
        return nil
    }

    /// 被捲到看不見的地方就捲回來
    private func reveal(_ v: UIView) {
        var up = v.superview
        while let s = up {
            if let scroll = s as? UIScrollView, scroll.contentSize.height > scroll.bounds.height + 1 {
                let r = v.convert(v.bounds, to: scroll), inset = scroll.adjustedContentInset
                let top = scroll.contentOffset.y + inset.top, bottom = scroll.contentOffset.y + scroll.bounds.height - inset.bottom
                if r.minY < top || r.maxY > bottom {
                    scrolled = scroll
                    let lowest = max(-inset.top, scroll.contentSize.height + inset.bottom - scroll.bounds.height)
                    scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: min(max(-inset.top, r.minY - inset.top - 24), lowest)), animated: false)
                }
                return
            }
            up = s.superview
        }
    }
}

extension AppTab {
    /// 分頁列的順序，和 `MainTabs` 一樣
    static let order: [AppTab] = [.study, .explore, .importing, .words, .profile]
    var name: String {
        switch self { case .study: "主頁"; case .explore: "探索"; case .importing: "新增"; case .words: "字庫"; case .profile: "我的" }
    }
    var icon: String {
        switch self { case .study: "juango.home"; case .explore: "juango.cards"; case .importing: "juango.add"; case .words: "juango.book"; case .profile: "juango.person" }
    }
}

/// 量那一塊在視窗裡的位置
private struct TourProbe: UIViewRepresentable {
    struct Weak { weak var view: UIView? }
    let id: String
    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.isUserInteractionEnabled = false
        Tour.shared.probes[id] = Weak(view: v)
        return v
    }
    func updateUIView(_ v: UIView, context: Context) { Tour.shared.probes[id] = Weak(view: v) }
}

private struct TourSpot: ViewModifier {
    let id: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        let on = Tour.shared.lit == id
        content
            .scaleEffect(on && !reduceMotion ? 1.03 : 1)
            .animation(.spring(duration: 0.45, bounce: 0.35), value: on)
            .background(TourProbe(id: id))
    }
}

extension View {
    /// 新手導覽會介紹到的地方，id 對應 `Tour.steps`
    @ViewBuilder func tourSpot(_ id: String?) -> some View {
        if let id { modifier(TourSpot(id: id)) } else { self }
    }
}

/// 整個畫面變暗，留一個圓角的洞；洞的位置和大小會跟著動畫
private struct TourShade: Shape {
    var hole: CGRect
    var tab: CGRect?
    var animatableData: CGRect.AnimatableData {
        get { hole.animatableData }
        set { hole.animatableData = newValue }
    }
    func path(in rect: CGRect) -> Path {
        var p = Path(rect)
        if hole.width > 1, hole.height > 1 {
            p = p.subtracting(Path(roundedRect: hole, cornerRadius: Self.radius(hole), style: .continuous))
        }
        if let tab { p = p.subtracting(Path(roundedRect: tab, cornerRadius: Self.radius(tab), style: .continuous)) }
        return p
    }
    static func radius(_ r: CGRect) -> CGFloat { min(Radius.section + 10, r.height / 2) }
}

struct TourOverlay: View {
    private var tour: Tour { .shared }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cardHeight: CGFloat = 170

    var body: some View {
        ZStack {
            if let i = tour.index {
                GeometryReader { outer in
                    let safe = outer.safeAreaInsets
                    GeometryReader { g in layer(i, size: g.size, origin: g.frame(in: .global).origin, safe: safe) }
                        .ignoresSafeArea()
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: tour.index == nil)
    }

    private func layer(_ i: Int, size: CGSize, origin: CGPoint, safe: EdgeInsets) -> some View {
        let hole = tour.frame.map { $0.offsetBy(dx: -origin.x, dy: -origin.y).insetBy(dx: -10, dy: -10) }
        let tab = tour.tabFrame.map { $0.offsetBy(dx: -origin.x, dy: -origin.y) }
        let middle = CGRect(x: size.width / 2, y: size.height / 2, width: 0, height: 0)
        return ZStack(alignment: .topLeading) {
            TourShade(hole: hole ?? middle, tab: tab)
                .fill(Color.black.opacity(0.6))
                .animation(reduceMotion || hole == nil ? nil : .spring(duration: 0.45, bounce: 0.2), value: hole)
                .contentShape(Rectangle())   // 導覽時底下不能點
            if let hole {
                card(i)
                    .frame(maxWidth: 380)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardHeight = $0 }
                    .padding(.horizontal, 18)
                    .frame(width: size.width)
.offset(y: place(hole, tab: tab, height: size.height, safe: safe))
                    .transition(.opacity)
                    .id(i)
            }
        }
        .animation(.easeOut(duration: 0.2), value: hole == nil)
    }

    /// 下面放得下就放下面，不然放上面；兩邊都放不下就疊在那一塊裡面
    private func place(_ hole: CGRect, tab: CGRect?, height: CGFloat, safe: EdgeInsets) -> CGFloat {
        var bottom = height - max(safe.bottom, 12) - 8
        if let tab, tab.minY > height * 0.75 { bottom = min(bottom, tab.minY - 8) }   // 說明卡不蓋住亮起的分頁圖示
        if hole.maxY + 14 + cardHeight <= bottom { return hole.maxY + 14 }
        if hole.minY - 14 - cardHeight >= safe.top + 4 { return hole.minY - 14 - cardHeight }
        return max(safe.top + 4, min(bottom, hole.maxY - 104) - cardHeight)   // 大卡片（探索）：放在卡片裡面，留出底下那排按鈕
    }

    private func card(_ i: Int) -> some View {
        let s = Tour.steps[i], last = i == Tour.steps.count - 1
        let next = last ? s.tab : Tour.steps[i + 1].tab
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                TabIcons.image(s.tab.icon).resizable().scaledToFit().frame(width: 18, height: 18).foregroundStyle(Color.themeAccent)
                Text("「\(s.tab.name)」分頁").font(.app(.footnote, .semibold)).foregroundStyle(Color.themeAccent)
                Spacer()
                Text("\(i + 1) / \(Tour.steps.count)").font(.app(.caption)).monospacedDigit().foregroundStyle(.textSecondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(s.title).font(.app(.headline)).accessibilityAddTraits(.isHeader)
                Text(s.text).font(.app(.subheadline)).foregroundStyle(.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button { tour.end() } label: {
                    Text(last ? "完成" : "略過").font(.app(.subheadline, .semibold)).foregroundStyle(Color.themeAccent)
                        .padding(.vertical, 10).padding(.trailing, 20).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                Spacer()
                // 下一步在別的分頁：先說要去哪一頁
                Button { if last { tour.end(); tour.opensAI = true } else { tour.next() } } label: { Text(last ? "看 AI 功能" : next != s.tab ? "前往「\(next.name)」" : "下一步").font(.app(.subheadline, .semibold)) }
                    .buttonStyle(CompactPillButtonStyle(prominent: true))
            }
        }
        .padding(18)
        .outlinedHardShadow()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}
