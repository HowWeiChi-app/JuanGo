import SwiftUI

/// 本季排行（supabase/36_字庫戰爭排行.sql）：打開時順便回報自己的進度
struct WWBoard: View {
    private struct Reply: Decodable {
        struct Row: Decodable { var rank, passed: Int; var name: String; var mine: Bool; var pid: String? }
        var season: String
        var rows: [Row]
        var previous: String?
        var last: [Row]?
    }
    @AppStorage("wordwar.progress") private var progress = 0
    @State private var board: Reply?
    @State private var error: String?
    /// 只用來檢舉、封鎖（和單字對戰同一套）
    @State private var battle = BattleModel(level: "3", tested: false)

    var body: some View {
        // 版面比照單字對戰的賽季排行
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let b = board {
                    SectionBox(header: "\(seasonName(b.season)) 即時排名",
                               footer: b.rows.contains(where: \.mine) ? "長按暱稱可檢舉或封鎖。" : "通過第一關即可上榜。長按暱稱可檢舉或封鎖。",
                               horizontalPadding: 0) {
                        VStack(spacing: 0) {
                            if b.rows.isEmpty {
                                Text("本季尚無人上榜").foregroundStyle(.textSecondary).sectionRow().padding(.horizontal, 16)
                            }
                            ForEach(Array(b.rows.enumerated()), id: \.element.rank) { i, r in
                                if i > 0 { Divider().padding(.horizontal, 16) }
                                row(r)
                            }
                        }
                    }
                    if let last = b.last, let previous = b.previous {
                        SectionBox(header: "\(seasonName(previous)) 最終排名", horizontalPadding: 0) {
                            VStack(spacing: 0) {
                                ForEach(Array(last.enumerated()), id: \.element.rank) { i, r in
                                    if i > 0 { Divider().padding(.horizontal, 16) }
                                    row(r)
                                }
                            }
                        }
                    }
                } else if let error {
                    SectionBox {
                        VStack(alignment: .leading, spacing: 0) {
                            Button { Task { await load() } } label: {
                                HStack { Text("無法讀取排行，請再試一次").foregroundStyle(Color.themeAccent); Spacer() }
                                    .sectionRow().contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Divider()
                            Text(error).font(.app(.footnote)).foregroundStyle(.textSecondary).sectionRow()
                        }
                    }
                } else {
                    SectionBox {
                        HStack { Spacer(); ProgressView(); Spacer() }.padding(.vertical, 24)
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .font(.app(.body))
        .themedBackground(title: "賽季排行")
        .navigationTitle("賽季排行")
        .navigationBarTitleDisplayMode(.large)
        .task { await load() }
        .refreshable { await load() }
    }

    private func row(_ r: Reply.Row) -> some View {
        HStack(spacing: 12) {
            Text("\(r.rank)").font(.app(.headline)).monospacedDigit()
                .frame(minWidth: 28, alignment: .leading)
                .foregroundStyle(r.rank <= 3 ? Color.themeAccent : .primary)
            Circle().fill(r.mine ? Color.themeAccent : Color.secondary.opacity(0.3)).frame(width: 34, height: 34)
                .overlay {
                    Text(r.name.first.map(String.init) ?? "?").font(.app(.subheadline, .bold))
                        .foregroundStyle(r.mine ? Color.onAccent : .primary)
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(r.name).font(.app(.subheadline, .semibold)).lineLimit(1)
                Text(r.passed > 0 ? "已通過 \(title(r.passed))" : "尚未過關").font(.app(.caption)).foregroundStyle(.textSecondary)
            }
            Spacer()
            Text(verbatim: String(r.passed)).font(.app(.headline)).monospacedDigit()
        }
        .padding(.horizontal, 16)
        .sectionRow()
        .accessibilityElement(children: .combine)
        .modifier(PlayerMenu(pid: r.mine ? nil : r.pid, name: r.name, model: battle))
    }

    /// "2026-T3" → "2026 S3"，寫法和單字對戰一樣
    private func seasonName(_ key: String) -> String {
        let p = key.components(separatedBy: "-T")
        return p.count == 2 ? "\(p[0]) S\(p[1])" : key
    }

    private func title(_ passed: Int) -> String {
        let all = WWStage.all
        return passed > 0 ? all[min(passed, all.count) - 1].title : "—"
    }

    private func load() async {
        guard Cloud.shared.signedIn else { error = "請先登入以查看排行榜"; return }
        do {
            let data = try await Cloud.shared.rpc("wordwar_board", ["p_passed": progress], timeout: 10)
            board = try JSONDecoder().decode(Reply.self, from: data)
            error = nil
        } catch {
            self.error = BattleModel.clean(error)
        }
    }
}
