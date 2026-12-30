import SwiftData
import SwiftUI
import UIKit

/// The app side of the free 1,000-word limit: counting saved words, and the alert when an add is stopped.
extension WordQuota {
    static func counts(_ w: Word) -> Bool {
        counts(cefr: w.cefr, fromExam: w.fromExam, inMyWords: w.inMyWords, favorite: w.favorite, inList: !w.lists.isEmpty)
    }

    static var unlimited: Bool { ProStore.shared.has(.words) }

    /// 開發者選項的示範：當作 1234 個字
    @MainActor static var demo: Status? {
        ProStore.shared.dev(.limitGrace) ? .grace(daysLeft: 7) : ProStore.shared.dev(.limitPaused) ? .readOnly : nil
    }

    @MainActor static func isOver(_ words: [Word]) -> Bool { demo != nil || !unlimited && words.filter(counts).count > limit }

    /// Where this device stands with `used` counted words.
    @MainActor static func status(_ used: Int) -> Status {
        status(used: used, since: QuotaGrace.shared.since, hadPro: QuotaGrace.shared.hadPro, now: .now, unlimited: unlimited)
    }

    /// Adding isn't limited: Pro, or over the limit and still within the 30 days.
    @MainActor static func isOpen(_ used: Int) -> Bool {
        if unlimited { return true }
        if case .grace = status(used) { return true }
        return false
    }

    /// Words now taking one of the 1,000 places.
    static func used(in ctx: ModelContext) -> Int {
        let lv = examLevels
        let fd = FetchDescriptor<Word>(predicate: #Predicate {
            !$0.fromExam && !lv.contains($0.cefr) && ($0.inMyWords || $0.favorite || !$0.lists.isEmpty)
        })
        if let n = try? ctx.fetchCount(fd) { return n }
        return ((try? ctx.fetch(FetchDescriptor<Word>())) ?? []).filter(counts).count
    }

    @MainActor static func hasRoom(in ctx: ModelContext) -> Bool {
        if unlimited { return true }
        let n = used(in: ctx)
        return n < limit || isOpen(n)
    }

    /// Whether saving this entry (to 我的單字 when `myWords`, and to `list`) would take a new place.
    static func takesPlace(_ e: DictEntry, existing: Word?, myWords: Bool, list: WordList?) -> Bool {
        guard myWords || list != nil else { return false }
        if let existing {
            return !counts(existing) && counts(cefr: existing.cefr, fromExam: existing.fromExam, inMyWords: true,
                                              favorite: false, inList: false)
        }
        return counts(cefr: e.lv, fromExam: false, inMyWords: true, favorite: false, inList: false)
    }

    /// Of these entries, the ones that may still be added, in order.
    @MainActor static func admitted(_ entries: [DictEntry], myWords: Bool = true, list: WordList? = nil, in ctx: ModelContext) -> [DictEntry] {
        let n = used(in: ctx)
        if isOpen(n) { return entries }
        var seen = Set<String>()
        let wanted = entries.map { e in
            let t = e.w.lowercased()
            guard seen.insert(t).inserted else { return false }
            return takesPlace(e, existing: Library.word(t, in: ctx), myWords: myWords, list: list)
        }
        return zip(entries, fit(wanted, used: n, unlimited: false)).filter(\.1).map(\.0)
    }

    /// For a word already in the store being put in 我的單字, 喜歡 or a list: false (and the card shows)
    /// when that would take a place there is no room for.
    @MainActor static func admit(_ w: Word, in ctx: ModelContext) -> Bool {
        if counts(w) || !counts(cefr: w.cefr, fromExam: w.fromExam, inMyWords: true, favorite: false, inList: false)
            || hasRoom(in: ctx) { return true }
        QuotaGate.shared.stopped()
        return false
    }
}

/// Shows 「免費版最多 1000 個單字…」 when `Library.add` turns a word away.
/// It is presented from UIKit on top of whatever is open, since words are added from sheets as well as tabs.
final class QuotaGate {
    static let shared = QuotaGate()
    /// set while a batch the user already agreed to cut short is being added, so the card doesn't show again
    private var quiet = false
    private weak var shown: UIViewController?

    func stopped() {
        guard !quiet, shown == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }),
              var top = scene.keyWindow?.rootViewController else { return }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        let vc = UIHostingController(rootView: QuotaFullCard()
            .environment(AppSettings.shared)
            .tint(AppSettings.shared.theme.accent)
            .fontDesign(AppSettings.shared.fontDesign)
            .font(.app(.body))
            .preferredColorScheme(AppSettings.shared.colorScheme))
        vc.view.backgroundColor = UIColor(AppSettings.shared.theme.background)
        if let sheet = vc.sheetPresentationController {
            sheet.detents = [.custom { _ in 250 }]
            sheet.calm()
            sheet.prefersGrabberVisible = true
        }
        shown = vc
        top.present(vc, animated: true)
    }

    /// Runs `body` without the card (the user was already told only part of it fits).
    func quietly(_ body: () -> Void) {
        quiet = true
        defer { quiet = false }
        body()
    }
}

private struct QuotaFullCard: View {
    @Environment(\.dismiss) private var dismiss
    @State private var paywall = false

    var body: some View {
        VStack(spacing: 14) {
            LIcon("tray.full.fill").font(.app(.title)).foregroundStyle(.tint)
            Text("單字已達上限").font(.app(.headline))
            Text(WordQuota.fullMessage).font(.app(.subheadline)).foregroundStyle(.textSecondary)
                .multilineTextAlignment(.center)
            Button("升級 Pro") { paywall = true }.buttonStyle(PillButtonStyle())
            Button("好") { dismiss() }.buttonStyle(.press).foregroundStyle(Color.themeAccent).font(.app(.subheadline, .semibold))
        }
        .padding(.horizontal, 24).padding(.top, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .themedBackground()
        .sheet(isPresented: $paywall, onDismiss: { if ProStore.shared.isPro { dismiss() } }) { ProPaywall() }
    }
}

extension View {
    /// Asks 「僅能加入前 N 個」 before adding a batch that only partly fits; `fits` is set by the caller.
    func quotaPartial(_ fits: Binding<Int?>, add: @escaping () -> Void) -> some View {
        alert(fits.wrappedValue.map { "僅能加入前 \($0) 個" } ?? "",
                           isPresented: Binding(get: { fits.wrappedValue != nil }, set: { if !$0 { fits.wrappedValue = nil } })
                           ) {
            Button("加入 \(fits.wrappedValue ?? 0) 個") { QuotaGate.shared.quietly(add) }
            Button("取消", role: .cancel) {}
        } message: { Text(WordQuota.fullMessage) }
    }
}

extension WordQuota {
    /// Before adding a batch: runs `add` when it all fits, shows the limit card when none does,
    /// otherwise returns how many fit for `quotaPartial`.
    @MainActor static func batch(_ entries: [DictEntry], list: WordList?, in ctx: ModelContext, add: () -> Void) -> Int? {
        let fits = admitted(entries, list: list, in: ctx).count
        if fits == entries.count { add(); return nil }
        if fits == 0 { QuotaGate.shared.stopped(); return nil }
        return fits
    }
}

/// 「已用 873 / 1000」 under a header, from 900 words on (nothing for Pro).
struct QuotaUsage: View {
    let words: [Word]

    var body: some View {
        let used = words.filter(WordQuota.counts).count
        if let text = WordQuota.usage(used, unlimited: WordQuota.unlimited) {
            Text(text)
                .font(.app(.footnote, .semibold))
                .foregroundStyle(used >= WordQuota.limit ? Color.red : .secondary)
                .monospacedDigit()
        }
    }
}

// MARK: - Over the limit (e.g. after Pro ends): 30 days of grace with three warnings, then read-only

extension Date {
    var monthDay: String { formatted(.dateTime.month(.defaultDigits).day().locale(.zh)) }
}

/// Whether Pro ended here, when the limit was first passed after that, and the in-app warnings already shown.
/// A signed-in account shares the date through supabase/24_單字上限提醒.sql, which also sends the same three
/// warnings by email.
@MainActor @Observable
final class QuotaGrace {
    static let shared = QuotaGrace()

    struct Warning: Equatable {
        var stage, over, daysLeft: Int
        var date: String
    }

    /// this device has seen Pro, or the server says the account's Pro ended
    private(set) var hadPro = UserDefaults.standard.bool(forKey: "quota.hadPro")
    private(set) var since = UserDefaults.standard.object(forKey: "quota.overSince") as? Date
    /// the warning waiting to be shown
    var warning: Warning?
    private var shown = UserDefaults.standard.integer(forKey: "quota.warned")

    private func note(_ date: Date?) {
        since = date
        UserDefaults.standard.set(date, forKey: "quota.overSince")
    }

    private func notePro() {
        hadPro = true
        UserDefaults.standard.set(true, forKey: "quota.hadPro")
    }

    /// Signing out: the next account starts clean (the server remembers each account's own date).
    func reset() {
        note(nil)
        hadPro = false
        shown = 0
        warning = nil
        for k in ["quota.hadPro", "quota.warned"] { UserDefaults.standard.removeObject(forKey: k) }
    }

    /// Marks the warning as seen, so each of the three shows once.
    func acknowledge() {
        guard let w = warning else { return }
        shown = w.stage
        UserDefaults.standard.set(shown, forKey: "quota.warned")
        warning = nil
    }

    /// Called when the app opens or comes back, and after the account or a sync changes things.
    func check(_ ctx: ModelContext) async {
        let cloud = Cloud.shared
        let used = WordQuota.used(in: ctx)
        if WordQuota.unlimited {
            // Pro: the next time it ends gets its own 30 days
            let noted = since != nil
            note(nil)
            notePro()
            shown = 0
            warning = nil
            UserDefaults.standard.removeObject(forKey: "quota.warned")
            if noted, cloud.signedIn { _ = await cloud.reportQuota(used: 0, since: nil) }
            return
        }
        guard used > WordQuota.limit else {
            // back within the limit: the emails stop, the date stays
            warning = nil
            if since != nil, cloud.signedIn { _ = await cloud.reportQuota(used: used, since: since) }
            return
        }
        if hadPro, since == nil { note(.now) }
        // until the account has answered, a Pro bought on another phone isn't known yet
        if cloud.signedIn, cloud.account == nil { return }
        if cloud.signedIn, let server = await cloud.reportQuota(used: used, since: since) {
            notePro()
            note(server)
        }
        guard let since, case .grace(let days) = WordQuota.status(used) else { warning = nil; return }
        let stage = WordQuota.warning(daysLeft: days)
        if stage > shown {
            warning = Warning(stage: stage, over: WordQuota.over(used), daysLeft: days,
                              date: WordQuota.freezeDate(since: since).monthDay)
        }
    }
}

/// The note at the top of 主頁 and 我的單字 while over the limit. Nothing is ever deleted: for 30 days words can
/// still be added, after that adding counted words is paused until back within the limit or on Pro.
struct QuotaBanner: View {
    let words: [Word]
    @State private var details = false

    var body: some View {
        let used = WordQuota.demo != nil ? 1234 : words.filter(WordQuota.counts).count
        if WordQuota.isOver(words) {
            let status = WordQuota.demo ?? WordQuota.status(used)
            Button { details = true } label: {
                HStack(alignment: .top, spacing: 12) {
                    LIcon(status == .readOnly ? "lock.fill" : "hourglass").font(.app(.title3)).foregroundStyle(Color.hsnuMagenta)
                    VStack(alignment: .leading, spacing: 3) {
                        if case .grace(let days) = status {
                            Text("單字超過上限 \(WordQuota.over(used)) 個，還有 \(days) 天").font(.app(.subheadline, .bold))
                            Text(WordQuota.graceMessage(date: freezeDay))
                                .font(.app(.footnote)).foregroundStyle(.textSecondary).multilineTextAlignment(.leading)
                        } else {
                            Text("單字超過上限 \(WordQuota.over(used)) 個，暫停新增").font(.app(.subheadline, .bold))
                            Text(WordQuota.overMessage)
                                .font(.app(.footnote)).foregroundStyle(.textSecondary).multilineTextAlignment(.leading)
                        }
                    }
                    Spacer(minLength: 0)
                    LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: Radius.section, style: .continuous).fill(Color.hsnuMagentaFill))
            }
            .buttonStyle(.press)
            .sheet(isPresented: $details) { QuotaOverView() }
        }
    }

    private var freezeDay: String { WordQuota.freezeDate(since: QuotaGrace.shared.since ?? .now).monthDay }
}

/// How long is left (or why adding is paused) and the two ways out: Pro, or deleting words yourself.
struct QuotaOverView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ownBar") private var ownBar = true
    @State private var paywall = false

    var body: some View {
        let used = WordQuota.demo != nil ? 1234 : WordQuota.used(in: ctx)
        let readOnly = (WordQuota.demo ?? WordQuota.status(used)) == .readOnly
        let freezeDay = WordQuota.freezeDate(since: QuotaGrace.shared.since ?? .now).monthDay
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SectionBox {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("免費版的「我的單字」最多 \(WordQuota.limit) 個，不含大考詞彙和考古題。您目前有 \(used) 個。")
                                .font(.app(.subheadline))
                            Text(readOnly ? WordQuota.overMessage : WordQuota.graceMessage(date: freezeDay))
                                .font(.app(.subheadline)).foregroundStyle(.textSecondary)
                        }
                        .padding(.vertical, 8)
                    }
                    SectionBox(header: "您可以", footer: "亦可將「我的單字」刪減至 \(WordQuota.limit) 個以內。") {
                        Button { paywall = true } label: {
                            HStack {
                                Label("訂閱 Pro，不限數量", systemImage: "crown.fill").foregroundStyle(Color.themeAccent)
                                Spacer()
                            }
                            .sectionRow()
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.press)
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
            }
            .themedBackground()
            .navigationTitle("單字超過上限")
            .navigationBarTitleDisplayMode(.inline)
            .ownBarItems([OwnBarButton(title: "完成", icon: "checkmark") { dismiss() }], back: false)
            .toolbar { if !ownBar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } } }
            .sheet(isPresented: $paywall, onDismiss: { if WordQuota.unlimited { dismiss() } }) { ProPaywall() }
        }
    }
}

/// Shows the three warnings of the 30 days, and clears the countdown older versions saved
/// (they deleted words 30 days after going over the limit).
struct QuotaReminders: ViewModifier {
    @Environment(\.modelContext) private var ctx
    @Environment(\.scenePhase) private var phase
    @State private var paywall = false
    private var grace: QuotaGrace { .shared }

    private struct Trigger: Equatable {
        var phase: ScenePhase
        var plan: String?
        var account: Bool
        var synced: Date?
    }

    func body(content: Content) -> some View {
        content
            .task { UserDefaults.standard.removeObject(forKey: "quota.countdown") }
            .task(id: Trigger(phase: phase, plan: Cloud.shared.account?.plan, account: Cloud.shared.account != nil,
                              synced: Cloud.shared.lastSync)) {
                guard phase == .active, AppSettings.shared.onboarded else { return }
                await grace.check(ctx)
            }
            .appAlert("單字超過上限 \(grace.warning?.over ?? 0) 個",
                   isPresented: Binding(get: { grace.warning != nil }, set: { if !$0 { grace.acknowledge() } }),
                   presenting: grace.warning) { _ in
                Button("升級 Pro") { grace.acknowledge(); paywall = true }
                Button("我知道了", role: .cancel) { grace.acknowledge() }
            } message: { w in
                Text("還有 \(w.daysLeft) 天。\(WordQuota.graceMessage(date: w.date))")
            }
            .sheet(isPresented: $paywall) { ProPaywall() }
    }
}
