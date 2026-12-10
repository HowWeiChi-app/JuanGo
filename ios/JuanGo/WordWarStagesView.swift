import SwiftUI

struct WWStagePicker: View {
    var start: (Int) -> Void
    /// 離線練習：每一關都能選
    var practice = false
    @AppStorage("wordwar.progress") private var progress = 0   // 已通過的關卡數
    @State private var tier = 1

    var body: some View {
        SectionBox(header: practice ? "關卡（練習：自選難度）" : "關卡") {
            VStack(spacing: 12) {
                Picker("大階", selection: $tier) { ForEach(WWStage.tiers, id: \.self) { Text("J\($0)").tag($0) } }.pickerStyle(.segmented).segmentedOutline()
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 10) {
                    ForEach(WWStage.all.indices.filter { WWStage.at($0).tier == tier }, id: \.self) { i in
                        let s = WWStage.at(i), open = practice || i <= progress
                        Button { start(i) } label: {
                            VStack(spacing: 2) {
                                Text(s.promotion ? "晉升賽" : "\(s.tier)-\(s.floor)").font(.app(.headline))
                                Image(systemName: !practice && i < progress ? "checkmark" : open ? "play.fill" : "lock.fill").font(.caption)
                            }
                            .foregroundStyle(Color.primary)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(Color.themeAccent.opacity(s.promotion ? 0.35 : 0.12), in: .rect(cornerRadius: 18))
                        }
                        // 同一列有很多按鈕，要用 borderless 才不會一起觸發
                        .buttonStyle(.borderless).disabled(!open).opacity(open ? 1 : 0.4)
                    }
                }
            }
            .padding(.vertical, 8)
        }
        .onAppear { tier = WWStage.at(min(progress, WWStage.all.count - 1)).tier }
    }
}

enum WWEncounter {
    typealias Option = (text: String, off: Bool, go: () -> Void)
    /// 照節點排三種事件；刷新過就換下一種。抽一個字考拼寫的由 quiz 回傳答對與否
    static func options(run: WordWarRun, act: @escaping ((inout WordWarRun) -> Void) -> Void,
                        quiz: @escaping (@escaping (Bool) -> Void) -> Void, rules: WWRules) -> [Option] {
        let event = ([2: 0, 6: 1][run.node] ?? 2) + (run.rerolled == "event-\(run.node)" ? 1 : 0)
        switch event % 3 {
        case 0:
            return [
                ("拼寫賭局：押 \(WWBalance.i("betCost")) 金幣，答對拿回 \(WWBalance.i("betPrize"))", run.gold < WWBalance.i("betCost"), {
                    act { $0.gold -= WWBalance.i("betCost") }
                    quiz { right in act { $0.betGold(right: right) } }
                }),
                ("免費換卡：下次刷新免費", false, { act { $0.freeSwap() } }),
                ("以血換錢：生命 -\(WWBalance.i("bloodHealth"))，金幣 +\(WWBalance.i("bloodGold"))", run.health <= WWBalance.i("bloodHealth"), { act { $0.bloodForGold() } }),
            ]
        case 1:
            return [("詞源祭壇：獻祭 \(run.sacrifice ?? "—")，得裝備和 \(WWBalance.i("altarGold")) 金幣", run.recruited.count < 2, { act { $0.offerUp() } }),
                    ("野外休息：生命 +\(WWBalance.i("restHeal"))", run.health >= run.maxHealth, { act { $0.health = min($0.maxHealth, $0.health + WWBalance.i("restHeal")); $0.visited = $0.node } }),
                    ("路邊拾荒：金幣 +\(WWBalance.i("scrapGold"))", false, { act { $0.gold += WWBalance.i("scrapGold"); $0.visited = $0.node } })]
        default:
            return [("高風險對賭：答對得神話之書，答錯生命 -\(WWBalance.i("gambleLoss"))", false, {
                quiz { right in act { $0.gamble(right: right, rules: rules) } }
            }),
                    ("野外休息：生命 +\(WWBalance.i("restHeal"))", run.health >= run.maxHealth, { act { $0.health = min($0.maxHealth, $0.health + WWBalance.i("restHeal")); $0.visited = $0.node } }),
                    ("路邊拾荒：金幣 +\(WWBalance.i("scrapGold"))", false, { act { $0.gold += WWBalance.i("scrapGold"); $0.visited = $0.node } })]
        }
    }
}

/// 整頁選擇裡的一張卡：「標題：說明」分兩行，幾張平分畫面高度
struct WWOption: View {
    var text: String
    var off = false
    var selected = false
    var art: AnyView? = nil
    var action: () -> Void

    var body: some View {
        let parts = text.split(separator: "：", maxSplits: 1).map(String.init)
        Button(action: action) {
            VStack(spacing: 12) {
                if let art { art } else {
                    Text(parts[0]).font(.app(.title2, .bold)).underline()
                    if parts.count > 1 { Text(parts[1]).font(.app(.body)) }
                }
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(.primary)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .outlinedHardShadow(border: selected ? Color.themeAccent : nil, lineWidth: selected ? 3 : 1.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(off).opacity(off ? 0.4 : 1)
    }
}

/// 圖像化的選項：圖示圈 + 名字，不寫說明
struct WWArtIcon: View {
    var symbol: String
    var tint: Color
    var size: CGFloat = 54
    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.46, weight: .bold)).foregroundStyle(tint)
            .frame(width: size, height: size).background(tint.opacity(0.16), in: .circle)
    }
}

/// 補給：單字卡（跟場上一樣的樣子）＋ 裝備圖示和說明
struct WWSupplyArt: View {
    var unit: WWUnit
    var owned: Bool
    var item: WWItem
    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 4) {
                WWUnitToken(unit: unit, minHeight: 128).frame(width: 150, height: 128)
                    .overlay { RoundedRectangle(cornerRadius: Radius.section).strokeBorder(Color.primary.opacity(0.35), lineWidth: 1) }
                    .overlay(alignment: .topTrailing) {
                        if owned {
                            Text("已有").font(.app(.caption, .bold)).foregroundStyle(Color.onAccent)
                                .padding(.horizontal, 8).padding(.vertical, 2)
                                .background(Color.themeAccent, in: .capsule).offset(x: 6, y: -8)
                        }
                    }
            }
            .frame(maxWidth: .infinity)
            Image(systemName: "plus").font(.system(size: 18, weight: .bold)).foregroundStyle(.secondary)
            // 裝備放進裝備欄的框裡
            VStack(spacing: 4) {
                WWArtIcon(symbol: item.symbol, tint: item.tint, size: 40)
                Text(item.name).font(.app(.subheadline, .bold)).underline()
                Text(item.effect).font(.app(.caption)).multilineTextAlignment(.center).minimumScaleFactor(0.8)
            }
            .padding(8).frame(width: 150, height: 128)
            .overlay { RoundedRectangle(cornerRadius: Radius.section).strokeBorder(.secondary.opacity(0.5), style: .init(lineWidth: 1, dash: [5])) }
            .frame(maxWidth: .infinity)
        }
    }
}

struct WWGearArt: View {
    var item: WWItem
    var body: some View {
        VStack(spacing: 6) {
            WWArtIcon(symbol: item.symbol, tint: item.tint, size: 56)
            Text(item.name).font(.app(.title3, .bold)).underline()
            Text(item.effect).font(.app(.subheadline)).multilineTextAlignment(.center)
        }
    }
}

/// 裝備圖示的顏色（畫面用，不放進引擎檔）
extension WWItem {
    var tint: Color {
        switch self {
        case .badgeV: WWStyle.color("v")
        case .badgeN: WWStyle.color("n")
        case .badgeA: WWStyle.color("a")
        case .badgeD: WWStyle.color("d")
        case .myth: .unsureYellow
        default: .themeAccent
        }
    }
}
