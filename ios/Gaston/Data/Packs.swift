import SwiftUI
import SwiftData

enum PackColor: String, CaseIterable {
    case blue, pink, yellow, green, purple, teal

    var tint: Color {
        switch self {
        case .blue: Palette.textLink
        case .pink: Palette.accentPink
        case .yellow: Palette.statusWarning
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

/// The four packs every install starts with (the user's own, empty), and Gaston's ready-made packs.
enum PackCatalog {
    struct Item { let key, name, icon: String; let color: PackColor; let pos: String? }

    static let starters: [Item] = [
        .init(key: "verbs", name: "Verbs", icon: "pack-zap", color: .pink, pos: "verb"),
        .init(key: "adjectives", name: "Adjectives", icon: "pack-tag", color: .yellow, pos: "adj"),
        .init(key: "adverbs", name: "Adverbs", icon: "pack-speed", color: .green, pos: "adv"),
        .init(key: "expressions", name: "Expressions", icon: "pack-quote", color: .blue, pos: "expr"),
    ]

    /// Looks given to packs the user creates, in turn.
    static let newLooks: [(String, PackColor)] = [("pack-folder", .blue), ("pack-folder", .purple), ("pack-folder", .teal),
                                                   ("pack-folder", .pink), ("pack-folder", .green), ("pack-folder", .yellow)]

    @MainActor
    static func seed(_ context: ModelContext) {
        let existing = (try? context.fetch(FetchDescriptor<Pack>())) ?? []
        let byKey = Dictionary(existing.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "packsV2") {
            // Before Cards, every catalog pack was created up front. Starters become the user's own,
            // and the theme packs that were never used go away (they can be added from Gaston's packs).
            for p in existing where !starters.contains(where: { $0.key == p.key }) && p.words.isEmpty { context.delete(p) }
            for item in starters { if let p = byKey[item.key] { p.isGaston = false; p.icon = item.icon; p.color = item.color.rawValue } }
            defaults.set(true, forKey: "packsV2")
        }
        if !defaults.bool(forKey: "starterPacks") {
            for (i, item) in starters.enumerated() where byKey[item.key] == nil {
                context.insert(Pack(key: item.key, name: item.name, icon: item.icon, color: item.color, isGaston: false, order: i))
            }
            defaults.set(true, forKey: "starterPacks")
        }
        try? context.save()
    }

    /// The pack Gaston suggests for a part of speech (Verbs for a verb…), if the user still has it.
    static func suggestedKey(forPos pos: String?) -> String? {
        starters.first { $0.pos != nil && $0.pos == pos }?.key
    }
}

/// Gaston's ready-made packs (gaston-packs.json, built from gaston-gui's packs).
struct GastonPack: Decodable, Identifiable {
    struct Word: Decodable { let fr: String; let pos: String?; let gender: String?; let en: String; let example: String?; let register: String? }
    let key, name, description, icon, color: String
    let into: String?          // the essentials fill a starter pack instead of making a new one
    let words: [Word]
    var id: String { key }
    var packColor: PackColor { PackColor(rawValue: color) ?? .blue }
    var isEssential: Bool { into != nil }

    static let all: [GastonPack] = {
        guard let url = Bundle.main.url(forResource: "gaston-packs", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([GastonPack].self, from: data)) ?? []
    }()
    static var essentials: [GastonPack] { all.filter(\.isEssential) }
    static var topics: [GastonPack] { all.filter { !$0.isEssential } }
    static func named(_ key: String) -> GastonPack? { all.first { $0.key == key } }

    /// Gaston packs already added (UserDefaults, like gaston-gui's "gastonAdded").
    static var added: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "gastonAdded") ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: "gastonAdded") }
    }
}


extension Pack {
    /// The four starter packs exist from day one, but only count as "my packs" once the user
    /// has filled one from Gaston's essentials. Packs the user created or added always count.
    var isChosen: Bool {
        guard PackCatalog.starters.contains(where: { $0.key == key }) else { return true }
        return GastonPack.essentials.contains { $0.into == key && GastonPack.added.contains($0.key) }
    }
}
