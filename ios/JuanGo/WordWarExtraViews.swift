import SwiftData
import SwiftUI

/// 單字圖鑑：只記遊戲裡的表現，和正式熟練度分開
struct WWRecord: Codable {
    var right = 0, wrong = 0, star = 0
    var gear: Set<String> = []

    private static let file = URL.applicationSupportDirectory.appending(path: "wordwar_dex.json")
    static var all: [String: WWRecord] {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([String: WWRecord].self, from: $0) } ?? [:]
    }
    static func update(_ term: String, _ change: (inout WWRecord) -> Void) {
        var d = all
        change(&d[term, default: WWRecord()])
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(d).write(to: file, options: .atomic)
    }

    /// 答錯寫回 App：加進我的單字（不佔額度）並照「再一次」排複習
    @MainActor static func mistake(_ term: String, in ctx: ModelContext) {
        guard let e = Dictionary_.lookup(term),
              let w = Library.word(term, in: ctx) ?? Library.add(e, fromExam: true, in: ctx) else { return }
        ctx.insert(ReviewLog(term: w.term, result: Grade.again.rawValue, wasNew: w.isNew))
        SRS.apply(.again, to: w)
        try? ctx.save()
    }
}

struct WWDex: View {
    private let records = WWRecord.all.sorted { $0.key < $1.key }
    var body: some View {
        List { Group {
            if records.isEmpty { Text("還沒有紀錄，打一局就有了。").foregroundStyle(.secondary) }
            ForEach(records, id: \.key) { term, x in
                let e = Dictionary_.lookup(term)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(term).font(.app(.headline))
                        Text(e?.ipa ?? "").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text(String(repeating: "★", count: x.star)).foregroundStyle(.orange)
                    }
                    Text("\(e?.pos ?? "")　\(e?.zh.first ?? "")").font(.app(.subheadline))
                    if let ex = e?.ex, !ex.isEmpty { Text(ex).font(.app(.caption)).foregroundStyle(.secondary) }
                    Text("答對率 \(x.right * 100 / max(1, x.right + x.wrong))%（\(x.right)／\(x.right + x.wrong)）"
                         + (x.gear.isEmpty ? "" : "　用過：" + x.gear.compactMap { WWItem(rawValue: $0)?.name }.sorted().joined(separator: "、")))
                        .font(.app(.caption2)).foregroundStyle(.secondary)
                }
            }
        }.listRowBackground(Color.cardFill) }
        .font(.app(.body))
        .themedBackground(title: "單字圖鑑")
        .navigationTitle("單字圖鑑")
        .navigationBarTitleDisplayMode(.large)
    }
}

/// 裝備袋：點裝備選角色；角色可以整組卸下
struct WWGear: View {
    var run: WordWarRun
    var rules: WWRules
    var act: ((inout WordWarRun) -> Void) -> Void
    /// J5 起裝上就綁定，只有賣掉角色才退回背包
    private var bound: Bool { run.stage.map { WWStage.at($0).tier >= WWBalance.i("lateTier") } ?? false }

    var body: some View {
        NavigationStack {
            List {
                Section("背包（點一下裝給角色）") {
                    if run.bag.isEmpty { Text("空的").foregroundStyle(.secondary) }
                    ForEach(Array(run.bag.enumerated()), id: \.offset) { _, item in
                        AppPopMenu {
                            let open = run.recruited.filter { run.gear($0).count < run.slots($0, rules) }
                            if open.isEmpty { AppMenuHeader("沒有空的裝備格") }
                            ForEach(open, id: \.self) { t in
                                AppMenuRow(title: t) { act { $0.equip(item, to: t, rules: rules) } }
                            }
                        } label: { Text("\(item.name)　\(item.effect)") }
                    }
                }
                Section {
                    ForEach(run.recruited, id: \.self) { t in
                        HStack {
                            Text(t)
                            Spacer()
                            Text(run.gear(t).map(\.name).joined(separator: "、")).foregroundStyle(.secondary)
                            if !bound && !run.gear(t).isEmpty { Button("卸下") { act { $0.unequip(t) } }.buttonStyle(.bordered) }
                        }
                    }
                } header: { Text("角色（1★ 一格、3★ 兩格）") } footer: { if bound { Text("J5 起裝備綁定角色，賣掉角色才會退回。") } }
            }
            .font(.app(.subheadline))
            .navigationTitle("裝備")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }
}
