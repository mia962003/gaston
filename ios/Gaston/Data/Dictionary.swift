import Foundation
import SQLite3

/// One headword from Gaston's dictionary (English Wiktionary, CC BY-SA 4.0).
struct DictEntry: Identifiable, Hashable, Sendable {
    struct Sense: Hashable, Sendable {
        let gloss: String
        let example: String?
        let register: String?
    }

    let id: Int
    let word: String            // headword without article
    let display: String         // "la louche", "avocat, avocate"
    let pos: String             // noun, verb, adj, adv, expr…
    let gender: String?         // m, f, mf
    let register: String?       // slang, informal, formal
    let rank: Int?
    let senses: [Sense]

    var posLabel: String { WordGrammar.posLabel(pos: pos, gender: gender) }

    /// Short English meaning for lists: first gloss, without bracketed notes.
    var shortMeaning: String {
        guard let g = senses.first?.gloss else { return "" }
        let trimmed = g.replacingOccurrences(of: #"\s*\([^)]*\)"#, with: "", options: .regularExpression)
        return trimmed.isEmpty ? g : trimmed
    }
}

enum WordGrammar {
    /// "Here in its plural form: cordes" → the part after "its".
    static func formLabel(tags: String?, pos: String) -> String? {
        guard let tags, !tags.isEmpty else { return nil }
        let t = Set(tags.split(separator: " ").map(String.init))
        if pos == "verb" {
            // A form shared by several moods or tenses (touche: present, subjunctive, imperative) gets no label.
            let moods = ["indicative", "subjunctive", "imperative", "conditional", "participle"].filter(t.contains)
            let tenses = ["present", "imperfect", "future", "historic"].filter(t.contains)
            if moods.count > 1 || tenses.count > 1 { return nil }
            if t.contains("participle") { return t.contains("present") ? "present participle" : "past participle" }
            if t.contains("subjunctive") { return "subjunctive form" }
            if t.contains("imperative") { return "imperative form" }
            if t.contains("conditional") { return "conditional form" }
            if t.contains("future") { return "future tense form" }
            if t.contains("imperfect") { return "imperfect form" }
            if t.contains("historic") { return "past historic form" }
            if t.contains("present") { return "present tense form" }
            return nil
        }
        if t.contains("feminine") && t.contains("plural") { return "feminine plural form" }
        if t.contains("feminine") { return "feminine form" }
        if t.contains("plural") { return "plural form" }
        return nil
    }

    static func posLabel(pos: String?, gender: String?) -> String {
        switch pos {
        case "noun":
            switch gender {
            case "m": "noun, m."
            case "f": "noun, f."
            case "mf": "noun, m. f."
            default: "noun"
            }
        case "adj": "adj."
        case "adv": "adv."
        case "verb": "verb"
        case "expr": "expression"
        case "interj": "interjection"
        case "prep": "preposition"
        case "conj": "conjunction"
        case "pron": "pronoun"
        case .some(let p): p
        case .none: ""
        }
    }

    /// Accent- and case-insensitive key, the same folding the dictionary builder uses.
    static func fold(_ s: String) -> String {
        s.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// "la pomme" → "pomme", "l’arbre" → "arbre": the part to match on.
    static func stripArticle(_ s: String) -> String {
        let f = fold(s)
        for a in ["le ", "la ", "les ", "l'", "un ", "une "] where f.hasPrefix(a) {
            return String(f.dropFirst(a.count)).trimmingCharacters(in: .whitespaces)
        }
        return f
    }
}

/// Read-only access to the bundled SQLite dictionary.
@MainActor
final class GastonDictionary {
    static let shared = GastonDictionary()
    private var db: OpaquePointer?

    var isAvailable: Bool { db != nil }

    private init() {
        guard let url = Bundle.main.url(forResource: "gaston-dict", withExtension: "sqlite") else { return }
        if sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) != SQLITE_OK {
            db = nil
        }
    }

    /// Prefix search on headwords, exact matches first, then the most frequent words.
    func search(_ query: String, limit: Int = 8) -> [DictEntry] {
        let q = WordGrammar.stripArticle(query)
        guard !q.isEmpty, db != nil else { return [] }
        let sql = """
        SELECT id FROM entries WHERE fold >= ?1 AND fold < ?1 || '\u{FFFF}'
        ORDER BY fold = ?1 DESC, rank IS NULL, rank, length(fold) LIMIT ?2
        """
        return ids(sql, [q, limit]).compactMap(entry)
    }

    struct Match: Sendable {
        let entry: DictEntry
        let formTags: String?        // set when the word was an inflected form ("plural", "present indicative"…)
    }

    /// Long-press lookup for a word or a short phrase read in `sentence`.
    /// Single words: exact headword or one of its forms ("cordes" → corde).
    /// Phrases: tries each word's lemma too ("pleuvait des cordes" → pleuvoir des cordes).
    func lookupInContext(_ text: String, sentence: String) -> Match? {
        guard db != nil else { return nil }
        let words = text.split(whereSeparator: { $0 == " " || $0 == "\u{00A0}" }).map(String.init)
        if words.count > 1 {
            var options: [[String]] = []
            for w in words.prefix(5) {
                let key = WordGrammar.fold(w)
                var opts = [key]
                for id in ids("SELECT entry_id FROM forms WHERE fold = ?1 LIMIT 3", [key]) {
                    if let lemma = entryWord(id), !opts.contains(lemma) { opts.append(lemma) }
                }
                options.append(opts)
            }
            var candidates: [String] = [""]
            for opts in options {
                candidates = candidates.flatMap { c in opts.map { c.isEmpty ? $0 : c + " " + $0 } }
                if candidates.count > 32 { candidates = Array(candidates.prefix(32)) }
            }
            for c in candidates {
                if let id = ids("SELECT id FROM entries WHERE fold = ?1 ORDER BY rank IS NULL, rank LIMIT 1", [c]).first,
                   let e = entry(id) {
                    return Match(entry: e, formTags: nil)
                }
            }
            return nil
        }
        return lookupAllInContext(text, sentence: sentence).first
    }

    /// Every reading of a single pressed word, best first (rules from gaston-gui):
    /// after a determiner the noun ("les nappes"), after a pronoun the verb ("tu nappes"),
    /// a plural noun before a rare verb form, otherwise the conjugated verb ("il a raté").
    func lookupAllInContext(_ text: String, sentence: String) -> [Match] {
        guard db != nil else { return [] }
        if text.contains(" ") { return lookupInContext(text, sentence: sentence).map { [$0] } ?? [] }
        let key = WordGrammar.stripArticle(text)
        guard !key.isEmpty else { return [] }
        var all: [Match] = ids("SELECT id FROM entries WHERE fold = ?1 ORDER BY rank IS NULL, rank LIMIT 4", [key])
            .compactMap(entry).map { Match(entry: $0, formTags: nil) }
        for (id, tags) in pairs("SELECT entry_id, tags FROM forms WHERE fold = ?1 LIMIT 6", [key]) {
            if let e = entry(id) { all.append(Match(entry: e, formTags: tags)) }
        }
        var seen = Set<Int>()
        all = all.filter { seen.insert($0.entry.id).inserted }
        let before = Self.wordBefore(text, in: sentence) ?? ""
        let determiners: Set<String> = Set("le la les l un une des du de d au aux mon ton son ma ta sa mes tes ses notre votre nos vos leurs ce cet cette ces quelques plusieurs chaque certains certaines tous toutes deux trois quatre cinq petits petites grands grandes beaux belles nouveaux nouvelles vieux autres".split(separator: " ").map(String.init))
        let pronouns: Set<String> = Set("je j tu il elle on nous vous ils elles se s me m te t ne n y en qui".split(separator: " ").map(String.init))
        let isVerb = { (m: Match) in m.entry.pos == "verb" }
        let pluralNoun = all.contains { !isVerb($0) && ($0.formTags ?? "").contains("plural") } && key.hasSuffix("s")
        func score(_ m: Match) -> Int {
            if determiners.contains(before) { return isVerb(m) ? 1 : 0 }
            if pronouns.contains(before) { return isVerb(m) ? 0 : 1 }
            if pluralNoun { return isVerb(m) ? 1 : 0 }
            return isVerb(m) && m.formTags != nil ? 0 : 1
        }
        return all.enumerated().sorted { (score($0.element), $0.offset) < (score($1.element), $1.offset) }.map(\.element)
    }

    private static func wordBefore(_ text: String, in sentence: String) -> String? {
        guard let r = sentence.range(of: text) else { return nil }
        let head = sentence[..<r.lowerBound]
        let parts = head.split(whereSeparator: { !$0.isLetter })
        return parts.last.map { WordGrammar.fold(String($0)) }
    }

    private func entryWord(_ id: Int) -> String? {
        guard let db else { return nil }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, "SELECT fold FROM entries WHERE id = ?", -1, &stmt, nil) == SQLITE_OK else { return nil }
        sqlite3_bind_int64(stmt, 1, Int64(id))
        return sqlite3_step(stmt) == SQLITE_ROW ? text(stmt, 0) : nil
    }

    private func pairs(_ sql: String, _ args: [String]) -> [(Int, String)] {
        guard let db else { return [] }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        for (i, a) in args.enumerated() { sqlite3_bind_text(stmt, Int32(i + 1), a, -1, SQLITE_TRANSIENT) }
        var out: [(Int, String)] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            out.append((Int(sqlite3_column_int64(stmt, 0)), text(stmt, 1) ?? ""))
        }
        return out
    }

    /// Entries for an exact word or one of its forms ("mangeait" → manger), for long-press.
    func lookup(_ word: String) -> [DictEntry] {
        let q = WordGrammar.stripArticle(word)
        guard !q.isEmpty, db != nil else { return [] }
        let sql = """
        SELECT id FROM entries WHERE fold = ?1
        UNION SELECT entry_id FROM forms WHERE fold = ?1
        LIMIT 6
        """
        return ids(sql, [q]).compactMap(entry).sorted { ($0.rank ?? .max) < ($1.rank ?? .max) }
    }

    func entry(_ id: Int) -> DictEntry? {
        guard let db else { return nil }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, "SELECT word, display, pos, gender, register, rank FROM entries WHERE id = ?", -1, &stmt, nil) == SQLITE_OK else { return nil }
        sqlite3_bind_int64(stmt, 1, Int64(id))
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        let word = text(stmt, 0) ?? "", display = text(stmt, 1) ?? word
        let pos = text(stmt, 2) ?? "", gender = text(stmt, 3), register = text(stmt, 4)
        let rank = sqlite3_column_type(stmt, 5) == SQLITE_NULL ? nil : Int(sqlite3_column_int64(stmt, 5))
        return DictEntry(id: id, word: word, display: display, pos: pos, gender: gender, register: register, rank: rank, senses: senses(id))
    }

    private func senses(_ id: Int) -> [DictEntry.Sense] {
        guard let db else { return [] }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, "SELECT gloss, example, register FROM senses WHERE entry_id = ? ORDER BY idx", -1, &stmt, nil) == SQLITE_OK else { return [] }
        sqlite3_bind_int64(stmt, 1, Int64(id))
        var out: [DictEntry.Sense] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            out.append(.init(gloss: text(stmt, 0) ?? "", example: text(stmt, 1), register: text(stmt, 2)))
        }
        return out
    }

    private func ids(_ sql: String, _ args: [Any]) -> [Int] {
        guard let db else { return [] }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        for (i, a) in args.enumerated() {
            if let s = a as? String { sqlite3_bind_text(stmt, Int32(i + 1), s, -1, SQLITE_TRANSIENT) }
            else if let n = a as? Int { sqlite3_bind_int64(stmt, Int32(i + 1), Int64(n)) }
        }
        var out: [Int] = []
        while sqlite3_step(stmt) == SQLITE_ROW { out.append(Int(sqlite3_column_int64(stmt, 0))) }
        return out
    }

    private func text(_ stmt: OpaquePointer?, _ col: Int32) -> String? {
        guard let c = sqlite3_column_text(stmt, col) else { return nil }
        return String(cString: c)
    }
}

nonisolated(unsafe) private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
