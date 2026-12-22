import SwiftUI
import SwiftData
import AuthenticationServices

/// Why the sign-in screens are showing.
enum SignInReason: String, Identifiable {
    case afterTrial     // they just started the free week
    case existing       // "I already have an account"
    case email          // Profile > Account > Continue with email
    var id: String { rawValue }
}

/// Sign in: Apple or an emailed 6-digit code, then "Account created" or "Welcome back".
struct LoginView: View {
    let reason: SignInReason
    let onDone: () -> Void

    enum Step: Equatable { case choose, email, code, done(created: Bool) }
    @State private var step: Step
    @State private var email = ""
    @State private var emailError: String?
    @State private var code = ""
    @State private var codeError = false
    @State private var busy = false
    @State private var resendAt = Date.now
    @State private var toast: ToastMessage?
    @FocusState private var focused: Bool
    @Environment(\.modelContext) private var context
    private let account = Account.shared

    init(reason: SignInReason, onDone: @escaping () -> Void) {
        self.reason = reason
        self.onDone = onDone
        let start: Step = switch ScreenshotMode.screen {
        case "login-email", "login-email-error": .email
        case "login-code", "login-code-error": .code
        case "login-created": .done(created: true)
        default: reason == .email ? .email : .choose
        }
        _step = State(initialValue: start)
        if ScreenshotMode.isActive {
            _email = State(initialValue: "mia@email.com")
            _code = State(initialValue: ScreenshotMode.screen == "login-code-error" ? "111111" : (ScreenshotMode.screen == "login-code" ? "1234" : ""))
            _codeError = State(initialValue: ScreenshotMode.screen == "login-code-error")
            _emailError = State(initialValue: ScreenshotMode.screen == "login-email-error" ? "This doesn’t look like a valid email address." : nil)
            _resendAt = State(initialValue: .now + 24)
        }
    }

    var body: some View {
        ZStack {
            switch step {
            case .choose: choose
            case .email, .code: form
            case .done(let created): done(created)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: step)
        .toast($toast)
    }

    // MARK: Choose

    private var choose: some View {
        VStack(spacing: 0) {
            SpeechBubble(tail: .down, radius: Radius.xl) {
                VStack(spacing: 4) {
                    Text(reason == .existing ? "Ah." : "Bon.").font(.onest(.bold, 24)).foregroundStyle(Palette.textPrimary)
                    Text(reason == .existing ? "I knew you looked familiar." : "Let’s keep your words safe.")
                        .font(.onest(.semibold, 17)).foregroundStyle(Palette.textSecondary)
                }
                .multilineTextAlignment(.center)
                .frame(width: 229)
            }
            .padding(.top, 70)
            Spacer(minLength: 16)
            Image("mascot-welcome").resizable().scaledToFit().frame(width: 243, height: 187).accessibilityHidden(true)
            Spacer(minLength: 16)
            VStack(spacing: 24) {
                VStack(spacing: 8) {
                    Text("Sign in to Gaston").font(.onest(.bold, 25)).foregroundStyle(Palette.textPrimary)
                    Text(reason == .afterTrial ? "Your free week is on. Sign in to keep your words safe." : "Get back on track.")
                        .font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary)
                }
                .multilineTextAlignment(.center)
                VStack(spacing: 12) {
                    SignInButton(kind: .apple) { Task { await apple() } }
                    SignInButton(kind: .email) { step = .email }
                }
                legal
                Button("Not now", action: onDone)
                    .font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary).buttonStyle(.plain)
            }
            .padding(32)
            .frame(maxWidth: .infinity)
            .background(
                UnevenRoundedRectangle(topLeadingRadius: Radius.xl, topTrailingRadius: Radius.xl)
                    .fill(Palette.surfaceDefault)
                    .shadow(color: Color(hex: 0x19339E, opacity: 0.10), radius: 7, y: -1)
                    .ignoresSafeArea(edges: .bottom)
            )
        }
        .background(ConfettiBackground())
        .disabled(busy)
    }

    private var legal: some View {
        Text(Self.legalText)
            .font(.onest(.medium, 12)).foregroundStyle(Palette.textSecondary).tint(Palette.textSecondary)
            .multilineTextAlignment(.center)
    }

    private static var legalText: AttributedString {
        let md = "New here? Signing in creates your account.\nBy continuing, you accept the **[Terms of use](https://www.apple.com/legal/internet-services/itunes/dev/stdeula/)** and **[Privacy policy](\(Links.privacy.absoluteString))**."
        return (try? AttributedString(markdown: md, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(md)
    }

    // MARK: Email and code

    private var form: some View {
        VStack(spacing: 36) {
            HStack {
                CircleIconButton(icon: "icon-chevron-left", iconSize: 30, background: Palette.bgGlass, label: "Back") {
                    if step == .code { step = .email; code = ""; codeError = false }
                    else if reason == .email { onDone() } else { step = .choose }
                }
                .frame(width: 40, height: 40)
                Spacer()
            }
            .frame(height: 50)
            VStack(spacing: 32) {
                GastonSays(text: step == .email ? "I won’t write to you, I promise." : "I sent you a 6-digit code. No pressure.")
                if step == .email { emailField } else { codeField }
                Spacer(minLength: 0)
                VStack(spacing: 16) {
                    if step == .email {
                        PillButton(title: busy ? "Sending…" : "Send me a code", style: busy ? .disabled : .primary) { Task { await sendCode() } }
                    } else {
                        PillButton(title: busy ? "Checking…" : "Confirm", style: code.count == 6 && !codeError && !busy ? .primary : .disabled) {
                            Task { await confirm() }
                        }
                        Button("Use a different email address") { step = .email; code = ""; codeError = false }
                            .font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary).buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .background(ConfettiBackground(dashes: false))
        .onAppear { focused = !ScreenshotMode.isActive || ScreenshotMode.screen?.hasSuffix("error") == false }
    }

    private var emailField: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your email address").font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                TextField("", text: $email, prompt: Text("you@email.com").foregroundStyle(Palette.textTertiary))
                    .font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                    .keyboardType(.emailAddress).textContentType(.emailAddress)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.send).onSubmit { Task { await sendCode() } }
                    .focused($focused)
                    .padding(16)
                    .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
                    .overlay(RoundedRectangle(cornerRadius: Radius.lg)
                        .strokeBorder(emailError != nil ? Palette.statusError : (focused ? Palette.accentDefault : Palette.borderStrong),
                                      lineWidth: emailError != nil || focused ? 2 : 1.5))
                    .onChange(of: email) { emailError = nil }
            }
            Text(emailError ?? "A 6-digit code will be sent to this address.")
                .font(.onest(.semibold, 14)).foregroundStyle(emailError != nil ? Palette.statusError : Palette.textSecondary)
                .multilineTextAlignment(.center)
        }
    }

    private var codeField: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Confirmation code").font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                ZStack {
                    TextField("", text: $code)
                        .keyboardType(.numberPad).textContentType(.oneTimeCode)
                        .focused($focused)
                        .foregroundStyle(.clear).tint(.clear)
                        .onChange(of: code) { _, v in
                            let digits = String(v.filter(\.isNumber).prefix(6))
                            if digits != v { code = digits }
                            codeError = false
                            if digits.count == 6 { Task { await confirm() } }
                        }
                        .accessibilityLabel("Confirmation code")
                    HStack(spacing: 8) {
                        ForEach(0..<6, id: \.self) { i in box(i) }
                    }
                    .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                .onTapGesture { focused = true }
            }
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let left = Int(resendAt.timeIntervalSince(ctx.date).rounded(.up))
                if left > 0 {
                    Text("Resend in 0:\(String(format: "%02d", left))")
                        .font(.onest(.semibold, 14)).foregroundStyle(Palette.textSecondary)
                } else {
                    Button("Resend code") { Task { await sendCode(resend: true) } }
                        .font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary).underline().buttonStyle(.plain)
                }
            }
        }
    }

    private func box(_ i: Int) -> some View {
        let chars = Array(code)
        let filled = i < chars.count
        let active = focused && i == chars.count
        let stroke: Color = codeError ? Palette.statusBadge : active ? Palette.accentDefault : filled ? Palette.textTertiary : Palette.borderStrong
        return Text(filled ? String(chars[i]) : "")
            .font(.onest(.semibold, 24)).foregroundStyle(Palette.textPrimary)
            .frame(maxWidth: .infinity).frame(height: 55)
            .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
            .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(stroke, lineWidth: filled || active || codeError ? 2 : 1.5))
    }

    // MARK: Done

    private func done(_ created: Bool) -> some View {
        VStack(spacing: 50) {
            Spacer()
            VStack(spacing: 32) {
                VStack(spacing: 26) {
                    SpeechBubble(tail: .down) {
                        Text(created ? "Et voilà." : "Re-bonjour !").font(.onest(.semibold, 20)).foregroundStyle(Palette.textPrimary)
                    }
                    Image("mascot-who").resizable().scaledToFit().frame(width: 134, height: 123).accessibilityHidden(true)
                }
                VStack(spacing: 12) {
                    Text(created ? "Account created" : "Welcome back!").font(.onest(.bold, 30)).foregroundStyle(Palette.textPrimary)
                    Text(created ? "You are now signed in as \(account.shownEmail)" : "Everything is just as you left it.")
                        .font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary)
                        .padding(.horizontal, 24)
                }
                .multilineTextAlignment(.center)
            }
            PillButton(title: "Get started", action: onDone).frame(width: 280)
            Spacer()
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .background(ConfettiBackground())
    }

    // MARK: Actions

    private func apple() async {
        busy = true
        defer { busy = false }
        guard let token = await AppleSignIn.identityToken() else { return }
        do {
            let s = try await account.signInWithApple(identityToken: token, context: context)
            step = .done(created: s.created)
        } catch {
            toast = ToastMessage(text: message(error), style: .warning)
        }
    }

    private func sendCode(resend: Bool = false) async {
        let e = email.trimmingCharacters(in: .whitespaces).lowercased()
        guard e.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]{2,}$"#, options: .regularExpression) != nil else {
            emailError = "This doesn’t look like a valid email address."
            return
        }
        busy = true
        defer { busy = false }
        do {
            try await account.sendCode(to: e)
            email = e
            resendAt = .now + 30
            code = ""
            codeError = false
            step = .code
            if resend { toast = ToastMessage(text: "A new code is on its way.") }
        } catch Account.Failure.invalidEmail {
            emailError = "This doesn’t look like a valid email address."
        } catch {
            toast = ToastMessage(text: message(error), style: .warning)
        }
    }

    private func confirm() async {
        guard code.count == 6, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let s = try await account.verify(email: email, code: code, context: context)
            focused = false
            step = .done(created: s.created)
        } catch Account.Failure.wrongCode {
            codeError = true
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        } catch {
            codeError = true
            toast = ToastMessage(text: message(error), style: .warning)
        }
    }

    private func message(_ error: Error) -> String {
        switch error as? Account.Failure {
        case .offline: "You seem to be offline. Check your connection and try again."
        case .expired: "This code has expired. Ask for a new one."
        case .tooMany: "Too many tries. Wait a little, then try again."
        case .emailUnavailable: "Gaston can’t send emails right now. Try signing in with Apple."
        default: "That didn’t work. Try again in a moment."
        }
    }
}

/// "Continue with Apple" / "Continue with email" pill buttons.
struct SignInButton: View {
    enum Kind { case apple, email }
    let kind: Kind
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if kind == .apple {
                    Image("logo-apple").renderingMode(.template).resizable().scaledToFit().frame(width: 15, height: 19)
                } else {
                    Image("icon-mail").renderingMode(.template).resizable().scaledToFit().frame(width: 18, height: 18)
                }
                Text(kind == .apple ? "Continue with Apple" : "Continue with email").font(.onest(.bold, 16))
            }
            .foregroundStyle(kind == .apple ? Palette.textOnCta : Palette.googleText)
            .frame(maxWidth: .infinity).frame(height: 52)
            .background(kind == .apple ? Palette.appleBlack : Palette.surfaceDefault, in: Capsule())
            .overlay { if kind == .email { Capsule().strokeBorder(Palette.borderStrong, lineWidth: 2) } }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Sign in with Apple, as an async call. Returns nil when the user cancels.
@MainActor
enum AppleSignIn {
    @MainActor
    private final class Delegate: NSObject, @preconcurrency ASAuthorizationControllerDelegate, @preconcurrency ASAuthorizationControllerPresentationContextProviding {
        var continuation: CheckedContinuation<String?, Never>?
        func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
            let token = (authorization.credential as? ASAuthorizationAppleIDCredential)?.identityToken.flatMap { String(data: $0, encoding: .utf8) }
            continuation?.resume(returning: token); continuation = nil
        }
        func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
            continuation?.resume(returning: nil); continuation = nil
        }
        func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
            UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
        }
    }
    private static var current: (Delegate, ASAuthorizationController)?

    static func identityToken() async -> String? {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.email]
        let controller = ASAuthorizationController(authorizationRequests: [request])
        let delegate = Delegate()
        controller.delegate = delegate
        controller.presentationContextProvider = delegate
        current = (delegate, controller)
        let token = await withCheckedContinuation { c in
            delegate.continuation = c
            controller.performRequests()
        }
        current = nil
        return token
    }
}
