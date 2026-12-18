import SwiftUI
import SwiftData

@main
struct GastonApp: App {
    let container: ModelContainer

    init() {
        let inMemory = ScreenshotMode.isActive
        let config = ModelConfiguration(isStoredInMemoryOnly: inMemory)
        do {
            container = try ModelContainer(for: SavedWord.self, Pack.self, configurations: config)
        } catch {
            fatalError("Could not open the word store: \(error)")
        }
        MainActor.assumeIsolated {
            PackCatalog.seed(container.mainContext)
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
    @State private var chrome = AppChrome(tab: ScreenshotMode.screen?.hasPrefix("words") == true ? .words : .read)
    @State private var newsStore = NewsStore(useSampleData: ScreenshotMode.isActive)

    var body: some View {
        @Bindable var chrome = chrome
        ZStack(alignment: .bottom) {
            Group {
                switch chrome.tab {
                case .read:
                    if ScreenshotMode.screen == "article" || ScreenshotMode.screen?.hasPrefix("word-") == true,
                       let first = ScreenshotMode.sampleArticles().first {
                        NavigationStack { ArticleView(article: first) }
                    } else {
                        ReadView(store: newsStore)
                    }
                case .words:
                    WordsView()
                default:
                    ComingSoon(title: chrome.tab.title)
                }
            }
            // 24 pt from the bottom edge of the screen, as in Figma (not from the safe area).
            if !chrome.hideTabBar {
                FloatingTabBar(selection: $chrome.tab, cardsBadge: ScreenshotMode.isActive ? 8 : 0)
                    .ignoresSafeArea(edges: .bottom)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.35), value: chrome.hideTabBar)
        .environment(chrome)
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
