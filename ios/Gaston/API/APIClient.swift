import Foundation

/// Talks to the Gaston content API (Cloudflare Worker).
struct APIClient: Sendable {
    let baseURL: URL

    static let live = APIClient(
        baseURL: URL(string: Bundle.main.object(forInfoDictionaryKey: "GastonAPIBaseURL") as? String
            ?? "https://gaston-api.mia-pellegrini.workers.dev")!
    )

    /// Approved articles, newest first. Pass `after` (the id of the last article shown) to load the next ones.
    func newsFeed(after: String? = nil, limit: Int = 10) async throws -> [Article] {
        var components = URLComponents(url: baseURL.appending(path: "v1/news/feed"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "limit", value: String(limit))]
        if let after { components.queryItems?.append(URLQueryItem(name: "after", value: after)) }
        let (data, response) = try await URLSession.shared.data(from: components.url!)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(NewsFeedResponse.self, from: data).articles
    }

    /// A word report: "Something wrong with this word?" or a word missing from the dictionary.
    struct Report: Encodable, Sendable {
        var kind: String              // feedback | unknown
        var word: String
        var reason: String? = nil     // wrong_translation, missing_meaning, wrong_example, wrong_pronunciation, other
        var note: String? = nil
        var entryId: Int? = nil
        var context: String? = nil
    }

    func send(_ report: Report) async throws {
        var request = URLRequest(url: baseURL.appending(path: "v1/reports"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(report)
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }
}
