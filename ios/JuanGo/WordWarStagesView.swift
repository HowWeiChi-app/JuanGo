import SwiftUI

struct WWStagePicker: View {
    var start: (Int) -> Void
    @AppStorage("wordwar.progress") private var progress = 0   // 已通過的關卡數
    @State private var tier = 1

    var body: some View {
        Section("關卡") {
            Picker("大階", selection: $tier) { ForEach(1...6, id: \.self) { Text("J\($0)").tag($0) } }.pickerStyle(.segmented)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 10) {
                ForEach(WWStage.all.indices.filter { WWStage.at($0).tier == tier }, id: \.self) { i in
                    let s = WWStage.at(i), open = i <= progress
                    Button { start(i) } label: {
                        VStack(spacing: 2) {
                            Text(s.promotion ? "晉升賽" : "\(s.tier)-\(s.floor)").font(.app(.headline))
                            Image(systemName: i < progress ? "checkmark" : open ? "play.fill" : "lock.fill").font(.caption)
                        }
                        .foregroundStyle(Color.primary)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Color.themeAccent.opacity(s.promotion ? 0.35 : 0.12), in: .rect(cornerRadius: 18))
                    }
                    // 同一列有很多按鈕，要用 borderless 才不會一起觸發
                    .buttonStyle(.borderless).disabled(!open).opacity(open ? 1 : 0.4)
                }
            }
            .padding(.vertical, 4)
        }
        .onAppear { tier = WWStage.at(min(progress, WWStage.all.count - 1)).tier }
    }
}

struct WWEncounter: View {
    var run: WordWarRun
    var act: ((inout WordWarRun) -> Void) -> Void
    /// 抽一個字考拼寫，回傳答對與否
    var quiz: (@escaping (Bool) -> Void) -> Void
    var rules: WWRules

    var body: some View {
        // 照節點排三種事件；刷新過就換下一種
        let event = ([2: 0, 6: 1][run.node] ?? 2) + (run.rerolled == "event-\(run.node)" ? 1 : 0)
        switch event % 3 {
        case 0:
            WWOption(text: "拼寫賭局：押 \(WWBalance.i("betCost")) 金幣，答對拿回 \(WWBalance.i("betPrize"))", off: run.gold < WWBalance.i("betCost")) {
                act { $0.gold -= WWBalance.i("betCost") }
                quiz { right in act { $0.betGold(right: right) } }
            }
            WWOption(text: "免費換卡：下次刷新免費") { act { $0.freeSwap() } }
            WWOption(text: "以血換錢：生命 -\(WWBalance.i("bloodHealth"))，金幣 +\(WWBalance.i("bloodGold"))", off: run.health <= WWBalance.i("bloodHealth")) { act { $0.bloodForGold() } }
        case 1:
            WWOption(text: "詞源祭壇：獻祭 \(run.sacrifice ?? "—")，得裝備和 \(WWBalance.i("altarGold")) 金幣", off: run.recruited.count < 2) { act { $0.offerUp() } }
        default:
            WWOption(text: "高風險對賭：答對得神話之書，答錯生命 -\(WWBalance.i("gambleLoss"))") {
                quiz { right in act { $0.gamble(right: right, rules: rules) } }
            }
        }
    }
}

/// 整頁選擇裡的一張卡：「標題：說明」分兩行，幾張平分畫面高度
struct WWOption: View {
    var text: String
    var off = false
    var action: () -> Void

    var body: some View {
        let parts = text.split(separator: "：", maxSplits: 1).map(String.init)
        Button(action: action) {
            VStack(spacing: 12) {
                Text(parts[0]).font(.app(.title2, .bold)).underline()
                if parts.count > 1 { Text(parts[1]).font(.app(.body)) }
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(.primary)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.cardFill, in: .rect(cornerRadius: Radius.section))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(off).opacity(off ? 0.4 : 1)
    }
}
