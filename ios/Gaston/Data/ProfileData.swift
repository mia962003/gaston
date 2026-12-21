import Foundation
import SwiftData

/// What the profile card shows about the user: their name and when they started.
enum ProfileInfo {
    /// Shown on the profile card. Empty until the user writes one ("My profile" then).
    static var name: String {
        get { UserDefaults.standard.string(forKey: "profileName") ?? "" }
        set { UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "profileName") }
    }

    /// The day Gaston was first opened. Older installs fall back to their oldest saved word.
    static func since(words: [SavedWord]) -> Date {
        let key = "firstOpened"
        if let d = UserDefaults.standard.object(forKey: key) as? Date {
            return min(d, words.map(\.createdAt).min() ?? d)
        }
        let d = words.filter { $0.source != "pack" }.map(\.createdAt).min() ?? .now
        UserDefaults.standard.set(d, forKey: key)
        return d
    }

    static func sinceLabel(_ date: Date) -> String {
        "Since " + date.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "en_US")))
    }

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }
}

/// Words the user never wants to see in their feed: posts and articles that contain one are hidden.
enum MutedWords {
    /// Kept as one line per word, so views can watch it with @AppStorage(MutedWords.key).
    static let key = "mutedWordsList"
    static var all: [String] {
        get { list(UserDefaults.standard.string(forKey: key) ?? "") }
        set { UserDefaults.standard.set(newValue.joined(separator: "\n"), forKey: key) }
    }
    static func list(_ stored: String) -> [String] { stored.split(separator: "\n").map(String.init) }

    enum AddResult { case added, alreadyMuted, empty }

    static func add(_ word: String) -> AddResult {
        let w = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !w.isEmpty else { return .empty }
        if all.contains(where: { WordGrammar.fold($0) == WordGrammar.fold(w) }) { return .alreadyMuted }
        all.insert(w, at: 0)
        return .added
    }

    static func remove(_ word: String) { all.removeAll { $0 == word } }

    /// True when the text contains one of the muted words as a whole word (accents and case don't matter).
    static func hides(_ text: String, muted: [String] = all) -> Bool {
        guard !muted.isEmpty else { return false }
        let hay = " " + WordGrammar.fold(text).map { $0.isLetter || $0.isNumber ? $0 : " " } .map(String.init).joined() + " "
        return muted.contains { m in
            let needle = WordGrammar.fold(m).map { $0.isLetter || $0.isNumber ? $0 : " " }.map(String.init).joined()
                .split(separator: " ").joined(separator: " ")
            return !needle.isEmpty && hay.contains(" \(needle) ")
        }
    }
}

// MARK: - Back up and restore (CSV)

enum WordsCSV {
    /// "French,English" then one row per saved word.
    static func export(_ words: [SavedWord]) -> URL? {
        var lines = ["French,English"]
        for w in words.sorted(by: { $0.createdAt < $1.createdAt }) {
            lines.append([w.term, w.translation].map(quote).joined(separator: ","))
        }
        let stamp = Date.now.formatted(.iso8601.year().month().day())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("gaston-words-\(stamp).csv")
        do {
            try (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch { return nil }
    }

    private static func quote(_ s: String) -> String {
        s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
    }

    /// Splits a CSV, TSV or Anki export into rows of cells. Anki's "#separator:tab" lines are honoured and skipped.
    static func parse(_ text: String) -> [[String]] {
        var lines = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        if lines.hasPrefix("\u{FEFF}") { lines.removeFirst() }
        var sep: Character = ","
        let meta = lines.split(separator: "\n", omittingEmptySubsequences: false).prefix { $0.hasPrefix("#") }
        if let s = meta.first(where: { $0.hasPrefix("#separator:") }) {
            switch s.dropFirst("#separator:".count).lowercased() {
            case "tab": sep = "\t"
            case "semicolon": sep = ";"
            case "pipe": sep = "|"
            case "space": sep = " "
            default: sep = ","
            }
        } else {
            // whichever of tab, semicolon and comma the first real line has most of
            let first = lines.split(separator: "\n").first { !$0.hasPrefix("#") } ?? ""
            let counts: [(Character, Int)] = [("\t", first.filter { $0 == "\t" }.count), (";", first.filter { $0 == ";" }.count), (",", first.filter { $0 == "," }.count)]
            if let best = counts.max(by: { $0.1 < $1.1 }), best.1 > 0 { sep = best.0 }
        }
        let body = lines.split(separator: "\n", omittingEmptySubsequences: false).drop { $0.hasPrefix("#") }.joined(separator: "\n")

        var rows: [[String]] = [], row: [String] = [], cell = "", inQuotes = false
        var it = Array(body), i = 0
        while i < it.count {
            let c = it[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < it.count && it[i + 1] == "\"" { cell.append("\""); i += 1 } else { inQuotes = false }
                } else { cell.append(c) }
            } else if c == "\"" && cell.isEmpty {
                inQuotes = true
            } else if c == sep {
                row.append(cell); cell = ""
            } else if c == "\n" {
                row.append(cell); rows.append(row); row = []; cell = ""
            } else { cell.append(c) }
            i += 1
        }
        if !cell.isEmpty || !row.isEmpty { row.append(cell); rows.append(row) }
        it = []
        return rows.map { $0.map(clean) }.filter { !$0.allSatisfy(\.isEmpty) }
    }

    /// Anki fields can hold HTML: keep the text only.
    private static func clean(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "<br>", with: "; ").replacingOccurrences(of: "<br/>", with: "; ").replacingOccurrences(of: "<br />", with: "; ")
        t = t.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&quot;", with: "\"")
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// One file being imported: its rows sorted into new words, words the user already has, and rows to fix.
struct ImportPlan {
    struct Row: Identifiable, Equatable {
        let id: Int            // row number in the file, from 1
        var french: String
        var english: String
        var isReadable: Bool { !french.isEmpty && !english.isEmpty }
    }

    let fileName: String
    var rows: [Row]
    var switched = false

    /// Reads a file into a plan, or nil when it isn't a table of words at all.
    static func read(_ url: URL) -> ImportPlan? {
        let ext = url.pathExtension.lowercased()
        guard ["csv", "tsv", "txt"].contains(ext) || ext.isEmpty else { return nil }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else { return nil }
        var table = WordsCSV.parse(text)
        guard !table.isEmpty, table.contains(where: { $0.count >= 2 }) || table.count > 1 else { return nil }
        // a header row ("French, English", "Front, Back") isn't a word
        if let h = table.first?.map({ WordGrammar.fold($0) }),
           h.contains(where: { ["french", "francais", "english", "anglais", "front", "back", "word", "mot", "translation", "meaning"].contains($0) }) {
            table.removeFirst()
        }
        let rows = table.enumerated().map { i, cells in
            Row(id: i + 1, french: cells.first ?? "", english: cells.count > 1 ? cells[1] : "")
        }
        guard !rows.isEmpty else { return nil }
        return ImportPlan(fileName: url.lastPathComponent, rows: rows)
    }

    /// Rows as the user sees them, after "Switch columns".
    var shown: [Row] { rows.map { switched ? Row(id: $0.id, french: $0.english, english: $0.french) : $0 } }

    func existing(in words: [SavedWord]) -> [Row: SavedWord] {
        let byKey = Dictionary(words.map { (WordGrammar.fold(WordGrammar.stripArticle($0.term)), $0) }, uniquingKeysWith: { a, _ in a })
        var out: [Row: SavedWord] = [:]
        for r in shown where r.isReadable {
            if let w = byKey[WordGrammar.fold(WordGrammar.stripArticle(r.french))] { out[r] = w }
        }
        return out
    }

    func counts(in words: [SavedWord]) -> (new: Int, existing: Int, unreadable: Int) {
        let readable = shown.filter(\.isReadable)
        let have = existing(in: words).count
        // the same word twice in a file counts once
        let fresh = Set(readable.map { WordGrammar.fold(WordGrammar.stripArticle($0.french)) }).count - have
        return (max(fresh, 0), have, shown.count - readable.count)
    }

    var unreadable: [Row] { shown.filter { !$0.isReadable } }

    mutating func fix(_ fixed: [Row]) {
        for f in fixed {
            guard let i = rows.firstIndex(where: { $0.id == f.id }) else { continue }
            rows[i] = switched ? Row(id: f.id, french: f.english, english: f.french) : f
        }
    }

    /// Adds the new words (and updates the ones the user has, if asked). Returns how many were added.
    @MainActor
    func apply(words: [SavedWord], pack: Pack?, updateExisting: Bool, context: ModelContext) -> Int {
        let have = existing(in: words)
        var seen = Set(words.map { WordGrammar.fold(WordGrammar.stripArticle($0.term)) })
        var added = 0
        let now = Date.now
        for (i, r) in shown.enumerated() where r.isReadable {
            if let w = have[r] {
                if updateExisting {
                    var m = w.meanings
                    if m.isEmpty { m = [Meaning(translation: r.english, example: nil, register: nil)] }
                    else { m[0] = Meaning(translation: r.english, example: m[0].example, register: m[0].register) }
                    w.meanings = m
                }
                continue
            }
            let key = WordGrammar.fold(WordGrammar.stripArticle(r.french))
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            let entry = GastonDictionary.shared.lookup(r.french).first
            let word = SavedWord(term: r.french, pos: entry?.pos, gender: entry?.gender,
                                 meanings: [Meaning(translation: r.english, example: nil, register: nil)],
                                 pack: pack, dictionaryId: entry?.id, createdAt: now.addingTimeInterval(-Double(i)))
            word.source = "import"
            context.insert(word)
            added += 1
        }
        try? context.save()
        return added
    }
}

extension ImportPlan.Row: Hashable {}

/// The subjects offered on the Help and feedback page.
enum FeedbackTopic: String, CaseIterable, Identifiable {
    case broken = "Something’s broken"
    case word = "A word or translation is wrong"
    case billing = "Billing or subscription"
    case other = "Something else"
    var id: String { rawValue }
}
