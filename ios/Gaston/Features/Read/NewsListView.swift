import SwiftUI

// Placeholder layout: replaced by the Figma Read screens.
struct NewsListView: View {
    @State var store: NewsStore

    var body: some View {
        NavigationStack {
            List {
                if let message = store.errorMessage {
                    Text(message).foregroundStyle(.secondary)
                }
                ForEach(store.days, id: \.date) { day in
                    Section(day.date) {
                        ForEach(day.articles) { article in
                            NavigationLink(value: article) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(article.topic).font(.footnote).foregroundStyle(.secondary)
                                    Text(article.title).font(.headline)
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("News")
            .navigationDestination(for: Article.self) { ArticleView(article: $0) }
            .refreshable { await store.load() }
            .task { await store.load() }
        }
    }
}
