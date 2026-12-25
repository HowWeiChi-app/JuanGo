import SwiftUI

@main struct PhraseLabApp: App {
    @State private var store = Store()
    var body: some Scene { WindowGroup { HomeView().environment(store).tint(.brand).task { await store.refresh() } } }

}
extension Color { static let brand = Color(red: 0.68, green: 0.11, blue: 0.20) }

struct HomeView: View {
    @Environment(Store.self) private var store
    @State private var path: [UUID] = []

    var body: some View {
        @Bindable var store = store
        NavigationStack(path: $path) {
            List {
                Section {
                    PasteButton(payloadType: String.self) { items in
                        Task { @MainActor in if let id = await store.add(items.joined(separator: "\n")) { path = [id] } }
                    }
                    .buttonBorderShape(.capsule).controlSize(.large).frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                } footer: { Text("複製一段英文文章，回到這裡按「貼上」，片語會自動標出來。") }
                if !store.articles.isEmpty {
                    Section("已收集 \(store.articles.count) 篇") {
                        ForEach(store.articles) { a in
                            NavigationLink(value: a.id) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(a.title).lineLimit(2)
                                    HStack(spacing: 6) {
                                        if a.reviewed { Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint) }
                                        Text("\(a.good.count) 個片語・標錯 \(a.wrong.count)・補上 \(a.missed.count)")
                                    }.font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .onDelete { i in i.map { store.articles[$0] }.forEach(store.delete) }
                    }
                }
            }
            .navigationTitle("片語收集")
            .navigationDestination(for: UUID.self) { id in if let a = store.articles.first(where: { $0.id == id }) { ArticleView(article: a) } }
            .task {   // LAB_SELFTEST=文字：打開測試文章並印出結果，不存檔
                if let t = ProcessInfo.processInfo.environment["LAB_SELFTEST"], let id = await store.preview(t) {
                    #if DEBUG   // LAB_SNAPSHOT=路徑：App 自己把畫面存成圖（首頁、文章頁）
                    if let p = ProcessInfo.processInfo.environment["LAB_SNAPSHOT"] {
                        let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene   // Mac 上縮成 iPhone 16 Pro 大小
                        scene?.sizeRestrictions?.minimumSize = CGSize(width: 402, height: 874); scene?.sizeRestrictions?.maximumSize = CGSize(width: 402, height: 874)
                        try? await Task.sleep(for: .seconds(1)); snapshot(p + "-1.png"); path = [id]
                        try? await Task.sleep(for: .seconds(2)); snapshot(p + "-2.png"); exit(0)
                    }
                    #endif
                    path = [id]
                }
            }
            .overlay { if store.busy { ProgressView("分析文章中⋯").padding(24).glassEffect(in: .rect(cornerRadius: 20)) } }
            .alert("沒有加入", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) { Button("好") {} } message: { Text(store.problem ?? "") }
        }
    }
}

struct ArticleView: View {
    @Environment(Store.self) private var store
    @State var article: Article
    @State private var picked: Mark?                    // 點到的片語，下方出現選項
    @State private var start: (s: Int, i: Int)?         // 正在圈的第一個字
    @State private var fixing: Mark?                    // 頭尾不準、等著重選

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(article.sentences.indices, id: \.self) { s in sentence(s) }
                if !article.good.isEmpty {
                    Text("片語").font(.headline).padding(.top, 8)
                    ForEach(Array(article.good.enumerated()), id: \.offset) { _, m in
                        HStack { Text(m.text); Spacer(); Text(m.score.map { "\(Int($0 * 100))%" } ?? "你補的").font(.footnote).foregroundStyle(.secondary) }
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle("文章").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button(article.reviewed ? "已看完 ✓" : "看完了") { article.reviewed.toggle(); reset() }.tint(.brand)
        }
        .safeAreaInset(edge: .bottom) { bar }
        .onChange(of: article) { store.update(article) }
        .sensoryFeedback(.selection, trigger: article)
    }

    private func sentence(_ s: Int) -> some View {
        let words = Lab.display(article.sentences[s])
        return FlowLayout(spacing: 0, line: 6) {
            ForEach(words.indices, id: \.self) { i in
                let m = mark(s, i), k = kind(m)
                Text(words[i].text).font(.system(.title3, design: .serif))
                    .strikethrough(k == .wrong, color: .secondary)
                    .foregroundStyle(k == .wrong ? .secondary : .primary)
                    .padding(.trailing, words[i].gap ? 6 : 0).padding(.vertical, 2)
                    .background(start?.s == s && start?.i == i ? Color.orange.opacity(0.45) : k.color)
                    .contentShape(Rectangle())
                    .onTapGesture { tap(s, i, m) }
                    .accessibilityAddTraits(.isButton)
            }
        }
    }

    enum Kind { case none, model, wrong, mine
        var color: Color { switch self { case .model: .brand.opacity(0.2); case .mine: .green.opacity(0.28); default: .clear } }
    }
    private func mark(_ s: Int, _ i: Int) -> Mark? {
        let hit = { (m: Mark) in m.s == s && m.a <= i && i < m.b }
        return article.missed.first(where: hit) ?? article.shown.first { hit($0) && !article.fixed.contains($0) }
    }
    private func kind(_ m: Mark?) -> Kind { guard let m else { return .none }; return m.score == nil ? .mine : article.wrong.contains(m) ? .wrong : .model }

    private func tap(_ s: Int, _ i: Int, _ m: Mark?) {
        if let st = start {
            start = nil
            guard st.s == s, st.i != i else { fixing = nil; return }   // 點同一個字或換一句：取消
            article.add(s: s, a: min(st.i, i), b: max(st.i, i) + 1)
            fixing = nil
        } else if fixing != nil || m == nil { start = (s, i); picked = nil }
        else { picked = picked == m ? nil : m }
    }
    private func reset() { picked = nil; start = nil; fixing = nil }

    @ViewBuilder private var bar: some View {
        Group {
            if let m = picked {
                VStack(spacing: 12) {
                    Text(m.text).font(.headline)
                    HStack(spacing: 10) {
                        if m.score == nil { Button("移除") { article.remove(m); picked = nil } }
                        else if article.wrong.contains(m) { Button("其實沒標錯") { article.wrong.remove(m); picked = nil } }
                        else { Button("不是片語") { article.wrong.insert(m); picked = nil } }
                        if m.score != nil { Button("頭尾不準") { article.wrong.remove(m); fixing = m; picked = nil } }
                        Button("關閉") { picked = nil }
                    }.buttonStyle(.glass)
                }
            } else if start != nil { Text("再點片語的最後一個字（點同一個字取消）") }
            else if let f = fixing { HStack { Text("重選「\(f.text)」：點第一個字"); Button("取消") { fixing = nil }.buttonStyle(.glass) } }
            else { Text("標錯的點一下。漏掉的，點第一個字再點最後一個字。").foregroundStyle(.secondary) }
        }
        .font(.subheadline).multilineTextAlignment(.center).tint(.brand)
        .padding(16).frame(maxWidth: .infinity).glassEffect(in: .rect(cornerRadius: 24)).padding(.horizontal, 16).padding(.bottom, 4)
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat, line: CGFloat
    private func place(_ width: CGFloat, _ subviews: Subviews) -> ([CGPoint], CGSize) {
        var pts: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, h: CGFloat = 0, w: CGFloat = 0
        for v in subviews {
            let z = v.sizeThatFits(.init(width: width, height: nil))
            if x > 0, x + z.width > width { x = 0; y += h + line; h = 0 }
            pts.append(CGPoint(x: x, y: y)); x += z.width + spacing; h = max(h, z.height); w = max(w, x)
        }
        return (pts, CGSize(width: min(w, width), height: y + h))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(proposal.width ?? 340, subviews).1 }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, place(b.width, subviews).0) { v.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: .init(width: b.width, height: nil)) }
    }
}

#if DEBUG
@MainActor private func snapshot(_ file: String) {
    guard let w = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows.first }).first else { print("SNAPSHOT 沒有視窗"); return }
    let img = UIGraphicsImageRenderer(bounds: w.bounds).image { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: true) }
    do { try img.pngData()?.write(to: URL(fileURLWithPath: file)); print("SNAPSHOT", file, w.bounds.size) } catch { print("SNAPSHOT", error) }
}
#endif
