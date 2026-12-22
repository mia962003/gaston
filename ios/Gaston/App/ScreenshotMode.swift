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
    /// Cards mockups: some words due, some new, a few verbs, and the review examples.
    /// Screens named "…-plus" or "…-trial" show a Plus account.
    static var plusState: Plus.State? {
        guard let s = screen else { return nil }
        if s.hasSuffix("-trial") { return .trial }
        if s.hasSuffix("-plus") { return .active }
        if s.hasSuffix("-cancelled") { return .cancelled }
        if s.hasSuffix("-billing") { return .billingIssue }
        return .free
    }

    static func samplePosts() -> [Post] {
        func author(_ did: String, _ handle: String, _ name: String) -> PostAuthor { PostAuthor(did: did, handle: handle, displayName: name, avatar: nil) }
        func ago(_ minutes: Double) -> String { ISO8601DateFormatter().string(from: Date.now.addingTimeInterval(-minutes * 60)) }
        return [
            Post(uri: "at://did:plc:ines/app.bsky.feed.post/1", cid: nil,
                 text: "Franchement, le lundi matin devrait être interdit. J'ai raté le bus, il pleuvait des cordes et ma prof de maths m'a regardée comme si j'avais commis un crime. Bref, je suis rentrée, j'ai mangé un pain au chocolat et tout va mieux. La vie est simple quand on a du beurre.",
                 createdAt: ago(24), replyCount: 2, likeCount: 14, political: false, author: author("did:plc:ines", "ines.dnvr", "Inès"), knownPercent: 92),
            Post(uri: "at://did:plc:tom/app.bsky.feed.post/2", cid: nil,
                 text: "Première année de fac et je comprends enfin pourquoi mes parents étaient toujours fatigués. J’en peux plus !",
                 createdAt: ago(60), replyCount: 0, likeCount: 3, political: false, author: author("did:plc:tom", "supertomtom", "Tom"), knownPercent: 84),
            Post(uri: "at://did:plc:anna/app.bsky.feed.post/3", cid: nil,
                 text: "Je viens de finir un roman en une seule nuit. Je ne sais pas si c'est une bonne idée de lire jusqu'à quatre heures du matin quand on travaille le lendemain, mais bon... aucun regret mdr",
                 createdAt: ago(180), replyCount: 0, likeCount: 9, political: false, author: author("did:plc:anna", "anna.bouquine", "Anna"), knownPercent: 78),
        ]
    }

    static func sampleReplies() -> [PostReply] {
        let ines = PostAuthor(did: "did:plc:ines", handle: "ines.dnvr", displayName: "Inès", avatar: nil)
        let lea = PostAuthor(did: "did:plc:lea", handle: "lea_mzl", displayName: "Léa", avatar: nil)
        let hugo = PostAuthor(did: "did:plc:hugo", handle: "hugo_bb", displayName: "Hugo", avatar: nil)
        return [
            PostReply(uri: "r1", text: "Mdr, du beurre salé j’espère.", createdAt: .now.addingTimeInterval(-20 * 60), author: lea,
                      replies: [PostReply(uri: "r2", text: "Évidemment, je suis pas une sauvage !", createdAt: .now.addingTimeInterval(-18 * 60), author: ines, replies: [])]),
            PostReply(uri: "r3", text: "On a la même prof de maths, je crois. Force à toi.", createdAt: .now.addingTimeInterval(-22 * 60), author: hugo, replies: []),
        ]
    }

    /// The import page's example: a few words, some already saved, three rows to fix.
    static func sampleImport() -> ImportPlan {
        let rows: [(String, String)] = [
            ("la boulangerie", "bakery"), ("le quotidien", "daily life"), ("", "to stroll"), ("épuisé", "exhausted"),
            ("manger", "to eat"), ("boire", "to drink"), ("triompher", ""), ("stagner, to stagnate", ""),
            ("flâner", "to wander"), ("la flemme", "laziness"), ("chouette", "great"), ("bosser", "to work"),
        ]
        return ImportPlan(fileName: "mes_mots_anki.csv", rows: rows.enumerated().map { ImportPlan.Row(id: $0.offset + 1, french: $0.element.0, english: $0.element.1) })
    }

    @MainActor static func seedCards(_ context: ModelContext, packs: [Pack]) {
        func pack(_ key: String) -> Pack? { packs.first { $0.key == key } }
        let extra: [(String, String, String?, String, Register?, String, String)] = [
            ("la boulangerie", "noun", "f", "bakery", nil, "places", "Il était 6h du matin, les boulangeries ouvraient à peine."),
            ("le boulot", "noun", "m", "job, work", .informal, "work", "J’ai trop de boulot cette semaine."),
            ("manger", "verb", nil, "to eat", nil, "verbs", "On mange ensemble ce soir ?"),
            ("boire", "verb", nil, "to drink", nil, "verbs", "Tu veux boire quelque chose ?"),
            ("dormir", "verb", nil, "to sleep", nil, "verbs", "J’ai mal dormi cette nuit."),
        ]
        for (i, w) in extra.enumerated() {
            let word = SavedWord(term: w.0, pos: w.1, gender: w.2, meanings: [Meaning(translation: w.3, example: w.6, register: w.4)],
                                 pack: pack(w.5), dictionaryId: nil, createdAt: Date.now.addingTimeInterval(Double(10 - i)))
            context.insert(word)
        }
        // six words due again today, the rest new
        let all = ((try? context.fetch(FetchDescriptor<SavedWord>(sortBy: [SortDescriptor(\.createdAt)]))) ?? [])
            .filter { !["la boulangerie", "le boulot"].contains($0.term) }
        for w in all.prefix(6) {
            var c = w.schedule
            c.reps = 3; c.state = .review; c.stability = 4; c.difficulty = 5
            c.lastReview = Date.now.addingTimeInterval(-5 * 86400); c.due = Date.now.addingTimeInterval(-3600)
            w.schedule = c
        }
        if screen == "home-progress" { let d = DayLog(date: DayLog.key()); d.reviewed = 9; d.newSeen = 3; context.insert(d) }
        if ["cards-nothing", "cards-nothing-done", "home-nothing", "home-done"].contains(screen) {
            for w in all { var c = w.schedule; c.reps = 2; c.state = .review; c.stability = 10; c.due = Date.now.addingTimeInterval(5 * 86400); w.schedule = c }
            for w in (try? context.fetch(FetchDescriptor<SavedWord>())) ?? [] where w.isNew { context.delete(w) }
            if screen == "cards-nothing-done" || screen == "home-done" { let d = DayLog(date: DayLog.key()); d.reviewed = 8; d.done = true; context.insert(d) }
        }
        let cal = Calendar.current
        for back in 1...4 {
            let d = DayLog(date: DayLog.key(cal.date(byAdding: .day, value: -back, to: .now)!)); d.done = true; d.reviewed = 10
            context.insert(d)
        }
    }

    @MainActor static func seedWords(_ context: ModelContext) {
        // the mockups use a few of Gaston's topic packs as if they had been added
        for key in ["nature", "animals", "food", "places", "work"] {
            if let gp = GastonPack.named(key) {
                context.insert(Pack(key: key, name: gp.name, icon: gp.icon, color: gp.packColor, isGaston: true, order: 10))
                GastonPack.added.insert(key)
            }
        }
        try? context.save()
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
        if screen?.hasPrefix("cards") == true || screen?.hasPrefix("review") == true || screen?.hasPrefix("profile") == true || screen?.hasPrefix("home") == true { seedCards(context, packs: packs) }
        if screen?.hasPrefix("home") == true { ProfileInfo.name = "Mia" }
        if screen?.hasPrefix("profile") == true {
            ProfileInfo.name = screen == "profile" ? "" : "Mia"
            MutedWords.all = screen == "profile-muted-empty" ? [] : ["football", "élection", "crypto"]
            UserDefaults.standard.set(Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 3)), forKey: "firstOpened")
            UserDefaults.standard.set(10, forKey: "newPerDay")
            UserDefaults.standard.set("english", forKey: "reviewDirection")
            UserDefaults.standard.set("type", forKey: "reviewMode")
            UserDefaults.standard.set(true, forKey: "reminderOn")
            UserDefaults.standard.set(20 * 60, forKey: "reminderTime")
        }
        try? context.save()
    }
}
