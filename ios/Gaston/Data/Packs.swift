import SwiftUI
import SwiftData

enum PackColor: String, CaseIterable {
    case blue, pink, yellow, green, purple, teal

    var tint: Color {
        switch self {
        case .blue: Palette.textLink
        case .pink: Palette.accentPink
        case .yellow: Palette.textSecondary     // known/mid-text in Figma
        case .green: Palette.statusSuccess
        case .purple: Palette.accentPurple
        case .teal: Palette.accentTeal
        }
    }

    var background: Color {
        switch self {
        case .blue: Palette.surfaceSelected
        case .pink: Palette.accentPinkBg
        case .yellow: Palette.statusWarningBg
        case .green: Palette.statusSuccessBg
        case .purple: Palette.accentPurpleBg
        case .teal: Palette.accentTealBg
        }
    }
}

/// Gaston's built-in packs. Their own word lists arrive with the Cards section;
/// for now they group the user's saved words.
enum PackCatalog {
    struct Item { let key, name, icon: String; let color: PackColor; let pos: String? }

    static let items: [Item] = [
        .init(key: "verbs", name: "Verbs", icon: "pack-verbs", color: .pink, pos: "verb"),
        .init(key: "adjectives", name: "Adjectives", icon: "pack-adjectives", color: .yellow, pos: "adj"),
        .init(key: "adverbs", name: "Adverbs", icon: "pack-folder", color: .purple, pos: "adv"),
        .init(key: "expressions", name: "Expressions", icon: "pack-expressions", color: .blue, pos: "expr"),
        .init(key: "animals", name: "Animals", icon: "pack-animals", color: .blue, pos: nil),
        .init(key: "nature", name: "Nature", icon: "pack-nature", color: .green, pos: nil),
        .init(key: "food", name: "Food", icon: "pack-food", color: .yellow, pos: nil),
        .init(key: "professions", name: "Professions", icon: "pack-professions", color: .blue, pos: nil),
    ]

    @MainActor
    static func seed(_ context: ModelContext) {
        let existing = (try? context.fetch(FetchDescriptor<Pack>())) ?? []
        let keys = Set(existing.map(\.key))
        for (i, item) in items.enumerated() where !keys.contains(item.key) {
            context.insert(Pack(key: item.key, name: item.name, icon: item.icon, color: item.color, isGaston: true, order: i))
        }
        try? context.save()
    }

    /// The pack Gaston suggests for a part of speech (Verbs for a verb…).
    static func suggestedKey(forPos pos: String?) -> String? {
        items.first { $0.pos != nil && $0.pos == pos }?.key
    }
}
