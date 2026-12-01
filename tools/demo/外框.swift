// 幫 iPhone 16 Pro 的螢幕錄影套上玫瑰金外框（含動態島），輸出 1080x1920 的 mp4。只用系統內建框架。
// 用法：swift tools/demo/外框.swift 錄影.mov 輸出.mp4 [起秒 迄秒]
//       swift tools/demo/外框.swift 錄影.mov 預覽.png --still 秒
// 加 --alpha 就不畫背景和陰影，輸出透明背景的 HEVC with alpha（副檔名用 .mov，不含聲音）
import AVFoundation
import AppKit
import CoreImage

let alpha = CommandLine.arguments.contains("--alpha")
let args = CommandLine.arguments.dropFirst().filter { $0 != "--alpha" }
guard args.count >= 2 else { print("用法：外框.swift 輸入 輸出 [起秒 迄秒 | --still 秒]"); exit(2) }
let input = URL(fileURLWithPath: args[0]), output = URL(fileURLWithPath: args[1])

let canvas = CGSize(width: 1080, height: 1920)
// 以下尺寸用螢幕原始像素（1206x2622）為單位，最後一起縮放
let screen = CGSize(width: 1206, height: 2622)
let bezel: CGFloat = 30, rim: CGFloat = 22
let body = CGSize(width: screen.width + (bezel + rim) * 2, height: screen.height + (bezel + rim) * 2)
let scale = canvas.height * 0.93 / body.height
let origin = CGPoint(x: (canvas.width - body.width * scale) / 2, y: (canvas.height - body.height * scale) / 2)

func color(_ hex: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}
func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil) }
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

// 機身、玻璃、螢幕的圓角照官網的超圓角輪廓裁切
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

/// 畫一張畫布大小的圖；phone 座標系以機身左下角為原點
func layer(_ draw: (CGContext) -> Void) -> CIImage {
    let c = CGContext(data: nil, width: Int(canvas.width), height: Int(canvas.height), bitsPerComponent: 8, bytesPerRow: 0,
                      space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    draw(c)
    return CIImage(cgImage: c.makeImage()!)
}
func phoneSpace(_ c: CGContext) { c.translateBy(x: origin.x, y: origin.y); c.scaleBy(x: scale, y: scale) }
/// 拉絲金屬感的玫瑰金：幾段明暗交錯的斜向漸層
func roseGold(_ c: CGContext, _ path: CGPath) {
    c.saveGState(); c.addPath(path); c.clip()
    let g = CGGradient(colorsSpace: srgb, colors: [0xF8DAD1, 0xC68C82, 0xEBC0B5, 0xB4776F, 0xDDA99F, 0xF4D2C8, 0xAE726B].map { color($0) } as CFArray,
                       locations: [0, 0.16, 0.34, 0.52, 0.7, 0.86, 1])!
    let b = path.boundingBox
    c.drawLinearGradient(g, start: CGPoint(x: b.minX, y: b.maxY), end: CGPoint(x: b.maxX, y: b.minY), options: [])
    c.restoreGState()
}
let bodyRect = CGRect(origin: .zero, size: body)
let screenRect = bodyRect.insetBy(dx: bezel + rim, dy: bezel + rim)

let base = layer { c in
    let bg = CGGradient(colorsSpace: srgb, colors: [color(0xFCF6F3), color(0xE9D3CD)] as CFArray, locations: [0, 1])!
    if !alpha { c.drawLinearGradient(bg, start: CGPoint(x: 0, y: canvas.height), end: .zero, options: []) }
    phoneSpace(c)
    // 側鍵：左邊是動作按鈕和音量鍵，右邊是側邊按鈕和相機控制（數字是離機身頂端的距離和長度）
    for (left, top, len, out) in [(true, 500.0, 140.0, 13.0), (true, 730, 250, 13), (true, 1030, 250, 13), (false, 830, 390, 13), (false, 1720, 270, 7)] {
        let r = CGRect(x: left ? -out : body.width - 14, y: body.height - top - len, width: out + 14, height: len)
        roseGold(c, rounded(r, 7))
        c.addPath(rounded(r, 7)); c.setStrokeColor(color(0x8E5A54)); c.setLineWidth(2); c.strokePath()
    }
    let outer = outline("body", bodyRect)
    c.saveGState()
    if !alpha { c.setShadow(offset: CGSize(width: 0, height: -26), blur: 60, color: color(0x5A2E2A, 0.32)) }
    c.addPath(outer); c.setFillColor(color(0xC68C82)); c.fillPath()
    c.restoreGState()
    roseGold(c, outer)
    for (inset, hex, alpha, width) in [(1.5, 0x8E5A54, 1.0, 3.0), (6, 0xFFEDE7, 0.85, 3), (rim - 2, 0x8E5A54, 0.9, 4)] {
        c.addPath(outline(inset < rim / 2 ? "body" : "glass", bodyRect.insetBy(dx: inset, dy: inset)))
        c.setStrokeColor(color(hex, alpha)); c.setLineWidth(width); c.strokePath()
    }
    c.addPath(outline("glass", bodyRect.insetBy(dx: rim, dy: rim))); c.setFillColor(color(0x0A0A0C)); c.fillPath()
}
let mask = layer { c in
    c.setFillColor(color(0x000000)); c.fill(CGRect(origin: .zero, size: canvas))
    phoneSpace(c); c.addPath(outline("display", screenRect)); c.setFillColor(color(0xFFFFFF)); c.fillPath()
}
// 錄影裡沒有動態島，位置對齊狀態列
let island = layer { c in
    phoneSpace(c)
    c.addPath(rounded(CGRect(x: screenRect.midX - 189, y: screenRect.maxY - 42 - 111, width: 378, height: 111), 55.5))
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

let ci = CIContext()
if alpha, args.count == 4, args[2] == "--still" {
    let source = try await AVAssetImageGenerator(asset: asset).image(at: CMTime(seconds: Double(args[3])!, preferredTimescale: 600)).image
    let image = ci.createCGImage(framed(CIImage(cgImage: source)), from: CGRect(origin: .zero, size: canvas))!
    try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: output)
} else if args.count == 4, args[2] == "--still" {
    let g = AVAssetImageGenerator(asset: asset)
    g.videoComposition = composition
    let image = try await g.image(at: CMTime(seconds: Double(args[3])!, preferredTimescale: 600)).image
    try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: output)
} else if alpha {
    // 系統的匯出流程會把透明度丟掉，所以逐格讀出、合成、寫入
    guard !FileManager.default.fileExists(atPath: output.path) else { print("\(output.path) 已經存在"); exit(1) }
    let whole = try await asset.load(.duration)
    let range = args.count == 4 ? CMTimeRange(start: CMTime(seconds: Double(args[2])!, preferredTimescale: 600),
                                              end: CMTime(seconds: Double(args[3])!, preferredTimescale: 600))
                                : CMTimeRange(start: .zero, duration: whole)
    let bgra: [String: Any] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
    let reader = try AVAssetReader(asset: asset)
    let frames = AVAssetReaderTrackOutput(track: try await asset.loadTracks(withMediaType: .video)[0], outputSettings: bgra)
    reader.add(frames); reader.timeRange = range
    let writer = try AVAssetWriter(outputURL: output, fileType: .mov)
    let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.hevcWithAlpha, AVVideoWidthKey: Int(canvas.width), AVVideoHeightKey: Int(canvas.height),
        AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                                    AVVideoTransferFunctionKey: kCVImageBufferTransferFunction_sRGB as String,
                                    AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 10_000_000]])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: bgra.merging(
        [kCVPixelBufferWidthKey as String: Int(canvas.width), kCVPixelBufferHeightKey as String: Int(canvas.height)]) { a, _ in a })
    writer.add(video)
    guard reader.startReading(), writer.startWriting() else { print(reader.error ?? writer.error!); exit(1) }
    writer.startSession(atSourceTime: .zero)
    // 不做色彩轉換，錄影的像素值原樣寫回去，色彩標記也和 QuickTime 錄影一樣（sRGB），否則深色會偏亮
    let raw = CIContext(options: [.workingColorSpace: NSNull()])
    var last = CMTime.invalid
    while let sample = frames.copyNextSampleBuffer() {
        guard let pixels = CMSampleBufferGetImageBuffer(sample) else { continue }
        let time = max(.zero, CMSampleBufferGetPresentationTimeStamp(sample) - range.start)
        if last.isValid, time <= last { continue }
        while !video.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 3_000_000) }
        let ok = autoreleasepool { () -> Bool in
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
            raw.render(framed(CIImage(cvPixelBuffer: pixels)), to: buffer!, bounds: CGRect(origin: .zero, size: canvas), colorSpace: nil)
            return adaptor.append(buffer!, withPresentationTime: time)
        }
        guard ok else { print(writer.error!); exit(1) }
        last = time
    }
    guard reader.status == .completed else { print(reader.error!); exit(1) }
    video.markAsFinished()
    writer.endSession(atSourceTime: range.duration)
    await writer.finishWriting()
    guard writer.status == .completed else { print(writer.error!); exit(1) }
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
