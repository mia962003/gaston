import Foundation

/// Cloud builds launch the app with `-screenshot <screen>` to render one screen with
/// fixed sample data, so each build produces the same reviewable screenshots.
enum ScreenshotMode {
    static var screen: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-screenshot"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    static var isActive: Bool { screen != nil }

    static func sampleArticles() -> [Article] {
        guard let url = Bundle.main.url(forResource: "sample-news", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let feed = try? JSONDecoder().decode(NewsFeedResponse.self, from: data)
        else { return [] }
        // Sample photos ship in the bundle; point relative URLs at the bundled file.
        return feed.articles.map { article in
            var article = article
            article.date = ParisDate.today   // samples always read as today's news
            if let image = article.image, image.url.scheme == nil,
               let local = Bundle.main.url(forResource: image.url.deletingPathExtension().relativeString,
                                           withExtension: image.url.pathExtension) {
                article.image = ArticleImage(url: local, alt: image.alt, creditName: image.creditName,
                                             creditUrl: image.creditUrl, sourceUrl: image.sourceUrl)
            }
            return article
        }
    }
}
