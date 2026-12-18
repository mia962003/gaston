import SwiftUI
import UIKit

/// A word or phrase the reader pressed, with the sentence it came from.
struct WordLookup: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let sentence: String
}

/// Which words are highlighted, shared by all paragraphs of a screen.
@MainActor @Observable
final class WordPicker {
    var paragraph: Int?
    var range: ClosedRange<Int>?
    var lookup: WordLookup?
    /// The word under the finger before the hold fires: tinted light blue (gaston-gui).
    var pressing: (paragraph: Int, token: Int)?

    func clear() {
        paragraph = nil
        range = nil
        pressing = nil
    }
}

/// Paragraph whose words can be pressed and held: hold 0.38 s on a word to pick it,
/// keep holding and slide to extend to a phrase (up to 8 words), release to look it up.
struct PressableText: View {
    let text: String
    let index: Int
    var role: TextRole = .articleBody
    var color: Color = Palette.textPrimary
    let picker: WordPicker

    @State private var frames: [Int: CGRect] = [:]
    private var tokens: [Token] { Token.split(text) }
    private var space: String { "pressable-\(index)" }

    var body: some View {
        let selected = picker.paragraph == index ? picker.range : nil
        FlowLayout {
            ForEach(tokens) { t in
                let on = selected.map { t.id >= $0.lowerBound && t.id <= $0.upperBound } ?? false
                Text(t.text)
                    .textRole(role)
                    .foregroundStyle(on ? Palette.textOnCta : color)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: { frames[t.id] = $0 }
                    .layoutValue(key: TokenKind.self, value: t.isSpace ? .space : (t.isWord ? .word : .punctuation))
            }
        }
        .background(alignment: .topLeading) {
            if let selected {
                highlight(selected)
            } else if let p = picker.pressing, p.paragraph == index, let f = frames[p.token] {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Palette.accentHighlight)
                    .frame(width: f.width + 4, height: min(22, f.height))
                    .offset(x: f.minX - 2, y: f.minY + max(0, (f.height - 22) / 2))
                    .transition(.opacity.animation(.easeOut(duration: 0.35)))
            }
        }
        .coordinateSpace(.named(space))
        .gesture(PressRecognizer(onDown: { point in
            if let i = wordIndex(at: point) { withAnimation(.easeOut(duration: 0.35)) { picker.pressing = (index, i) } }
        }, onLift: {
            if picker.range == nil || picker.paragraph != index { picker.pressing = nil }
        }) { state, point in handle(state, at: point) })
        .accessibilityElement(children: .combine)
    }

    private func highlight(_ range: ClosedRange<Int>) -> some View {
        // One rounded box per line of the selection.
        let rects = range.compactMap { frames[$0] }
        let lines = Dictionary(grouping: rects) { Int($0.midY.rounded()) }.values.map { group in
            group.reduce(group[0]) { $0.union($1) }
        }
        return ZStack(alignment: .topLeading) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, r in
                let inset = max(0, (r.height - 22) / 2)
                RoundedRectangle(cornerRadius: 4)
                    .fill(Palette.accentDefault)
                    .frame(width: r.width + 4, height: r.height - inset * 2)
                    .offset(x: r.minX - 2, y: r.minY + inset)
            }
        }
    }

    private func handle(_ state: UIGestureRecognizer.State, at point: CGPoint) {
        switch state {
        case .began:
            guard let i = wordIndex(at: point) else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            picker.pressing = nil
            picker.paragraph = index
            picker.range = i...i
        case .changed:
            guard picker.paragraph == index, let start = picker.range?.lowerBound, let i = wordIndex(at: point) else { return }
            let anchor = picker.range.map { $0.lowerBound == start ? start : $0.upperBound } ?? start
            var r = min(anchor, i)...max(anchor, i)
            let words = tokens.filter { r.contains($0.id) && $0.isWord }.count
            if words > 8 { return }
            r = trimmed(r)
            if r != picker.range { UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.6) }
            picker.range = r
        case .ended:
            guard picker.paragraph == index, let r = picker.range else { return }
            let phrase = tokens.filter { r.contains($0.id) }.map(\.text).joined()
                .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            picker.lookup = WordLookup(text: phrase, sentence: Self.sentence(containing: r, in: tokens))
            // the highlight stays a moment while the sheet comes up, then goes (gaston-gui)
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                if !ScreenshotMode.isActive { picker.paragraph = nil; picker.range = nil }
            }
        case .cancelled, .failed:
            picker.clear()
        default:
            break
        }
    }

    private func trimmed(_ r: ClosedRange<Int>) -> ClosedRange<Int> {
        var lo = r.lowerBound, hi = r.upperBound
        while lo < hi, !tokens[lo].isWord { lo += 1 }
        while hi > lo, !tokens[hi].isWord { hi -= 1 }
        return lo...hi
    }

    /// The word under the finger, or the nearest word on the same line.
    private func wordIndex(at p: CGPoint) -> Int? {
        let words = tokens.filter(\.isWord)
        if let hit = words.first(where: { frames[$0.id]?.insetBy(dx: -2, dy: 0).contains(p) == true }) { return hit.id }
        let sameLine = words.filter { guard let f = frames[$0.id] else { return false }; return p.y >= f.minY && p.y <= f.maxY }
        return sameLine.min { abs((frames[$0.id]?.midX ?? 0) - p.x) < abs((frames[$1.id]?.midX ?? 0) - p.x) }?.id
    }

    private static func sentence(containing r: ClosedRange<Int>, in tokens: [Token]) -> String {
        let enders: Set<Character> = [".", "!", "?", "…"]
        var lo = r.lowerBound, hi = r.upperBound
        while lo > 0, !tokens[lo - 1].text.contains(where: enders.contains) { lo -= 1 }
        while hi < tokens.count - 1, !tokens[hi].text.contains(where: enders.contains) { hi += 1 }
        return tokens[lo...hi].map(\.text).joined().trimmingCharacters(in: .whitespaces)
    }

    struct Token: Identifiable {
        let id: Int
        let text: String
        let isWord: Bool
        var isSpace: Bool { text.allSatisfy(\.isWhitespace) }

        /// Words (letters, digits, inner hyphens) and the separators between them.
        /// A separator keeps its trailing space so lines break after punctuation.
        static func split(_ s: String) -> [Token] {
            var out: [Token] = []
            var current = ""
            var currentIsWord: Bool?
            func flush() {
                if !current.isEmpty { out.append(Token(id: out.count, text: current, isWord: currentIsWord ?? false)) }
                current = ""
            }
            let chars = Array(s)
            for (i, c) in chars.enumerated() {
                let isWordChar = c.isLetter || c.isNumber
                    || (c == "-" && i > 0 && i < chars.count - 1 && chars[i - 1].isLetter && chars[i + 1].isLetter)
                if c == " " {
                    flush()
                    out.append(Token(id: out.count, text: " ", isWord: false))
                    currentIsWord = nil
                    continue
                }
                if currentIsWord != nil && currentIsWord != isWordChar { flush() }
                currentIsWord = isWordChar
                current.append(c)
            }
            flush()
            return out
        }
    }
}

private struct TokenKind: LayoutValueKey {
    enum Kind { case word, space, punctuation }
    static let defaultValue = Kind.word
}

/// Lays words out left to right and wraps. Spaces at the start of a line take no room,
/// and punctuation stays on the line of the word before it.
struct FlowLayout: SwiftUI.Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = arrange(subviews, width: width)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(subviews, width: bounds.width) {
            for (i, x) in row.items {
                subviews[i].place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + row.y), proposal: .unspecified)
            }
        }
    }

    private struct Row { var items: [(Int, CGFloat)] = []; var y: CGFloat = 0; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        var x: CGFloat = 0
        for (i, v) in subviews.enumerated() {
            let size = v.sizeThatFits(.unspecified)
            let kind = v[TokenKind.self]
            let isSpace = kind == .space
            if x + size.width > width, x > 0, kind == .word {
                let last = rows[rows.count - 1]
                rows.append(Row(y: last.y + last.height))
                x = 0
            }
            if isSpace && x == 0 { continue }
            rows[rows.count - 1].items.append((i, x))
            x += size.width
            rows[rows.count - 1].width = max(rows[rows.count - 1].width, x)
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows
    }
}

/// UIKit long press, so the location is known and scrolling stops while a word is picked.
struct PressRecognizer: UIGestureRecognizerRepresentable {
    var onDown: (CGPoint) -> Void = { _ in }
    var onLift: () -> Void = {}
    let action: (UIGestureRecognizer.State, CGPoint) -> Void

    /// Long press that also says when the finger lands and lifts, so the word can be tinted
    /// during the hold. Moving more than 8 pt before the hold is a scroll: the tint goes.
    final class Recognizer: UILongPressGestureRecognizer {
        var onDown: (CGPoint) -> Void = { _ in }
        var onLift: () -> Void = {}
        /// The touch in the paragraph's own coordinates (set from the representable's converter).
        var local: () -> CGPoint? = { nil }
        private var start: CGPoint?
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesBegan(touches, with: event)
            if let t = touches.first, let v = view {
                start = t.location(in: v)
                if let p = local() { onDown(p) }
            }
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesMoved(touches, with: event)
            if state == .possible, let s = start, let t = touches.first, let v = view {
                let p = t.location(in: v)
                if hypot(p.x - s.x, p.y - s.y) > 8 { start = nil; onLift() }
            }
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesEnded(touches, with: event)
            onLift()
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesCancelled(touches, with: event)
            onLift()
        }
    }

    func makeUIGestureRecognizer(context: Context) -> Recognizer {
        let g = Recognizer()
        g.minimumPressDuration = 0.38
        g.allowableMovement = 8
        g.onDown = onDown
        g.onLift = onLift
        let converter = context.converter
        g.local = { converter.localLocation }
        return g
    }

    func updateUIGestureRecognizer(_ recognizer: Recognizer, context: Context) {
        recognizer.onDown = onDown
        recognizer.onLift = onLift
    }

    func handleUIGestureRecognizerAction(_ recognizer: Recognizer, context: Context) {
        action(recognizer.state, context.converter.localLocation)
    }
}
