import Foundation
import SwiftData

enum Register: String, Codable, CaseIterable, Identifiable {
    case slang, informal, common, formal
    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    init?(dictionary value: String?) {
        guard let value else { return nil }
        self = Register(rawValue: value) ?? .common
    }
}

enum Progress: String, Codable, CaseIterable, Identifiable {
    case new, learning, known
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

struct Meaning: Codable, Hashable {
    var translation: String
    var example: String?
    var register: Register?
}

@Model
final class Pack {
    @Attribute(.unique) var key: String
    var name: String
    var icon: String
    var color: String          // PackColor raw value
    var isGaston: Bool         // a theme pack added from Gaston's packs (the starter packs are the user's own)
    var order: Int
    var createdAt: Date?
    @Relationship(deleteRule: .nullify, inverse: \SavedWord.pack) var words: [SavedWord] = []

    init(key: String, name: String, icon: String, color: PackColor, isGaston: Bool, order: Int) {
        self.key = key
        self.name = name
        self.icon = icon
        self.color = color.rawValue
        self.isGaston = isGaston
        self.order = order
        self.createdAt = .now
    }

    var packColor: PackColor { PackColor(rawValue: color) ?? .blue }
}

@Model
final class SavedWord {
    var id: UUID
    var term: String           // with article: "la grenouille"
    var pos: String?
    var gender: String?
    var meanings: [Meaning]
    var progressRaw: String
    var createdAt: Date
    var dictionaryId: Int?
    var pack: Pack?
    var source: String?        // "pack" when it came from one of Gaston's packs

    // Review scheduling (FSRS). New words have no due date until their first review.
    var due: Date?
    var stability: Double = 0
    var difficulty: Double = 0
    var reps: Int = 0
    var lapses: Int = 0
    var cardStateRaw: Int = 0
    var lastReview: Date?

    init(term: String, pos: String?, gender: String?, meanings: [Meaning], pack: Pack?, dictionaryId: Int?, createdAt: Date = .now) {
        self.id = UUID()
        self.term = term
        self.pos = pos
        self.gender = gender
        self.meanings = meanings
        self.progressRaw = Progress.new.rawValue
        self.createdAt = createdAt
        self.dictionaryId = dictionaryId
        self.pack = pack
    }

    var progress: Progress {
        get { Progress(rawValue: progressRaw) ?? .new }
        set { progressRaw = newValue.rawValue }
    }

    var posLabel: String { WordGrammar.posLabel(pos: pos, gender: gender) }
    var translation: String { meanings.map(\.translation).filter { !$0.isEmpty }.joined(separator: "; ") }
    var register: Register? { meanings.first?.register }
    var matchKey: String { WordGrammar.stripArticle(term) }

    var isNew: Bool { reps == 0 }
    func isDue(_ now: Date = .now) -> Bool { !isNew && (due ?? .distantFuture) <= now }

    var schedule: CardSchedule {
        get { CardSchedule(due: due ?? .now, stability: stability, difficulty: difficulty, reps: reps, lapses: lapses,
                           state: CardState(rawValue: cardStateRaw) ?? .new, lastReview: lastReview) }
        set {
            due = newValue.due; stability = newValue.stability; difficulty = newValue.difficulty
            reps = newValue.reps; lapses = newValue.lapses; cardStateRaw = newValue.state.rawValue; lastReview = newValue.lastReview
            // My words' New / Learning / Known follows the card: known once it holds for three weeks
            progress = reps == 0 ? .new : (newValue.state == .review && stability >= 21 ? .known : .learning)
        }
    }
}

/// One day of reviews ("2026-12-20", local time).
@Model
final class DayLog {
    @Attribute(.unique) var date: String
    var reviewed: Int = 0
    var newSeen: Int = 0
    var done: Bool = false

    init(date: String) { self.date = date }

    static func key(_ d: Date = .now) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
}
