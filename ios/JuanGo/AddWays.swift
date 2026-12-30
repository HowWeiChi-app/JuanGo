import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers

// 直接加單字的方法：拍照、相簿、檔案、貼上、分享代碼。「新增」頁和投稿課本單字共用。Android 的在 add_ways.dart。

/// 用法：畫面放 AddWaysRows(ways:)，外層加 .addWays(ways, destination:)
@MainActor @Observable
final class AddWays {
    var camera = false
    var photos = false
    var files = false
    var askCode = false
    var code = ""
    var photo: PhotosPickerItem?
    var candidates: OCRCandidates?
    var scan: ScanResult?
    var file: BackupFile?
    var busy = false
    /// 加入結果、錯誤一律用 alert
    var notice: String?
    /// 按下任何一種方法時先做的事（投稿頁用來準備清單）
    @ObservationIgnored var prepare: () -> Void = {}

    /// Opens the clipboard's text in the word picker. For text from another app iOS asks the reader first;
    /// answering 不允許 reads the same as an empty clipboard.
    func paste() {
        let text = ChunkerMode.on ? ChunkerMode.article : (UIPasteboard.general.strings?.joined(separator: "\n") ?? "")
        if text.isEmpty { notice = "未讀取到可貼上的文字" }
        else { candidates = OCRCandidates(text: text, fromFile: true) }
    }

    func recognize(_ image: UIImage) async {
        busy = true
        defer { busy = false }
        guard let r = await PhotoScanner.scan(image) else { return }
        if r.tokens.isEmpty {
            candidates = OCRCandidates(text: "", fromFile: false)   // shows "未找到英文單字"
        } else {
            try? await Task.sleep(for: .milliseconds(350))   // let the camera / picker finish dismissing
            scan = r
        }
    }

    func fetchCode() async {
        busy = true; defer { busy = false }
        do { file = try await Cloud.shared.fetch(code: code) } catch { notice = error.localizedDescription }
    }

    func open(_ url: URL) {
        if url.pathExtension.lowercased() == "json" {   // a JuanGo list or backup someone shared
            do { file = try Backup.read(url) } catch { notice = error.localizedDescription }
            return
        }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        if let text = try? String(contentsOf: url, encoding: .utf8) { candidates = OCRCandidates(text: text, fromFile: true) }
    }
}

struct AddWaysRows: View {
    let ways: AddWays

    var body: some View {
        VStack(spacing: 0) {
            AddWayRow("拍照掃描", "camera.viewfinder") { ways.prepare(); ways.camera = true }
            Divider().padding(.leading, 38)
            AddWayRow("從相簿選取照片", "photo.stack") { ways.prepare(); ways.photos = true }
            Divider().padding(.leading, 38)
            AddWayRow("匯入檔案", "doc.text") { ways.prepare(); ways.files = true }
            Divider().padding(.leading, 38)
            HStack(spacing: 14) {
                LIcon("doc.on.clipboard").foregroundStyle(Color.themeAccent).frame(width: 24)
                Text("貼上單字清單").foregroundStyle(.primary)
                Spacer()
                Button { ways.prepare(); ways.paste() } label: { Text("貼上").font(.app(.subheadline, .semibold)) }
                    .buttonStyle(CompactPillButtonStyle(prominent: true))
            }
            .sectionRow()
            Divider().padding(.leading, 38)
            AddWayRow("輸入分享代碼", "square.and.arrow.down.fill") { ways.code = ""; ways.askCode = true }
        }
    }
}

struct AddWayRow: View {
    let title: String, icon: String
    let action: () -> Void
    init(_ title: String, _ icon: String, action: @escaping () -> Void) { self.title = title; self.icon = icon; self.action = action }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                LIcon(icon).foregroundStyle(Color.themeAccent).frame(width: 24)
                Text(title).foregroundStyle(.primary)
                Spacer()
            }
            .sectionRow()
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }
}

extension View {
    /// destination：加到哪個清單，nil 是我的單字
    func addWays(_ ways: AddWays, destination: WordList?) -> some View { modifier(AddWaysScreens(ways: ways, destination: destination)) }
}

private struct AddWaysScreens: ViewModifier {
    @Bindable var ways: AddWays
    let destination: WordList?
    @Environment(\.modelContext) private var ctx

    func body(content: Content) -> some View {
        content
            .appAlert(ways.notice ?? "", isPresented: Binding(get: { ways.notice != nil }, set: { if !$0 { ways.notice = nil } })) {
                Button("好") {}
            }
            .liquidProgress(ways.busy ? (1, 1) : nil) { _, _ in "正在辨識文字…" }
            .backupImport($ways.file, ctx: ctx) { r in withAnimation { ways.notice = r } }
            .appAlert("輸入分享代碼", isPresented: $ways.askCode) {
                TextField("例如 K7Q3-P9XM", text: $ways.code).textInputAutocapitalization(.characters).autocorrectionDisabled()
                Button("查詢") { Task { await ways.fetchCode() } }
                Button("取消", role: .cancel) {}
            } message: { Text("分享代碼 8 碼，於分享者設定的期限內有效。") }
            .sheet(item: $ways.candidates) { c in OCRPickerView(candidates: c, destination: destination) { added($0) } }
            .fullScreenCover(item: $ways.scan) { r in ScanView(result: r, destination: destination) { added($0) } }
            .fullScreenCover(isPresented: $ways.camera) {
                CameraPicker { image in Task { await ways.recognize(image) } }.ignoresSafeArea()
            }
            .photosPicker(isPresented: $ways.photos, selection: $ways.photo, matching: .images)
            #if DEBUG
            .task {   // simulator testing: SIMCTL_CHILD_JUANGO_SCAN_IMAGE=/path/to/page.jpg
                if let p = ProcessInfo.processInfo.environment["JUANGO_SCAN_IMAGE"], let img = UIImage(contentsOfFile: p) { await ways.recognize(img) }
            }
            #endif
            .onChange(of: ways.photo) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) { await ways.recognize(img) }
                    ways.photo = nil
                }
            }
            .fileImporter(isPresented: $ways.files, allowedContentTypes: [.plainText, .commaSeparatedText, .text, .json]) { result in
                if case .success(let url) = result { ways.open(url) }
            }
    }

    private func added(_ n: Int) { withAnimation { ways.notice = "已加入 \(n) 個單字" } }
}
