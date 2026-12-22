import SwiftUI

/// A white speech bubble. The tail points left (towards Gaston beside it) or down (Gaston below).
struct SpeechBubble<Content: View>: View {
    enum Tail { case left, down, none }
    var tail: Tail = .left
    var radius: CGFloat = Radius.lg
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(16)
            .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: radius))
            .background(alignment: tail == .down ? .bottom : .leading) {
                switch tail {
                case .left:
                    BubbleTail().fill(Palette.surfaceDefault).frame(width: 30, height: 15)
                        .rotationEffect(.degrees(90)).offset(x: -15, y: 12)
                case .down:
                    BubbleTail().fill(Palette.surfaceDefault).frame(width: 35, height: 17).offset(y: 16)
                case .none:
                    EmptyView()
                }
            }
    }
}

/// Gaston's head on the left, talking (onboarding steps, login, paywalls).
struct GastonSays: View {
    let text: String
    var body: some View {
        HStack(spacing: 24) {
            Image("mascot-home").resizable().scaledToFit().frame(width: 105, height: 96)
                .accessibilityHidden(true)
            SpeechBubble(tail: .left) {
                Text(text).font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The scattered blue dashes and two soft circles behind onboarding, login and paywall screens.
struct ConfettiBackground: View {
    var circles: Color = Palette.surfaceSelected
    var dashes = true
    var body: some View {
        GeometryReader { g in
            ZStack {
                Palette.bgApp
                Circle().fill(circles).frame(width: 311, height: 311).position(x: 70, y: 118)
                Circle().fill(circles).frame(width: 310, height: 310).position(x: g.size.width - 48, y: 574)
                if dashes { ForEach(Array(Self.marks.enumerated()), id: \.offset) { _, d in
                    Capsule().fill(Palette.ctaPrimaryBg).frame(width: d.w, height: 6)
                        .rotationEffect(.degrees(d.r))
                        .position(x: d.x * g.size.width, y: d.y)
                } }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private static let marks: [(x: Double, y: Double, w: CGFloat, r: Double)] = [
        (0.85, 160, 19, -67), (0.15, 72, 23, -24), (0.30, 170, 15, -142), (0.81, 345, 15, -106), (0.15, 510, 15, -76),
    ]
}
