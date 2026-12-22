import SwiftUI
import SwiftData

@main
struct GastonApp: App {
    let container: ModelContainer

    init() {
        let inMemory = ScreenshotMode.isActive
        let config = ModelConfiguration(isStoredInMemoryOnly: inMemory)
        do {
            container = try ModelContainer(for: SavedWord.self, Pack.self, DayLog.self, configurations: config)
        } catch {
            fatalError("Could not open the word store: \(error)")
        }
        MainActor.assumeIsolated {
            if inMemory { UserDefaults.standard.removeObject(forKey: "gastonAdded"); ["packsV2", "starterPacks"].forEach { UserDefaults.standard.removeObject(forKey: $0) } }
            PackCatalog.seed(container.mainContext)
            if Reminders.isOn { Reminders.schedule() }
            if inMemory, ScreenshotMode.screen != "words-empty" { ScreenshotMode.seedWords(container.mainContext) }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}

struct RootView: View {
    @State private var chrome = AppChrome(tab: RootView.startTab)
    @AppStorage("onboarded") private var onboarded = false
    @Environment(\.scenePhase) private var phase
    @Environment(\.modelContext) private var context
    private var showOnboarding: Bool {
        if let s = ScreenshotMode.screen { return s.hasPrefix("onboarding") }
        return !onboarded
    }
    @Query private var allWords: [SavedWord]
    @Query private var days: [DayLog]

    static var startTab: AppTab {
        let s = ScreenshotMode.screen ?? ""
        return s.hasPrefix("words") ? .words : (s.hasPrefix("cards") || s.hasPrefix("review")) ? .cards : s.hasPrefix("profile") ? .profile : s.hasPrefix("home") ? .home : .read
    }
    @State private var newsStore = NewsStore(useSampleData: ScreenshotMode.isActive)
    @State private var visited: Set<AppTab> = [RootView.startTab]

    @ViewBuilder private func tabContent(_ tab: AppTab) -> some View {
        switch tab {
        case .read:
            if ScreenshotMode.screen == "article" || ScreenshotMode.screen?.hasPrefix("word-") == true,
               let first = ScreenshotMode.sampleArticles().first {
                NavigationStack { ArticleView(article: first) }
            } else {
                ReadView(store: newsStore)
            }
        case .words:
            WordsView()
        case .cards:
            CardsView()
        case .profile:
            ProfileView()
        case .home:
            HomeView()
        }
    }

    var body: some View {
        Group {
            if showOnboarding {
                OnboardingView(onFinish: { subscribed in
                    onboarded = true
                    if subscribed { chrome.signIn = .afterTrial }
                }, onSignIn: {
                    onboarded = true
                    chrome.signIn = .existing
                })
            } else {
                app
            }
        }
        .environment(chrome)
        .task { Plus.shared.start() }
        // the backup goes up whenever the app is put away
        .onChange(of: phase) { _, p in
            if p == .background { Task { await Account.shared.backUp(context: context) } }
        }
    }

    private var app: some View {
        @Bindable var chrome = chrome
        return ZStack(alignment: .bottom) {
            // Tabs stay alive once visited, so switching back shows them at once (gaston-gui).
            ZStack {
                ForEach(AppTab.allCases, id: \.self) { tab in
                    if visited.contains(tab) {
                        tabContent(tab)
                            .opacity(chrome.tab == tab ? 1 : 0)
                            .allowsHitTesting(chrome.tab == tab)
                            .accessibilityHidden(chrome.tab != tab)
                    }
                }
            }
            .onChange(of: chrome.tab, initial: true) { _, t in visited.insert(t) }
            // 24 pt from the bottom edge of the screen, as in Figma (not from the safe area).
            if !chrome.hideTabBar {
                FloatingTabBar(selection: $chrome.tab, cardsBadge: ReviewQueue.today(words: allWords, day: days.first { $0.date == DayLog.key() }).total)
                    .ignoresSafeArea(edges: .bottom)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.35), value: chrome.hideTabBar)
        .paywallHost()
        .fullScreenCover(item: $chrome.signIn) { reason in
            LoginView(reason: reason) { chrome.signIn = nil }
        }
        .onAppear {
            switch ScreenshotMode.screen {
            case "paywall-onboarding": chrome.showPaywall(.onboarding)
            case "paywall-word": chrome.showPaywall(.wordLimit("“la flemme”"))
            case "paywall-packs": chrome.showPaywall(.packs)
            case let l? where l.hasPrefix("login"): chrome.signIn = .existing
            default: break
            }
        }
        .ignoresSafeArea(.keyboard)
    }
}

private struct ComingSoon: View {
    let title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).textRole(.pageTitle).foregroundStyle(Palette.textPrimary)
            Text("Coming soon").textRole(.pageSubtitle).foregroundStyle(Palette.textTertiary)
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, Layout.pageTop)
        .background(DecorBackground())
    }
}
