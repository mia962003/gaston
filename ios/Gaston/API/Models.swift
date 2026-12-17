import Foundation

struct ArticleSource: Codable, Hashable, Sendable {
    let outlet: String
    let url: URL
}

struct ArticleImage: Codable, Hashable, Sendable {
    let url: URL
    let alt: String
    let creditName: String
    let creditUrl: URL
    let sourceUrl: URL
}

struct Article: Codable, Identifiable, Hashable, Sendable {
    let id: String
    var date: String          // Paris date, YYYY-MM-DD
    let position: Int
    let title: String
    let standfirst: String
    let topic: String
    let tone: String
    let body: String
    let wordCount: Int
    let sources: [ArticleSource]
    var image: ArticleImage? = nil
    /// Share of the text's words the user already knows (0–100). Not computed yet:
    /// only sample data has it, so the tag shows in screenshots only for now.
    var knownPercent: Int? = nil

    /// Body split into paragraphs (blank-line separated in the API).
    var paragraphs: [String] {
        body.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

struct NewsFeedResponse: Codable, Sendable {
    let articles: [Article]
}
