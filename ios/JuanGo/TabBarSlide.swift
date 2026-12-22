import SwiftUI
import UIKit

// 子頁面收起分頁列：像 Threads 一樣直直往下滑出去，返回時往上滑回來，不淡出；捲動不收。
// 系統的 toolbarVisibility 進頁時瞬間消失、返回要等頁面停住才突然出現。這裡進頁的瞬間把畫面上那條列拍下來，
// 讓照片滑出去；返回時照片先滑回來，等真的列出現再拿掉。版面（底部留白）仍由 toolbarVisibility 管。

extension View {
    /// 這一頁（和從它再推進去的頁）不顯示分頁列。`themedBackground` 已經套好，頁面不用自己寫
    func hidesTabBar() -> some View {
        toolbarVisibility(.hidden, for: .tabBar).background(TabBarSlideHook())
    }
}

private struct TabBarSlideHook: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> TabBarSlideController { TabBarSlideController() }
    func updateUIViewController(_ vc: TabBarSlideController, context: Context) {}
}

private final class TabBarSlideController: UIViewController {
    override func loadView() {
        view = UIView()
        view.isUserInteractionEnabled = false
    }

    /// 自己那一頁還在不在導覽堆疊裡：返回一開始就會被拿掉，側滑返回取消時會放回來；
    /// 被全螢幕畫面（練習、付費頁）蓋住時還在，分頁列就不動
    /// 從別的地方切到另一個分頁時，這一頁的分頁列也不算收著
    var inStack: Bool {
        guard let nav = navigationController else { return false }
        if let tab = tabBarController?.selectedViewController, !sequence(first: self as UIViewController, next: \.parent).contains(tab) { return false }
        var vc: UIViewController? = self
        while let v = vc {
            if nav.viewControllers.contains(v) { return true }
            vc = v.parent
        }
        return false
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard presentingViewController == nil else { return }   // 彈出頁和全螢幕畫面蓋在分頁列上面，不用收
        TabBarSlide.shared.appear(self)   // SwiftUI 推頁時 animated 一律是 false，不能拿來判斷
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        TabBarSlide.shared.changed()
    }
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        TabBarSlide.shared.changed()
    }
}

@MainActor final class TabBarSlide {
    static let shared = TabBarSlide()
    private static let time = 0.3

    /// 分頁列玻璃底座最後一次看得到時的位置（TabBarStyler 量的，視窗座標）
    var barFrame: CGRect?
    weak var window: UIWindow?

    private let pages = NSHashTable<TabBarSlideController>.weakObjects()
    private var hidden = false
    /// 分頁列的照片：收起來時留著，返回時再用
    private var photo: UIView?
    private var photoStyle: UIUserInterfaceStyle = .unspecified
    private var waiting: Task<Void, Never>?

    fileprivate func appear(_ page: TabBarSlideController) {
        pages.add(page)
        guard !hidden else { return }
        hidden = true
        // 要在這一刻拍：下一輪畫面更新時系統的列就不見了
        slideOut()
    }

    /// 等這一輪的導覽堆疊更新完再看：推進下一頁和返回都會走到這裡
    fileprivate func changed() {
        DispatchQueue.main.async { [self] in
            let inside = pages.allObjects.contains(where: \.inStack)
            guard inside != hidden else { return }
            hidden = inside
            if inside { slideOut() } else { slideIn() }
        }
    }

    private var moves: Bool { !UIAccessibility.isReduceMotionEnabled }

    private func slideOut() {
        waiting?.cancel()
        guard moves, let window, let frame = barFrame, frame.width > frame.height else { return drop() }   // iPhone Duo 的分頁列在側邊
        if photo?.superview == nil {
            // 已經在畫面上的（側滑返回到一半又取消）直接從原地滑下去，不用重拍
            drop()
            guard let shot = window.resizableSnapshotView(from: frame, afterScreenUpdates: false, withCapInsets: .zero) else { return }
            shot.frame = frame
            shot.layer.cornerRadius = frame.height / 2
            shot.layer.cornerCurve = .continuous
            shot.clipsToBounds = true
            shot.isUserInteractionEnabled = false
            shot.accessibilityElementsHidden = true
            window.addSubview(shot)
            photo = shot
            photoStyle = window.traitCollection.userInterfaceStyle
        }
        guard let photo else { return }
        // 推頁的這一刻 SwiftUI 把 UIView 動畫整個關掉，直接 animate 會瞬間跳到底；照片先蓋著，下一輪再滑
        DispatchQueue.main.async { [self] in
            guard hidden, photo === self.photo else { return }
            UIView.animate(withDuration: Self.time, delay: 0, options: [.curveEaseIn, .beginFromCurrentState]) {
                photo.transform = self.below(frame, window)
            } completion: { [self] done in
                if done, hidden { photo.removeFromSuperview() }   // 照片留著，返回時再用
            }
        }
    }

    private func slideIn() {
        waiting?.cancel()
        guard moves, let window, let photo, let frame = barFrame, photo.bounds.size == frame.size,
              photoStyle == window.traitCollection.userInterfaceStyle else { return drop() }   // 中途切換深淺色：照片不對了，交給系統
        if photo.superview == nil {
            photo.transform = below(frame, window)
            window.addSubview(photo)
        }
        UIView.animate(withDuration: Self.time, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) { photo.transform = .identity }
        waiting = Task { [self] in
            // 真的列要等返回動畫停住才出現；它回來後多等兩格再拿掉照片，中間不會閃
            let end = Date.now.addingTimeInterval(3)
            try? await Task.sleep(for: .seconds(Self.time))
            while !Task.isCancelled, Date.now < end, !barIsBack(window) { try? await Task.sleep(for: .milliseconds(16)) }
            try? await Task.sleep(for: .milliseconds(34))
            if !Task.isCancelled, !hidden { drop() }
        }
    }

    private func below(_ frame: CGRect, _ window: UIWindow) -> CGAffineTransform {
        CGAffineTransform(translationX: 0, y: window.bounds.height - frame.minY + 8)
    }

    private func drop() {
        photo?.layer.removeAllAnimations()
        photo?.removeFromSuperview()
        photo = nil
    }

    /// 系統的列看得到、而且已經停在原位
    private func barIsBack(_ window: UIWindow) -> Bool {
        guard let v = TabBarStyler.StylerController.findPlatter(in: window).map(TabBarStyler.StylerController.glass), let frame = barFrame else { return false }
        var up: UIView? = v
        while let u = up {
            if u.isHidden || u.alpha < 0.99 || (u.layer.presentation()?.opacity ?? 1) < 0.99 { return false }
            up = u.superview
        }
        let now = (v.layer.presentation() ?? v.layer).convert(v.bounds, to: window.layer.presentation() ?? window.layer)
        return abs(now.minY - frame.minY) < 1
    }
}
