import Foundation
import SwiftData

enum Register: String, Codable, CaseIterable, Identifiable {
    case slang, common, formal
    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    /// The dictionary has four levels; the app keeps three (informal counts as slang).
    init?(dictionary value: String?) {
        switch value {
        case "slang", "informal": self = .slang
        case "formal": self = .formal
        case .none: return nil
        default: self = .common
        }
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
    var isGaston: Bool
    var order: Int
    @Relationship(deleteRule: .nullify, inverse: \SavedWord.pack) var words: [SavedWord] = []

    init(key: String, name: String, icon: String, color: PackColor, isGaston: Bool, order: Int) {
        self.key = key
        self.name = name
        self.icon = icon
        self.color = color.rawValue
        self.isGaston = isGaston
        self.order = order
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
}
