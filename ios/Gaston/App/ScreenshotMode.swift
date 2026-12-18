import Foundation
import SwiftData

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
                                             creditUrl: image.creditUrl, sourceUrl: image.sourceUrl, crop: image.crop)
            }
            return article
        }
    }

    /// Words from the Figma mockups (newest first), plus fillers so the count reads 67.
    @MainActor static func seedWords(_ context: ModelContext) {
        let packs = (try? context.fetch(FetchDescriptor<Pack>())) ?? []
        func pack(_ key: String) -> Pack? { packs.first { $0.key == key } }
        let named: [(String, String?, String?, String, Register?, String?, String?, Bool)] = [
            ("l’arbre", "noun", "m", "tree", nil, "nature", nil, true),
            ("la chambre", "noun", "f", "room", nil, nil, nil, true),
            ("rapidement", "adv", nil, "quickly", nil, "adverbs", nil, false),
            ("la grenouille", "noun", "f", "frog", nil, "animals", nil, false),
            ("le tunnel", "noun", "m", "tunnel", nil, nil, nil, false),
            ("passionné", "adj", nil, "passionate", nil, "adjectives", nil, false),
            ("l’écureuil", "noun", "m", "squirrel", nil, "animals", nil, false),
            ("bref", "adv", nil, "anyway, in short", .slang, "adverbs", "Bref, au final tout s’est bien passé.", true),
            ("louche", "adj", nil, "shady, fishy", .slang, "adjectives", nil, false),
            ("la pomme", "noun", "f", "apple", nil, "food", nil, false),
            ("le ciel", "noun", "m", "sky", nil, "nature", nil, false),
            ("la mer", "noun", "f", "sea", nil, "nature", nil, false),
            ("l’océan", "noun", "m", "ocean", nil, "nature", nil, false),
            ("l’herbe", "noun", "f", "grass", nil, "nature", nil, false),
            ("la fleur", "noun", "f", "flower", nil, "nature", nil, false),
            ("le nuage", "noun", "m", "cloud", nil, "nature", nil, false),
        ]
        if screen == "word-sheet-saved" {
            context.insert(SavedWord(term: "la corde", pos: "noun", gender: "f", meanings: [Meaning(translation: "rope")],
                                     pack: nil, dictionaryId: GastonDictionary.shared.lookupInContext("corde", sentence: "").map(\.entry.id)))
        }
        let start = Date.now
        // the select-mode mockup lists nature words first
        let order = screen == "words-select" ? named.sorted { ($0.5 == "nature" ? 0 : 1, 0) < ($1.5 == "nature" ? 0 : 1, 0) } : named
        for (i, w) in order.enumerated() {
            let word = SavedWord(term: w.0, pos: w.1, gender: w.2, meanings: [Meaning(translation: w.3, example: w.6, register: w.4)],
                                 pack: w.5.flatMap(pack), dictionaryId: nil, createdAt: start.addingTimeInterval(-Double(i) * 60))
            word.progress = w.7 ? .new : .learning
            context.insert(word)
        }
        for i in 0..<(67 - named.count) {
            let word = SavedWord(term: "mot \(i + 1)", pos: "noun", gender: "m", meanings: [Meaning(translation: "word \(i + 1)")],
                                 pack: nil, dictionaryId: nil, createdAt: start.addingTimeInterval(-3600 - Double(i) * 60))
            word.progress = .learning
            context.insert(word)
        }
        try? context.save()
    }
}
