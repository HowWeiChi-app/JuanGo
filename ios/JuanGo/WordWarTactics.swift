import Foundation

/// 節點的位面編號：「2-3」＝位面二第 3 格（補給也算一格，排在遭遇事件前面）
func wwNodeLabel(_ node: Int, supply: Bool = false) -> String {
    let p = node < 5 ? 0 : node < 9 ? 1 : 2
    let lower = [0, 5, 9][p]
    let events = WordWarRun.eventNodes.filter { $0 >= lower && $0 <= node }.count   // 含自己的補給格
    return "\(p + 1)-\(node - lower + events + (supply ? 0 : 1))"
}

/// 投資策略：1-2、2-1、3-1 打完後三選一。立即加成，或指定節點的增益
struct WWTactic: Hashable, Codable, RawRepresentable, CaseIterable {
    let rawValue: String
    static let ids = "cash rush crate heal gloves scope boots bossAtk rewardGold"
    init(unchecked id: String) { rawValue = id }
    init?(rawValue: String) {
        guard Self.ids.split(separator: " ").contains(where: { $0 == rawValue }) || WWBalance.content.tactic[rawValue] != nil else { return nil }
        self.rawValue = rawValue
    }
    init(from decoder: Decoder) throws { rawValue = try decoder.singleValueContainer().decode(String.self) }
    func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(rawValue) }
    static let cash = WWTactic(unchecked: "cash"), rush = WWTactic(unchecked: "rush"), crate = WWTactic(unchecked: "crate"), heal = WWTactic(unchecked: "heal")   // 立即
    static let gloves = WWTactic(unchecked: "gloves"), scope = WWTactic(unchecked: "scope"), boots = WWTactic(unchecked: "boots")   // 到獎勵關時拿到裝備
    static let bossAtk = WWTactic(unchecked: "bossAtk"), rewardGold = WWTactic(unchecked: "rewardGold")   // 頭目戰／獎勵關的增益
    static var allCases: [WWTactic] { ids.split(separator: " ").map { WWTactic(unchecked: String($0)) } + WWBalance.content.tacticList.map { WWTactic(unchecked: $0.id) } }
    var custom: WWContent.Tactic? { WWBalance.content.tactic[rawValue] }
    var known: Bool { WWTactic(rawValue: rawValue) != nil }

    /// 到指定節點才發的裝備
    var grant: WWItem? { [WWTactic.gloves: .gloves, .scope: .scope, .boots: .boots][self] ?? custom?.grant.flatMap { WWItem(rawValue: $0) } }
    /// 目標節點：從遭遇事件（from）算起，獎勵關在下一格、頭目在後兩格
    func target(from node: Int) -> Int? {
        switch self {
        case .gloves, .scope, .boots, .rewardGold: node + 1
        case .bossAtk: node + 2
        default:
            if let c = custom { c.grant != nil ? node + (c.grantAt ?? 1) : c.atk != nil ? node + (c.atkAt ?? 2) : nil } else { nil }
        }
    }
    func text(from node: Int) -> String {
        let t = target(from: node).map { wwNodeLabel($0) } ?? ""
        return switch self {
        case .cash: "週轉金：立即 +\(WWBalance.i("tacticCash")) 金幣"
        case .rush: "速成班：商店立即升 1 級"
        case .crate: "補給箱：立即獲得 1 件隨機裝備"
        case .heal: "療養：立即回復 \(Int(WWBalance.v("tacticHeal") * 100))% 生命"
        case .gloves: "連擊訓練：到 \(t) 時獲得連擊手套"
        case .scope: "瞄準訓練：到 \(t) 時獲得準星"
        case .boots: "輕裝訓練：到 \(t) 時獲得疾風靴"
        case .bossAtk: "備戰頭目：\(t) 的頭目戰全隊攻擊 +\(Int(WWBalance.v("tacticBoss") * 100))%"
        case .rewardGold: "豐收：\(t) 獎勵關的金幣 ×2"
        default: custom.map { $0.text.replacingOccurrences(of: "{at}", with: t) } ?? "（需要更新才看得到）"
        }
    }
}

struct WWPlan: Codable, Hashable { var tactic: WWTactic; var node: Int }

/// 補給：一個角色加一件裝備，三選一
struct WWSupply: Codable, Hashable { var term: String; var item: WWItem; var owned: Bool }

extension WordWarRun {
    static let eventNodes: Set<Int> = [2, 6, 10]

    /// 剛抵達節點：發放到期的策略裝備；遭遇事件前先排好投資策略和補給
    mutating func arrive(_ r: WWRules) {
        for p in plans ?? [] where p.node == node { if let i = p.tactic.grant { gain(i) } }
        plans?.removeAll { $0.node == node && $0.tactic.grant != nil }
        if Self.eventNodes.contains(node), !(tacticDone ?? []).contains(node) {
            tacticOffer = Array(WWTactic.allCases.shuffled(using: &rng).prefix(3))
            offerSupply(r)
        }
    }

    mutating func takeTactic(_ t: WWTactic) {
        guard tacticOffer != nil else { return }
        switch t {
        case .cash: gold += WWBalance.i("tacticCash")
        case .rush: level = min(6, level + 1)
        case .crate: if let i = WWItem.normal.randomElement(using: &rng) { gain(i) }
        case .heal: health = min(maxHealth, health + Int(Double(maxHealth) * WWBalance.v("tacticHeal")))
        default:
            if let c = t.custom {
                gold += c.gold ?? 0; level = min(6, level + (c.level ?? 0))
                health = min(maxHealth, health + Int(Double(maxHealth) * (c.heal ?? 0)))
                for _ in 0..<(c.crates ?? 0) { if let i = WWItem.normal.randomElement(using: &rng) { gain(i) } }
            }
            if let n = t.target(from: node) { plans = (plans ?? []) + [WWPlan(tactic: t, node: n)] }
        }
        tacticDone = (tacticDone ?? []) + [node]
        tacticOffer = nil
    }

    /// 刷新：換三個沒出現過的
    mutating func rerollTactic() {
        let rest = WWTactic.allCases.filter { !(tacticOffer ?? []).contains($0) }.shuffled(using: &rng)
        tacticOffer = Array(rest.prefix(3))
    }

    /// 這個節點生效的新增投資策略：全隊攻擊加成
    var planAtk: Double { (plans ?? []).filter { $0.node == node }.reduce(0) { $0 + ($1.tactic.custom?.atk ?? 0) } }
    func hasPlan(_ t: WWTactic) -> Bool { plans?.contains { $0.tactic == t && $0.node == node } ?? false }

    /// 三份補給：每份 20% 是已有的角色，其餘從還沒抽到的字裡挑
    mutating func offerSupply(_ r: WWRules) {
        var out: [WWSupply] = []
        var taken = Set<String>()
        for _ in 0..<3 {
            let own = recruited.filter { !taken.contains($0) }
            let open = pool.filter { undrawn.contains($0.term) && !taken.contains($0.term) && $0.level <= max(2, level) }.map(\.term)
            let wantOwned = !own.isEmpty && (Double.random(in: 0..<1, using: &rng) < WWBalance.v("supplyOwned") || open.isEmpty)
            guard let term = (wantOwned ? own : open).randomElement(using: &rng) ?? own.randomElement(using: &rng),
                  let item = WWItem.normal.randomElement(using: &rng) else { continue }
            taken.insert(term)
            out.append(WWSupply(term: term, item: item, owned: recruited.contains(term)))
        }
        supplyOffer = out.isEmpty ? nil : out
    }

    /// 選一份：角色（新的放備戰席、已有的多一張）和裝備一起拿到，裝備直接裝在這個角色身上
    mutating func takeSupply(_ s: WWSupply, rules r: WWRules) {
        guard supplyOffer != nil else { return }
        if copies[s.term] == nil {
            undrawn.remove(s.term)
            spots[s.term] = freeSpot(r) ?? 29
            recruited.append(s.term)
            copies[s.term] = 1
        } else {
            copies[s.term] = min(r.starCopies.last!, (copies[s.term] ?? 0) + 1)
        }
        if gear(s.term).count < slots(s.term, r) {
            equipped = (equipped ?? [:]).merging([s.term: gear(s.term) + [s.item]]) { $1 }
        } else { gain(s.item) }
        supplyOffer = nil
    }
}
