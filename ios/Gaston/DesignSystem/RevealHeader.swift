import SwiftUI

/// Scroll state of a page's back header (from gaston-gui's RevealHeader):
/// at the top it sits in the page; scrolling down hides it once it has gone by;
/// scrolling up a little brings it back over a soft blur.
@MainActor @Observable
final class RevealState {
    enum Mode { case rest, up, away }
    var mode: Mode = .rest
    var y: CGFloat = 0
    private var last: CGFloat = 0

    func scrolled(to newY: CGFloat, height: CGFloat) {
        y = newY
        var next = mode
        if newY <= 4 { next = .rest }
        else if newY < last - 6 { next = .up }
        else if newY > last + 6 && newY > height { next = .away }
        if abs(newY - last) > 6 || newY <= 4 { last = newY }
        if next != mode { withAnimation(.easeOut(duration: 0.25)) { mode = next } }
    }
}

struct RevealHeader<Content: View>: View {
    let state: RevealState
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.horizontal, 20)
            .padding(.top, Layout.pageTop)
            .padding(.bottom, 10)
            .background(alignment: .top) {
                // bg/app at 82% over a 14 pt blur, fading out 28 pt below the header
                ZStack {
                    Rectangle().fill(.ultraThinMaterial)
                    Palette.bgApp.opacity(0.82)
                }
                .padding(.bottom, -28)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.7), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea(edges: .top)
                .opacity(state.mode == .up ? 1 : 0)
            }
            .offset(y: offset)
    }

    private var offset: CGFloat {
        switch state.mode {
        case .rest: -max(0, state.y)          // scrolls with the page
        case .up: 0
        case .away: -200
        }
    }
}
