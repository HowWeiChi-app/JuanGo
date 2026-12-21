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
    /// J7 之後的大階：更新包有帶這欄才開放。舊版 App 看不懂會略過，所以 floors、starts 維持 6 個
    struct ExtraTier: Codable { var floors, start, affixCount: Int; var allySpd: Double?; var season, from: String? }
    var extraTiers: [ExtraTier]?

    var extra: [String: Double]?         // 其他單一數值，鍵見 defaults
    var lists: [String: [Double]]?       // 其他整組數值，鍵見 defaultLists

    static let defaults: [String: Double] = ["earlyHeal": 40, "goldCap": 10, "compoundOff": 0.3, "bountySeconds": 5, "bountyRefund": 0.5, "scholarShift": 5, "scholarGold": 5, "hellShift": 8, "hellLevel": 4, "steadyShift": -3, "steadyHealth": 1.25, "strategyGold": 3, "inflation": 1, "strictFine": 2, "forgetting": 0.3, "longLetters": 8, "longSlow": 0.2, "picky": 0.35, "gale": 0.4, "foeCrit": 0.25, "critBase": 1.5, "survivorLoss": 3, "foeCritPower": 1.5, "auraBonus": 0.1, "auraPull": 0.3, "pullCap": 0.4, "aHeal": 50, "strikeA": 1.5, "strikeD": 0.4, "shieldBreak": 1.5, "dEvery": 6, "dDelay": 0.2, "winHeal": 2, "maxHealth": 100, "lateHealth": 80, "lateTier": 5, "promoHealth": 0.7, "promoBoss": 1.25, "boxHeal": 0.2, "insuranceGold": 4, "betCost": 3, "betPrize": 9, "bloodHealth": 10, "bloodGold": 6, "restHeal": 20, "scrapGold": 5, "altarGold": 3, "gambleLoss": 15, "scale": 10.37, "tacticCash": 10, "encounterNeed": 0.25, "encounterLoss": 15, "encounterHp": 1.25, "encounterAtk": 1.5, "tacticHeal": 0.25, "tacticBoss": 0.25, "supplyOwned": 0.2, "enemyAtk": 0.275, "aoeSpread": 0.25, "damagePieces": 4, "nodeXP": 2, "ultGain": 25, "ultHit": 10, "ultPower": 2.5, "traitSpd": 80, "traitDamage": 0.3, "bossAoeEvery": 3, "playTotalMs": 55000, "playMinMs": 450, "playMaxMs": 1200, "playExtraMs": 110, "playFast": 2, "shiftEnemy": 0.15, "damageSpread": 0.1, "baseCrit": 0.05, "luckyChance": 0.1, "luckyPower": 1.3, "bossShare": 0.15]
    static let defaultLists: [String: [Double]] = ["comboAgain": [0.05, 0.1, 0.15, 0.15], "bondAtk": [0, 0.15, 0.35, 0.6], "bondCombo": [0, 0, 0.3, 0.6], "bondShield": [0, 40, 100, 160], "bondDr": [0, 0, 0.2, 0.2], "bondReflect": [0, 0, 0, 0.3], "bondCrit": [0, 0.2, 0.4, 0.65], "bondCritDmg": [0, 0.3, 0.7, 1.2], "bondSpd": [0, 0.15, 0.3, 0.5], "bondPull": [0, 0, 0.1, 0.1], "backSlots": [3, 3, 4, 4, 5, 6], "hellStars": [1, 2, 3, 5], "affixCount": [1, 1, 1, 2, 3, 4], "costPower": [0.8, 1, 1.2, 1.45, 1.7, 2], "starAtk": [1, 1.6, 2.5, 4.2], "starHp": [1, 1.8, 3.2, 5.5], "starSpd": [1, 1.15, 1.3, 1.5], "timeLimit": [450, 375, 300], "verbParts": [0.27, 0.32, 0.41], "bossParts": [0.43, 0.57], "traitBuff": [0.2, 0.3, 0.45], "traitHaste": [0.1, 0.15, 0.25], "traitPull": [0.25, 0.4, 1.0], "gradeHealth": [40, 70, 85, 100], "gradeSteps": [1, 2, 3, 3, 3], "pullAlly": [0.2, 0.25, 0.35, 0.5], "posV": [0.11, 0.12, 0.13, 0.14, 0.15, 0.16, 0.19], "posN": [0.14, 0.15, 0.16, 0.17, 0.18, 0.2], "posA": [0.13, 0.15, 0.16, 0.17, 0.18, 0.21], "posD": [0.1, 0.11, 0.12, 0.12, 0.13, 0.13, 0.14, 0.15]]
    static func v(_ k: String) -> Double { current.extra?[k] ?? defaults[k]! }
    static func i(_ k: String) -> Int { Int(v(k)) }
    static func list(_ k: String) -> [Double] { current.lists?[k] ?? defaultLists[k]! }

    static let defaultItems: [String: Double] = ["blade": 0.2, "scope": 0.15, "boots": 0.15, "gloves": 0.15, "shield": 0.25,
                                                 "charm": 100, "piggy": 1, "coupon": 1, "myth": 0.25, "notebook": 0.06, "mistakes": 0.05, "fit": 1.5,
                                                 "hammer": 0.45, "rage": 0.35, "hawk": 0.3, "twin": 0.25, "grail": 0.5, "armor": 60, "vault": 2, "hammerSpd": 0.1, "rageHp": 0.2, "hawkAtk": 0.1, "twinAtk": 0.15, "grailSpd": 0.1, "armorHp": 0.15]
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
        var content: WWContent?

        /// 壞的或不完整的檔案不能用，免得開局就閃退
        var isValid: Bool {
            if let r = rules, !(r.nodes.count == 13 && r.cards.count == 6 && r.perLevel.count == 6 && r.levelCost.count == 5
                && r.population.count == 6 && r.odds.count == 6 && r.odds.allSatisfy { $0.count == 6 && $0.reduce(0, +) > 0 }
                && r.starCopies.count == 4 && r.slots > 0 && r.interest.per > 0) { return false }
            if let c = content, !c.isValid { return false }
            if let b = balance, !(b.power > 0 && ["1", "4", "5", "8", "9", "12"].allSatisfy { b.enemies[$0]?.isEmpty == false }) { return false }
            if let b = balance {
                if let p = b.planes, !(p.count == 3 && p.allSatisfy { $0 > 0 }) { return false }
                if let f = b.floors, !(f.count == 6 && f.allSatisfy { (1...60).contains($0) }) { return false }
                if let s = b.starts, !(s.count == 6 && s.allSatisfy { $0 > 0 }) { return false }
                if let t = b.extraTiers, !(t.count <= 4 && t.allSatisfy { (1...60).contains($0.floors) && $0.start > 0 && (0...6).contains($0.affixCount) && (0.5...3).contains($0.allySpd ?? 1) }) { return false }
                // 其他數值：範圍離譜或長度不對就整包不用
                for (k, x) in b.extra ?? [:] where !(x.isFinite && abs(x) <= 100_000 && (x >= 0 || k == "steadyShift")) { return false }
                for (k, x) in b.lists ?? [:] where !((k.hasSuffix("Parts") ? (1...6).contains(x.count) : k.hasPrefix("pos") ? (1...10).contains(x.count) && x.reduce(0, +) > 0 : x.count == (WWBalance.WWDefaultCount(k) ?? x.count)) && x.allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 100_000 }) { return false }
                if (b.extra?["bossAoeEvery"] ?? 1) < 1 || (b.extra?["dEvery"] ?? 1) < 1 || (b.extra?["traitSpd"] ?? 1) <= 0 || (b.extra?["playFast"] ?? 1) < 1 || (b.extra?["maxHealth"] ?? 1) < 1 || (b.extra?["scale"] ?? 1) <= 0 || (b.extra?["hellLevel"] ?? 1) > 6 { return false }
                if (b.enemyGrowth ?? 0) < 0 || (b.allyGrowth ?? 0) < 0 { return false }
            }
            return true
        }
    }

    static var file: URL { URL.applicationSupportDirectory.appending(path: "wordwar_update.json") }
    /// 下載的和 App 內建的（發版當時線上的那一包，wordwar_pack.json）取版本新的：新安裝不用再下載一次
    private static func read() -> Pack? {
        func load(_ url: URL?) -> Pack? {
            url.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(Pack.self, from: $0) }.flatMap { $0.isValid ? $0 : nil }
        }
        return [load(file), load(Bundle.main.url(forResource: "wordwar_pack", withExtension: "json"))]
            .compactMap { $0 }.max { $0.version < $1.version }
    }
    nonisolated(unsafe) static var pack: Pack? = read()
    static func reload() { pack = read() }
    static var current: WWBalance { pack?.balance ?? builtIn }
    /// 更新包新增的裝備、投資環境、投資策略（沒有就是空的）
    static var content: WWContent { pack?.content ?? WWContent() }
}

extension WWBalance {
    /// 打到敵人弱點／脾氣時，行動值推遲或提前的比例（相對一次完整行動）
    static var shiftEnemy: Double { v("shiftEnemy") }
    /// 我方傷害浮動、基礎暴擊、幸運機率與倍率、魔王分給小怪的比例
    static var damageSpread: Double { v("damageSpread") }
    static var baseCrit: Double { v("baseCrit") }
    static var luckyChance: Double { v("luckyChance") }
    static var luckyPower: Double { v("luckyPower") }
    static var bossShare: Double { v("bossShare") }
    /// 我方一次出手的分段（照比例，總和不必剛好是 1）
    static var posParts: [String: [Double]] {
        Dictionary(uniqueKeysWithValues: ["v", "n", "a", "d"].map { p in
            let l = list("pos" + p.uppercased()), s = l.reduce(0, +)
            return (p, l.map { $0 / s })
        })
    }
    /// 拉條手各星級拉的比例
    static var pullAlly: [Double] { list("pullAlly") }
}

/// 更新包新增的內容：全部用現有的數值組合，不需要改 App。
/// 鍵都可省略；id 只能用英數與底線，不能和內建重複。
struct WWContent: Codable {
    /// 裝備：百分比欄位 0.2 ＝ +20%（atk、hp、spd 乘上 1+值；crit、combo 直接加）；shield 是固定護盾值（同「護符」的 100）
    struct Gear: Codable {
        var id, name: String
        var symbol: String?          // SF Symbol 名稱
        var price: Int
        var text: String?            // 說明；省略就由數值自動產生
        var atk, hp, spd, crit, combo, shield, stackAtk, stackHit: Double?
        var badges: [String]?        // 羈絆："v" "n" "a" "d"
        var stageGold: Int?          // 每過一關金幣
        var refreshOff: Int?         // 刷新費減少

        func apply(to u: inout WWUnit) {
            u.atk *= 1 + (atk ?? 0); u.hp *= 1 + (hp ?? 0); u.spd *= 1 + (spd ?? 0)
            u.crit += crit ?? 0; u.combo += combo ?? 0; u.shield += (shield ?? 0) * WWBattle.scale
            u.stackAtk += stackAtk ?? 0; u.stackHit += stackHit ?? 0
            if let b = badges, !b.isEmpty { u.extra = (u.extra ?? []) + b }
        }
        var effectText: String {
            if let t = text { return t }
            let p = { (x: Double) in "\(Int((x * 100).rounded()))%" }
            var out: [String] = []
            for (n, x) in [("攻擊", atk), ("生命", hp), ("速度", spd)] { if let x, x != 0 { out.append("\(n) \(x > 0 ? "+" : "")\(p(x))") } }
            for (n, x) in [("暴擊率", crit), ("連擊率", combo)] { if let x, x != 0 { out.append("\(n) +\(p(x))") } }
            if let x = shield, x > 0 { out.append("自帶護盾") }
            if let x = stackAtk, x > 0 { out.append("每次出手攻擊 +\(p(x))") }
            if let x = stackHit, x > 0 { out.append("每次挨打攻擊 +\(p(x))") }
            if let b = badges, !b.isEmpty { out.append("加入羈絆") }
            if let x = stageGold, x != 0 { out.append("每過一關金幣 +\(x)") }
            if let x = refreshOff, x != 0 { out.append("刷新費 -\(x)") }
            return out.joined(separator: "，")
        }
    }
    /// 投資環境（開局選）：難度 shift、利息上限 goldCap、升級費折扣 upgradeOff、每關金幣 stageGold、商店等級 level、生命倍率 health、答錯不罰 noFine、開局金幣 gold
    struct Strategy: Codable {
        var id, title: String
        var shift, goldCap, stageGold, level, gold: Int?
        var upgradeOff, health: Double?
        var noFine: Bool?
    }
    /// 投資策略（遭遇事件三選一）：立即 gold／level／heal（生命比例）／crates（隨機裝備數）；
    /// 指定節點：grant（裝備 id，grantAt 格後發，預設 1）或 atk（全隊攻擊加成，atkAt 格後的戰鬥，預設 2）。text 裡的 {at} 會換成節點編號
    struct Tactic: Codable {
        var id, text: String
        var gold, level, crates, grantAt, atkAt: Int?
        var heal, atk: Double?
        var grant: String?
    }
    var items: [Gear]?
    var strategies: [Strategy]?
    var tactics: [Tactic]?

    var gearList: [Gear] { items ?? [] }
    var strategyList: [Strategy] { strategies ?? [] }
    var tacticList: [Tactic] { tactics ?? [] }
    var gear: [String: Gear] { Dictionary(gearList.map { ($0.id, $0) }) { a, _ in a } }
    var strategy: [String: Strategy] { Dictionary(strategyList.map { ($0.id, $0) }) { a, _ in a } }
    var tactic: [String: Tactic] { Dictionary(tacticList.map { ($0.id, $0) }) { a, _ in a } }

    var isValid: Bool {
        let okID = { (s: String) in (1...24).contains(s.count) && s.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") } }
        let num = { (x: Double?) in x.map { $0.isFinite && abs($0) <= 10_000 } ?? true }
        let small = { (x: Double?) in x.map { $0.isFinite && $0 >= -0.9 && $0 <= 20 } ?? true }
        let ids = gearList.map(\.id) + strategyList.map(\.id) + tacticList.map(\.id)
        guard gearList.count <= 60, strategyList.count <= 30, tacticList.count <= 30 else { return false }
        for g in gearList {
            guard okID(g.id), !WWItem.builtIn.contains(WWItem(unchecked: g.id)), !g.name.isEmpty, g.name.count <= 12, (0...99).contains(g.price),
                  [g.atk, g.hp, g.spd, g.crit, g.combo, g.stackAtk, g.stackHit].allSatisfy(small), num(g.shield), (g.shield ?? 0) >= 0,
                  (g.badges ?? []).allSatisfy({ ["v", "n", "a", "d"].contains($0) }), abs(g.stageGold ?? 0) <= 50, abs(g.refreshOff ?? 0) <= 50 else { return false }
        }
        for s in strategyList {
            guard okID(s.id), !s.title.isEmpty, abs(s.shift ?? 0) <= 30, (0...100).contains(s.goldCap ?? 0), abs(s.stageGold ?? 0) <= 50, (0...6).contains(s.level ?? 0), (0...100).contains(s.gold ?? 0),
                  (s.upgradeOff ?? 0) >= 0, (s.upgradeOff ?? 0) <= 0.9, num(s.upgradeOff), (0.3...5).contains(s.health ?? 1) else { return false }
        }
        for t in tacticList {
            guard okID(t.id), !t.text.isEmpty, (0...100).contains(t.gold ?? 0), (0...6).contains(t.level ?? 0), (0...5).contains(t.crates ?? 0), (0...3).contains(t.grantAt ?? 1), (0...3).contains(t.atkAt ?? 2),
                  (0...1).contains(t.heal ?? 0), (0...5).contains(t.atk ?? 0), (t.grant == nil || gearList.contains { $0.id == t.grant } || WWItem.builtIn.contains { $0.rawValue == t.grant }) else { return false }
        }
        let builtinIDs = Set((WWStrategy.ids + " " + WWTactic.ids).split(separator: " ").map(String.init))
        return Set(ids).count == ids.count && strategyList.allSatisfy { !builtinIDs.contains($0.id) } && tacticList.allSatisfy { !builtinIDs.contains($0.id) }
    }
}
