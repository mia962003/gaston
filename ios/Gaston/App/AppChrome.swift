import SwiftUI
import SwiftData

/// App-wide UI state that screens can change: which tab is shown, and whether
/// the floating tab bar is hidden (select mode, the New word screen…).
@MainActor @Observable
final class AppChrome {
    var tab: AppTab
    var hideTabBar = false
    /// Set by Home's search button: the Words tab focuses its search field when it sees it.
    var focusWordsSearch = false

    /// The Gaston Plus paywall, when shown, and what to do once the user subscribed.
    var paywall: PaywallRequest?
    /// Screens that can show the paywall (the app, then any sheet above it). The last one shows it.
    var paywallHosts: [UUID] = []

    /// The sign-in screens, when shown (after starting the trial, "I already have an account", Profile).
    var signIn: SignInReason?

    init(tab: AppTab) { self.tab = tab }

    /// Runs `save` at once, or after the paywall when a free user already has 5 words.
    func saveNewWord(_ term: String, context: ModelContext, save: @escaping () -> Void) {
        if Plus.shared.atWordLimit(context: context) {
            paywall = PaywallRequest(kind: .wordLimit("“\(term.trimmingCharacters(in: .whitespaces))”"), then: save)
        } else {
            save()
        }
    }

    func showPaywall(_ kind: PaywallKind, then: (() -> Void)? = nil) {
        paywall = PaywallRequest(kind: kind, then: then)
    }
}

struct PaywallRequest: Identifiable {
    let id = UUID()
    let kind: PaywallKind
    let then: (() -> Void)?
}

/// Lets this screen show the paywall when it's the one on top.
struct PaywallHost: ViewModifier {
    @Environment(AppChrome.self) private var chrome
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { chrome.paywallHosts.append(id) }
            .onDisappear { chrome.paywallHosts.removeAll { $0 == id } }
            .fullScreenCover(item: Binding(
                get: { chrome.paywallHosts.last == id ? chrome.paywall : nil },
                set: { if $0 == nil { chrome.paywall = nil } })) { request in
                PaywallView(kind: request.kind) { subscribed in
                    chrome.paywall = nil
                    if subscribed { request.then?() }
                }
            }
    }
}

extension View {
    func paywallHost() -> some View { modifier(PaywallHost()) }
}
