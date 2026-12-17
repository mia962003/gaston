import SwiftUI

/// Bottom sheet for one saved word: audio, tags, meanings, example, Delete / Edit.
struct WordSheet: View {
    let word: SavedWord
    let onDelete: () -> Void
    let onEdit: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 0) {
                        SheetTopBar { dismiss() }
                        VStack(alignment: .leading, spacing: 16) {
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(spacing: 12) {
                                    Text(word.term).textRole(.sheetWord).foregroundStyle(Palette.textPrimary)
                                    Button { Speech.shared.say(word.term) } label: {
                                        Icon(name: "icon-volume", size: 24)
                                            .foregroundStyle(Palette.textLink)
                                            .frame(width: 50, height: 50)
                                            .background(Palette.surfaceSubtle, in: Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Hear \(word.term)")
                                }
                                if !word.posLabel.isEmpty {
                                    Text(word.posLabel).textRole(.bodyMedium).foregroundStyle(Palette.textTertiary)
                                }
                            }
                            tags
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(Array(word.meanings.enumerated()), id: \.offset) { _, m in
                                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                                        Text("EN").font(.custom(OnestWeight.bold.rawValue, size: 14)).tracking(0.4)
                                            .foregroundStyle(Palette.textSecondary)
                                            .padding(.horizontal, 6).frame(height: 24)
                                            .background(Palette.surfaceChip, in: RoundedRectangle(cornerRadius: Radius.tag))
                                        Text(m.translation).textRole(.translationLarge).foregroundStyle(Palette.textPrimary)
                                    }
                                }
                            }
                        }
                    }
                    if let example = word.meanings.compactMap(\.example).first(where: { !$0.isEmpty }) {
                        Text(Self.highlight(example, word: word.matchKey))
                            .textRole(.bodyMedium)
                            .foregroundStyle(Palette.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16).padding(.vertical, 12)
                            .background(Palette.bgApp, in: RoundedRectangle(cornerRadius: Radius.lg))
                    }
                }
                HStack(spacing: 16) {
                    PillButton(title: "Delete", icon: "icon-trash", style: .destructive, action: onDelete).frame(width: 140)
                    PillButton(title: "Edit", icon: "icon-pencil", style: .outline, action: onEdit)
                }
            }
        }
    }

    private var tags: some View {
        HStack(spacing: 8) {
            switch word.progress {
            case .new: Tag(text: "New", style: .progressNew, focused: true)
            case .learning: Tag(text: "Learning", style: .progressLearning, focused: true)
            case .known: Tag(text: "Known", style: .progressKnown, focused: true)
            }
            if let pack = word.pack { Tag(text: pack.name, style: .pack, focused: true) }
            if let r = word.register { Tag(text: r.label, style: .register, focused: true) }
        }
    }

    /// The example with the word (or a form starting with its stem) in bold.
    static func highlight(_ text: String, word: String) -> AttributedString {
        var out = AttributedString(text)
        let stem = String(word.prefix(max(3, word.count - 2)))
        let folded = WordGrammar.fold(text)
        if let r = folded.range(of: WordGrammar.fold(stem)) {
            // extend to the end of the word
            var end = r.upperBound
            while end < folded.endIndex, folded[end].isLetter { end = folded.index(after: end) }
            let lower = folded.distance(from: folded.startIndex, to: r.lowerBound)
            let length = folded.distance(from: r.lowerBound, to: end)
            let start = out.index(out.startIndex, offsetByCharacters: lower)
            let stop = out.index(start, offsetByCharacters: length)
            out[start..<stop].font = .custom(OnestWeight.bold.rawValue, size: 16)
            out[start..<stop].foregroundColor = Palette.textPrimary
        }
        return out
    }
}
