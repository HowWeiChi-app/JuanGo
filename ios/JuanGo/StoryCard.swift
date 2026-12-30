import SwiftUI

// 分享到限時動態的圖（360×640，輸出 1080×1920）：成就圖和好友代碼圖共用同一張底，內容寫在攤開的卷軸上。
// Android 的在 story_card.dart，位置和顏色兩邊要一樣。
// 底是 App 原本的紙紋，不加光芒、彩紙（使用者 2026-12-22 嫌醜）。
// Instagram 會蓋住上面約 250、下面約 340（1920 裡），文字都放在中間。

private let ink = Color(hex: 0x2B2024)
private func pen(_ w: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round) }

private struct StoryCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Text("捲字 JuanGo").font(.app(size: 22, .bold)).foregroundStyle(Color.themeAccent).frame(height: 27)
            Spacer(minLength: 0)
            content
                .padding(.horizontal, 30).padding(.vertical, 42)
                .frame(width: 312)
                .background { Scroll() }
            Spacer(minLength: 0)
            Text(verbatim: "@HowWeiChi").font(.app(size: 13, .semibold)).foregroundStyle(.textSecondary).frame(height: 16)
        }
        .padding(.top, 52).padding(.bottom, 74)
        .frame(width: 360, height: 640)
        .background { ZStack { AppSettings.shared.theme.background; PaperGrainView() } }
        .clipped()
        // 一律用淺色配色；圖的大小固定，字不跟著系統字級放大
        .environment(\.colorScheme, .light)
        .environment(\.dynamicTypeSize, .large)
    }
}

/// 攤開的卷軸：上下各一根軸，中間是紙
private struct Scroll: View {
    var body: some View {
        Canvas { ctx, all in
            // Canvas 會把畫到外面的切掉，四邊多留 8 給墨線和陰影
            ctx.translateBy(x: 8, y: 8)
            let w = all.width - 16, h = all.height - 16
            let paper = CGRect(x: 14, y: 14, width: w - 28, height: h - 28)
            let rods = [CGRect(x: 0, y: 0, width: w, height: 28), CGRect(x: 0, y: h - 28, width: w, height: 28)]
            func rod(_ r: CGRect) -> Path { Path(roundedRect: r, cornerRadius: r.height / 2, style: .circular) }
            func line(_ x: CGFloat, _ r: CGRect) -> Path {
                Path { $0.move(to: CGPoint(x: x, y: r.minY + 1)); $0.addLine(to: CGPoint(x: x, y: r.maxY - 1)) }
            }
            ctx.drawLayer { c in
                c.translateBy(x: 4, y: 5)
                c.fill(Path(paper.insetBy(dx: -1.5, dy: -1.5)), with: .color(ink))
                for r in rods { c.fill(rod(r.insetBy(dx: -1.5, dy: -1.5)), with: .color(ink)) }
            }
            ctx.fill(Path(paper), with: .color(Color(hex: 0xFFF8EA)))
            // 紙靠近軸的地方暗一點，看起來是捲進去的
            ctx.fill(Path(CGRect(x: paper.minX, y: 28, width: paper.width, height: 7)), with: .color(Color(hex: 0xF1E2C6)))
            ctx.stroke(Path(paper), with: .color(ink), style: pen(3))
            for r in rods {
                ctx.fill(rod(r), with: .color(Color(hex: 0xF0DAB2)))
                ctx.fill(Path(roundedRect: CGRect(x: r.minX + 24, y: r.minY + 6, width: r.width - 48, height: 4), cornerRadius: 2), with: .color(Color(hex: 0xFFF0D2)))
                ctx.stroke(rod(r), with: .color(ink), style: pen(3))
                ctx.stroke(line(r.minX + 14, r), with: .color(ink), style: pen(2.4))
                ctx.stroke(line(r.maxX - 14, r), with: .color(ink), style: pen(2.4))
            }
        }
        .padding(-8)
    }
}

/// 連續天數（中斷時改放學過的單字）和等級最高的四枚徽章
private struct AchievementCard: View {
    let stats: Stats

    var body: some View {
        let best = BadgeKind.best(4, stats: stats)
        let on = stats.streak > 0
        StoryCard {
            VStack(spacing: 0) {
                Text(on ? "連續學習" : "學過單字").font(.app(size: 17, .bold)).frame(height: 21)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: String(on ? stats.streak : stats.learnedTotal)).font(.app(size: 76, .bold)).foregroundStyle(Color.themeAccent)
                    Text(on ? "天" : "個").font(.app(size: 26, .bold))
                }
                .lineLimit(1).minimumScaleFactor(0.5).frame(height: 80)
                Path { $0.move(to: CGPoint(x: 2, y: 1)); $0.addLine(to: CGPoint(x: 250, y: 1)) }
                    .stroke(ink.opacity(0.35), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, dash: [5, 7]))
                    .frame(width: 252, height: 2)
                    .padding(.top, 8).padding(.bottom, 14)
                VStack(spacing: 12) {
                    ForEach(0..<2, id: \.self) { row in
                        HStack(spacing: 0) {
                            ForEach(best[(row * 2)..<(row * 2 + 2)]) { k in medal(k) }
                        }
                    }
                }
            }
            .foregroundStyle(ink)
        }
    }

    private func medal(_ k: BadgeKind) -> some View {
        let v = BadgeKind.value(k.id, stats: stats)
        return VStack(spacing: 0) {
            MedalCoin(kind: k, tier: k.earned(for: v), size: 74)
            Text(k.title).font(.app(size: 14, .bold)).frame(height: 17).padding(.top, 2)
            Text(verbatim: "\(v) \(k.unit)").font(.app(size: 13, .semibold)).foregroundStyle(ink.opacity(0.65)).frame(height: 16)
        }
        .frame(maxWidth: .infinity)
    }
}

/// 好友代碼：QR code、代碼、說明
private struct InviteCard: View {
    let title, code, link, hint: String

    var body: some View {
        StoryCard {
            VStack(spacing: 0) {
                Text(title).font(.app(size: 32, .bold)).foregroundStyle(Color.themeAccent).frame(height: 39)
                Group {
                    if let ui = QR.image(link) { Image(uiImage: ui).interpolation(.high).resizable().scaledToFit() }
                }
                .frame(width: 184, height: 184).padding(12)
                .background(.white, in: .rect(cornerRadius: 16))
                .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(ink, lineWidth: 3) }
                .padding(.vertical, 14)
                // 代碼固定用等寬字，不跟著 App 的字體設定
                Text(code).font(.system(size: 32, weight: .bold, design: .monospaced)).kerning(2).lineLimit(1).minimumScaleFactor(0.5).frame(height: 41)
                Text(hint).font(.app(size: 14, .semibold)).foregroundStyle(ink.opacity(0.65)).multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7).frame(height: 38).padding(.top, 6)
            }
            .foregroundStyle(ink)
        }
    }
}

@MainActor private func render(_ card: some View) -> UIImage? {
    let r = ImageRenderer(content: card)
    r.scale = 3
    return r.uiImage
}

@MainActor func renderShareCard(title: String, code: String, link: String, hint: String) -> UIImage? {
    render(InviteCard(title: title, code: code, link: link, hint: hint))
}

// MARK: - 送進 Instagram

/// 要送進限時動態的圖；設定給 `.storySharing` 就會送出
struct StoryRequest: Identifiable, Equatable {
    let id = UUID()
    let image: UIImage?

    init(_ image: UIImage?) { self.image = image }
    /// 按一下就把成就圖送進 Instagram 限時動態的編輯畫面，不經過預覽或存圖
    @MainActor init(achievement stats: Stats) { image = render(AchievementCard(stats: stats)) }
}

private struct StorySharing: ViewModifier {
    @Binding var request: StoryRequest?
    @State private var notice: String?

    func body(content: Content) -> some View {
        content
            .onChange(of: request) { _, r in
                guard let r else { return }
                request = nil
                send(r)
            }
            .appAlert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) { Button("好") {} }
    }

    private func send(_ r: StoryRequest) {
        guard let image = r.image else { notice = "無法分享"; return }
        switch InstagramStory.share(image) {
        case .opened: break
        case .notInstalled: notice = "此裝置未安裝 Instagram"
        case .noAppID: presentShareSheet([image])
        }
    }
}

extension View {
    func storySharing(_ request: Binding<StoryRequest?>) -> some View { modifier(StorySharing(request: request)) }
}
