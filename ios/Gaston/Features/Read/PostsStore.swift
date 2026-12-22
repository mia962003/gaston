import Foundation
import Observation

struct PostAuthor: Codable, Hashable, Sendable {
    let did: String
    let handle: String
    let displayName: String
    let avatar: URL?
}

struct Post: Codable, Identifiable, Hashable, Sendable {
    let uri: String
    let cid: String?
    let text: String
    let createdAt: String
    let replyCount: Int
    let likeCount: Int
    let political: Bool
    let author: PostAuthor
    /// Not computed yet for real posts: only the sample posts carry it.
    var knownPercent: Int? = nil

    var id: String { uri }
    var date: Date { Post.parse(createdAt) ?? .now }
    /// https://bsky.app/profile/<handle>/post/<rkey>
    var webURL: URL? {
        guard let rkey = uri.split(separator: "/").last else { return nil }
        return URL(string: "https://bsky.app/profile/\(author.handle)/post/\(rkey)")
    }

    static func parse(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }

    /// "24m", "3h", "2d", then "12 Dec".
    static func age(_ date: Date, now: Date = .now) -> String {
        let s = max(0, now.timeIntervalSince(date))
        if s < 60 { return "now" }
        if s < 3600 { return "\(Int(s / 60))m" }
        if s < 86400 { return "\(Int(s / 3600))h" }
        if s < 7 * 86400 { return "\(Int(s / 86400))d" }
        return date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "en_GB")))
    }
}

struct PostsFeedResponse: Codable, Sendable { let posts: [Post] }

/// A reply in a post's thread, read straight from Bluesky's public API.
struct PostReply: Identifiable, Hashable, Sendable {
    let uri: String
    let text: String
    let createdAt: Date
    let author: PostAuthor
    var replies: [PostReply]
    var id: String { uri }
}

enum PostSort: String, CaseIterable { case level, newest }

extension APIClient {
    func postsFeed(before: String? = nil, limit: Int = 30) async throws -> [Post] {
        var components = URLComponents(url: baseURL.appending(path: "v1/posts/feed"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "limit", value: String(limit))]
        if let before { components.queryItems?.append(URLQueryItem(name: "before", value: before)) }
        let (data, response) = try await URLSession.shared.data(from: components.url!)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(PostsFeedResponse.self, from: data).posts
    }

    struct PostReport: Encodable, Sendable {
        let uri: String
        let did: String
        let handle: String
        let reason: String
        var note: String? = nil
    }

    func send(_ report: PostReport) async throws {
        var request = URLRequest(url: baseURL.appending(path: "v1/posts/report"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(report)
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
    }
}

/// Replies come from Bluesky directly (public, no account needed). Replies with a warning label
/// or in another language than French are left out.
enum BlueskyThread {
    static func replies(to uri: String) async throws -> [PostReply] {
        var c = URLComponents(string: "https://public.api.bsky.app/xrpc/app.bsky.feed.getPostThread")!
        c.queryItems = [URLQueryItem(name: "uri", value: uri), URLQueryItem(name: "depth", value: "3"), URLQueryItem(name: "parentHeight", value: "0")]
        let (data, response) = try await URLSession.shared.data(from: c.url!)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw URLError(.badServerResponse) }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let thread = root["thread"] as? [String: Any] else { return [] }
        return parse(thread["replies"])
    }

    private static func parse(_ any: Any?) -> [PostReply] {
        guard let list = any as? [[String: Any]] else { return [] }
        return list.compactMap { node in
            guard let post = node["post"] as? [String: Any],
                  let record = post["record"] as? [String: Any],
                  let text = record["text"] as? String, !text.isEmpty,
                  let a = post["author"] as? [String: Any],
                  let did = a["did"] as? String, let handle = a["handle"] as? String else { return nil }
            let labels = (post["labels"] as? [[String: Any]] ?? []) + (a["labels"] as? [[String: Any]] ?? [])
            if labels.contains(where: { ["porn", "sexual", "nudity", "graphic-media", "gore", "!hide", "!warn", "!no-unauthenticated"].contains($0["val"] as? String ?? "") }) { return nil }
            if let langs = record["langs"] as? [String], !langs.isEmpty, !langs.contains(where: { $0.hasPrefix("fr") }) { return nil }
            let author = PostAuthor(did: did, handle: handle, displayName: (a["displayName"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? handle,
                                    avatar: (a["avatar"] as? String).flatMap(URL.init(string:)))
            return PostReply(uri: post["uri"] as? String ?? UUID().uuidString, text: text,
                             createdAt: Post.parse(record["createdAt"] as? String ?? "") ?? .now,
                             author: author, replies: parse(node["replies"]))
        }
        .sorted { $0.createdAt < $1.createdAt }
    }
}

/// Accounts the user chose to stop seeing. Kept on the phone.
enum HiddenAccounts {
    static let key = "posts.hiddenAccounts"
    struct Entry: Codable, Hashable { let did: String; let handle: String; let name: String }

    static func all(_ stored: String = UserDefaults.standard.string(forKey: key) ?? "") -> [Entry] {
        (try? JSONDecoder().decode([Entry].self, from: Data(stored.utf8))) ?? []
    }
    static func save(_ list: [Entry]) {
        let data = (try? JSONEncoder().encode(list)) ?? Data("[]".utf8)
        UserDefaults.standard.set(String(decoding: data, as: UTF8.self), forKey: key)
    }
    static func hide(_ a: PostAuthor) {
        var list = all()
        guard !list.contains(where: { $0.did == a.did }) else { return }
        list.insert(Entry(did: a.did, handle: a.handle, name: a.displayName), at: 0)
        save(list)
    }
    static func show(_ did: String) { save(all().filter { $0.did != did }) }
}

@MainActor
@Observable
final class PostsStore {
    private(set) var posts: [Post] = []
    private(set) var isLoading = false
    private(set) var canLoadMore = true
    private(set) var offline = false
    private(set) var failed = false
    private let useSampleData: Bool
    private let api: APIClient
    private let pageSize = 30

    init(useSampleData: Bool = false, api: APIClient = .live) {
        self.useSampleData = useSampleData
        self.api = api
        if useSampleData {
            posts = ScreenshotMode.samplePosts()
            let screen = ScreenshotMode.screen ?? ""
            HiddenAccounts.save(screen == "posts-empty" ? posts.map { .init(did: $0.author.did, handle: $0.author.handle, name: $0.author.displayName) } : [])
            if screen.hasPrefix("posts") { MutedWords.all = screen == "posts-noresults" ? ["je", "le", "la", "de"] : [] }
            if screen == "posts-offline" { posts = []; offline = true }
        }
    }

    func refresh() async {
        guard !useSampleData else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let page = try await api.postsFeed(limit: pageSize)
            posts = page
            canLoadMore = page.count == pageSize
            offline = false
            failed = false
        } catch {
            offline = (error as? URLError)?.code == .notConnectedToInternet || (error as? URLError)?.code == .networkConnectionLost
            failed = !offline
        }
    }

    func loadMore() async {
        guard !useSampleData, !isLoading, let last = posts.last?.createdAt else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let page = try await api.postsFeed(before: last, limit: pageSize)
            posts += page.filter { new in !posts.contains { $0.uri == new.uri } }
            canLoadMore = page.count == pageSize
        } catch {
            failed = true
        }
    }
}
