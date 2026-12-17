import SwiftUI

enum ReadSection: Hashable { case posts, news }

/// Read tab: Posts / News switch, one-time hint, then the selected feed.
struct ReadView: View {
    @State var store: NewsStore
    @State private var section: ReadSection = .news
    @AppStorage("hint.pressAndHold.dismissed") private var hintDismissed = false
    @State private var path: [Article] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    VStack(alignment: .leading, spacing: 16) {
                        PillSwitch(options: [(.posts, "Posts"), (.news, "News")], selection: $section)
                        if !hintDismissed {
                            HintBanner(text: "Press and hold a word to see its meaning and add it to your cards.") {
                                withAnimation(.spring(duration: 0.4, bounce: 0.15)) { hintDismissed = true }
                            }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                        switch section {
                        case .news: NewsFeed(store: store)
                        case .posts: PostsPlaceholder()
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 108)
            }
            .scrollIndicators(.hidden)
            .background(DecorBackground())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Article.self) { ArticleView(article: $0) }
            .task { if store.articles.isEmpty { await store.refresh() } }
            .refreshable { await store.refresh() }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Read").textRole(.pageTitle).foregroundStyle(Palette.textPrimary)
                Text("Posts and news in real French").textRole(.pageSubtitle).foregroundStyle(Palette.textTertiary)
            }
            Spacer()
            CircleIconButton(icon: "icon-refresh", label: "Refresh") {
                Task { await store.refresh() }
            }
        }
    }
}

private struct NewsFeed: View {
    let store: NewsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(countLabel).textRole(.bodyMedium).foregroundStyle(Palette.textTertiary)
                Spacer()
                Button(action: { /* TODO: News - Filters screen */ }) {
                    HStack(spacing: 10) {
                        Icon(name: "icon-filter", size: 20)
                        Text("Filter").textRole(.linkSemibold)
                    }
                    .foregroundStyle(Palette.textLink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.sm))
                    .overlay(RoundedRectangle(cornerRadius: Radius.sm).strokeBorder(Palette.borderDefault, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            if let message = store.errorMessage, store.articles.isEmpty {
                Text(message).textRole(.bodyMedium).foregroundStyle(Palette.textTertiary)
            }

            ForEach(store.articles) { article in
                NavigationLink(value: article) {
                    NewsCard(article: article)
                }
                .buttonStyle(.plain)
            }

            if store.canLoadMore, !store.articles.isEmpty {
                OutlinePillButton(title: "Load more articles", fill: Palette.bgApp) {
                    Task { await store.loadMore() }
                }
            }
        }
    }

    private var countLabel: String {
        switch store.todayCount {
        case 0: "No new articles yet today"
        case 1: "1 article today"
        default: "\(store.todayCount) articles today"
        }
    }
}

struct NewsCard: View {
    let article: Article

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                HStack(spacing: 12) {
                    GastonAvatar()
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Gaston").textRole(.cardSource).foregroundStyle(Palette.textPrimary)
                        Text(ParisDate.label(for: article.date)).textRole(.cardMeta).foregroundStyle(Palette.textSecondary)
                    }
                }
                Spacer()
                Icon(name: "icon-more", size: 26).foregroundStyle(Palette.textTertiary)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(article.title)
                    .textRole(.cardTitle)
                    .foregroundStyle(Palette.textPrimary)
                    .multilineTextAlignment(.leading)
                Text(article.standfirst)
                    .textRole(.cardExcerpt)
                    .foregroundStyle(Palette.textTertiary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    Tag(text: article.topic)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
        .contentShape(RoundedRectangle(cornerRadius: Radius.lg))
    }
}

/// Placeholder until the Gaston mascot avatar is exported from Figma.
struct GastonAvatar: View {
    var body: some View {
        Text("G")
            .font(.custom(OnestWeight.bold.rawValue, size: 18))
            .foregroundStyle(Palette.textLink)
            .frame(width: 40, height: 40)
            .background(Palette.surfaceSelected, in: Circle())
    }
}

private struct PostsPlaceholder: View {
    var body: some View {
        Text("Posts are coming soon.")
            .textRole(.bodyMedium)
            .foregroundStyle(Palette.textTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
    }
}
