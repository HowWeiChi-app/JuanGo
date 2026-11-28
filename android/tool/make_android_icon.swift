// 產生 Android 圖示。輸入是 tool/icon_source/ 裡的兩張 1024×1024 PNG：
//   icon.png          和 iPhone 版同一個設計的滿版方形圖（兩張字卡）
//   notification.png  透明底的白色剪影，通知列用
// adaptive icon 的圖層是 108dp、桌面只露出中間約 72dp，所以圖放在中間 2/3，
// 外圈用圖最邊緣的像素往外延伸：不管桌面把圖示裁成圓形還是方形，都不會露出白邊。
// 用法（在 android 資料夾）：
//   swiftc -O tool/make_android_icon.swift -o /tmp/make-android-icon
//   /tmp/make-android-icon tool/icon_source tool/icon
import AppKit

let args = CommandLine.arguments
func load(_ name: String) -> CGImage {
    NSImage(contentsOfFile: "\(args[1])/\(name)")!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
}
let source = load("icon.png"), mono = load("notification.png")
let w = source.width, h = source.height
let out = args[2]

func render(_ size: Int, to path: String, draw: (CGContext, CGFloat) -> Void) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    let c = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    c.interpolationQuality = .high
    draw(c, CGFloat(size))
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

for (name, dp) in [("mdpi", 1.0), ("hdpi", 1.5), ("xhdpi", 2.0), ("xxhdpi", 3.0), ("xxxhdpi", 4.0)] {
    let dir = "\(out)/mipmap-\(name)"
    try! FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    render(Int(108 * dp), to: "\(dir)/ic_launcher_foreground.png") { c, n in
        let m = n / 6, icon = n * 2 / 3
        func strip(_ crop: CGRect, to rect: CGRect) { c.draw(source.cropping(to: crop)!, in: rect) }
        // CGImage 的裁切座標 y 往下，畫布的 y 往上
        strip(CGRect(x: 0, y: h - 2, width: w, height: 1), to: CGRect(x: 0, y: 0, width: n, height: m + 1))              // 下
        strip(CGRect(x: 0, y: 1, width: w, height: 1), to: CGRect(x: 0, y: n - m - 1, width: n, height: m + 1))          // 上
        strip(CGRect(x: 1, y: 0, width: 1, height: h), to: CGRect(x: 0, y: m, width: m + 1, height: icon))               // 左
        strip(CGRect(x: w - 2, y: 0, width: 1, height: h), to: CGRect(x: n - m - 1, y: m, width: m + 1, height: icon))   // 右
        c.draw(source, in: CGRect(x: m, y: m, width: icon, height: icon))
    }
    render(Int(48 * dp), to: "\(dir)/ic_launcher.png") { c, n in
        c.draw(source, in: CGRect(x: 0, y: 0, width: n, height: n))
    }
    // 通知列的小圖示：Android 只看透明度
    render(Int(24 * dp), to: "\(dir)/ic_notification.png") { c, n in
        c.draw(mono, in: CGRect(x: 0, y: 0, width: n, height: n))
    }
}
let any = "\(out)/mipmap-anydpi-v26"
try! FileManager.default.createDirectory(atPath: any, withIntermediateDirectories: true)
try! """
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@android:color/black" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>

""".write(toFile: "\(any)/ic_launcher.xml", atomically: true, encoding: .utf8)
