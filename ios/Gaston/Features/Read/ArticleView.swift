import SwiftUI
import SwiftData

/// News - Article. The photo (Unsplash, picked on the review page) is optional
/// and always credited, as Unsplash requires.
struct ArticleView: View {
    let article: Article
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppChrome.self) private var chrome
    @Query(sort: \Pack.order) private var packs: [Pack]
    @Query private var words: [SavedWord]
    @State private var picker = WordPicker()
    @State private var toast: ToastMessage?
    @State private var manualWord: WordEditorRoute?
    @State private var header = RevealState()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Color.clear.frame(height: 50) // room for the header, which floats above
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 8) {
                        if let topic = Topic(label: article.topic) {
                            Tag(text: topic.label, style: .topic(topic), focused: true)
                        }
                        if let known = article.known {
                            Tag(text: "\(known)% known", style: .knownOnBg, focused: true)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        PressableText(text: article.title, index: 1000, role: .articleTitle, picker: picker)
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
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in
            header.scrolled(to: y, height: 50 + Layout.pageTop)
        }
        .overlay(alignment: .top) {
            RevealHeader(state: header) { topBar }
        }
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
                    chrome.saveNewWord(draft.term, context: context) {
                        toast = ToastMessage(text: WordsModel.store(draft, editing: nil, packs: packs, context: context))
                        manualWord = nil
                    }
                }
            }
        }
        .onAppear(perform: applyScreenshotState)
        // inner pages have no tab bar
        .onAppear { chrome.hideTabBar = true }
        .onDisappear { chrome.hideTabBar = false }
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

/// Photo in a 7:4 frame (350×200), radius lg, with the credit Unsplash requires.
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
            Palette.surfaceSelected
                .aspectRatio(7 / 4, contentMode: .fit)
                .overlay {
                    AsyncImage(url: image.url) { phase in
                        if case .success(let img) = phase {
                            CropLayout(crop: image.crop ?? ImageCrop()) { img.resizable().scaledToFill() }
                        } else {
                            Color.clear
                        }
                    }
                    .allowsHitTesting(false)
                }
                .clipShape(RoundedRectangle(cornerRadius: Radius.lg))
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isImage)
                .accessibilityLabel(image.alt)

            Text(credit)
                .font(.custom(OnestWeight.medium.rawValue, size: 14, relativeTo: .footnote))
                .foregroundStyle(Palette.textTertiary)
                .tint(Palette.textTertiary)
        }
    }
}

/// Fills the frame with the photo, then applies the crop from the review page
/// (same maths as `layout` in backend/src/admin.ts).
private struct CropLayout: SwiftUI.Layout {
    let crop: ImageCrop

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let zoomed = ProposedViewSize(width: bounds.width * crop.zoom, height: bounds.height * crop.zoom)
        for photo in subviews {
            let size = photo.sizeThatFits(zoomed)
            photo.place(
                at: CGPoint(x: bounds.minX - (size.width - bounds.width) * crop.x,
                            y: bounds.minY - (size.height - bounds.height) * crop.y),
                anchor: .topLeading, proposal: zoomed)
        }
    }
}
