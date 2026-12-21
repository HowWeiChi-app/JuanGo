// MARK: - HWC Chunker 錄影模式（只在「捲字 Dev」，環境變數 JUANGO_CHUNKER=1）
// 用的是正常的 App 介面：直接開在「新增」分頁，按「貼上」就貼上寫死的範例文章（不讀剪貼簿，也不會跳出「允許貼上」），
// 「模型找到的片語」直接用寫死的結果（是 HWC Chunker 在手機上實際跑出來的），不載入模型，錄影時不會因為載模型或推論掉格。
import SwiftUI
import QuartzCore

enum ChunkerMode {
    /// 只有 Dev 版（bundle id 以 .dev 結尾）才會進來，正式版和 TestFlight 碰不到。
    static var on: Bool { DevPhrases.isDevBuild && ProcessInfo.processInfo.environment["JUANGO_CHUNKER"] != nil }
    static var timing: Bool { ProcessInfo.processInfo.environment["JUANGO_TIMING"] != nil }   // 跑真的模型並印出每個片語的辨識時間
    static var measure: Bool { ProcessInfo.processInfo.environment["JUANGO_FPS"] != nil }

    static let article = """
    When I first moved to the city, I had to get used to a very different way of life. I could not keep up with the fast pace at work, and I often felt that I was falling behind. My apartment was small, and the street outside was never quiet. Every morning I took the same crowded train to the office.
    In the end, I decided to take a break and think about what really mattered to me. I made a list of things I wanted to focus on. It turned out that I had been taking on too much, so I learned to say no. My manager was surprised at first, but she soon came to rely on my honest answers.
    On weekends I started to look forward to long walks by the river. I met a few neighbors who were happy to point out the best cafes nearby. We often talked about books, music, and the places we hoped to visit. One of them taught me how to cook a simple soup.
    Little by little, the city stopped feeling strange. I found a small bookshop and spent hours there, looking through old magazines. I began to take advantage of every free evening to learn new things. I signed up for a class, and I was excited to meet people from all over the world.
    Of course, there were hard days too. Sometimes I missed my family so much that I wanted to give up and go home. Instead of staying silent, I called my mother and told her how I felt. She reminded me that every change takes time, and that I should be proud of how far I had come.
    Looking back, I am grateful for the people who helped me carry on. I am also aware of how much I have grown. Rather than fear the unknown, I now try to look for the good in it. At the same time, I know there is still a long way to go, but I no longer give up when things get tough.
    """

    /// 寫死的時間表：[每句辨識完的時刻（ms，從開始分析算起），該句的片語與信心]。
    /// 在 iPhone 16 Pro 上用真的模型量到的（模型已載入的那一輪：每句推論約 30 ms，全篇 322 ms；第一次要載模型，第一句會多花約 1 秒）。
    static let schedule: [(ms: Int, phrases: [(String, Double)])] = [
        (158, [("get used to", 0.987)]),
        (192, [("keep up with", 0.991), ("falling behind", 0.997)]),
        (222, [("in the end", 0.997), ("take a break", 0.997), ("think about", 0.744)]),
        (255, [("turned out", 0.998), ("taking on", 0.997)]),
        (283, [("looking back", 0.998), ("grateful for", 0.994), ("carry on", 0.997)]),
        (322, [("at the same time", 0.997), ("give up", 0.998)]),
    ]

    /// 寫死的中文意思（錄影模式不查字典、不做 AI 翻譯）
    static let meanings: [String: String] = [
        "get used to": "習慣於", "keep up with": "跟上", "falling behind": "落後", "in the end": "最後；終究",
        "take a break": "休息一下", "think about": "思考；考慮", "turned out": "結果是；原來", "taking on": "承擔；接下",
        "looking back": "回頭看", "grateful for": "感激", "carry on": "繼續下去", "at the same time": "同時", "give up": "放棄",
    ]
    /// 中文意思比片語晚出現的時間
    static let meaningDelay = 200

    /// 照時間表重播：片語在實測的時刻出現，中文意思各晚 0.2 秒、照片語的順序出現。
    /// 其餘時間完全閒置（沒有模型、沒有輪詢、沒有動畫計時器）。
    static func replay(onUpdate: (@MainActor ([DevPhrases.Found]) -> Void)?, onMeaning: (@MainActor (String) -> Void)?) async -> [DevPhrases.Found] {
        enum Event { case phrase(Int), meaning(String) }
        var events: [(ms: Int, order: Int, e: Event)] = []
        var n = 0
        for (k, step) in schedule.enumerated() {
            events.append((step.ms, n, .phrase(k)))
            for (p, sc) in step.phrases where sc >= 0.7 { n += 1; events.append((step.ms + meaningDelay, n, .meaning(p))) }
            n += 1
        }
        events.sort { ($0.ms, $0.order) < ($1.ms, $1.order) }
        var agg: [DevPhrases.Found] = []
        let t0 = ContinuousClock.now
        for ev in events {
            try? await ContinuousClock().sleep(until: t0 + .milliseconds(ev.ms))
            switch ev.e {
            case .phrase(let k):
                for (p, sc) in schedule[k].phrases where sc >= 0.7 { agg.append(DevPhrases.Found(term: p, count: 1, score: sc)) }
                let r = agg.sorted { $0.score > $1.score }
                if let onUpdate { await MainActor.run { onUpdate(r) } }
            case .meaning(let t):
                if let onMeaning { await MainActor.run { onMeaning(t) } }
            }
        }
        return agg.sorted { $0.score > $1.score }
    }
}

/// 量畫面實際幀率（JUANGO_FPS=1 時每 2 秒在主控台印一行：平均幀率、最長一幀、超過 20ms 的幀數）。
/// 鎖在 60Hz：螢幕錄影是 60fps，跑 120 沒有意義。
final class FPSProbe: NSObject {
    static let shared = FPSProbe()
    private var link: CADisplayLink?
    private var last = CACurrentMediaTime(), windowStart = CACurrentMediaTime()
    private var frames = 0, slow = 0, worst = 0.0
    func start() {
        guard link == nil else { return }
        let l = CADisplayLink(target: self, selector: #selector(tick))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
        l.add(to: .main, forMode: .common); link = l
    }
    @objc private func tick(_ l: CADisplayLink) {
        let now = CACurrentMediaTime(), dt = now - last; last = now
        frames += 1; worst = max(worst, dt); if dt > 0.020 { slow += 1 }
        if now - windowStart >= 2 {
            print(String(format: "FPS %.1f  最長一幀 %.1f ms  超過20ms %d 幀", Double(frames) / (now - windowStart), worst * 1000, slow))
            frames = 0; slow = 0; worst = 0; windowStart = now
        }
    }
}
