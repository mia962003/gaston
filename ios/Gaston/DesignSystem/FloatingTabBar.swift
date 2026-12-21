import SwiftUI

enum AppTab: CaseIterable, Hashable {
    case home, read, words, cards, profile

    var title: String {
        switch self {
        case .home: "Home"
        case .read: "Read"
        case .words: "Words"
        case .cards: "Cards"
        case .profile: "Profile"
        }
    }

    var icon: String {
        switch self {
        case .home: "tab-home"
        case .read: "tab-read"
        case .words: "tab-words"
        case .cards: "tab-cards"
        case .profile: "tab-profile"
        }
    }
}

/// Floating glass tab bar ("nav · Accueil" in Figma): 20pt from the sides, 24pt from the bottom.
struct FloatingTabBar: View {
    @Binding var selection: AppTab
    var cardsBadge: Int = 0

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                item(tab)
            }
        }
        .background(alignment: .leading) {
            // the white pill slides to the selected tab (gaston-gui: .38s, ease .32,.72,0,1)
            GeometryReader { g in
                let w = g.size.width / CGFloat(AppTab.allCases.count)
                let i = CGFloat(AppTab.allCases.firstIndex(of: selection) ?? 0)
                Capsule()
                    .fill(Color.white.opacity(0.75))
                    .shadow(color: Color(hex: 0x19339E, opacity: 0.12), radius: 0.75, x: 0, y: 1)
                    .frame(width: w)
                    .offset(x: w * i)
                    .animation(.timingCurve(0.32, 0.72, 0, 1, duration: 0.38), value: selection)
            }
        }
        .padding(5)
        .background {
            RoundedRectangle(cornerRadius: Radius.sheet)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: Radius.sheet).fill(Color.white.opacity(0.58)))
        }
        .overlay(RoundedRectangle(cornerRadius: Radius.sheet).strokeBorder(Color.white.opacity(0.55), lineWidth: 1))
        .overlay(alignment: .top) {
            // inset highlight along the top edge
            RoundedRectangle(cornerRadius: Radius.sheet)
                .strokeBorder(Color.white.opacity(0.95), lineWidth: 1)
                .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.08)))
        }
        .compositingGroup()
        .shadow(color: Color(hex: 0x19339E, opacity: 0.14), radius: 7.5, x: 0, y: 10)
        .padding(.horizontal, 20)
        .padding(.bottom, 18) // gaston-gui: 14 pt + (home-indicator inset − 30)
    }

    private func item(_ tab: AppTab) -> some View {
        let isOn = tab == selection
        return Button {
            selection = tab // tabs switch at once; only the pill slides
        } label: {
            VStack(spacing: 1.62) {
                Icon(name: tab.icon, size: 21)
                Text(tab.title).textRole(isOn ? .tabLabelSelected : .tabLabel)
            }
            .foregroundStyle(isOn ? Palette.textLink : Palette.textSecondary)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .overlay(alignment: .topLeading) {
                if tab == .cards, cardsBadge > 0 {
                    Text("\(cardsBadge)")
                        .font(.custom(OnestWeight.bold.rawValue, size: 10, relativeTo: .caption2))
                        .foregroundStyle(Palette.textOnCta)
                        .padding(.horizontal, 5)
                        .frame(height: 17)
                        .background(Palette.statusBadge, in: Capsule())
                        .offset(x: 41.41, y: 3)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
