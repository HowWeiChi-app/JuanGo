import SwiftUI
import AuthenticationServices

/// What comes before onboarding on the first launch: the opening animation, then an optional sign-in.
struct WelcomeGate: View {
    @Environment(AppSettings.self) private var settings
    private enum Step { case intro, login }
    @State private var step = Step.intro

    /// `SIMCTL_CHILD_JUANGO_ONBOARD=<page>` jumps straight to an onboarding page; any other value shows the welcome.
    private var skipped: Bool {
        #if DEBUG
        if let v = ProcessInfo.processInfo.environment["JUANGO_ONBOARD"] { return Int(v) != nil }
        #endif
        return settings.welcomed
    }

    var body: some View {
        ZStack {
            if skipped {
                OnboardingView().transition(.opacity)
            } else if step == .intro {
                IntroView {
                    if Cloud.shared.signedIn { settings.welcomed = true } else { step = .login }
                }.transition(.opacity)
            } else {
                WelcomeLogin().transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: step)
        .animation(.easeInOut(duration: 0.4), value: settings.welcomed)
    }
}

/// The two characters of 捲字 roll up into place. Tapping skips it.
private struct IntroView: View {
    var done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var finished = false
    private var font: AppFont { .shared }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 4) {
                ForEach(Array("捲字".enumerated()), id: \.offset) { i, c in
                    Text(String(c)).font(.app(size: 72, .bold))
                        .rotation3DEffect(.degrees(shown || reduceMotion ? 0 : -90), axis: (1, 0, 0), anchor: .bottom)
                        .offset(y: shown || reduceMotion ? 0 : 36)
                        .opacity(shown ? 1 : 0)
                        .animation(.spring(duration: 0.7, bounce: 0.35).delay(Double(i) * 0.18), value: shown)
                }
            }
            Capsule().fill(Color.themeAccent).frame(width: shown ? 120 : 0, height: 5)
                .animation(.easeOut(duration: 0.5).delay(0.55), value: shown)
            Text("JuanGo").font(.app(.headline)).foregroundStyle(.secondary)
                .opacity(shown ? 1 : 0)
                .animation(.easeOut(duration: 0.4).delay(0.8), value: shown)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("捲字")
        // wait for the app font so the characters don't change shape halfway
        .task(id: font.ready) {
            if !font.ready { try? await Task.sleep(for: .seconds(4)) }
            if Task.isCancelled { return }
            shown = true
            // a tap as each character lands, then a softer one under the line
            let haptics = AppSettings.shared.haptics
            for (wait, weight) in [(0.3, 0.7), (0.18, 0.9), (0.4, 0.5)] {
                try? await Task.sleep(for: .seconds(wait))
                if Task.isCancelled || finished { return }
                if haptics { UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: weight) }
            }
            try? await Task.sleep(for: .seconds(1.32))
            if !Task.isCancelled { finish() }
        }
    }

    private func finish() {
        if finished { return }
        finished = true
        done()
    }
}

/// Sign in with an emailed code, or skip. An account that already has a cloud backup skips onboarding too.
private struct WelcomeLogin: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var ctx
    @State private var email = ""
    @State private var sentTo: String?
    @State private var code = ""
    @State private var busy = false
    @State private var message: String?
    @Environment(\.authorizationController) private var authorization
    private var cloud: Cloud { .shared }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("登入").font(.app(size: 34, .bold))
                        Text(sentTo.map { "驗證碼已寄到 \($0)。若未收到，請查看垃圾郵件。" } ?? "登入後可雲端同步和單字對戰。之後也能在設定裡登入。")
                            .font(.app(.subheadline)).foregroundStyle(.secondary)
                    }
                    if sentTo == nil {
                        TextField("Email", text: $email)
                            .keyboardType(.emailAddress).textContentType(.emailAddress)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .padding(.horizontal, 16).frame(minHeight: 54)
                            .background(Color.cardFill, in: RoundedRectangle(cornerRadius: Radius.section, style: .continuous))
                    } else {
                        CodeBoxes(code: $code).onChange(of: code) { _, c in if c.count == 6 { Task { await verify() } } }
                        Button("換一個 Email") { sentTo = nil; code = "" }.font(.app(.subheadline, .semibold))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24).padding(.top, 36)
            }
            .scrollDismissesKeyboard(.interactively)
            VStack(spacing: 10) {
                Button(title) { Task { if sentTo == nil { await send() } else { await verify() } } }
                    .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
                    .disabled(busy || (sentTo == nil ? !email.contains("@") || !email.contains(".") : code.count != 6))
                if sentTo == nil, cloud.passkeysEnabled {
                    Button("用通行密鑰登入") { Task { await usePasskey() } }
                        .buttonStyle(PillButtonStyle())
                        .disabled(busy)
                }
                Button("暫不登入") { settings.welcomed = true }
                    .buttonStyle(PillButtonStyle(foreground: .secondary))
                    .disabled(busy)
            }
            .padding(.horizontal, 20).padding(.bottom, 14)
        }
        .task { await cloud.loadPasskeysEnabled() }
        .appAlert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("好") { message = nil }
        }
    }

    private var title: String {
        if sentTo == nil { return busy ? "寄送中…" : "寄驗證碼" }
        return busy ? "登入中…" : "登入"
    }

    private func send() async {
        busy = true; defer { busy = false }
        do { try await cloud.sendCode(to: email); sentTo = email.trimmingCharacters(in: .whitespaces); code = "" }
        catch { message = error.localizedDescription }
    }

    private func verify() async {
        guard let sentTo, code.count == 6, !busy else { return }
        busy = true; defer { busy = false }
        do { try await cloud.verify(email: sentTo, code: code) }
        catch { code = ""; message = error.localizedDescription; return }
        await finishSignIn()
    }

    private func usePasskey() async {
        guard !busy else { return }
        busy = true; defer { busy = false }
        do { try await cloud.signInWithPasskey { try await PasskeyPrompt.signIn($0, using: authorization) } }
        catch { message = PasskeyPrompt.message(error); return }
        await finishSignIn()
    }

    private func finishSignIn() async {
        // "已同步" means the account had a backup, now restored here
        let result = (try? await cloud.sync(ctx)) ?? ""
        settings.welcomed = true
        if result.hasPrefix("已同步") {
            cloud.notice = "已登入 \(cloud.session?.email ?? "")，\(result)"
            settings.onboarded = true
        }
    }
}
