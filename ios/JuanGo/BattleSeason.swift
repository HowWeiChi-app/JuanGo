import SwiftUI

// MARK: - 對戰主題橫幅（supabase 46、48、49）
// 主題名稱、說明、徽章、考試日期全部來自資料庫，App 不寫死；2026 年或主題未啟用時伺服器回傳空，橫幅隱藏。

/// battle_season_info() 的回傳
struct BattleSeasonInfo: Decodable {
    var season: String?
    var slot: Int?
    var themeKey: String?
    var title: String?
    var examTarget: String?
    var description: String?
    var badgeName: String?
    var themeEnabled: Bool?
    var firstDay: String?
    var lastDay: String?
}

/// juango_battle_exam_dates 的一列（公開可讀）
struct BattleExamDate: Decodable {
    var examKey: String
    var startsOn: String
    var endsOn: String
}

/// 快取的整包資料：橫幅、本季結算徽章、考試日期
struct BattleSeasonBundle {
    var info: BattleSeasonInfo
    var badgeName: String?
    var exams: [BattleExamDate]
}

@MainActor
enum BattleSeasonStore {
    /// 快取約 6 小時；App 啟動、回前景時刷新
    private static let ttl: TimeInterval = 6 * 3600
    private static var cached: BattleSeasonBundle?
    private static var fetchedAt: Date?

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    /// 回傳目前應顯示的資料；沒有主題或失敗時回傳 nil（橫幅隱藏）
    static func bundle(force: Bool = false) async -> BattleSeasonBundle? {
        #if DEBUG
        if let demo = demoBundle() { return demo }
        #endif
        if !force, let fetchedAt, Date.now.timeIntervalSince(fetchedAt) < ttl { return cached }
        guard Cloud.shared.signedIn else { return nil }
        do {
            let data = try await Cloud.shared.rpc("battle_season_info", timeout: 10)
            guard let info = try? decoder.decode(BattleSeasonInfo?.self, from: data),
                  info.themeEnabled == true, let slot = info.slot else {
                cached = nil; fetchedAt = .now
                return nil
            }
            let badge = try await badgeName(slot: slot)
            let exams = (try? await examDates()) ?? []
            let bundle = BattleSeasonBundle(info: info, badgeName: badge, exams: exams)
            cached = bundle; fetchedAt = .now
            return bundle
        } catch {
            // 失敗時保留舊快取，不讓橫幅閃爍
            return cached
        }
    }

    /// 本季結算徽章：用 slot 查主題表（窗口期的 badge_name 會跟窗口主題走，不能用）
    private static func badgeName(slot: Int) async throws -> String? {
        let url = restURL("juango_battle_season_themes", [
            URLQueryItem(name: "select", value: "slot,badge_name"),
            URLQueryItem(name: "slot", value: "eq.\(slot)"),
        ])
        let d = try await Cloud.shared.sendRaw(url, method: "GET", timeout: 10)
        struct Row: Decodable { var slot: Int; var badgeName: String? }
        return (try decoder.decode([Row].self, from: d)).first?.badgeName
    }

    private static func examDates() async throws -> [BattleExamDate] {
        let url = restURL("juango_battle_exam_dates", [
            URLQueryItem(name: "select", value: "exam_key,starts_on,ends_on"),
        ])
        let d = try await Cloud.shared.sendRaw(url, method: "GET", timeout: 10)
        return try decoder.decode([BattleExamDate].self, from: d)
    }

    private static func restURL(_ table: String, _ query: [URLQueryItem]) -> URL {
        var c = URLComponents(url: CloudConfig.url.appendingPathComponent("rest/v1/" + table), resolvingAgainstBaseURL: false)!
        c.queryItems = query
        return c.url!
    }

    // MARK: 考試倒數

    /// 台灣日期的 yyyy-MM-dd 解析
    static let taipei: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Taipei")!
        return c
    }()
    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.calendar = taipei
        f.timeZone = taipei.timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func examLabel(_ key: String) -> String? {
        switch key {
        case "gsat": return "學測"
        case "cap": return "會考"
        default: return nil
        }
    }

    /// 下一場考試（尚未結束）在 100 天內才回傳：(名稱, 倒數天數)；考試中回傳 0
    static func nextExam(in exams: [BattleExamDate], now: Date = .now) -> (name: String, days: Int)? {
        let today = taipei.startOfDay(for: now)
        let upcoming = exams.compactMap { e -> (String, Date, Date, String)? in
            guard let name = examLabel(e.examKey), let s = dayFormat.date(from: e.startsOn),
                  let end = dayFormat.date(from: e.endsOn) else { return nil }
            return (name, s, end, e.examKey)
        }
        .filter { $0.2 >= today }
        .sorted { $0.1 < $1.1 }
        guard let next = upcoming.first else { return nil }
        let days = taipei.dateComponents([.day], from: today, to: next.1).day ?? 0
        if days < 0 { return (next.0, 0) }
        guard days <= 100 else { return nil }
        return (next.0, days)
    }

    #if DEBUG
    /// 截圖用：JUANGO_BATTLE_SEASON=1 顯示示範橫幅（文案只為畫面預覽，正式值由資料庫回傳）
    private static func demoBundle() -> BattleSeasonBundle? {
        guard ProcessInfo.processInfo.environment["JUANGO_BATTLE_SEASON"] == "1" else { return nil }
        let info = BattleSeasonInfo(season: "2027 S2", slot: 2, themeKey: "demo", title: "會考決戰",
                                    examTarget: "cap", description: "示範橫幅", badgeName: "決戰卷王",
                                    themeEnabled: true, firstDay: nil, lastDay: nil)
        let exam = BattleExamDate(examKey: "cap", startsOn: "2027-05-15", endsOn: "2027-05-16")
        return BattleSeasonBundle(info: info, badgeName: "決戰卷王", exams: [exam])
    }
    #endif
}

/// 對戰首頁的主題橫幅
struct BattleSeasonBanner: View {
    let bundle: BattleSeasonBundle
    private var countdown: (name: String, days: Int)? { BattleSeasonStore.nextExam(in: bundle.exams) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(bundle.info.title ?? "").font(.app(.headline, .bold))
                Spacer()
                if let cd = countdown {
                    Text(cd.days == 0 ? "\(cd.name)考試中" : "\(cd.name)倒數 \(cd.days) 天")
                        .font(.app(.caption, .semibold)).foregroundStyle(Color.themeAccent)
                }
            }
            if let d = bundle.info.description, !d.isEmpty {
                Text(d).font(.app(.subheadline)).foregroundStyle(.textSecondary)
            }
            if let badge = bundle.badgeName, !badge.isEmpty {
                Label("本季結算徽章：\(badge)", systemImage: "rosette")
                    .font(.app(.footnote, .semibold)).foregroundStyle(Color.themeAccent)
            }
        }
        .padding(.vertical, 4)
    }
}

/// 離線練習等沒有伺服器時的賽季名稱，規則和 battle_season_info 一樣：2026 以前六季（每兩個月），2027 起四季（每三個月）
enum BattleSeasonLabel {
    static func current(now: Date = .now) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Taipei")!
        let y = c.component(.year, from: now), m = c.component(.month, from: now)
        return y < 2027 ? "\(y) S\((m - 1) / 2 + 1)" : "\(y) S\((m - 1) / 3 + 1)"
    }
}
