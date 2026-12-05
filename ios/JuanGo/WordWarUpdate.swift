import CloudKit
import SwiftUI

/// 跟例句修正檔放同一個 record type（ContentPatch），record name 是 "wordwar"
enum WWUpdate {
    private static var latest: (CKDatabase, CKRecord.ID) {
        (CKContainer(identifier: "iCloud.me.howweichi.juango").publicCloudDatabase, CKRecord.ID(recordName: "wordwar"))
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

/// 進字庫戰爭開始畫面時查一次，同意才下載
struct WWUpdateRow: View {
    @State private var offer: ContentPatch.Offer?
    @State private var state = ""

    var body: some View {
        Group {
            if !state.isEmpty {
                Text(state).font(.app(.caption)).foregroundStyle(.secondary)
            } else if let offer {
                Button {
                    state = "下載中…"
                    Task { state = await WWUpdate.download() ? "數值已更新" : "下載失敗，下次再試" }
                } label: {
                    Label("下載遊戲更新：\(offer.message)", systemImage: "arrow.down.circle.fill").font(.app(.subheadline, .bold))
                }
            }
        }
        .task { offer = await WWUpdate.check() }
    }
}
