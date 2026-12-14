import SwiftUI
import UIKit

// MARK: - 捲字自己畫的分頁列
// 系統 tab bar 會被隱藏，我們在它原來的底座位置（視窗座標）畫同樣大小的分頁列。
// 墨線外框、硬陰影和選中的透鏡都畫在同一個膠囊上，所以不會錯開、不會斷開。

/// 分頁圖示（juango.* symbol set）：放大成固定尺寸的模板圖
enum TabIcons {
    private static var cache: [String: UIImage] = [:]

    static func image(_ name: String) -> UIImage {
        if let cached = cache[name] { return cached }
        let cfg = UIImage.SymbolConfiguration(pointSize: 22.5, weight: .regular)
        guard let sym = UIImage(named: name, in: nil, with: cfg) else { return UIImage(named: name) ?? UIImage() }
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.opaque = false
        let img = UIGraphicsImageRenderer(size: sym.size, format: fmt).image { _ in
            sym.draw(in: CGRect(origin: .zero, size: sym.size))
        }.withRenderingMode(.alwaysTemplate)
        cache[name] = img
        return img
    }
}

/// 找到系統 tab bar 的底座，量出它在視窗裡的位置，並把系統的 tab bar 隱藏。只讀取、不畫任何東西。
struct SystemTabBarProbe: UIViewControllerRepresentable {
    var onFrame: (CGRect) -> Void

    func makeUIViewController(context: Context) -> ProbeController {
        let vc = ProbeController()
        vc.onFrame = onFrame
        return vc
    }

    func updateUIViewController(_ vc: ProbeController, context: Context) {
        vc.onFrame = onFrame
    }

    final class ProbeController: UIViewController {
        var onFrame: ((CGRect) -> Void)?
        private var last: CGRect?

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            // 這個 VC 是 SwiftUI 的子控制器，不在 UITabBarController 底下，所以從視窗的根往下找
            guard let tabs = view.window?.rootViewController.flatMap(Self.findTabs) else { return }
            let bar = tabs.tabBar
            // 系統的 tab bar 和它的玻璃底座都要藏起來（只隱藏 UITabBar 不夠：底座會從邊緣露出一圈）
            bar.isHidden = true
            bar.alpha = 0
            // 底座：高度至少 44、寬度超過 tab bar 的四成（和之前的疊層做法相同）
            guard let platter = bar.subviews.first(where: { $0.frame.height >= 44 && $0.frame.width > bar.bounds.width * 0.4 }),
                  platter.bounds.width > 0 else { return }
            platter.isHidden = true
            platter.alpha = 0
            let rect = platter.convert(platter.bounds, to: nil)
            guard rect != last else { return }
            last = rect
            #if DEBUG
            print("TABBAR platter window frame \(rect) bar \(bar.convert(bar.bounds, to: nil))")
            #endif
            onFrame?(rect)
        }

        /// 深度優先找第一個 UITabBarController（模態展示的畫面會在另一條分支，這裡只找主分頁）
        static func findTabs(in vc: UIViewController) -> UITabBarController? {
            if let t = vc as? UITabBarController { return t }
            for c in vc.children { if let t = findTabs(in: c) { return t } }
            return vc.presentedViewController.flatMap(findTabs)
        }
    }
}

/// 分頁列本體：填滿外面給的框，墨線膠囊底座、硬陰影，和一顆按索引移動的透鏡。
/// 透鏡不用 matchedGeometryEffect：它就是一個常駐的視圖，位置由索引決定，所以第一次切換也會滑動。
struct JuanTabBar: View {
    let current: AppTab
    let select: (AppTab) -> Void
    @Environment(\.colorScheme) private var scheme

    private static let items: [(tab: AppTab, title: String, icon: String)] = [
        (.study, "主頁", "juango.home"),
        (.explore, "探索", "juango.cards"),
        (.importing, "新增", "juango.add"),
        (.words, "字庫", "juango.book"),
        (.profile, "我的", "juango.person"),
    ]

    /// 跟 Core.swift 的 inkOutline／inkShadow 相同
    private var outline: Color { scheme == .dark ? .white.opacity(0.24) : .black.opacity(0.82) }
    private var shadow: Color { scheme == .dark ? .black.opacity(0.72) : .black.opacity(0.82) }

    private var index: Int { Self.items.firstIndex { $0.tab == current } ?? 0 }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(Self.items.enumerated()), id: \.element.tab) { i, item in
                Button {
                    withAnimation(.spring(duration: 0.42, bounce: 0.18)) { select(item.tab) }
                } label: {
                    Image(uiImage: TabIcons.image(item.icon))
                        .renderingMode(.template)
                        .foregroundStyle(i == index ? Color.themeAccent : Color.primary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(i == index ? .isSelected : [])
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // 外框與陰影用和卡片完全相同的 outlinedHardShadow，不再自己畫；底色用卡片色（不透明）
        .overlay {
            GeometryReader { g in
                // 每格寬 = (總寬 − 左右各 6)／5；透鏡左右各縮 3、上下各縮 6
                let cell = (g.size.width - 8) / CGFloat(Self.items.count)
                // 透鏡四邊都離外框 4 pt（左右與上下一致）；格子與圖示的中心一致
                Capsule().fill(Color.themeAccent.opacity(0.16))
                    .frame(width: cell, height: g.size.height - 8)
                    .offset(x: 4 + CGFloat(index) * cell, y: 4)
                    .animation(.spring(duration: 0.42, bounce: 0.18), value: index)
                    .allowsHitTesting(false)
            }
        }
        // 同 outlinedHardShadow 的三層（底色、墨線、右下陰影），但不加它的內縮 padding：
        // 分頁列是用 .position 對齊系統底座的，內縮會讓外框往左上偏 1～2 pt，看起來像雙線
        .background(Color.cardFill)
        .clipShape(Capsule())
        .overlay {
            Capsule().strokeBorder(outline, lineWidth: 1.5).allowsHitTesting(false)
        }
        .background {
            Capsule().fill(shadow).offset(x: 1.5, y: 2)
        }
    }
}

/// 把分頁列放在系統 tab bar 原來的位置與大小。
/// 系統底座的 frame 是視窗座標；這裡的 GeometryReader 讀出自己在視窗裡的位置，再用 position 對齊。
/// 下方的空間用 safeAreaInset 留給頁面，讓捲動內容不會被蓋住。
struct PositionedTabBar: View {
    let platter: CGRect?
    let current: AppTab
    let select: (AppTab) -> Void

    var body: some View {
        GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            if let p = platter {
                JuanTabBar(current: current, select: select)
                    .frame(width: p.width, height: p.height)
                    .position(x: p.midX - origin.x, y: p.midY - origin.y)
            }
        }
        .frame(height: reserved)
    }

    /// 從底座頂端到螢幕底端的高度，給頁面當底部留白
    private var reserved: CGFloat {
        guard let p = platter else { return 0 }
        return max(0, UIScreen.main.bounds.height - p.minY)
    }
}

/// 底部有分頁列時，頁面捲動內容要留的底部空間（沿用 WIP 的 key；目前分頁列用 safeAreaInset，預設 0）
extension EnvironmentValues {
    @Entry var tabBarScrollMargin: CGFloat = 0
}
