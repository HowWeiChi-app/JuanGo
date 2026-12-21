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
    static func replace(_ d: [String: WWRecord]) {
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(d).write(to: file, options: .atomic)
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
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionBox {
                    VStack(spacing: 0) {
                        if records.isEmpty {
                            Text("尚無紀錄，完成一局後將顯示於此。").foregroundStyle(.textSecondary).sectionRow()
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        ForEach(Array(records.enumerated()), id: \.element.key) { i, pair in
                            if i > 0 { Divider() }
                            let (term, x) = pair
                            let e = Dictionary_.lookup(term)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(term).font(.app(.headline))
                                    Text(e?.ipa ?? "").font(.caption).foregroundStyle(.textSecondary)
                                    Spacer()
                                    Text(String(repeating: "★", count: x.star)).foregroundStyle(.orange)
                                }
                                Text("\(e?.pos ?? "")　\(e?.zh.first ?? "")").font(.app(.subheadline))
                                if let ex = e?.ex, !ex.isEmpty { Text(ex).font(.app(.caption)).foregroundStyle(.textSecondary) }
                                Text("答對率 \(x.right * 100 / max(1, x.right + x.wrong))%（\(x.right)／\(x.right + x.wrong)）"
                                     + (x.gear.isEmpty ? "" : "　用過：" + x.gear.compactMap { WWItem(rawValue: $0)?.name }.sorted().joined(separator: "、")))
                                    .font(.app(.caption2)).foregroundStyle(.textSecondary)
                            }
                            .sectionRow()
                        }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .font(.app(.body))
        .themedBackground(title: "單字圖鑑")
        .navigationTitle("單字圖鑑")
        .navigationBarTitleDisplayMode(.large)
    }
}

