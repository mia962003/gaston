import Foundation
import Observation

@MainActor
@Observable
final class NewsStore {
    private(set) var articles: [Article] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private let useSampleData: Bool
    private let api: APIClient

    init(useSampleData: Bool = false, api: APIClient = .live) {
        self.useSampleData = useSampleData
        self.api = api
        if useSampleData { articles = ScreenshotMode.sampleArticles() }
    }

    /// Articles grouped by day, newest day first.
    var days: [(date: String, articles: [Article])] {
        Dictionary(grouping: articles, by: \.date)
            .sorted { $0.key > $1.key }
            .map { ($0.key, $0.value.sorted { $0.position < $1.position }) }
    }

    func load() async {
        guard !useSampleData else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            articles = try await api.newsFeed()
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't load the news. Pull to try again."
        }
    }
}
