import Foundation

/// How much French the user said they have (onboarding, step 1).
enum FrenchLevel: String, CaseIterable, Identifiable {
    case starting, getBy, comfortable, fluent
    var id: String { rawValue }

    var title: String {
        switch self {
        case .starting: "Just starting"
        case .getBy: "I get by"
        case .comfortable: "Pretty comfortable"
        case .fluent: "Ça va, je gère"
        }
    }
    var detail: String {
        switch self {
        case .starting: "Bonjour, merci, a croissant please.\nAfter that, I’m lost."
        case .getBy: "I can talk about my day, slowly.\nFast talkers lose me."
        case .comfortable: "I follow most conversations.\nSlang and jokes still slip past me."
        case .fluent: "Films without subtitles.\nI’m here for the slang and the details."
        }
    }
    /// How many of the most common French words this level is assumed to know.
    var knownWords: Int {
        switch self {
        case .starting: 600
        case .getBy: 2500
        case .comfortable: 6000
        case .fluent: 12000
        }
    }

    static var current: FrenchLevel {
        get { FrenchLevel(rawValue: UserDefaults.standard.string(forKey: "frenchLevel") ?? "") ?? .getBy }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "frenchLevel") }
    }
}

/// "% known": the share of a text's words the user probably knows. A word counts as known when
/// it's among the most common French words for their level (word list from OpenSubtitles,
/// hermitdave/FrequencyWords), or when it's one of their cards they've already studied.
@MainActor
enum KnownWords {
    private static let ranked: [String: Int] = {
        guard let url = Bundle.main.url(forResource: "french-frequency", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        var out: [String: Int] = [:]
        for (i, w) in text.split(separator: "\n").enumerated() where out[String(w)] == nil { out[String(w)] = i }
        return out
    }()

    /// Words from cards studied at least once, folded. Set by the app when words change.
    static var studied: Set<String> = []

    static func update(studied words: [SavedWord]) {
        studied = Set(words.filter { $0.reps > 0 }.map { WordGrammar.fold(WordGrammar.stripArticle($0.term)) })
    }

    static func percent(_ text: String, level: FrenchLevel = .current) -> Int? {
        let limit = level.knownWords
        var total = 0, known = 0
        for raw in text.split(whereSeparator: { !$0.isLetter && $0 != "'" && $0 != "’" && $0 != "-" }) {
            var w = raw.lowercased().replacingOccurrences(of: "’", with: "'")
            // "l'école" → "école", "aujourd'hui" stays whole when it's a word of its own
            if ranked[w] == nil, let i = w.firstIndex(of: "'") { w = String(w[w.index(after: i)...]) }
            w = w.trimmingCharacters(in: CharacterSet(charactersIn: "'-"))
            guard w.count > 1 || ["a", "à", "y"].contains(w) else { continue }
            total += 1
            if let r = ranked[w], r < limit { known += 1 }
            else if studied.contains(WordGrammar.fold(w)) { known += 1 }
        }
        guard total >= 5 else { return nil }
        return Int((Double(known) / Double(total) * 100).rounded())
    }
}

extension Article {
    @MainActor var known: Int? { knownPercent ?? KnownWords.percent(title + " " + standfirst + " " + body) }
}

extension Post {
    @MainActor var known: Int? { knownPercent ?? KnownWords.percent(text) }
}
