import Foundation

/// 字庫戰爭進度同步：通關進度、圖鑑、進行中的局跟著帳號走（supabase/38_字庫戰爭同步.sql）。
/// 合併在伺服器算；局只有同平台的另一台接得上。
struct WWSyncReply {
    var season: String
    var progress: Int
    var dex: [String: WWRecord]
    var run: WordWarRun?
    var runAt: Int64
    var platform: String
}

enum WWSync {
    /// 本機的局最後一次存檔的時間（毫秒）；清掉局也算一次
    static var runAt: Int64 {
        get { Int64(UserDefaults.standard.double(forKey: "wordwar.runAt")) }
        set { UserDefaults.standard.set(Double(newValue), forKey: "wordwar.runAt") }
    }
    static func touch() { runAt = Int64(Date.now.timeIntervalSince1970 * 1000) }

    private static func object<T: Encodable>(_ v: T) -> Any? {
        (try? JSONEncoder().encode(v)).flatMap { try? JSONSerialization.jsonObject(with: $0) }
    }
    /// 兩個平台共用的局：亂數狀態用有號 64 位元（Dart 的 int）。iOS 內部是無號，上傳時轉過去、下載時轉回來
    private static func wireRun(_ r: WordWarRun) -> Any? {
        guard var o = object(r) as? [String: Any] else { return nil }
        o["rng"] = ["state": Int64(bitPattern: r.rng.state)]
        return o
    }
    private static func localRun(_ any: Any) -> WordWarRun? {
        guard var o = any as? [String: Any], var g = o["rng"] as? [String: Any], let n = g["state"] as? NSNumber else { return nil }
        g["state"] = NSNumber(value: UInt64(bitPattern: n.int64Value))
        o["rng"] = g
        guard let d = try? JSONSerialization.data(withJSONObject: o), var r = try? JSONDecoder().decode(WordWarRun.self, from: d) else { return nil }
        r.purgeUnknown()
        return r
    }

    /// 開新局（supabase/39_字庫戰爭開局.sql）：回傳要玩的局——帳號上已有進行中的就是那一局；nil 是今天的免費場用完
    static func open(season: String, run: WordWarRun) async throws -> WordWarRun? {
        touch()
        let args: [String: Any] = ["p_season": season, "p_run": wireRun(run) ?? NSNull(), "p_run_at": runAt, "p_platform": "ios"]
        let data = try await Cloud.shared.rpc("wordwar_open", args, timeout: 15)
        guard let j = try JSONSerialization.jsonObject(with: data) as? [String: Any], let ok = j["ok"] as? Bool else { throw URLError(.cannotParseResponse) }
        guard ok else { return nil }
        guard j["resumed"] as? Bool == true else { return run }
        guard let r = j["run"].flatMap(localRun) else { throw URLError(.cannotDecodeContentData) }
        runAt = (j["run_at"] as? NSNumber)?.int64Value ?? runAt
        return r
    }

    static func sync(season: String, progress: Int, run: WordWarRun?) async throws -> WWSyncReply {
        let args: [String: Any] = [
            "p_season": season, "p_progress": progress,
            "p_dex": object(WWRecord.all) ?? [String: Any](),
            "p_run": run.flatMap { wireRun($0) } ?? NSNull(),
            "p_run_at": runAt, "p_platform": "ios",
        ]
        let data = try await Cloud.shared.rpc("wordwar_sync", args, timeout: 15)
        guard let j = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw URLError(.cannotParseResponse) }
        let dex = (j["dex"]).flatMap { try? JSONSerialization.data(withJSONObject: $0) }
            .flatMap { try? JSONDecoder().decode([String: WWRecord].self, from: $0) } ?? [:]
        var remote: WordWarRun?
        if let r = j["run"], !(r is NSNull) { remote = localRun(r) }
        return WWSyncReply(season: j["season"] as? String ?? "", progress: j["progress"] as? Int ?? 0, dex: dex, run: remote,
                           runAt: (j["run_at"] as? NSNumber)?.int64Value ?? 0, platform: j["platform"] as? String ?? "")
    }
}
