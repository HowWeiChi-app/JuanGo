import Foundation

/// 對戰規則的線上資源包：伺服器 `battle_rules()`（juango_battle_rules，對應 supabase/對戰規則.json）。
/// 啟動時下載、存在本機；沒下載過或失敗就用內建值，所以離線也能用。
/// 伺服器的計分、配對、排位都直接讀同一張表；這裡只是讓 App 的顯示和離線練習跟它一致。
@MainActor enum BattleBalance {
    /// 配對時間（伺服器 battle_find 用同一組值）
    struct Match: Codable {
        var start, grow, growS, wide, wideS, botBase: Int
        var botS: [Int]
    }
    /// 每題分數（同 battle_points）
    struct Points: Codable {
        var correct: Int
        var speed, minMs: Double
        var kneeMs, knee, steepMs, steep: Double?
    }
    struct Pack: Codable {
        var match: Match
        var rounds: Int
        var roundMs, revealMs: Double
        var points: Points
        var freeDaily: Int
    }

    static let defaults = Pack(
        match: Match(start: 10, grow: 20, growS: 10, wide: 200, wideS: 6, botBase: 5, botS: [3, 6]),
        rounds: 10, roundMs: 10_000, revealMs: 3_000,
        points: Points(correct: 33, speed: 67, minMs: 400, kneeMs: 1_000, knee: 65.2, steepMs: 3_500, steep: 51.5),
        freeDaily: 10)

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    private static let file: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("battle_rules.json")
    }()

    private static var cached: Pack? = {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? decoder.decode(Pack.self, from: data)
    }()

    /// 目前生效的規則（下載過用下載的，否則內建）
    static var current: Pack { cached ?? defaults }
    static var match: Match { current.match }

    /// 向伺服器要最新規則；失敗就保留舊的
    static func refresh() async {
        do {
            let data = try await Cloud.shared.rpc("battle_rules", timeout: 10)
            let pack = try decoder.decode(Pack.self, from: data)
            cached = pack
            try? data.write(to: file, options: .atomic)
        } catch {
            // 離線或伺服器忙：下次再試
        }
    }

    /// 一題的分數：照 battle_points（伺服器）的三段曲線算，0.4 秒內答對只給正確分
    static func points(ms: Double, correct: Bool) -> Int {
        let p = current.points
        guard correct else { return 0 }
        let lim = current.roundMs
        let t0 = p.minMs, t1 = p.kneeMs ?? t0, t2 = p.steepMs ?? t0
        let s0 = p.speed, s1 = p.knee ?? s0, s2 = p.steep ?? s0
        if ms < t0 { return p.correct }
        let t = min(max(ms, 0), lim)
        var v: Double
        if t <= t1 {
            v = t1 == t0 ? s0 : s0 - (s0 - s1) * (t - t0) / (t1 - t0)
        } else if t <= t2 {
            let a = t1 == t0 ? 0 : (s0 - s1) / (t1 - t0)
            let u = t - t1
            let c = t2 == t1 ? 0 : (s1 - s2 - a * (t2 - t1)) / ((t2 - t1) * (t2 - t1))
            v = s1 - a * u - c * u * u
        } else {
            v = lim == t2 ? s0 : s2 * (lim - t) / (lim - t2)
        }
        return Int((Double(p.correct) + max(v, 0) + 0.5).rounded(.down))
    }
}
