import SwiftUI

@main
struct GastonApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

struct RootView: View {
    @State private var tab: AppTab = .read
    @State private var newsStore = NewsStore(useSampleData: ScreenshotMode.isActive)

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                case .read:
                    if ScreenshotMode.screen == "article", let first = ScreenshotMode.sampleArticles().first {
                        NavigationStack { ArticleView(article: first) }
                    } else {
                        ReadView(store: newsStore)
                    }
                default:
                    ComingSoon(title: tab.title)
                }
            }
            // 24 pt from the bottom edge of the screen, as in Figma (not from the safe area).
            FloatingTabBar(selection: $tab, cardsBadge: ScreenshotMode.isActive ? 8 : 0)
                .ignoresSafeArea(edges: .bottom)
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
