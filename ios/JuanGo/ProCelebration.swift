import SwiftUI

// 付費完成、拿到活動徽章的慶祝畫面：徽章用不同的動作登場、彩帶從徽章噴出來，再一項項列出解鎖的功能。
// 底色就是 App 原本的，不另外加背景（使用者 2026-12-22：加了光芒、星星會醜）。
// Android 的在 pro_celebration.dart，時間、數量、顏色和文字兩邊要一起改。

/// 剛買成功的東西，或剛拿到的活動徽章
struct ProPurchase: Identifiable {
    enum Kind: String { case juango, gos, pass180, mars, event }
    let id = UUID()
    let kind: Kind
    /// 還要告訴使用者的事（未登入時買的、要等伺服器開通）
    var note: String? = nil
    /// kind 是 event 時的那一枚
    var badge: BadgeKind? = nil
}

/// 每一種方案的排場
private struct CelebrationStyle {
    let title: String, sub: String
    /// 中央那枚徽章；look 是外框等級
    let medal: BadgeKind
    let confetti: [UInt32]
    /// 每一波彩帶的張數和開始時間
    let bursts: [(count: Int, at: Double)]
    var turns = 0.0
    /// 徽章從多遠的地方進來（正的是從下面往上衝）、一開始多大
    var from: CGFloat = -180, scale = 0.2
    var button = "開始使用"
    /// 有解鎖 Pro 功能，下面列出來；只送徽章的沒有，徽章就放大一點
    var unlocks = true

    static func of(_ p: ProPurchase) -> CelebrationStyle {
        switch p.kind {
        case .juango:
            .init(title: "歡迎加入捲字 Pro", sub: "以下功能已全部解鎖",
                  medal: BadgeKind(id: "pro", title: "捲字 Pro", note: "", unit: "", tiers: [1], look: 3, back: "Pro"),
                  confetti: [0xE5485D, 0xFFF8EA, 0x4C9BD0, 0x3FA287], bursts: [(44, 0.45)], turns: 1)
        case .gos:
            .init(title: "歡迎加入 GOs PRO", sub: "捲字與 GOs PRO 合作服務已全部解鎖",
                  medal: BadgeKind(id: "gos", title: "GOs PRO", note: "", unit: "", tiers: [1], look: 5, back: "GOs"),
                  confetti: [0xF0BC3C, 0xFFE08A, 0xB79BF0, 0x8FE3EC], bursts: [(60, 0.6), (40, 1.3), (40, 2.0)], turns: 2)
        case .pass180:
            .init(title: "考前衝刺開始", sub: "捲字 Pro 180 天，不自動續訂",
                  medal: BadgeKind(id: "pass180", title: "考前衝刺包", note: "", unit: "", tiers: [1], look: 4, back: "180"),
                  confetti: [0xF58A3C, 0xFFD257, 0xFFF8EA], bursts: [(36, 0.7)], from: 520, scale: 1)
        case .mars:
            .init(title: "感謝您的贊助", sub: "已取得「火星贊助者」徽章\n可在「我的 › 成就」查看",
                  medal: .mars, confetti: [0xFFD257, 0xE0693F, 0xE5485D], bursts: [(30, 0.6)], turns: 1, from: 0, button: "完成", unlocks: false)
        case .event:
            // 文字、彩帶和登場方式是後台設定的（supabase/59_活動徽章.sql）
            .init(title: p.badge?.party?.title ?? "", sub: p.badge?.party?.sub ?? "", medal: p.badge ?? .mars,
                  confetti: p.badge?.party?.confetti ?? [], bursts: [(40, 0.6), (30, 1.3)], turns: p.badge?.party?.turns ?? 1,
                  from: p.badge?.party?.enter == "rise" ? 520 : p.badge?.party?.enter == "drop" ? -180 : 0,
                  scale: p.badge?.party?.enter == "rise" ? 1 : 0.2, button: "完成", unlocks: false)
        }
    }
}

struct ProCelebrationView: View {
    let purchase: ProPurchase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now
    @State private var landed = false
    @State private var shown = false
    @State private var over = false
    @State private var turn = 0.0
    @State private var hover = false
    /// 徽章的中心在畫面上的位置：彩帶從這裡噴出來
    @State private var center = CGPoint.zero

    private static let features = [
        ("infinity", "「我的單字」不限數量"), ("character.bubble", "雲端 AI 翻譯、例句與掃描校對"), ("bolt.fill", "單字對戰不限場次"),
        ("books.vertical.fill", "課文書架與課本單字不限課數"), ("chart.bar.xaxis", "進階分析"),
    ]

    var body: some View {
        let s = CelebrationStyle.of(purchase)
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    coin(s, size: s.unlocks ? 180 : 220).padding(.top, 20).padding(.bottom, s.unlocks ? 18 : 28)
                    VStack(spacing: 6) {
                        Text(s.title).font(.app(size: 30, .bold)).accessibilityAddTraits(.isHeader)
                        Text(s.sub).font(.app(.subheadline, .semibold)).foregroundStyle(.textSecondary)
                    }
                    .multilineTextAlignment(.center)
                    .modifier(Rise(on: shown, delay: 0))
                    if s.unlocks { unlocked.padding(.top, 20) }
                    if let note = purchase.note {
                        Text(note).font(.app(.footnote, .semibold)).foregroundStyle(.textSecondary).multilineTextAlignment(.center)
                            .padding(.top, 14).modifier(Rise(on: shown, delay: 1.2))
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 12)
                .readableColumn()
                .frame(maxWidth: .infinity, minHeight: geo.size.height)   // 放得下就整個置中，下面才不會空一片
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom) {
            Button(s.button) { dismiss() }
                .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
                .padding(.horizontal, 24).padding(.vertical, 12)
                .readableColumn()
        }
        .themedBackground()
        .overlay { if !reduceMotion && !over { confetti(s).ignoresSafeArea() } }
        .task {
            start = .now
            if AppSettings.shared.haptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            if reduceMotion { landed = true; shown = true; return }
            withAnimation(.spring(duration: 0.8, bounce: 0.3)) { landed = true }
            withAnimation(.easeOut(duration: 1.1)) { turn = 360 * s.turns }
            try? await Task.sleep(for: .milliseconds(600))
            shown = true
            hover = purchase.kind == .pass180   // 火箭停下後還微微飄著
            try? await Task.sleep(for: .seconds(5))
            over = true
        }
    }

    private func coin(_ s: CelebrationStyle, size: CGFloat) -> some View {
        MedalCoin(kind: s.medal, tier: 1, size: size)
            .rotation3DEffect(.degrees(turn), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .scaleEffect(landed ? 1 : s.scale)
            .offset(y: landed ? 0 : s.from)
            // 一直重複的動畫只能套在徽章的位移上：用 withAnimation 會連同時出現的文字一起上下跳
            .animation(hover ? .easeInOut(duration: 1.3).repeatForever(autoreverses: true) : nil) { $0.offset(y: hover ? -5 : 0) }
            .opacity(landed ? 1 : 0)
            .frame(width: size, height: size)
            .onGeometryChange(for: CGPoint.self) { let f = $0.frame(in: .global); return CGPoint(x: f.midX, y: f.midY) } action: { center = $0 }
            .accessibilityHidden(true)
    }

    /// 解鎖的功能，一項一項浮出來
    private var unlocked: some View {
        SectionBox(verticalPadding: 14) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(Self.features.enumerated()), id: \.offset) { i, f in
                    HStack(spacing: 12) {
                        LIcon(f.0).font(.app(.body, .semibold)).foregroundStyle(Color.themeAccent).frame(width: 24)
                        Text(f.1).font(.app(.subheadline, .semibold))
                        Spacer(minLength: 0)
                        LIcon("checkmark").font(.app(.footnote, .bold)).foregroundStyle(Color.themeAccent)
                    }
                    .modifier(Rise(on: shown, delay: 0.1 + 0.12 * Double(i + 1)))
                }
            }
        }
        .modifier(Rise(on: shown, delay: 0))
    }

    /// 從徽章附近往外噴、受重力往下掉的彩帶
    private func confetti(_ s: CelebrationStyle) -> some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, _ in
                let t = tl.date.timeIntervalSince(start)
                var i = 0
                for b in s.bursts {
                    let u = t - b.at
                    for _ in 0..<b.count {
                        i += 1
                        guard u > 0, u < 3.4 else { continue }
                        let angle = Self.noise(i, 1) * 2 * .pi, speed = 160 + 300 * Self.noise(i, 2), out = (1 - exp(-1.6 * u)) / 1.6
                        let x = center.x + cos(angle) * speed * out
                        let y = center.y + (sin(angle) * speed - 170) * out + 95 * u * u
                        let w = 8 + 5 * Self.noise(i, 3), flip = abs(cos(u * (3 + 5 * Self.noise(i, 4))))
                        let rect = CGRect(x: -w / 2, y: -w * flip * 0.8, width: w, height: max(1.5, w * 1.6 * flip))
                        let path = i % 3 == 0 ? Path(ellipseIn: rect) : Path(roundedRect: rect, cornerRadius: 1.5)
                        ctx.drawLayer { c in
                            c.opacity = u > 2.6 ? max(0, (3.4 - u) / 0.8) : 1
                            c.translateBy(x: x, y: y)
                            c.rotate(by: .radians(u * 4 * (Self.noise(i, 5) - 0.5)))
                            c.fill(path, with: .color(Color(hex: s.confetti[i % s.confetti.count])))
                            c.stroke(path, with: .color(Color(hex: 0x2B2024)), lineWidth: 1.6)
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    /// 固定的亂數：每次播的樣子都一樣，兩個平台也一樣
    private nonisolated static func noise(_ i: Int, _ k: Int) -> Double {
        let v = sin(Double(i) * 12.9898 + Double(k) * 78.233) * 43758.5453
        return v - v.rounded(.down)
    }
}

/// 晚一點淡入、往上浮
private struct Rise: ViewModifier {
    let on: Bool
    let delay: Double
    func body(content: Content) -> some View {
        content.opacity(on ? 1 : 0).offset(y: on ? 0 : 14)
            .animation(.easeOut(duration: 0.4).delay(delay), value: on)
    }
}
