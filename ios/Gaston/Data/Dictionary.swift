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
