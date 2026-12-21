import CloudKit
import SwiftUI

/// 跟例句修正檔放同一個 record type（ContentPatch），record name 是 "word-war"（build 5 起；舊版讀的 "wordwar" 不再更新）
enum WWUpdate {
    private static var latest: (CKDatabase, CKRecord.ID) {
        (CKContainer(identifier: "iCloud.me.howweichi.juango").publicCloudDatabase, CKRecord.ID(recordName: "word-war"))
    }

    static func check() async -> ContentPatch.Offer? {
        let (db, id) = latest
        guard let record = try? await db.records(for: [id], desiredKeys: ["version", "size", "summary"])[id]?.get(),
              let version = record["version"] as? Int64, version > Int64(WWBalance.pack?.version ?? 0) else { return nil }
        return ContentPatch.Offer(size: record["size"] as? Int64 ?? 0, summary: record["summary"] as? String ?? "")
    }

    static func download() async -> Bool {
        let (db, id) = latest
        do {
            let record = try await db.record(for: id)
            guard let url = (record["data"] as? CKAsset)?.fileURL else { return false }
            let data = try Data(contentsOf: url)
            guard try JSONDecoder().decode(WWBalance.Pack.self, from: data).isValid else { return false }
            try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            try data.write(to: WWBalance.file, options: .atomic)
            // 層數改了的話，把進度換到新清單的同一關
            let done = UserDefaults.standard.integer(forKey: "wordwar.progress")
            let old = WWStage.all, spot = done < old.count ? old[done] : nil
            WWBalance.reload()
            let new = WWStage.all
            let moved = spot.map { s in
                new.firstIndex { $0.tier == s.tier && $0.promotion == s.promotion && (s.promotion || $0.floor >= s.floor) }
                    ?? new.firstIndex { $0.tier == s.tier && $0.promotion } ?? done
            } ?? new.count
            UserDefaults.standard.set(moved, forKey: "wordwar.progress")
            return true
        } catch {
            DevLog.add("app", "wordwar update: \(error.localizedDescription)")
            return false
        }
    }
}

/// 開 App 有新的遊戲更新就先問
struct WWUpdatePrompt: ViewModifier {
    @State private var offer: ContentPatch.Offer?
    @State private var failed = false

    func body(content: Content) -> some View {
        content
            .task {
                guard let found = await WWUpdate.check() else { return }
                // 等其他視窗（更新導覽、例句更新）關掉再跳
                repeat { try? await Task.sleep(for: .milliseconds(900)) } while ContentPatchPrompt.somethingPresented && !Task.isCancelled
                offer = found
            }
            .appAlert("下載遊戲更新？", isPresented: Binding(get: { offer != nil }, set: { if !$0 { offer = nil } })) {
                Button("下載") { Task { failed = !(await WWUpdate.download()) } }
                Button("稍後", role: .cancel) {}
            } message: { Text((offer?.message ?? "") + "\n開始字庫戰爭前需先下載。") }
            .appAlert("下載失敗", isPresented: $failed) {
                Button("好") {}
            } message: { Text("進入字庫戰爭時可再下載。") }
    }
}

/// 有新版就一定要下載才能玩
struct WWUpdateGate: View {
    var offer: ContentPatch.Offer
    var done: () -> Void
    @State private var loading = false
    @State private var failed = false

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.down.circle.fill").font(.system(size: 52)).foregroundStyle(Color.themeAccent)
            Text("需先下載遊戲更新").font(.app(.title2, .bold))
            Text(offer.message).font(.app(.subheadline)).foregroundStyle(.textSecondary).multilineTextAlignment(.center)
            if loading {
                ProgressView()
            } else {
                Button(failed ? "下載失敗，重試" : "下載") {
                    loading = true
                    Task {
                        if await WWUpdate.download() { done() } else { failed = true }
                        loading = false
                    }
                }
                .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, height: 50, glass: true))
                .font(.app(.headline))
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
