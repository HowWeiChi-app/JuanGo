// 幫 iPhone 16 Pro 的螢幕錄影套上玫瑰金外框（含動態島），輸出 1080x1920 的 mp4。只用系統內建框架。
// 用法：swift tools/demo/外框.swift 錄影.mov 輸出.mp4 [起秒 迄秒]
//       swift tools/demo/外框.swift 錄影.mov 預覽.png --still 秒
import AVFoundation
import AppKit
import CoreImage

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 2 else { print("用法：外框.swift 輸入 輸出 [起秒 迄秒 | --still 秒]"); exit(2) }
let input = URL(fileURLWithPath: args[0]), output = URL(fileURLWithPath: args[1])

let canvas = CGSize(width: 1080, height: 1920)
// 以下尺寸用螢幕原始像素（1206x2622）為單位，最後一起縮放。比例、輪廓和按鍵位置照官網 site.css 的 .device--iphone
let screen = CGSize(width: 1206, height: 2622)
let body = CGSize(width: screen.width / 0.92651, height: screen.height / 0.9648)
let scale = canvas.height * 0.93 / body.height
let origin = CGPoint(x: (canvas.width - body.width * scale) / 2, y: (canvas.height - body.height * scale) / 2)

func color(_ hex: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

let outlines = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("iphone-outline.css"), encoding: .utf8)
/// CSS 的 polygon()：百分比相對於 box，y 由上往下
func outline(_ name: String, _ box: CGRect) -> CGPath {
    let list = outlines.components(separatedBy: "--dv-\(name): polygon(")[1].components(separatedBy: ")")[0]
    let points = list.split(separator: ",").map { pair -> CGPoint in
        let v = pair.split(separator: " ").map { Double($0.replacingOccurrences(of: "%", with: ""))! / 100 }
        return CGPoint(x: box.minX + box.width * v[0], y: box.maxY - box.height * v[1])
    }
    let p = CGMutablePath(); p.addLines(between: points); p.closeSubpath()
    return p
}
/// 官網位置的百分比（左、上、寬、高）換成機身座標（左下角為原點）
func part(_ left: Double, _ top: Double, _ width: Double, _ height: Double) -> CGRect {
    CGRect(x: body.width * left / 100, y: body.height * (1 - (top + height) / 100), width: body.width * width / 100, height: body.height * height / 100)
}
let bodyRect = CGRect(origin: .zero, size: body)
let rimRect = bodyRect.insetBy(dx: body.width * 0.0125, dy: body.height * 0.006)
let blackRect = bodyRect.insetBy(dx: body.width * 0.0167, dy: body.height * 0.008)
let screenRect = part(3.674, 1.76, 92.651, 96.48)

// 玫瑰金：官網四階色（由暗到亮）換成玫瑰金，錐形漸層的角度和官網相同
let m1 = 0xB0766D, m2 = 0xC58C82, m3 = 0xD7A398, m4 = 0xF3CFC5
let conic: [(Int, Double)] = [(m2, 0), (m3, 16), (m4, 26), (m3, 34), (m1, 58), (m2, 84), (m3, 104), (m2, 128), (m3, 146), (m4, 154),
                              (m2, 166), (m1, 188), (m3, 206), (m2, 222), (m3, 256), (m4, 284), (m3, 306), (m4, 334), (m3, 346), (m2, 360)]
func metal(_ c: CGContext, _ path: CGPath) {
    c.saveGState(); c.addPath(path); c.clip()
    // CoreGraphics 沒有現成的錐形漸層：從中心切成細扇形，和 CSS 一樣從正上方順時針
    c.setShouldAntialias(false)
    let center = CGPoint(x: bodyRect.midX, y: bodyRect.midY), radius = bodyRect.height
    func point(_ degrees: Double) -> CGPoint { CGPoint(x: center.x + radius * sin(degrees * .pi / 180), y: center.y + radius * cos(degrees * .pi / 180)) }
    for step in 0..<1440 {
        let d = Double(step) / 4
        let i = conic.lastIndex { $0.1 <= d }!, from = conic[i], to = conic[min(i + 1, conic.count - 1)]
        let t = to.1 > from.1 ? (d - from.1) / (to.1 - from.1) : 0
        let mix = [16, 8, 0].reduce(0) { sum, shift in
            let x = Double(from.0 >> shift & 255), y = Double(to.0 >> shift & 255)
            return sum | Int((x + (y - x) * t).rounded()) << shift
        }
        c.move(to: center); c.addLine(to: point(d)); c.addLine(to: point(d + 0.35)); c.closePath()
        c.setFillColor(color(mix)); c.fillPath()
    }
    c.restoreGState()
}

/// 畫一張畫布大小的圖；phone 座標系以機身左下角為原點
func layer(_ draw: (CGContext) -> Void) -> CIImage {
    let c = CGContext(data: nil, width: Int(canvas.width), height: Int(canvas.height), bitsPerComponent: 8, bytesPerRow: 0,
                      space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    draw(c)
    return CIImage(cgImage: c.makeImage()!)
}
func phoneSpace(_ c: CGContext) { c.translateBy(x: origin.x, y: origin.y); c.scaleBy(x: scale, y: scale) }

let base = layer { c in
    let bg = CGGradient(colorsSpace: srgb, colors: [color(0xFCF6F3), color(0xE9D3CD)] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(bg, start: CGPoint(x: 0, y: canvas.height), end: .zero, options: [])
    phoneSpace(c)
    // 官網的兩層 box-shadow（以寬 280px 的手機為準；陰影不受座標縮放影響，用畫布像素）
    let css = body.width * scale / 280
    for (x, y, blur, alpha) in [(1.0, 2.0, 4.0, 0.16), (3, 9, 24, 0.18)] {
        c.saveGState()
        c.setShadow(offset: CGSize(width: x * css, height: -y * css), blur: blur * css, color: color(0x262421, alpha))
        c.addPath(outline("body", bodyRect)); c.setFillColor(color(m2)); c.fillPath()
        c.restoreGState()
    }
    metal(c, outline("body", bodyRect))
    let rim = outline("glass", rimRect)
    metal(c, rim)
    c.addPath(rim); c.setFillColor(color(0xFFFFFF, 0.13)); c.fillPath()
    c.addPath(outline("glass", blackRect)); c.setFillColor(color(0x000000)); c.fillPath()
    // 側鍵：動作按鈕、音量鍵、側邊按鈕和相機控制
    let corner = body.width * 2 / 280
    let keys = CGGradient(colorsSpace: srgb, colors: [m4, m3, m2, m1].map { color($0) } as CFArray, locations: [0, 0.14, 0.55, 1])!
    for r in [part(-0.626, 20.55, 0.626, 4.6), part(-0.626, 28.55, 0.626, 7.47), part(-0.626, 38.02, 0.626, 7.47), part(100, 31.12, 0.626, 11.8)] {
        let left = r.minX < 0
        // 只有外側兩角是圓的：多畫出去一段再裁掉
        c.saveGState(); c.clip(to: r)
        c.addPath(CGPath(roundedRect: CGRect(x: left ? r.minX : r.minX - corner, y: r.minY, width: r.width + corner, height: r.height),
                         cornerWidth: corner, cornerHeight: corner, transform: nil))
        c.clip()
        c.drawLinearGradient(keys, start: CGPoint(x: 0, y: r.maxY), end: CGPoint(x: 0, y: r.minY), options: [])
        c.restoreGState()
    }
    c.addPath(CGPath(roundedRect: part(100 - 0.626, 59.9, 0.626, 11.4), cornerWidth: 3, cornerHeight: 3, transform: nil))
    c.setFillColor(color(0x8A564F)); c.fillPath()
}
let mask = layer { c in
    c.setFillColor(color(0x000000)); c.fill(CGRect(origin: .zero, size: canvas))
    phoneSpace(c); c.addPath(outline("display", screenRect)); c.setFillColor(color(0xFFFFFF)); c.fillPath()
}
// 實機錄影裡沒有動態島，照官網 .dv-cam 的位置畫上去
let island = layer { c in
    phoneSpace(c)
    let r = part(39.09, 3.303, 21.82, 4.046)
    c.addPath(CGPath(roundedRect: r, cornerWidth: r.height / 2, cornerHeight: r.height / 2, transform: nil))
    c.setFillColor(color(0x000000)); c.fillPath()
}

func framed(_ source: CIImage) -> CIImage {
    let e = source.extent
    let video = source.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
        .transformed(by: CGAffineTransform(scaleX: screenRect.width * scale / e.width, y: screenRect.height * scale / e.height), highQualityDownsample: true)
        .transformed(by: CGAffineTransform(translationX: origin.x + screenRect.minX * scale, y: origin.y + screenRect.minY * scale))
    let shown = video.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: base, kCIInputMaskImageKey: mask])
    return island.composited(over: shown).cropped(to: CGRect(origin: .zero, size: canvas))
}

let asset = AVURLAsset(url: input)
let composition = try await AVMutableVideoComposition.videoComposition(with: asset) { request in
    request.finish(with: framed(request.sourceImage), context: nil)
}
composition.renderSize = canvas
composition.frameDuration = CMTime(value: 1, timescale: 60)

if args.count == 4, args[2] == "--still" {
    let g = AVAssetImageGenerator(asset: asset)
    g.videoComposition = composition
    let image = try await g.image(at: CMTime(seconds: Double(args[3])!, preferredTimescale: 600)).image
    try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: output)
} else {
    // 不覆蓋已經有的檔案
    guard !FileManager.default.fileExists(atPath: output.path) else { print("\(output.path) 已經存在"); exit(1) }
    let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality)!
    export.videoComposition = composition
    if args.count == 4 {
        export.timeRange = CMTimeRange(start: CMTime(seconds: Double(args[2])!, preferredTimescale: 600),
                                       end: CMTime(seconds: Double(args[3])!, preferredTimescale: 600))
    }
    try await export.export(to: output, as: .mp4)
}
print("完成：\(output.path)")
