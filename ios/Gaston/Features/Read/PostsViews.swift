import SwiftUI
import SwiftData

// MARK: - Feed

/// Read > Posts: count and filter, the posts, then "Load more posts".
struct PostsFeed: View {
    let store: PostsStore
    let picker: WordPicker
    let onFilter: () -> Void
    let onMore: (Post) -> Void
    let onOpen: (Post) -> Void
    let onResetFilters: () -> Void
    let onManageAccounts: () -> Void

    @AppStorage(MutedWords.key) private var muted = ""
    @AppStorage(HiddenAccounts.key) private var hiddenRaw = ""
    @AppStorage("posts.sort") private var sort: PostSort = .level
    @AppStorage("posts.hidePolitics") private var hidePolitics = true

    private var hiddenDids: Set<String> { Set(HiddenAccounts.all(hiddenRaw).map(\.did)) }

    private var visible: [Post] {
        let mutedWords = MutedWords.list(muted)
        let list = store.posts.filter { p in
            !hiddenDids.contains(p.author.did) && !(hidePolitics && p.political) && !MutedWords.hides(p.text, muted: mutedWords)
        }
        guard sort == .level else { return list }
        // closest to 90% known first; posts without a score keep their order after
        return list.enumerated().sorted { a, b in
            let ka = a.element.knownPercent.map { abs($0 - 90) } ?? 1000
            let kb = b.element.knownPercent.map { abs($0 - 90) } ?? 1000
            return ka == kb ? a.offset < b.offset : ka < kb
        }.map(\.element)
    }

    private var filtersOn: Int { (sort == .newest ? 1 : 0) + (hidePolitics ? 0 : 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if store.offline && store.posts.isEmpty {
                countRow(count: 0)
                FeedEmptyState(icon: "icon-wifi-off", title: "No internet connection",
                               message: "You need to be connected to read posts and news. You can still study your cards.",
                               button: "Refresh") { Task { await store.refresh() } }
            } else if !store.posts.isEmpty && store.posts.allSatisfy({ hiddenDids.contains($0.author.did) }) {
                FeedEmptyState(icon: "icon-at-sign", title: "Your feed is empty",
                               message: "You've hidden every account. Bring one back and the posts return.",
                               button: "Add accounts", action: onManageAccounts)
            } else if !store.posts.isEmpty && visible.isEmpty {
                countRow(count: 0, highlighted: true)
                FeedEmptyState(icon: "icon-search-x", title: "No posts found",
                               message: "Try adjusting your filters or resetting them.",
                               button: "Reset filters", action: onResetFilters)
            } else {
                countRow(count: visible.filter { Calendar.current.isDateInToday($0.date) }.count)
                if store.failed && store.posts.isEmpty {
                    Text("Couldn't load the posts. Pull down to try again.").textRole(.bodyMedium).foregroundStyle(Palette.textTertiary)
                }
                ForEach(visible) { post in
                    PostCard(post: post, picker: picker, onMore: { onMore(post) }, onOpen: { onOpen(post) })
                }
                if store.canLoadMore && !store.posts.isEmpty {
                    OutlinePillButton(title: "Load more posts", fill: Palette.bgApp) { Task { await store.loadMore() } }
                }
            }
        }
    }

    private func countRow(count: Int, highlighted: Bool = false) -> some View {
        HStack {
            Text(count == 1 ? "1 post today" : "\(count) posts today").textRole(.bodyMedium).foregroundStyle(Palette.textTertiary)
            Spacer()
            Button(action: onFilter) {
                HStack(spacing: highlighted ? 8 : 10) {
                    Icon(name: "icon-filter", size: 20)
                    Text(filtersOn > 0 ? "Filter (\(filtersOn))" : "Filter").textRole(.linkSemibold)
                }
                .foregroundStyle(Palette.textLink)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(highlighted || filtersOn > 0 ? Palette.surfaceSelected : Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.sm))
                .overlay(RoundedRectangle(cornerRadius: Radius.sm)
                    .strokeBorder(highlighted || filtersOn > 0 ? Palette.borderFocus : Palette.borderDefault, lineWidth: highlighted || filtersOn > 0 ? 1.5 : 1))
            }
            .buttonStyle(.plain)
        }
    }
}

/// Icon in a circle, title, message and a button, centred (empty feed, offline, no results).
struct FeedEmptyState: View {
    let icon: String
    let title: String
    let message: String
    let button: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 32) {
            EmptyState(icon: icon, title: title, message: message)
            PillButton(title: button, action: action).fixedSize()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12).padding(.vertical, 48)
    }
}

// MARK: - Post card

struct PostAvatar: View {
    let author: PostAuthor
    var size: CGFloat = 40
    var body: some View {
        AsyncImage(url: author.avatar.flatMap { URL(string: $0.absoluteString.replacingOccurrences(of: "/avatar/", with: "/avatar_thumbnail/")) }) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Text(String(author.displayName.prefix(1)).uppercased())
                .font(.onest(.bold, size * 0.4)).foregroundStyle(Palette.textLink)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.surfaceSelected)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

struct PostAuthorRow: View {
    let author: PostAuthor
    let date: Date
    var isAuthor = false
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            PostAvatar(author: author)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text(author.displayName).font(.onest(.semibold, 18)).foregroundStyle(Palette.textPrimary).lineLimit(1)
                    if isAuthor {
                        Text("Author").font(.onest(.bold, 14)).foregroundStyle(Palette.textLink)
                            .padding(.horizontal, 8).frame(height: 23)
                            .background(Palette.surfaceSelected, in: RoundedRectangle(cornerRadius: Radius.tag))
                    }
                }
                HStack(spacing: 6) {
                    Text("@" + author.handle.replacingOccurrences(of: ".bsky.social", with: "")).lineLimit(1).truncationMode(.middle)
                    Circle().frame(width: 3, height: 3)
                    Text(trailing ?? Post.age(date)).lineLimit(1).layoutPriority(1)
                }
                .font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct PostCard: View {
    let post: Post
    let picker: WordPicker
    var showReplies = true
    let onMore: () -> Void
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                PostAuthorRow(author: post.author, date: post.date)
                Spacer(minLength: 8)
                Button(action: onMore) {
                    Icon(name: "icon-more", size: 26).foregroundStyle(Palette.textSecondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                        .padding(-9)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("More options")
            }
            PressableText(text: post.text, index: post.uri.hashValue, picker: picker)
            if post.knownPercent != nil || (showReplies && post.replyCount > 0) {
                HStack(spacing: 12) {
                    if let known = post.knownPercent { Tag(text: "\(known)% known", style: .known) }
                    if showReplies && post.replyCount > 0 {
                        Button(action: onOpen) {
                            Text(post.replyCount == 1 ? "1 reply" : "\(post.replyCount) replies")
                                .font(.onest(.medium, 16)).foregroundStyle(Palette.textTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
    }
}

// MARK: - Thread

struct PostThreadView: View {
    let post: Post
    let onMore: (Post) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var replies: [PostReply] = []
    @State private var loading = true
    @State private var picker = WordPicker()
    @State private var toast: ToastMessage?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageHeader(title: "Post by @" + post.author.handle.replacingOccurrences(of: ".bsky.social", with: "")) { dismiss() }
                PostCard(post: post, picker: picker, showReplies: false, onMore: { onMore(post) }, onOpen: {})
                VStack(alignment: .leading, spacing: 16) {
                    let count = max(post.replyCount, replies.count)
                    Text(count == 1 ? "1 reply" : "\(count) replies").font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary)
                    if loading {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 24)
                    } else if replies.isEmpty {
                        Text("The replies couldn’t be loaded, or they’re not in French.")
                            .font(.onest(.medium, 16)).foregroundStyle(Palette.textTertiary)
                    }
                    ForEach(replies) { reply in
                        ReplyCard(reply: reply, rootAuthor: post.author.did, picker: picker)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, Layout.pageTop)
            .padding(.bottom, 48)
        }
        .scrollIndicators(.hidden)
        .background(DecorBackground())
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden()
        .wordLookup(picker: picker, toast: $toast)
        .toast($toast)
        .task {
            if ScreenshotMode.isActive { replies = ScreenshotMode.sampleReplies(); loading = false; return }
            replies = (try? await BlueskyThread.replies(to: post.uri)) ?? []
            loading = false
        }
    }
}

/// A reply, with its own answers indented under a line from the avatar.
struct ReplyCard: View {
    let reply: PostReply
    let rootAuthor: String
    let picker: WordPicker

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            entry(reply, nested: false)
            ForEach(Array(reply.replies.prefix(3).enumerated()), id: \.element.id) { i, child in
                entry(child, nested: true)
                    .anchorPreference(key: ThreadAnchorKey.self, value: .bounds) { i == 0 ? $0 : nil }
                    .padding(.leading, 40)
            }
        }
        .overlayPreferenceValue(ThreadAnchorKey.self) { anchor in
            // the thread line: down from the first avatar, curving into the first answer
            GeometryReader { g in
                if let anchor {
                    let r = g[anchor]
                    let y = r.minY + 21.5
                    Path { p in
                        p.move(to: CGPoint(x: 20, y: 46))
                        p.addLine(to: CGPoint(x: 20, y: y - 14))
                        p.addQuadCurve(to: CGPoint(x: 34, y: y), control: CGPoint(x: 20, y: y))
                        p.addLine(to: CGPoint(x: r.minX - 4, y: y))
                    }
                    .stroke(Palette.accentHighlight, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
            }
            .allowsHitTesting(false)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
    }

    private func entry(_ r: PostReply, nested: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PostAuthorRow(author: r.author, date: r.createdAt, isAuthor: r.author.did == rootAuthor)
            PressableText(text: r.text, index: r.uri.hashValue, role: nested ? .bodyMedium : .articleBody, picker: picker)
                .padding(.leading, nested ? 0 : 52)
        }
    }
}

struct ThreadAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

// MARK: - Word lookups from any text

extension View {
    /// The word sheet for PressableText on this page, plus "Add it manually".
    func wordLookup(picker: WordPicker, toast: Binding<ToastMessage?>) -> some View {
        modifier(WordLookupHost(picker: picker, toast: toast))
    }
}

struct WordLookupHost: ViewModifier {
    @Bindable var picker: WordPicker
    @Binding var toast: ToastMessage?
    @Environment(\.modelContext) private var context
    @Query private var words: [SavedWord]
    @Query(sort: \Pack.order) private var packs: [Pack]
    @State private var manualWord: WordEditorRoute?

    func body(content: Content) -> some View {
        content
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
    }
}

// MARK: - Sheets

enum PostSheet: Identifiable {
    case more(Post), report(Post), reported(Post), stop(Post), filters
    var id: String {
        switch self {
        case .more(let p): "more-" + p.uri
        case .report(let p): "report-" + p.uri
        case .reported(let p): "reported-" + p.uri
        case .stop(let p): "stop-" + p.uri
        case .filters: "filters"
        }
    }
}

/// "…" on a post: open on Bluesky, stop showing the account, report.
struct PostMoreSheet: View {
    let post: Post
    let onStop: () -> Void
    let onReport: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        FittedSheet {
            VStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 0) {
                    SheetTopBar { dismiss() }
                    PostAuthorRow(author: post.author, date: post.date, trailing: "post from Bluesky")
                }
                VStack(spacing: 16) {
                    VStack(spacing: 8) {
                        row("icon-external-link", "Open on Bluesky") { if let u = post.webURL { openURL(u) } }
                        ListDivider()
                        row("icon-user-round-minus", "Stop showing this account", action: onStop)
                        ListDivider()
                        row("icon-flag", "Report this post", danger: true, action: onReport)
                    }
                    Button("Cancel") { dismiss() }
                        .font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary)
                        .underline()
                        .buttonStyle(.plain)
                }
            }
        }
    }

    private func row(_ icon: String, _ title: String, danger: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Icon(name: icon, size: 18).foregroundStyle(danger ? Palette.statusError : Palette.borderFocus)
                    .frame(width: 36, height: 36)
                    .background(danger ? Palette.statusErrorBg : Palette.surfaceSelected, in: Circle())
                Text(title).font(.onest(.semibold, 16)).foregroundStyle(danger ? Palette.statusError : Palette.textLink)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// "Report this post": a reason, and a note for "Other".
struct ReportPostSheet: View {
    let post: Post
    let onSent: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var reason: String? = ScreenshotMode.screen == "posts-report-other" ? "other" : ScreenshotMode.screen == "posts-report" ? "spam" : nil
    @State private var note = ScreenshotMode.screen == "posts-report-other" ? "She keeps posting the same link under every post ..." : ""
    @State private var sending = false
    @State private var failed = false
    @FocusState private var focused: Bool

    static let reasons: [(String, String)] = [("spam", "Spam"), ("scam", "Scam or fraud"), ("harassment", "Harassment or bullying"),
                                              ("hate", "Hate or violence"), ("sexual", "Sexual content"), ("other", "Other")]

    var body: some View {
        VStack(spacing: 32) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 16) {
                        SheetTopBar { dismiss() }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Report this post").textRole(.sheetTitle).foregroundStyle(Palette.textPrimary)
                            Text("This report will go to our team at Gaston, not Bluesky. @\(post.author.handle) won’t find out about it.")
                                .textRole(.wordMeta).foregroundStyle(Palette.textSecondary)
                        }
                    }
                    VStack(spacing: 8) {
                        ForEach(Array(Self.reasons.enumerated()), id: \.offset) { i, r in
                            if i > 0 { ListDivider() }
                            Button { reason = r.0; if r.0 == "other" { focused = true } } label: {
                                HStack(spacing: 24) {
                                    Text(r.1).font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                                    Spacer()
                                    ZStack {
                                        if reason == r.0 {
                                            Circle().fill(Palette.accentDefault)
                                            Icon(name: "icon-check-bold", size: 15).foregroundStyle(Palette.textOnCta)
                                        } else {
                                            Circle().strokeBorder(Palette.borderStrong, lineWidth: 2)
                                        }
                                    }
                                    .frame(width: 24, height: 24)
                                }
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        if reason == "other" {
                            TextField("", text: $note, prompt: Text("Tell us what’s wrong").foregroundStyle(Palette.textTertiary), axis: .vertical)
                                .font(.onest(.medium, 18)).foregroundStyle(Palette.textPrimary)
                                .lineLimit(2...6)
                                .focused($focused)
                                .padding(12)
                                .focusRing(focused || ScreenshotMode.screen == "posts-report-other", radius: Radius.lg)
                        }
                    }
                    if failed {
                        Text("The report couldn’t be sent. Check your connection and try again.")
                            .font(.onest(.semibold, 14)).foregroundStyle(Palette.statusError)
                    }
                }
            }
            .scrollIndicators(.hidden)
            PillButton(title: sending ? "Sending…" : "Send report", style: reason == nil || sending ? .disabled : .primary, action: send)
        }
        .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 16)
        .background(Palette.surfaceDefault)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(40)
    }

    private func send() {
        guard let reason, !sending else { return }
        sending = true
        failed = false
        Task {
            do {
                try await APIClient.live.send(APIClient.PostReport(uri: post.uri, did: post.author.did, handle: post.author.handle,
                                                                   reason: reason, note: note.isEmpty ? nil : note))
                onSent()
            } catch {
                failed = true
            }
            sending = false
        }
    }
}

// MARK: - Filters

struct PostsFiltersSheet: View {
    let onMutedWords: () -> Void
    let onManageAccounts: () -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("posts.sort") private var savedSort: PostSort = .level
    @AppStorage("posts.hidePolitics") private var savedHidePolitics = true
    @AppStorage(MutedWords.key) private var muted = ""
    @AppStorage(HiddenAccounts.key) private var hiddenRaw = ""
    @State private var sort: PostSort = .level
    @State private var hidePolitics = true
    let accountCount: Int

    private var changes: Int { (sort == .newest ? 1 : 0) + (hidePolitics ? 1 : 0) }

    var body: some View {
        VStack(spacing: 32) {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    VStack(alignment: .leading, spacing: 16) {
                        Capsule().fill(Palette.borderGrabber).frame(width: 50, height: 4).frame(maxWidth: .infinity).padding(.top, -12)
                        SheetTopBar { dismiss() }
                        HStack(alignment: .lastTextBaseline) {
                            Text("Filter posts").textRole(.sheetTitle).foregroundStyle(Palette.textPrimary)
                            Spacer()
                            Button("Reset") { sort = .level; hidePolitics = true }
                                .font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary)
                                .underline().buttonStyle(.plain)
                        }
                    }
                    section("Sort by") {
                        radio("Best for my level", sort == .level) { sort = .level }
                        radio("Newest", sort == .newest) { sort = .newest }
                    }
                    Rectangle().fill(Palette.borderDefault).frame(height: 1.5)
                    section("Hide") {
                        Button { withAnimation(.snappy(duration: 0.2)) { hidePolitics.toggle() } } label: {
                            HStack {
                                Text("Political topics").textRole(.rowLabel).foregroundStyle(Palette.labelPrimary)
                                Spacer()
                                GastonSwitch(isOn: hidePolitics)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        link("Muted words", MutedWords.list(muted).count, action: onMutedWords)
                    }
                    Rectangle().fill(Palette.borderDefault).frame(height: 1.5)
                    section("Your feed") {
                        link("Manage accounts", max(0, accountCount - HiddenAccounts.all(hiddenRaw).count), action: onManageAccounts)
                    }
                }
                .padding(.top, 20)
            }
            .scrollIndicators(.hidden)
            PillButton(title: changes > 0 ? "Apply filters (\(changes))" : "Apply filters") {
                savedSort = sort
                savedHidePolitics = hidePolitics
                dismiss()
            }
        }
        .padding(.horizontal, 24).padding(.bottom, 16)
        .background(Palette.surfaceDefault)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(40)
        .onAppear { sort = savedSort; hidePolitics = savedHidePolitics }
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).textRole(.sectionTitle).foregroundStyle(Palette.textLink)
            VStack(spacing: 20) { content() }
        }
    }

    private func radio(_ title: String, _ on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).textRole(.rowLabel).foregroundStyle(Palette.labelPrimary)
                Spacer()
                RadioButton(isOn: on)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func link(_ title: String, _ count: Int, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).textRole(.rowLabel).foregroundStyle(Palette.labelPrimary)
                Spacer()
                HStack(spacing: 4) {
                    Text("\(count)").font(.onest(.semibold, 14)).foregroundStyle(Palette.textTertiary)
                    Icon(name: "icon-chevron-right", size: 20).foregroundStyle(Palette.textTertiary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Manage accounts

/// Accounts the user stopped seeing, with a way to bring each one back.
struct ManageAccountsView: View {
    @AppStorage(HiddenAccounts.key) private var hiddenRaw = ""
    @Environment(ProfileModel.self) private var model

    var body: some View {
        SettingsPage(title: "Manage accounts") {
            let hidden = HiddenAccounts.all(hiddenRaw)
            if hidden.isEmpty {
                EmptyState(icon: "icon-at-sign", title: "No hidden accounts",
                           message: "Accounts you stop seeing from a post’s “…” menu show up here, so you can bring them back.")
                    .padding(.horizontal, 12).padding(.vertical, 32)
            } else {
                SettingsSection(title: hidden.count == 1 ? "1 hidden account" : "\(hidden.count) hidden accounts",
                                note: "Posts from these accounts don’t show in your feed.") {
                    ForEach(Array(hidden.enumerated()), id: \.element.did) { i, a in
                        if i > 0 { ListDivider() }
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(a.name).font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                                Text("@" + a.handle).font(.onest(.medium, 14)).foregroundStyle(Palette.textTertiary)
                            }
                            Spacer()
                            Button {
                                withAnimation(.snappy) { HiddenAccounts.show(a.did) }
                                model.say("You’ll see posts from @\(a.handle) again.")
                            } label: {
                                Text("Show again").font(.onest(.bold, 14)).foregroundStyle(Palette.textLink)
                                    .padding(.horizontal, 12).frame(height: 36)
                                    .background(Palette.surfaceSelected, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 8)
                    }
                }
            }
        }
    }
}
