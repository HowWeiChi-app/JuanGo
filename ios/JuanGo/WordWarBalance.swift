import Foundation

/// 字庫戰爭可線上更新的數值（tools/wordwar/make_update.py 產生）。沒下載過就用內建值。
struct WWBalance: Codable {
    struct Group: Codable { var n: Int; var hp, atk: Double; var boss: Bool }
    var power: Double
    var rewardGold: Int
    var enemies: [String: [[Group]]]     // 節點索引 → 波 → 敵人組
    var shields: [String: Double]
    var damage: [String: Int]
    // 以下可省略，省略就用內建值
    var itemValues: [String: Double]?    // 裝備主效果；"fit" 是詞性適配倍率
    var itemPrices: [String: Int]?
    var enemyGrowth, allyGrowth: Double?  // 每一級難度
    var planes: [Double]?                // 三個位面的敵人倍率
    var floors, starts: [Int]?           // J1～J6 的層數與起始難度

    var extra: [String: Double]?         // 其他單一數值，鍵見 defaults
    var lists: [String: [Double]]?       // 其他整組數值，鍵見 defaultLists

    static let defaults: [String: Double] = ["earlyHeal": 40, "goldCap": 10, "compoundOff": 0.3, "bountySeconds": 5, "bountyRefund": 0.5, "scholarShift": 5, "scholarGold": 5, "hellShift": 8, "hellLevel": 4, "steadyShift": -3, "steadyHealth": 1.25, "strategyGold": 3, "inflation": 1, "strictFine": 2, "forgetting": 0.3, "longLetters": 8, "longSlow": 0.2, "picky": 0.35, "gale": 0.4, "winHeal": 2, "maxHealth": 100, "lateHealth": 80, "lateTier": 5, "promoHealth": 0.7, "promoBoss": 1.25, "boxHeal": 0.2, "insuranceGold": 4, "betCost": 3, "betPrize": 9, "bloodHealth": 10, "bloodGold": 6, "altarGold": 3, "gambleLoss": 15, "scale": 10.37, "enemyAtk": 0.275, "aoeSpread": 0.25, "damagePieces": 4, "nodeXP": 2, "ultGain": 25, "ultHit": 10, "ultPower": 2.5, "traitSpd": 80, "traitDamage": 0.3, "bossAoeEvery": 3, "playTotalMs": 55000, "playMinMs": 450, "playMaxMs": 1200, "playExtraMs": 110, "playFast": 2]
    static let defaultLists: [String: [Double]] = ["comboAgain": [0.05, 0.1, 0.15, 0.15], "backSlots": [3, 3, 4, 4, 5, 6], "hellStars": [1, 2, 3, 5], "affixCount": [1, 1, 1, 2, 3, 4], "costPower": [0.8, 1, 1.2, 1.45, 1.7, 2], "starAtk": [1, 1.6, 2.5, 4.2], "starHp": [1, 1.8, 3.2, 5.5], "starSpd": [1, 1.1, 1.2, 1.3], "timeLimit": [450, 375, 300], "verbParts": [0.27, 0.32, 0.41], "bossParts": [0.43, 0.57], "traitBuff": [0.2, 0.3, 0.45], "traitHaste": [0.1, 0.15, 0.25], "traitPull": [0.25, 0.4, 1.0], "gradeHealth": [40, 70, 85, 100], "gradeSteps": [1, 2, 3, 3, 3]]
    static func v(_ k: String) -> Double { current.extra?[k] ?? defaults[k]! }
    static func i(_ k: String) -> Int { Int(v(k)) }
    static func list(_ k: String) -> [Double] { current.lists?[k] ?? defaultLists[k]! }

    static let defaultItems: [String: Double] = ["blade": 0.2, "scope": 0.15, "boots": 0.15, "gloves": 0.15, "shield": 0.25,
                                                 "charm": 100, "piggy": 1, "coupon": 1, "myth": 0.35, "notebook": 0.06, "mistakes": 0.05, "fit": 1.5]
    func item(_ k: String) -> Double { itemValues?[k] ?? Self.defaultItems[k] ?? 0 }

    static let builtIn: WWBalance = {
        func g(_ n: Int, _ hp: Double, _ atk: Double, boss: Bool = false) -> Group { Group(n: n, hp: hp, atk: atk, boss: boss) }
        return WWBalance(power: 2.1, rewardGold: 5, enemies: [
            "0": [[g(4, 5000, 80)]], "1": [[g(3, 17900, 80)]], "3": [[g(4, 5000, 90)]],
            "4": [[g(2, 17900, 80), g(1, 53600, 160, boss: true)]], "5": [[g(4, 16100, 110)], [g(3, 14200, 110)]],
            "7": [[g(4, 5000, 120)]], "8": [[g(2, 26700, 120), g(1, 107000, 250, boss: true)]],
            "9": [[g(5, 17900, 160)], [g(3, 17900, 160)]], "11": [[g(4, 5000, 160)]],
            "12": [[g(3, 26700, 170)], [g(1, 187400, 380, boss: true)]]],
            shields: ["5": 80, "8": 150, "9": 150, "12": 250],
            damage: ["1": 6, "4": 12, "5": 10, "8": 20, "9": 15, "12": 30])
    }()

    static func WWDefaultCount(_ k: String) -> Int? { defaultLists[k]?.count }

    /// 下載的整包：版本、規則表、數值
    struct Pack: Codable {
        var version: Int
        var rules: WWRules?
        var balance: WWBalance?

        /// 壞的或不完整的檔案不能用，免得開局就閃退
        var isValid: Bool {
            if let r = rules, !(r.nodes.count == 13 && r.cards.count == 6 && r.perLevel.count == 6 && r.levelCost.count == 5
                && r.population.count == 6 && r.odds.count == 6 && r.odds.allSatisfy { $0.count == 6 && $0.reduce(0, +) > 0 }
                && r.starCopies.count == 4 && r.slots > 0 && r.interest.per > 0) { return false }
            if let b = balance, !(b.power > 0 && ["1", "4", "5", "8", "9", "12"].allSatisfy { b.enemies[$0]?.isEmpty == false }) { return false }
            if let b = balance {
                if let p = b.planes, !(p.count == 3 && p.allSatisfy { $0 > 0 }) { return false }
                if let f = b.floors, !(f.count == 6 && f.allSatisfy { (1...60).contains($0) }) { return false }
                if let s = b.starts, !(s.count == 6 && s.allSatisfy { $0 > 0 }) { return false }
                // 其他數值：範圍離譜或長度不對就整包不用
                for (k, x) in b.extra ?? [:] where !(x.isFinite && abs(x) <= 100_000 && (x >= 0 || k == "steadyShift")) { return false }
                for (k, x) in b.lists ?? [:] where !((k.hasSuffix("Parts") ? (1...6).contains(x.count) : x.count == (WWBalance.WWDefaultCount(k) ?? x.count)) && x.allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 100_000 }) { return false }
                if (b.extra?["bossAoeEvery"] ?? 1) < 1 || (b.extra?["traitSpd"] ?? 1) <= 0 || (b.extra?["playFast"] ?? 1) < 1 || (b.extra?["maxHealth"] ?? 1) < 1 || (b.extra?["scale"] ?? 1) <= 0 || (b.extra?["hellLevel"] ?? 1) > 6 { return false }
                if (b.enemyGrowth ?? 0) < 0 || (b.allyGrowth ?? 0) < 0 { return false }
            }
            return true
        }
    }

    static var file: URL { URL.applicationSupportDirectory.appending(path: "wordwar_update.json") }
    private static func read() -> Pack? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Pack.self, from: $0) }.flatMap { $0.isValid ? $0 : nil }
    }
    nonisolated(unsafe) static var pack: Pack? = read()
    static func reload() { pack = read() }
    static var current: WWBalance { pack?.balance ?? builtIn }
}

extension WWBalance {
    /// 打到敵人弱點／脾氣時，行動值推遲或提前的比例（相對一次完整行動）
    static var shiftEnemy: Double { 0.15 }
    /// 我方傷害浮動、基礎暴擊、幸運機率與倍率、魔王分給小怪的比例
    static var damageSpread: Double { 0.1 }
    static var baseCrit: Double { 0.05 }
    static var luckyChance: Double { 0.1 }
    static var luckyPower: Double { 1.3 }
    static var bossShare: Double { 0.15 }
    /// 我方一次出手的分段（總和都是 1）
    static var posParts: [String: [Double]] { [
        "v": [0.11, 0.12, 0.13, 0.14, 0.15, 0.16, 0.19], "n": [0.14, 0.15, 0.16, 0.17, 0.18, 0.2],
        "a": [0.13, 0.15, 0.16, 0.17, 0.18, 0.21], "d": [0.1, 0.11, 0.12, 0.12, 0.13, 0.13, 0.14, 0.15]] }
    /// 拉條手各星級拉的比例
    static var pullAlly: [Double] { [0.2, 0.25, 0.35, 0.5] }
}
