import SwiftUI

// Placeholder layout: replaced by the Figma article screen.
struct ArticleView: View {
    let article: Article

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(article.topic).font(.footnote).foregroundStyle(.secondary)
                Text(article.title).font(.title).bold()
                Text(article.standfirst).font(.headline)
                ForEach(article.paragraphs, id: \.self) { Text($0) }
                Text("Sources: " + article.sources.map(\.outlet).joined(separator: " · "))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
