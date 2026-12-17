import SwiftUI
import UIKit

// MARK: - 分頁列
// 分頁列用系統的（iPhone 在底部、iPhone Duo 在側邊，系統自己排版和選取透鏡）。
// 只換圖示，並用 UIKit 在玻璃底座的圖層上加一圈墨線外框；不加硬陰影（畫在半透明玻璃後面會透出第二條線）。

/// 分頁圖示（juango.* symbol set）：放大成固定大小的模板圖，系統分頁列才不會把它縮得太小
enum TabIcons {
    private static var cache: [String: UIImage] = [:]

    static func image(_ name: String) -> Image {
        if let cached = cache[name] { return Image(uiImage: cached) }
        let cfg = UIImage.SymbolConfiguration(pointSize: 24, weight: .regular)
        let base = UIImage(named: name, in: nil, with: cfg) ?? UIImage(named: name) ?? UIImage()
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.opaque = false
        let img = UIGraphicsImageRenderer(size: base.size, format: fmt).image { _ in
            base.draw(in: CGRect(origin: .zero, size: base.size))
        }.withRenderingMode(.alwaysTemplate)
        cache[name] = img
        return Image(uiImage: img)
    }
}

struct TabBarStyler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> StylerController { StylerController() }
    func updateUIViewController(_ vc: StylerController, context: Context) { vc.apply() }

    final class StylerController: UIViewController {
        private var timer: Timer?
        private weak var platter: UIView?
        private var sizeWatch: NSKeyValueObservation?
        private var applied: (CGSize, Bool)?

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            // 系統的浮動列比 SwiftUI 晚排好：找到之前每 0.25 秒找一次，找到後快取，之後每秒只做便宜的檢查
            timer?.invalidate()
            var n = 0
            timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] t in
                guard let self else { t.invalidate(); return }
                n += 1
                self.apply()
                if self.platter != nil || n >= 40 {
                    t.invalidate()
                    self.timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.apply() }
                }
            }
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            timer?.invalidate()
        }

        func apply() {
            guard let window = view.window else { return }
            if platter?.window == nil {
                applied = nil
                platter = Self.findPlatter(in: window).map(Self.glass)
                // 按住時系統把玻璃放大：圓角跟著新尺寸改
                sizeWatch = platter?.layer.observe(\.bounds) { [weak self] _, _ in
                    MainActor.assumeIsolated { self?.apply() }
                }
            }
            guard let platter else { return }
            let dark = platter.traitCollection.userInterfaceStyle == .dark
            if let applied, applied.0 == platter.bounds.size, applied.1 == dark { return }
            applied = (platter.bounds.size, dark)
            let l = platter.layer
            l.cornerRadius = min(platter.bounds.width, platter.bounds.height) / 2
            l.cornerCurve = .continuous
            l.borderWidth = 1.5
            l.borderColor = (dark ? UIColor.white.withAlphaComponent(0.24) : UIColor.black.withAlphaComponent(0.82)).cgColor
        }

        /// 按住時會長大的是裡面這一層，外層尺寸不變：框畫在外層會留在原地或被放大的玻璃蓋掉
        static func glass(in v: UIView) -> UIView {
            func find(_ u: UIView) -> UIView? {
                if String(describing: type(of: u)).contains("TabBarItemPlatterView") { return u }
                for c in u.subviews { if let f = find(c) { return f } }
                return nil
            }
            return find(v) ?? v
        }

        /// 系統分頁列的玻璃底座：浮動列裡包著 _UITabBarExpansionPlatterContainer 的玻璃視圖；
        /// 否則是 UITabBar 底下最寬（或最高）的子視圖。
        static func findPlatter(in root: UIView) -> UIView? {
            var found: UIView?
            func walk(_ v: UIView) {
                if found != nil { return }
                let name = String(describing: type(of: v))
                if name.contains("TabBarExpansionPlatterContainer") {
                    var up = v.superview
                    while let u = up, !String(describing: type(of: u)).contains("GlassInteraction") { up = u.superview }
                    found = up ?? v
                    return
                }
                if let bar = v as? UITabBar, !bar.isHidden, bar.alpha > 0 {
                    let wide = bar.bounds.width >= bar.bounds.height
                    let cand = bar.subviews.filter { $0.bounds.width > 40 && $0.bounds.height >= 44 }
                    if let c = cand.max(by: { (wide ? $0.bounds.width : $0.bounds.height) < (wide ? $1.bounds.width : $1.bounds.height) }),
                       (wide ? c.bounds.width : c.bounds.height) > (wide ? bar.bounds.width : bar.bounds.height) * 0.4 { found = c; return }
                }
                v.subviews.forEach(walk)
            }
            walk(root)
            return found
        }
    }
}

/// 底部有分頁列時，頁面捲動內容要留的底部空間（沿用 WIP 的 key；目前預設 0）
extension EnvironmentValues {
    @Entry var tabBarScrollMargin: CGFloat = 0
}
