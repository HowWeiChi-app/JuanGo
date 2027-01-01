import Foundation

/// The free version's 1,000-word limit. Android has the same rule in word_quota.dart;
/// both are checked against tools/tests/單字上限案例.json.
/// Only Foundation here, so tools/tests/單字上限測試.sh can compile it on its own.
enum WordQuota {
    static let limit = 1000
    /// 「已用 x / 1000」 shows from this many words on
    static let showFrom = 900
    static let fullMessage = "免費版最多 1000 個單字，升級 Pro 即無上限"

    /// Whether a saved word takes one of the 1,000 places: it is in 我的單字, 喜歡 or one of the user's lists,
    /// and is neither 大考 vocabulary (level 1–6) nor a word added from an exam's missed words.
    /// `inList` 用到才讀：問一個字在哪些清單要查資料庫
    static func counts(cefr: String, fromExam: Bool, inMyWords: Bool, favorite: Bool, inList: @autoclosure () -> Bool) -> Bool {
        !fromExam && !examLevels.contains(cefr) && (inMyWords || favorite || inList())
    }

    /// Which of the words being added may go in, in order. `wanted[i]` is whether word i would take a new place;
    /// words that don't always go in, the others until the places run out.
    static func fit(_ wanted: [Bool], used: Int, unlimited: Bool) -> [Bool] {
        if unlimited { return wanted.map { _ in true } }
        var room = max(0, limit - used)
        return wanted.map { takes in
            guard takes else { return true }
            guard room > 0 else { return false }
            room -= 1
            return true
        }
    }

    /// 「已用 x / 1000」, or nil while there is no need to show it.
    static func usage(_ used: Int, unlimited: Bool) -> String? {
        unlimited || used < showFrom ? nil : "已用 \(used) / \(limit)"
    }

    // MARK: Over the limit: 30 days of grace after Pro ends, then read-only; nothing is deleted

    /// Days after going over the limit during which words can still be added.
    static let graceDays = 30

    /// How many counted words are over the limit.
    static func over(_ used: Int) -> Int { max(0, used - limit) }

    /// When adding stops for someone who went over the limit at `since`.
    static func freezeDate(since: Date) -> Date { since.addingTimeInterval(Double(graceDays) * 86_400) }

    enum Status: Equatable {
        /// within the limit, or Pro
        case ok
        /// over the limit with days left (a part of a day counts as one): words can still be added
        case grace(daysLeft: Int)
        /// over the limit and the 30 days have passed: adding counted words is paused
        case readOnly
    }

    /// The 30 days are only for someone whose Pro ended (`hadPro`); anyone else over the limit (say from restoring a
    /// backup file) is read-only straight away. `since` is when the limit was first passed after Pro ended, and
    /// stays until Pro is back, so deleting words and bringing them back doesn't start the days again;
    /// nil while it hasn't been noted yet, which counts as just now.
    static func status(used: Int, since: Date?, hadPro: Bool, now: Date, unlimited: Bool) -> Status {
        if unlimited || used <= limit { return .ok }
        guard hadPro else { return .readOnly }
        guard let since else { return .grace(daysLeft: graceDays) }
        let left = Int((freezeDate(since: since).timeIntervalSince(now) / 86_400).rounded(.up))
        return left > 0 ? .grace(daysLeft: min(left, graceDays)) : .readOnly
    }

    /// Which of the three warnings is due: 1 on going over, 2 with 7 days left, 3 with 1 day left.
    static func warning(daysLeft: Int) -> Int { daysLeft <= 1 ? 3 : daysLeft <= 7 ? 2 : 1 }

    static let overMessage = "所有單字均會保留，仍可瀏覽與複習，僅暫停新增；刪減至 1000 個以內或訂閱 Pro 後即可繼續新增。"

    /// `date` is the day adding stops, e.g. 「12/28」.
    static func graceMessage(date: String) -> String {
        "\(date) 起超過 1000 個會暫停新增，已儲存的單字不會刪除。"
    }
}
