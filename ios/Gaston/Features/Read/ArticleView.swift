import SwiftUI

/// News - Article. The photo (Unsplash, picked on the review page) is optional
/// and always credited, as Unsplash requires.
struct ArticleView: View {
    let article: Article
    @Environment(\.dismiss) private var dismiss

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
                    Text(article.standfirst).textRole(.articleBody)
                    ForEach(Array(article.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                        Text(paragraph).textRole(.articleBody)
                    }
                }
                .foregroundStyle(Palette.textPrimary)
                .textSelection(.enabled)
            }
            .padding(.horizontal, 20)
            .padding(.top, Layout.pageTop)
            .padding(.bottom, 108)
        }
        .scrollIndicators(.hidden)
        .background(DecorBackground())
        .toolbar(.hidden, for: .navigationBar)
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
