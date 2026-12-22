import SwiftUI

/// First-time tips: shown once each, until Profile > "Show tips again".
enum Tips {
    static let cardsGuide = "tips.cardsGuide"
    static let firstReview = "tips.firstReview"
    static let readPress = "hint.pressAndHold.dismissed"      // the Read banner ("Press and hold…")

    static func seen(_ key: String) -> Bool {
        if let s = ScreenshotMode.screen { return !s.contains("tip") }
        return UserDefaults.standard.bool(forKey: key)
    }
    static func markSeen(_ key: String) { UserDefaults.standard.set(true, forKey: key) }
    static func reset() { for k in [cardsGuide, firstReview, readPress] { UserDefaults.standard.removeObject(forKey: k) } }
}

/// Frames of the things a guide points at.
struct TipTargets: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    func tipTarget(_ id: String) -> some View {
        anchorPreference(key: TipTargets.self, value: .bounds) { [id: $0] }
    }
}

/// A step of a guide: what it points at and what it says.
struct GuideStep: Equatable {
    let target: String
    let title: String
    let text: String
}

/// Darkens the screen around one target, with a card that explains it.
struct GuideOverlay: View {
    let steps: [GuideStep]
    let anchors: [String: Anchor<CGRect>]
    @Binding var index: Int
    let onStep: (GuideStep) -> Void
    let onFinish: () -> Void

    var body: some View {
        GeometryReader { g in
            if index < steps.count, let anchor = anchors[steps[index].target] {
                let step = steps[index]
                let r = g[anchor].insetBy(dx: -8, dy: -10)
                let below = r.midY < g.size.height / 2
                ZStack(alignment: below ? .top : .bottom) {
                    Path { p in
                        p.addRect(CGRect(origin: .zero, size: g.size).insetBy(dx: -200, dy: -200))
                        p.addRoundedRect(in: r, cornerSize: CGSize(width: Radius.lg, height: Radius.lg))
                    }
                    .fill(Color.black.opacity(0.3), style: FillStyle(eoFill: true))
                    .contentShape(Rectangle())
                    .onTapGesture {}
                    card(step)
                        .frame(width: min(g.size.width - 40, 350))
                        .padding(.top, below ? r.maxY + 10 : 0)
                        .padding(.bottom, below ? 0 : g.size.height - r.minY + 10)
                }
                .frame(width: g.size.width, height: g.size.height)
                .ignoresSafeArea()
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.25), value: index)
                .onAppear { onStep(step) }
                .onChange(of: index) { _, i in if i < steps.count { onStep(steps[i]) } }
            }
        }
        .ignoresSafeArea()
    }

    private func card(_ step: GuideStep) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("\(index + 1)/\(steps.count)").font(.onest(.semibold, 14)).foregroundStyle(Palette.textSecondary)
                    Text(step.title).font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                    Spacer(minLength: 0)
                    Button(action: onFinish) { Icon(name: "icon-x", size: 24).foregroundStyle(Palette.textSecondary) }
                        .buttonStyle(.plain).accessibilityLabel("Close tips")
                }
                Text(step.text).font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 16) {
                if index > 0 {
                    SmallPill(title: "Back", outline: true) { index -= 1 }
                }
                SmallPill(title: index == steps.count - 1 ? "Finish" : "Continue", outline: false) {
                    if index == steps.count - 1 { onFinish() } else { index += 1 }
                }
            }
        }
        .padding(16)
        .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

/// 44pt pill used in the guide card.
struct SmallPill: View {
    let title: String
    let outline: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.onest(.bold, 16))
                .foregroundStyle(outline ? Palette.textLink : Palette.textOnCta)
                .frame(maxWidth: .infinity).frame(height: 44)
                .background(outline ? Color.clear : Palette.ctaPrimaryBg, in: Capsule())
                .overlay { if outline { Capsule().strokeBorder(Palette.borderFocus, lineWidth: 2) } }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Gaston at the bottom of the first review, explaining the card and the buttons.
struct ReviewTip: View {
    let flipped: Bool
    var body: some View {
        HStack(alignment: .center, spacing: 24) {
            Image("mascot-home").resizable().scaledToFit().frame(width: 77, height: 70).accessibilityHidden(true)
            SpeechBubble(tail: .left) {
                Text(flipped ? "How hard did that feel? Your answer determines how long it takes until you see it again."
                             : "Your first review. Try to remember what it means, then tap the card.")
                    .font(.onest(.medium, 16)).foregroundStyle(Palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 10)
        .transition(.opacity)
        .accessibilityElement(children: .combine)
    }
}
