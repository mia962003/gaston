import Foundation

/// Talks to the Gaston content API (Cloudflare Worker).
struct APIClient: Sendable {
    let baseURL: URL

    static let live = APIClient(
        baseURL: URL(string: Bundle.main.object(forInfoDictionaryKey: "GastonAPIBaseURL") as? String
            ?? "https://gaston-api.mia-pellegrini.workers.dev")!
    )

    /// Approved articles, newest first. Pass `before` (a Paris date) to load older days.
    func newsFeed(before: String? = nil, limit: Int = 30) async throws -> [Article] {
        var components = URLComponents(url: baseURL.appending(path: "v1/news/feed"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "limit", value: String(limit))]
        if let before { components.queryItems?.append(URLQueryItem(name: "before", value: before)) }
        let (data, response) = try await URLSession.shared.data(from: components.url!)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(NewsFeedResponse.self, from: data).articles
    }
}
