import SwiftUI
import SwiftData

enum ReadSection: Hashable { case posts, news }

enum ReadRoute: Hashable { case thread(Post), manageAccounts, mutedWords }

/// Read tab: Posts / News switch, one-time hint, then the selected feed.
struct ReadView: View {
    @State var store: NewsStore
    @State private var posts = PostsStore(useSampleData: ScreenshotMode.isActive)
    @State private var section: ReadSection = ScreenshotMode.screen?.hasPrefix("posts") == true ? .posts : (ScreenshotMode.isActive ? .news : .posts)
    @AppStorage("hint.pressAndHold.dismissed") private var hintDismissed = false
    @State private var path = NavigationPath()
    @State private var picker = WordPicker()
    @State private var postSheet: PostSheet?
    @State private var toast: ToastMessage?
    @State private var settings = ProfileModel()
    @Environment(AppChrome.self) private var chrome
    @Query private var words: [SavedWord]
    @State private var showFilters = ScreenshotMode.screen == "filters"
    @AppStorage("news.hiddenTopics") private var hiddenTopicsRaw = ScreenshotMode.screen == "filters" ? "Tech,Sport,Offbeat" : ""

    private var hiddenTopics: Set<Topic> {
        Set(hiddenTopicsRaw.split(separator: ",").compactMap { Topic(label: String($0)) })
    }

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
                        case .news: NewsFeed(store: store, hiddenTopics: hiddenTopics) { showFilters = true }
                        case .posts:
                            PostsFeed(store: posts, picker: picker,
                                      onFilter: { postSheet = .filters },
                                      onMore: { postSheet = .more($0) },
                                      onOpen: { path.append(ReadRoute.thread($0)) },
                                      onResetFilters: resetPostFilters,
                                      onManageAccounts: { path.append(ReadRoute.manageAccounts) })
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
            .navigationDestination(for: Article.self) { ArticleView(article: $0) }
            .navigationDestination(for: ReadRoute.self) { route in
                switch route {
                case .thread(let post): PostThreadView(post: post) { postSheet = .more($0) }
                case .manageAccounts: ManageAccountsView()
                case .mutedWords: MutedWordsView()
                }
            }
            .task {
                if store.articles.isEmpty { await store.refresh() }
                if posts.posts.isEmpty { await posts.refresh() }
            }
            .refreshable { await refreshSection() }
            .sheet(isPresented: $showFilters) {
                FiltersSheet(hidden: hiddenTopics) { newHidden in
                    hiddenTopicsRaw = Topic.allCases.filter { newHidden.contains($0) }.map(\.label).joined(separator: ",")
                }
            }
        }
        .wordLookup(picker: picker, toast: $toast)
        .sheet(item: $postSheet) { sheet in postSheetView(sheet) }
        .toast($toast)
        .toast($settings.toast)
        .environment(settings)
        .onChange(of: path.count) { chrome.hideTabBar = path.count > 0 }
        .onAppear(perform: applyPostsScreenshot)
        .onAppear { KnownWords.update(studied: words) }
    }

    private func refreshSection() async {
        if section == .posts { await posts.refresh() } else { await store.refresh() }
    }

    private func resetPostFilters() {
        UserDefaults.standard.set(PostSort.level.rawValue, forKey: "posts.sort")
        UserDefaults.standard.set(true, forKey: "posts.hidePolitics")
        MutedWords.all = []
    }

    @ViewBuilder private func postSheetView(_ sheet: PostSheet) -> some View {
        switch sheet {
        case .more(let post):
            PostMoreSheet(post: post, onStop: { swap(to: .stop(post)) }, onReport: { swap(to: .report(post)) })
        case .report(let post):
            ReportPostSheet(post: post) { swap(to: .reported(post)) }
        case .reported(let post):
            ConfirmSheet(icon: "icon-flag", iconTint: Palette.statusError, iconBackground: Palette.statusErrorBg,
                         title: "Merci, report received",
                         message: "Our team will review this post and account within 48 hours.",
                         primaryTitle: "Done", primaryStyle: .primary,
                         secondaryTitle: "Also stop seeing @\(post.author.handle)",
                         onPrimary: { postSheet = nil }, onSecondary: { hide(post) }, onClose: { postSheet = nil })
        case .stop(let post):
            ConfirmSheet(icon: "icon-user-round-minus", iconTint: Palette.borderFocus, iconBackground: Palette.surfaceSelected,
                         title: "Stop seeing @\(post.author.handle)?",
                         message: "You won’t see posts from this account again, unless you add it back manually.",
                         primaryTitle: "Yes, remove this account", primaryStyle: .primary, secondaryTitle: "Cancel",
                         onPrimary: { hide(post) }, onSecondary: { postSheet = nil }, onClose: { postSheet = nil })
        case .filters:
            PostsFiltersSheet(onMutedWords: { postSheet = nil; path.append(ReadRoute.mutedWords) },
                              onManageAccounts: { postSheet = nil; path.append(ReadRoute.manageAccounts) },
                              accountCount: Set(posts.posts.map(\.author.did)).count)
        }
    }

    /// One sheet replaces another once the first is gone.
    private func swap(to next: PostSheet) {
        postSheet = nil
        Task { try? await Task.sleep(for: .milliseconds(350)); postSheet = next }
    }

    private func hide(_ post: Post) {
        postSheet = nil
        withAnimation(.snappy) { HiddenAccounts.hide(post.author) }
        toast = ToastMessage(text: "You won’t see posts from @\(post.author.handle) anymore.")
        if path.count > 0 { path.removeLast(path.count) }
    }

    private func applyPostsScreenshot() {
        guard let s = ScreenshotMode.screen, s.hasPrefix("posts"), let first = posts.posts.first else { return }
        switch s {
        case "posts-thread": path.append(ReadRoute.thread(first))
        case "posts-more": postSheet = .more(first)
        case "posts-report", "posts-report-other": postSheet = .report(first)
        case "posts-reported": postSheet = .reported(first)
        case "posts-stop": postSheet = .stop(first)
        case "posts-filters": postSheet = .filters
        case "posts-manage":
            for p in posts.posts.prefix(2) { HiddenAccounts.hide(p.author) }
            path.append(ReadRoute.manageAccounts)
        default: break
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
                Task { await refreshSection() }
            }
        }
    }
}

private struct NewsFeed: View {
    let store: NewsStore
    let hiddenTopics: Set<Topic>
    let onFilter: () -> Void

    @AppStorage(MutedWords.key) private var muted = ""

    private var visible: [Article] {
        let mutedWords = MutedWords.list(muted)
        return store.articles.filter { article in
            if MutedWords.hides(article.title + " " + article.standfirst + " " + article.body, muted: mutedWords) { return false }
            guard let topic = Topic(label: article.topic) else { return true }
            return !hiddenTopics.contains(topic)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(countLabel).textRole(.bodyMedium).foregroundStyle(Palette.textTertiary)
                Spacer()
                Button(action: onFilter) {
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

            ForEach(visible) { article in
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
        let today = visible.filter { $0.date == ParisDate.today }.count
        return switch today {
        case 0: "No new articles yet today"
        case 1: "1 article today"
        default: "\(today) articles today"
        }
    }
}

struct NewsCard: View {
    let article: Article
    private var topic: Topic? { Topic(label: article.topic) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                HStack(spacing: 12) {
                    if let topic {
                        TopicTile(topic: topic)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(article.topic).textRole(.topicLabel).foregroundStyle(topic?.colors.icon ?? Palette.textPrimary)
                        Text(ParisDate.label(for: article.date)).textRole(.cardMeta).foregroundStyle(Palette.textSecondary)
                    }
                }
                Spacer()
                Icon(name: "icon-more", size: 26).foregroundStyle(Palette.textSecondary)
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
                if let known = article.known {
                    Tag(text: "\(known)% known", style: .known)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
        .contentShape(RoundedRectangle(cornerRadius: Radius.lg))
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
