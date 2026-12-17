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
    var body: some View {
        switch ScreenshotMode.screen {
        case "article":
            NavigationStack {
                if let first = ScreenshotMode.sampleArticles().first {
                    ArticleView(article: first)
                }
            }
        default:
            NewsListView(store: NewsStore(useSampleData: ScreenshotMode.isActive))
        }
    }
}
