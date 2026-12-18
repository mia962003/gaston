import SwiftUI
import SwiftData

enum WordSort: String, CaseIterable, Identifiable {
    case newest, byPack, alphabetical
    var id: String { rawValue }
    var label: String {
        switch self {
        case .newest: "Newest"
        case .byPack: "By pack"
        case .alphabetical: "A to Z"
        }
    }
    var summary: String {
        switch self {
        case .newest: "Newest first"
        case .byPack: "By pack"
        case .alphabetical: "A to Z"
        }
    }
}

struct WordFilters: Equatable {
    var sort: WordSort = .newest
    var progress: Set<Progress> = []                     // empty = all
    var registers: Set<Register> = Set(Register.allCases)
    var packKeys: Set<String> = []                       // empty = all packs

    /// Number of filters that differ from the defaults (shown on the button).
    var activeCount: Int {
        var n = 0
        if sort != .newest { n += 1 }
        if !progress.isEmpty { n += 1 }
        if registers != Set(Register.allCases) { n += 1 }
        if !packKeys.isEmpty { n += 1 }
        return n
    }

    func apply(to words: [SavedWord]) -> [SavedWord] {
        let filtered = words.filter { w in
            (progress.isEmpty || progress.contains(w.progress))
                && (registers == Set(Register.allCases) || registers.contains(w.register ?? .common))
                && (packKeys.isEmpty || packKeys.contains(w.pack?.key ?? ""))
        }
        switch sort {
        case .newest:
            return filtered.sorted { $0.createdAt > $1.createdAt }
        case .alphabetical:
            return filtered.sorted { $0.matchKey.localizedCompare($1.matchKey) == .orderedAscending }
        case .byPack:
            return filtered.sorted {
                let a = $0.pack?.order ?? .max, b = $1.pack?.order ?? .max
                return a != b ? a < b : $0.matchKey.localizedCompare($1.matchKey) == .orderedAscending
            }
        }
    }
}

/// Draft of a word being added or edited.
struct WordDraft: Equatable {
    var term = ""
    var meanings: [Meaning] = [Meaning(translation: "")]
    var packKey: String?
    var pos: String?
    var gender: String?
    var dictionaryId: Int?
    var filledByGaston = false
    var packSuggested = false

    var isComplete: Bool {
        !term.trimmingCharacters(in: .whitespaces).isEmpty
            && !(meanings.first?.translation.trimmingCharacters(in: .whitespaces).isEmpty ?? true)
    }

    init() {}

    init(word: SavedWord) {
        term = word.term
        meanings = word.meanings.isEmpty ? [Meaning(translation: "")] : word.meanings
        packKey = word.pack?.key
        pos = word.pos
        gender = word.gender
        dictionaryId = word.dictionaryId
    }

    init(entry: DictEntry) {
        self.init()
        fill(from: entry)
    }

    mutating func fill(from entry: DictEntry) {
        term = entry.display
        let sense = entry.senses.first
        meanings = [Meaning(translation: entry.shortMeaning, example: sense?.example,
                            register: Register(dictionary: sense?.register ?? entry.register) ?? .common)]
        pos = entry.pos
        gender = entry.gender
        dictionaryId = entry.id
        filledByGaston = true
        if packKey == nil, let key = PackCatalog.suggestedKey(forPos: entry.pos) {
            packKey = key
            packSuggested = true
        }
    }

    mutating func clearGastonFill() {
        meanings = [Meaning(translation: "")]
        pos = nil
        gender = nil
        dictionaryId = nil
        filledByGaston = false
        if packSuggested { packKey = nil; packSuggested = false }
    }
}

@MainActor @Observable
final class WordsModel {
    var filters = WordFilters()
    var query = ""
    var selecting = false
    var selection: Set<UUID> = []
    var openWord: SavedWord?
    var confirmDelete: [SavedWord] = []
    var showFilters = false
    var movePackFor: [SavedWord] = []
    var editor: WordEditorRoute?
    var toast: ToastMessage?

    func save(_ draft: WordDraft, editing word: SavedWord?, packs: [Pack], context: ModelContext) {
        toast = ToastMessage(text: Self.store(draft, editing: word, packs: packs, context: context))
    }

    /// Saves a new or edited word and returns the toast text.
    @discardableResult
    static func store(_ draft: WordDraft, editing word: SavedWord?, packs: [Pack], context: ModelContext) -> String {
        let pack = packs.first { $0.key == draft.packKey }
        let toast: String
        let meanings = draft.meanings.filter { !$0.translation.trimmingCharacters(in: .whitespaces).isEmpty }
        if let word {
            word.term = draft.term.trimmingCharacters(in: .whitespaces)
            word.meanings = meanings
            word.pack = pack
            word.pos = draft.pos
            word.gender = draft.gender
            toast = "“\(WordGrammar.stripArticle(word.term))” was edited successfully."
        } else {
            let w = SavedWord(term: draft.term.trimmingCharacters(in: .whitespaces), pos: draft.pos, gender: draft.gender,
                              meanings: meanings, pack: pack, dictionaryId: draft.dictionaryId)
            context.insert(w)
            toast = "“\(w.matchKey)” was added to your words."
        }
        try? context.save()
        return toast
    }

    func quickAdd(_ entry: DictEntry, packs: [Pack], context: ModelContext) {
        save(WordDraft(entry: entry), editing: nil, packs: packs, context: context)
    }

    func delete(_ words: [SavedWord], context: ModelContext) {
        let name = words.count == 1 ? "“\(words[0].matchKey)” was" : "\(words.count) words were"
        words.forEach(context.delete)
        try? context.save()
        selection.removeAll()
        selecting = false
        toast = ToastMessage(text: "\(name) removed from your words.")
    }

    func move(_ words: [SavedWord], to pack: Pack?, context: ModelContext) {
        words.forEach { $0.pack = pack }
        try? context.save()
        selection.removeAll()
        selecting = false
        let name = words.count == 1 ? "“\(words[0].matchKey)” was" : "\(words.count) words were"
        toast = ToastMessage(text: "\(name) moved to \(pack?.name ?? "no pack").")
    }
}

/// What the New / Edit word screen is opened for.
struct WordEditorRoute: Identifiable, Hashable {
    let id = UUID()
    var draft: WordDraft
    var editing: SavedWord?

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}
