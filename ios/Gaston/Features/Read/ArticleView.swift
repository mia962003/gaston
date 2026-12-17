import SwiftUI

/// News - Article. The design was drawn for single-outlet articles with a photo;
/// Gaston writes its own articles from several sources, so the photo is left out
/// and "Read more on …" becomes a list of the sources.
struct ArticleView: View {
    let article: Article
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                topBar
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 8) {
                        Tag(text: article.topic, focused: true)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(article.title).textRole(.articleTitle).foregroundStyle(Palette.textPrimary)
                        Text(ParisDate.label(for: article.date)).textRole(.bodyMedium).foregroundStyle(Palette.textSecondary)
                    }
                }
                VStack(alignment: .leading, spacing: 16) {
                    Text(article.standfirst).textRole(.articleLead)
                    ForEach(Array(article.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                        Text(paragraph).textRole(.articleBody)
                    }
                }
                .foregroundStyle(Palette.textPrimary)
                .textSelection(.enabled)
                sources
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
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
            Text("Gaston").textRole(.navTitle).foregroundStyle(Palette.textPrimary)
            Spacer()
            Color.clear.frame(width: 50, height: 50)
        }
        .frame(height: 50)
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(article.sources.count == 1 ? "Written by Gaston from 1 source" : "Written by Gaston from \(article.sources.count) sources")
                .textRole(.bodyMedium)
                .foregroundStyle(Palette.textSecondary)
            ForEach(article.sources, id: \.self) { source in
                Link(destination: source.url) {
                    HStack(spacing: 10) {
                        Icon(name: "icon-external-link", size: 20)
                        Text(source.outlet).textRole(.linkSemibold)
                    }
                    .foregroundStyle(Palette.textLink)
                }
            }
        }
        .padding(.top, 8)
    }
}
