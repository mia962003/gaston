import Foundation
import Observation

@MainActor
@Observable
final class NewsStore {
    private(set) var articles: [Article] = []
    private(set) var isLoading = false
    private(set) var canLoadMore = true
    private(set) var errorMessage: String?
    private let useSampleData: Bool
    private let api: APIClient
    private let pageSize = 30

    init(useSampleData: Bool = false, api: APIClient = .live) {
        self.useSampleData = useSampleData
        self.api = api
        if useSampleData {
            articles = ScreenshotMode.sampleArticles()
            canLoadMore = true
        }
    }

    var todayCount: Int {
        articles.filter { $0.date == ParisDate.today }.count
    }

    /// Reload from the newest day.
    func refresh() async {
        guard !useSampleData else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let page = try await api.newsFeed(limit: pageSize)
            articles = page
            canLoadMore = page.count == pageSize
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't load the news. Check your connection and try again."
        }
    }

    /// Load the days before the oldest article shown.
    func loadMore() async {
        guard !useSampleData, !isLoading, let oldest = articles.last?.date else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let page = try await api.newsFeed(before: oldest, limit: pageSize)
            articles += page.filter { new in !articles.contains { $0.id == new.id } }
            canLoadMore = page.count == pageSize
        } catch {
            errorMessage = "Couldn't load more articles. Try again."
        }
    }
}

enum ParisDate {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Paris")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static var today: String { formatter.string(from: .now) }

    /// "Today", "Yesterday", or "16 Dec".
    static func label(for date: String) -> String {
        guard let day = formatter.date(from: date) else { return date }
        let cal = Calendar(identifier: .gregorian)
        if date == today { return "Today" }
        if let y = cal.date(byAdding: .day, value: -1, to: .now), formatter.string(from: y) == date { return "Yesterday" }
        let out = DateFormatter()
        out.locale = Locale(identifier: "en_GB")
        out.dateFormat = "d MMM"
        return out.string(from: day)
    }
}
