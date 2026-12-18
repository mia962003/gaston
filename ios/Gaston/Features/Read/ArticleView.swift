import SwiftUI
import SwiftData

/// News - Article. The photo (Unsplash, picked on the review page) is optional
/// and always credited, as Unsplash requires.
struct ArticleView: View {
    let article: Article
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Pack.order) private var packs: [Pack]
    @Query private var words: [SavedWord]
    @State private var picker = WordPicker()
    @State private var toast: ToastMessage?
    @State private var manualWord: WordEditorRoute?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                topBar
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 8) {
                        if let topic = Topic(label: article.topic) {
                            Tag(text: topic.label, style: .topic(topic), focused: true)
                        }
                        if let known = article.knownPercent {
                            Tag(text: "\(known)% known", style: .knownOnBg, focused: true)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(article.title).textRole(.articleTitle).foregroundStyle(Palette.textPrimary)
                        Text(ParisDate.label(for: article.date)).textRole(.bodyMedium).foregroundStyle(Palette.textSecondary)
                    }
                }
                if let image = article.image {
                    ArticlePhoto(image: image)
                }
                VStack(alignment: .leading, spacing: 16) {
                    // Press and hold a word (or slide over a phrase) to look it up.
                    ForEach(Array(([article.standfirst] + article.paragraphs).enumerated()), id: \.offset) { i, paragraph in
                        PressableText(text: paragraph, index: i, picker: picker)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, Layout.pageTop)
            .padding(.bottom, 108)
        }
        .scrollIndicators(.hidden)
        .background(DecorBackground())
        .toolbar(.hidden, for: .navigationBar)
        .toast($toast)
        .sheet(item: $picker.lookup, onDismiss: { picker.clear() }) { lookup in
            WordLookupSheet(lookup: lookup,
                            onAdded: { toast = ToastMessage(text: $0) },
                            onAddManually: { text in
                                var d = WordDraft()
                                d.term = text
                                manualWord = WordEditorRoute(draft: d)
                            },
                            onFeedbackSent: { toast = ToastMessage(text: "Merci! Your feedback was sent successfully.") })
        }
        .fullScreenCover(item: $manualWord) { route in
            NavigationStack {
                WordEditorView(route: route, words: words, packs: packs) { draft in
                    toast = ToastMessage(text: WordsModel.store(draft, editing: nil, packs: packs, context: context))
                    manualWord = nil
                }
            }
        }
        .onAppear(perform: applyScreenshotState)
    }

    private func applyScreenshotState() {
        guard let screen = ScreenshotMode.screen, screen.hasPrefix("word-") else { return }
        let samples: [String: (String, String)] = [
            "word-sheet": ("cordes", "Il pleuvait des cordes."),
            "word-sheet-saved": ("cordes", "Il pleuvait des cordes."),
            "word-sheet-unknown": ("gênance", "Quelle gênance."),
            "word-sheet-meanings": ("touche", "Ne touche pas à ça, c’est chaud."),
            "word-sheet-meanings-open": ("touche", "Ne touche pas à ça, c’est chaud."),
            "word-sheet-packs": ("touche", "Ne touche pas à ça, c’est chaud."),
            "word-sheet-wrong": ("touche", "Ne touche pas à ça, c’est chaud."),
            "word-sheet-faux-ami": ("actuellement", "Chloé est actuellement en vacances à Marseille."),
            "word-sheet-slang": ("mdr", "Mdr, t’es sérieux ?"),
        ]
        if let (text, sentence) = samples[screen] {
            picker.paragraph = 0
            picker.range = 0...0
            picker.lookup = WordLookup(text: text, sentence: sentence)
        } else if screen == "word-highlight" || screen == "word-highlight-multi" {
            let tokens = PressableText.Token.split(article.standfirst)
            let target = screen == "word-highlight" ? ["coureurs"] : ["vingt", "mille", "coureurs"]
            let ids = tokens.filter { target.contains($0.text) }.map(\.id)
            if let lo = ids.min(), let hi = ids.max() {
                picker.paragraph = 0
                picker.range = lo...hi
            }
        }
    }

    private var topBar: some View {
        HStack {
            CircleIconButton(icon: "icon-chevron-left", iconSize: 30, background: Palette.bgGlass, label: "Back") {
                dismiss()
            }
            Spacer()
            Text("Gaston news").textRole(.navTitle).foregroundStyle(Palette.textPrimary)
            Spacer()
            Color.clear.frame(width: 50, height: 50)
        }
        .frame(height: 50)
    }
}

/// 200pt photo, radius lg, with the credit Unsplash requires.
private struct ArticlePhoto: View {
    let image: ArticleImage

    private var credit: AttributedString {
        var name = AttributedString(image.creditName)
        name.link = image.creditUrl
        var unsplash = AttributedString("Unsplash")
        unsplash.link = image.sourceUrl
        return AttributedString("Photo: ") + name + AttributedString(" / ") + unsplash
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AsyncImage(url: image.url) { phase in
                switch phase {
                case .success(let img): img.resizable().scaledToFill()
                default: Palette.surfaceSelected
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 200)
            .clipShape(RoundedRectangle(cornerRadius: Radius.lg))
            .accessibilityLabel(image.alt)

            Text(credit)
                .font(.custom(OnestWeight.medium.rawValue, size: 14, relativeTo: .footnote))
                .foregroundStyle(Palette.textTertiary)
                .tint(Palette.textTertiary)
        }
    }
}
