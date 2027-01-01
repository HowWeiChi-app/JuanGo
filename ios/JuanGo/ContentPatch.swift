import CloudKit
import Foundation
import SwiftData
import SwiftUI

/// 內建字典的線上修正檔（tools/content/發布修正.py 產生），放在 CloudKit 公開資料庫：
/// record type ContentPatch、record name "latest"、欄位 version (Int64) 和 data (Asset)。
/// 下載後存在本機，下次開 App 時蓋在內建字典上。App 也內建發版當時的同一份（content_patch.json），
/// 所以新版不會再問已經附帶的內容，已存單字也跟著換。欄位只有在目前內容還是舊版（`was`）時才換，
/// 所以較新版 App 內建的內容不會被舊修正檔蓋回去。
nonisolated struct ContentPatch: Decodable, Sendable {
    struct Entry: Decodable {
        var w: String
        var set: Fields
        /// nil = 新增的字
        var was: Old?
    }
    struct Fields: Decodable { var ipa, pos, def, ex, exZh, ex2, ex2Zh, lv: String?; var zh: [String]? }
    struct Old: Decodable { var ipa, pos, def, ex, exZh, ex2, ex2Zh, lv: [String]?; var zh: [[String]]? }

    var version: Int
    var entries: [Entry]
    /// 比上次套用的大時，已存單字的例句不管是什麼（換一句換過的也是）都換一次
    var reset: Int?
    /// 整年的考古題；rev 比 App 內建的大才換
    var exams: [Exam]?

    func apply(to list: [Exam]) -> [Exam] {
        var out = list
        for e in exams ?? [] {
            if let i = out.firstIndex(where: { $0.id == e.id }) {
                if (e.rev ?? 0) > (out[i].rev ?? 0) { out[i] = e }
            } else {
                out.append(e)
            }
        }
        return ExamKind.allCases.flatMap { k in out.filter { $0.kind == k }.sorted { $0.year > $1.year } }
    }

    func apply(to list: [DictEntry]) -> [DictEntry] {
        var out = list
        let index = Dictionary(list.enumerated().map { ($1.w, $0) }, uniquingKeysWith: { a, _ in a })
        for p in entries {
            guard let i = index[p.w] else {
                if p.was == nil, let zh = p.set.zh {
                    out.append(DictEntry(w: p.w, ipa: p.set.ipa ?? "", pos: p.set.pos ?? "", zh: zh, def: p.set.def ?? "",
                                         ex: p.set.ex ?? "", exZh: p.set.exZh ?? "", ex2: p.set.ex2, ex2Zh: p.set.ex2Zh,
                                         lv: p.set.lv ?? "—"))
                }
                continue
            }
            func swap<T: Equatable>(_ field: inout T, _ new: T?, _ old: [T]?) {
                if let new, old?.contains(field) == true { field = new }
            }
            swap(&out[i].ipa, p.set.ipa, p.was?.ipa)
            swap(&out[i].pos, p.set.pos, p.was?.pos)
            swap(&out[i].def, p.set.def, p.was?.def)
            swap(&out[i].ex, p.set.ex, p.was?.ex)
            swap(&out[i].exZh, p.set.exZh, p.was?.exZh)
            // 第二句可以沒有：沒有當成空字串比，才補得上
            if let new = p.set.ex2, p.was?.ex2?.contains(out[i].ex2 ?? "") == true { out[i].ex2 = new }
            if let new = p.set.ex2Zh, p.was?.ex2Zh?.contains(out[i].ex2Zh ?? "") == true { out[i].ex2Zh = new }
            swap(&out[i].lv, p.set.lv, p.was?.lv)
            swap(&out[i].zh, p.set.zh, p.was?.zh)
        }
        return out
    }

    private static var file: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("content-patch-2.json")
    }

    private static func read(_ url: URL?) -> ContentPatch? {
        url.flatMap { try? JSONDecoder().decode(ContentPatch.self, from: Data(contentsOf: $0)) }
    }
    private static let bundledURL = Bundle.main.url(forResource: "content_patch", withExtension: "json")

    /// 只讀檔案開頭的版本號（發布修正.py 固定寫在最前面），不用解整份
    private static func headVersion(_ url: URL?) -> Int {
        guard let url, let h = try? FileHandle(forReadingFrom: url) else { return 0 }
        defer { try? h.close() }
        let head = String(decoding: (try? h.read(upToCount: 64)) ?? Data(), as: UTF8.self)
        if let m = head.firstMatch(of: /^\s*\{\s*"version"\s*:\s*(\d+)/) { return Int(m.1) ?? 0 }
        return read(url)?.version ?? 0
    }
    private static let bundledVersion = headVersion(bundledURL)
    private static let downloadedVersion = headVersion(file)
    /// 內建和下載的兩份取版本新的
    static let currentVersion = max(bundledVersion, downloadedVersion)
    /// 下載的修正檔，比內建的新才有。內建那份的內容發版時就已經在 words.json、exams.json 裡，平常不用讀
    static let downloaded: ContentPatch? = downloadedVersion > bundledVersion ? read(file) : nil
    /// 修已存的單字用的那一份。內建的很大，不要在主執行緒呼叫
    static func newest() -> ContentPatch? { downloaded ?? read(bundledURL) }

    /// 下載當時雲端紀錄的版本號。不看檔案裡寫的，兩邊填得不一樣也不會一直重問
    private static let downloadedKey = "contentPatchVersion2"
    private static let resetKey = "contentPatchReset"
    private static var have: Int64 {
        max(Int64(UserDefaults.standard.integer(forKey: downloadedKey)), Int64(currentVersion))
    }

    /// 修已存單字用的索引，在背景建好再用
    struct Fixes: Sendable {
        let byWord: [String: Entry]
        /// 例句要不要不管是什麼都換一次；全部的字都換完才呼叫 `didReset`
        let reset: Int?
    }
    var fixes: Fixes {
        Fixes(byWord: Dictionary(entries.map { ($0.w, $0) }, uniquingKeysWith: { _, b in b }),
              reset: (reset ?? 0) > UserDefaults.standard.integer(forKey: Self.resetKey) ? reset : nil)
    }

    /// 已存的單字：還是舊內建內容的才跟著換；`reset` 有新的就把例句全部換一次（意思和解釋不受 reset 影響）。不存檔。
    @MainActor static func update(_ w: Word, with fixes: Fixes) {
        guard let p = fixes.byWord[w.term] else { return }
        if w.senseID == nil {   // 對照字的意思是另外選的，不動
            let now = SavedWordFix(meanings: w.meanings, definition: w.definition, pos: w.pos, ipa: w.ipa, example: w.example, exampleZh: w.exampleZh)
            let new = now.applying(.init(zh: p.set.zh, def: p.set.def, pos: p.set.pos, ipa: p.set.ipa, ex: p.set.ex, exZh: p.set.exZh),
                                   was: p.was.map { .init(zh: $0.zh, def: $0.def) })
            if new != now {
                w.meanings = new.meanings; w.definition = new.definition; w.pos = new.pos; w.ipa = new.ipa
                w.example = new.example; w.exampleZh = new.exampleZh
            }
        }
        // 按「換一句」換成第二句的字，跟著第二句的修正走
        if fixes.reset == nil, let old = p.was?.ex2, let ex = p.set.ex2, !w.example.isEmpty, w.example != ex, old.contains(w.example) {
            w.example = ex; w.exampleZh = p.set.ex2Zh ?? ""; return
        }
        guard let old = p.was?.ex, let ex = p.set.ex, w.example != ex,
              fixes.reset != nil || (!w.example.isEmpty && old.contains(w.example)) else { return }
        w.example = ex; w.exampleZh = p.set.exZh ?? ""
    }
    static func didReset(_ n: Int) { UserDefaults.standard.set(n, forKey: resetKey) }

    /// 雲端上比本機新的修正檔（欄位 size (Int64)、summary (String) 給詢問視窗用）
    struct Offer {
        let size: Int64
        let summary: String
        var message: String {
            (summary.isEmpty ? "有新內容" : summary) + (size > 0 ? "\n大小約 \(size.formatted(.byteCount(style: .file)))" : "")
        }
    }

    private static var latest: (CKDatabase, CKRecord.ID) {
        (CKContainer(identifier: "iCloud.me.howweichi.juango").publicCloudDatabase, CKRecord.ID(recordName: "latest"))
    }

    /// 只查版本、大小和項目，不下載。沒網路、還沒發布過就是 nil。
    static func check() async -> Offer? {
        let (db, id) = latest
        do {
            let head = try await db.records(for: [id], desiredKeys: ["version", "size", "summary"])
            guard let record = try head[id]?.get(), let version = record["version"] as? Int64,
                  version > have
            else { return nil }
            return Offer(size: record["size"] as? Int64 ?? 0, summary: record["summary"] as? String ?? "")
        } catch {
            DevLog.add("app", "content patch: \(error.localizedDescription)")
            return nil
        }
    }

    /// 使用者同意後才下載；`progress` 是 0…1。回傳有沒有成功
    static func download(progress: @escaping @Sendable (Double) -> Void) async -> Bool {
        let (db, id) = latest
        do {
            let (data, version) = try await fetchData(db, id, progress: progress)
            _ = try JSONDecoder().decode(ContentPatch.self, from: data)   // 壞檔不存
            try data.write(to: file, options: .atomic)
            UserDefaults.standard.set(Int(version), forKey: downloadedKey)
            return true
        } catch {
            DevLog.add("app", "content patch: \(error.localizedDescription)")
            return false
        }
    }

    /// async 版的 record(for:) 拿不到進度，所以用 operation
    private nonisolated static func fetchData(_ db: CKDatabase, _ id: CKRecord.ID,
                                              progress: @escaping @Sendable (Double) -> Void) async throws -> (Data, Int64) {
        try await withCheckedThrowingContinuation { done in
            let op = CKFetchRecordsOperation(recordIDs: [id])
            op.qualityOfService = .userInitiated
            op.perRecordProgressBlock = { _, p in progress(p) }
            nonisolated(unsafe) var result: Result<(Data, Int64), Error> = .failure(CKError(.unknownItem))
            op.perRecordResultBlock = { _, r in
                result = r.flatMap { record in
                    Result {
                        guard let url = (record["data"] as? CKAsset)?.fileURL else { throw CKError(.assetFileNotFound) }
                        return (try Data(contentsOf: url), record["version"] as? Int64 ?? 0)
                    }
                }
            }
            op.fetchRecordsResultBlock = { all in
                if case .failure(let error) = all, case .failure = result { done.resume(throwing: error) }
                else { done.resume(with: result) }
            }
            db.add(op)
        }
    }
}

/// 每次開 App 有新的修正檔就先問，同意才下載（使用行動網路的人可以晚點再抓）
struct ContentPatchPrompt: ViewModifier {
    @State private var offer: ContentPatch.Offer?
    @State private var downloading = false
    @State private var size: Int64 = 0
    @State private var ok = false
    @State private var finished = false

    static var somethingPresented: Bool {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            .contains { ($0 is AppOverlayWindow && !$0.isHidden) || $0.isKeyWindow && $0.rootViewController?.presentedViewController != nil }
    }

    func body(content: Content) -> some View {
        content
            .task {
                var offered = await ContentPatch.check()
                #if DEBUG
                // 測試用：不管雲端版本，一定跳詢問視窗
                if ProcessInfo.processInfo.environment["JUANGO_PATCH"] != nil {
                    offered = ContentPatch.Offer(size: 3_340_631, summary: "更新單字例句")
                }
                #endif
                guard let found = offered else { return }
                // 更新導覽、更新提醒還開著時跳視窗，系統會排隊到它關掉才用滑入的方式放上來
                repeat { try? await Task.sleep(for: .milliseconds(600)) } while Self.somethingPresented && !Task.isCancelled
                offer = found
            }
            .appAlert("下載更新？", isPresented: Binding(get: { offer != nil }, set: { if !$0 { offer = nil } })) {
                Button("下載") { size = offer?.size ?? 0; downloading = true }
                Button("稍後", role: .cancel) {}
            } message: { Text(offer?.message ?? "") }
            .appOverlay(downloading, onDismiss: { finished = true }) {
                ContentPatchDownload(size: size) { done in
                    ok = done
                    downloading = false
                }
            }
            // 完成／失敗用一般的自製 alert，進場和退出動畫跟其他視窗一樣
            .appAlert(ok ? "下載完成" : "下載失敗", isPresented: $finished) {
                Button("好") {}
            } message: { Text(ok ? "下次開啟 App 後生效。" : "下次開啟 App 再試。") }
    }
}

/// 下載中的卡片：樣子和進退場動畫照自製的 appAlert（Components.swift 的 AppAlertScreen）
private struct ContentPatchDownload: View {
    let size: Int64
    let close: (Bool) -> Void
    @State private var progress = 0.0
    @State private var shown = false
    @State private var leaving = false

    var body: some View {
        ZStack {
            AppAlertShade(shown: shown)
            VStack(alignment: .leading, spacing: 6) {
                Text("下載中").font(.app(.headline))
                ProgressView(value: progress).tint(Color.themeAccent).padding(.top, 6)
                HStack {
                    Text(progress.formatted(.percent.precision(.fractionLength(0))))
                    Spacer()
                    if size > 0 {
                        Text("\(Int64(progress * Double(size)).formatted(.byteCount(style: .file))) / \(size.formatted(.byteCount(style: .file)))")
                    }
                }
                .font(.app(.footnote)).foregroundStyle(.textSecondary).monospacedDigit()
                .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .padding(.top, 8)
            .padding(14)
            .frame(width: 300)
            .outlinedHardShadow(radius: 38, fill: .cardFill)
            .scaleEffect(shown ? 1 : leaving ? 0.92 : 1.18)
            .opacity(shown ? 1 : 0)
        }
        .accessibilityAddTraits(.isModal)
        .onAppear { withAnimation(.spring(duration: 0.36, bounce: 0.22)) { shown = true } }
        .task {
            // 檔案很小時一閃就過，進度條至少走 1.2 秒讓人看得到
            let start = ContinuousClock.now
            let done = await ContentPatch.download { p in Task { @MainActor in
                // CloudKit 一次跳一大段，用動畫接起來
                withAnimation(.easeOut(duration: 0.6)) { progress = max(progress, min(p, 0.99)) }
            } }
            if done {
                let left = max(Duration.seconds(1.2) - start.duration(to: .now), .seconds(0.4))
                withAnimation(.easeOut(duration: left / .seconds(1))) { progress = 1 }
                try? await Task.sleep(for: left)
            }
            leaving = true
            withAnimation(.easeIn(duration: 0.18)) { shown = false } completion: { close(done) }
        }
    }
}
