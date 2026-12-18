import SwiftUI

/// News topics (stored with their English label by the writer; see news/WRITING.md).
enum Topic: String, CaseIterable, Identifiable, Hashable {
    case politics = "Politics"
    case world = "World"
    case economy = "Economy"
    case society = "Society"
    case environment = "Environment & nature"
    case science = "Science"
    case tech = "Tech"
    case health = "Health"
    case sport = "Sports"
    case culture = "Culture"
    case art = "Art & design"
    case everyday = "Everyday life"
    case offbeat = "Offbeat"

    var id: String { rawValue }
    var label: String { rawValue }

    init?(label: String) {
        // older drafts used "Sport"
        self.init(rawValue: label == "Sport" ? "Sports" : label)
    }

    /// topic/<name>/icon and topic/<name>/bg variables.
    var colors: (icon: Color, bg: Color) {
        switch self {
        case .politics: (Color(hex: 0x19339E), Color(hex: 0xDEE7FF))
        case .world: (Color(hex: 0x0F6E66), Color(hex: 0xD3F2EC))
        case .economy: (Color(hex: 0x7A5300), Color(hex: 0xFFF0C7))
        case .society: (Color(hex: 0x6A3BC2), Color(hex: 0xECE4FF))
        case .environment: (Color(hex: 0x1E7A3E), Color(hex: 0xDCF4E2))
        case .science: (Color(hex: 0x0B6FA8), Color(hex: 0xDCEFFB))
        case .tech: (Color(hex: 0x3F4A8A), Color(hex: 0xE4E7F6))
        case .health: (Color(hex: 0xC0283A), Color(hex: 0xFFE1E4))
        case .sport: (Color(hex: 0xB4490F), Color(hex: 0xFFE8D6))
        case .culture: (Color(hex: 0xA12C8E), Color(hex: 0xFBE3F5))
        case .art: (Color(hex: 0xC2366F), Color(hex: 0xFFE0EE))
        case .everyday: (Color(hex: 0x6B5A3A), Color(hex: 0xF2EBDD))
        case .offbeat: (Color(hex: 0x5E7A00), Color(hex: 0xEDF6CC))
        }
    }

    var icon: String {
        switch self {
        case .politics: "topic-politics"
        case .world: "topic-world"
        case .economy: "topic-economy"
        case .society: "topic-society"
        case .environment: "topic-environment"
        case .science: "topic-science"
        case .tech: "topic-tech"
        case .health: "topic-health"
        case .sport: "topic-sport"
        case .culture: "topic-culture"
        case .art: "topic-art"
        case .everyday: "topic-everyday"
        case .offbeat: "topic-offbeat"
        }
    }
}

/// 40×40 tile, radius sm, topic bg with the topic icon.
struct TopicTile: View {
    let topic: Topic

    var body: some View {
        Icon(name: topic.icon)
            .foregroundStyle(topic.colors.icon)
            .frame(width: 40, height: 40)
            .background(topic.colors.bg, in: RoundedRectangle(cornerRadius: Radius.sm))
    }
}
