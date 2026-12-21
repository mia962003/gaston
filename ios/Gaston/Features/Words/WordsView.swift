import SwiftUI
import SwiftData

/// My words: saved words, search (your words + Gaston's dictionary), select mode.
struct WordsView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppChrome.self) private var chrome
    @Query private var words: [SavedWord]
    @Query(sort: \Pack.order) private var packs: [Pack]
    @State private var model = WordsModel()
    @FocusState private var searchFocused: Bool

    private var searching: Bool { searchFocused || !model.query.isEmpty }
    private var visible: [SavedWord] { model.filters.apply(to: words) }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                ScrollView {
                    VStack(alignment: .leading, spacing: searching ? 32 : 16) {
                        VStack(alignment: .leading, spacing: 24) {
                            header
                            if !words.isEmpty {
                                VStack(spacing: 16) {
                                    SearchField(placeholder: "Search for a word", text: $model.query, focused: $searchFocused)
                                    if !searching { sortRow }
                                }
                            }
                        }
                        content
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, Layout.pageTop)
                    .padding(.bottom, 200)
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollIndicators(.hidden)
                bottomAction
            }
            .background(DecorBackground())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $model.editor) { route in
                WordEditorView(route: route, words: words, packs: packs) { draft in
                    model.save(draft, editing: route.editing, packs: packs, context: context)
                    model.editor = nil
                }
            }
        }
        .toast($model.toast)
        .sheet(item: $model.openWord) { word in
            WordSheet(word: word) {
                model.openWord = nil
                model.confirmDelete = [word]
            } onEdit: {
                model.openWord = nil
                model.editor = WordEditorRoute(draft: WordDraft(word: word), editing: word)
            }
        }
        .sheet(isPresented: Binding(get: { !model.confirmDelete.isEmpty }, set: { if !$0 { model.confirmDelete = [] } })) {
            let targets = model.confirmDelete
            ConfirmSheet(icon: "icon-trash", iconTint: Palette.statusError, iconBackground: Palette.statusErrorBg,
                         title: targets.count == 1 ? "Delete “\(targets.first?.matchKey ?? "")”?" : "Delete \(targets.count) words?",
                         message: "Any review progress will also disappear.\nYou’d have to add \(targets.count == 1 ? "it" : "them") again and start over.",
                         primaryTitle: "Yes, delete \(targets.count == 1 ? "it" : "them")", primaryStyle: .destructive,
                         secondaryTitle: "Cancel",
                         onPrimary: { model.confirmDelete = []; model.delete(targets, context: context) },
                         onSecondary: { model.confirmDelete = [] },
                         onClose: { model.confirmDelete = [] })
        }
        .sheet(isPresented: $model.showFilters) {
            WordsFilterSheet(filters: model.filters, packs: packs) { model.filters = $0 }
        }
        .sheet(isPresented: Binding(get: { !model.movePackFor.isEmpty }, set: { if !$0 { model.movePackFor = [] } })) {
            let targets = model.movePackFor
            ChoosePackSheet(title: targets.count == 1 ? "Move “\(targets[0].matchKey)” to a pack" : "Move \(targets.count) words to a pack",
                            selectedKey: targets.count == 1 ? targets[0].pack?.key : nil, packs: packs) { key in
                model.movePackFor = []
                model.move(targets, to: packs.first { $0.key == key }, context: context)
            }
        }
        .onChange(of: model.selecting) { chrome.hideTabBar = model.selecting }
        .onChange(of: model.editor) { chrome.hideTabBar = model.editor != nil || model.selecting }
        .onAppear(perform: applyScreenshotState)
    }

    // MARK: Header

    @ViewBuilder private var header: some View {
        if model.selecting {
            HStack(spacing: 12) {
                Button { withAnimation { model.selecting = false; model.selection.removeAll() } } label: {
                    Icon(name: "icon-x", size: 30)
                        .foregroundStyle(Palette.textSecondary)
                        .frame(width: 50, height: 50)
                        .background(Palette.bgGlass, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Stop selecting")
                Spacer()
                Text("\(model.selection.count) selected").textRole(.navTitleSmall).foregroundStyle(Palette.textPrimary)
                Spacer()
                Button(model.selection.count == visible.count ? "Deselect all" : "Select all") {
                    model.selection = model.selection.count == visible.count ? [] : Set(visible.map(\.id))
                }
                .font(.custom(OnestWeight.bold.rawValue, size: 16))
                .foregroundStyle(Palette.textLink)
                .buttonStyle(.plain)
            }
            .frame(height: 55)
        } else {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("My words").textRole(.pageTitle).foregroundStyle(Palette.textPrimary)
                    Text(words.count == 1 ? "1 word" : "\(words.count) words").textRole(.pageSubtitle).foregroundStyle(Palette.textTertiary)
                }
                Spacer()
                if !words.isEmpty {
                    Button("Select") { withAnimation { searchFocused = false; model.query = ""; model.selecting = true } }
                        .font(.custom(OnestWeight.bold.rawValue, size: 16))
                        .foregroundStyle(Palette.textLink)
                        .buttonStyle(.plain)
                }
            }
        }
    }

    private var sortRow: some View {
        HStack {
            Text(model.filters.sort.summary).textRole(.bodyMedium).foregroundStyle(Palette.textTertiary)
            Spacer()
            FilterChipButton(title: "Sort and filter", activeCount: model.filters.activeCount) { model.showFilters = true }
        }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        if words.isEmpty {
            VStack(spacing: 32) {
                EmptyState(icon: "tab-words", title: "No words yet",
                           message: "Search for words in the dictionary, or save words you find while reading posts or articles.")
                VStack(spacing: 16) {
                    PillButton(title: "Search for a word", icon: "icon-search") {
                        model.editor = WordEditorRoute(draft: WordDraft())
                    }
                    PillButton(title: "Read posts and articles", style: .outline, fill: Palette.bgApp) { chrome.tab = .read }
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 593)
        } else if searching {
            SearchResults(query: model.query, words: words, onOpen: { model.openWord = $0 },
                          onAdd: { model.quickAdd($0, packs: packs, context: context) },
                          onEdit: { model.editor = WordEditorRoute(draft: WordDraft(entry: $0)) })
        } else if visible.isEmpty {
            VStack(spacing: 32) {
                EmptyState(icon: "icon-search-x", title: "No words found", message: "Try adjusting your filters \nor resetting them.")
                PillButton(title: "Reset filters", style: .outline, fill: Palette.bgApp) { model.filters = WordFilters() }
                    .frame(width: 182)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 420)
        } else {
            WordListCard(words: visible, selecting: model.selecting, selection: model.selection) { word in
                if model.selecting {
                    if model.selection.contains(word.id) { model.selection.remove(word.id) } else { model.selection.insert(word.id) }
                } else {
                    model.openWord = word
                }
            }
        }
    }

    // MARK: Bottom

    @ViewBuilder private var bottomAction: some View {
        if model.selecting {
            let chosen = words.filter { model.selection.contains($0.id) }
            HStack(spacing: 12) {
                PillButton(title: "Delete", icon: "icon-trash", style: .destructive) { model.confirmDelete = chosen }
                    .frame(width: 169)
                PillButton(title: "Move to pack", icon: "icon-move-to-pack") { model.movePackFor = chosen }
            }
            .disabled(chosen.isEmpty)
            .opacity(chosen.isEmpty ? 0.5 : 1)
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 32)
            .background(LinearGradient(colors: [Palette.bgApp.opacity(0), Palette.bgApp], startPoint: .top, endPoint: .init(x: 0.5, y: 0.35)))
            .ignoresSafeArea(edges: .bottom)
        } else if !words.isEmpty {
            let q = model.query.trimmingCharacters(in: .whitespaces)
            Group {
                if searching && !q.isEmpty {
                    let noResults = SearchResults.isEmpty(query: q, words: words)
                    PillButton(title: "Add “\(q)” myself", icon: "icon-plus", style: noResults ? .primary : .outline,
                               fill: noResults ? nil : Palette.bgApp) {
                        var d = WordDraft()
                        d.term = q
                        model.editor = WordEditorRoute(draft: d)
                    }
                } else if !searching {
                    PillButton(title: "Add a new word", icon: "icon-plus") { model.editor = WordEditorRoute(draft: WordDraft()) }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 114)
            .ignoresSafeArea(edges: .bottom)
        }
    }

    // MARK: Screenshots

    private func applyScreenshotState() {
        guard let screen = ScreenshotMode.screen, screen.hasPrefix("words") else { return }
        let byTerm = { (t: String) in words.first { $0.matchKey == t } }
        switch screen {
        case "words-search": model.query = "louche"
        case "words-empty-search": model.query = "ahdbvzedj"
        case "words-search-short": model.query = "man"
        case "words-search-typo": model.query = "mnager"
        case "words-search-english": model.query = "eat"
        case "words-search-long": model.query = "anticonstitutionnellement"
        case "words-word": model.openWord = byTerm("bref")
        case "words-delete": model.confirmDelete = byTerm("bref").map { [$0] } ?? []
        case "words-select":
            model.selecting = true
            model.selection = Set(["arbre", "ocean", "fleur"].compactMap { byTerm($0)?.id })
        case "words-filters": model.showFilters = true
        case "words-empty-filters":
            model.filters.progress = [.known]
            model.filters.registers = [.formal]
        case "words-toast": model.toast = ToastMessage(text: "“louche” was added to your words.")
        case "words-new": model.editor = WordEditorRoute(draft: WordDraft())
        case "words-new-matching":
            var d = WordDraft(); d.term = "avoca"
            model.editor = WordEditorRoute(draft: d)
        case "words-new-filled":
            if let e = GastonDictionary.shared.search("avocat").first(where: { $0.shortMeaning.contains("lawyer") }) {
                var d = WordDraft(entry: e); d.term = "l’avocat"; d.packKey = "professions"; d.packSuggested = false
                d.meanings[0].translation = "lawyer"
                d.meanings[0].example = "Tu vas vraiment le poursuivre en justice? J’espère que t’as un bon avocat, hein."
                d.meanings[0].register = .common
                model.editor = WordEditorRoute(draft: d)
            }
        case "words-new-multiple":
            var d = WordDraft(); d.term = "toucher"; d.pos = "verb"; d.packKey = "verbs"; d.packSuggested = true
            d.meanings = [Meaning(translation: "to touch", example: "Ne touche pas à ce qui m’appartient.", register: .common),
                          Meaning(translation: "to earn, to get paid", example: "Elle touche à peu près 2 000 euros par mois.", register: .slang)]
            model.editor = WordEditorRoute(draft: d)
        case "words-new-error":
            var d = WordDraft(); d.term = "la pomme"
            model.editor = WordEditorRoute(draft: d)
        case "words-choose-pack", "words-discard":
            var d = WordDraft(); d.term = screen == "words-discard" ? "l’avocat" : "toucher"
            if screen == "words-discard" { d.meanings[0].translation = "lawyer" }
            model.editor = WordEditorRoute(draft: d)
        default: break
        }
    }
}

// MARK: - List

struct WordListCard: View {
    let words: [SavedWord]
    var selecting = false
    var selection: Set<UUID> = []
    let onTap: (SavedWord) -> Void

    var body: some View {
        LazyVStack(spacing: 8) {
            ForEach(Array(words.enumerated()), id: \.element.id) { i, word in
                if i > 0 { Rectangle().fill(Palette.borderDefault).frame(height: 1.5) }
                Button { onTap(word) } label: {
                    WordRow(term: word.term, posLabel: word.posLabel, meaning: word.translation) {
                        if selecting {
                            Checkbox(isOn: selection.contains(word.id))
                        } else if word.progress == .new {
                            Tag(text: "New", style: .progressNew)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
    }
}

/// Term + part of speech on the first line, meaning below, trailing accessory.
struct WordRow<Accessory: View>: View {
    let term: String
    let posLabel: String
    var registerTag: String? = nil
    let meaning: String
    @ViewBuilder let accessory: Accessory

    var body: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(term).textRole(.wordTerm).foregroundStyle(Palette.textPrimary)
                    if !posLabel.isEmpty { Text(posLabel).textRole(.wordMeta).foregroundStyle(Palette.textTertiary) }
                    if let registerTag {
                        Text(registerTag).textRole(.tagSmall).foregroundStyle(Palette.textSecondary)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Palette.surfaceChip, in: RoundedRectangle(cornerRadius: Radius.tag))
                    }
                }
                .lineLimit(1)
                Text(meaning).textRole(.wordMeta).foregroundStyle(Palette.textSecondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            accessory
        }
        .frame(height: 54)
        .contentShape(Rectangle())
    }
}

// MARK: - Search

struct SearchResults: View {
    let query: String
    let words: [SavedWord]
    let onOpen: (SavedWord) -> Void
    let onAdd: (DictEntry) -> Void
    let onEdit: (DictEntry) -> Void

    /// The user's own words: the exact word, then words starting with it, then English meanings,
    /// then a one-letter typo (from 4 letters). At most 5, so the dictionary keeps room.
    static func saved(_ query: String, in words: [SavedWord]) -> [SavedWord] {
        let q = WordGrammar.stripArticle(query)
        guard !q.isEmpty else { return [] }
        let qb = Array(q.utf8)
        func score(_ w: SavedWord) -> Int? {
            if w.matchKey == q { return 0 }
            if w.matchKey.hasPrefix(q) { return 1 }
            if WordGrammar.fold(w.translation).contains(q) { return 2 }
            if qb.count >= 4 {
                let key = Array(w.matchKey.utf8)
                let edits = min(GastonDictionary.editDistance(qb, key, max: 1),
                                key.count > qb.count ? GastonDictionary.editDistance(qb, Array(key.prefix(qb.count)), max: 1) : 2)
                if edits == 1 { return 3 }
            }
            return nil
        }
        let found = words.compactMap { w in score(w).map { (w, $0) } }
        return Array(found.sorted { ($0.1, $0.0.matchKey.count) < ($1.1, $1.0.matchKey.count) }.map(\.0).prefix(5))
    }

    /// Gaston's dictionary, minus words already saved, so the whole list stays at about 10.
    @MainActor static func dictionary(_ query: String, excluding saved: [SavedWord], shown: Int = 0) -> [DictEntry] {
        let savedIds = Set(saved.compactMap(\.dictionaryId))
        let savedKeys = Set(saved.map { "\($0.matchKey)|\($0.pos ?? "")" })
        let results = GastonDictionary.shared.search(query, limit: 16).filter { e in
            !savedIds.contains(e.id) && !savedKeys.contains("\(WordGrammar.stripArticle(e.display))|\(e.pos)")
        }
        return Array(results.prefix(10 - min(shown, 5)))
    }

    @MainActor static func isEmpty(query: String, words: [SavedWord]) -> Bool {
        saved(query, in: words).isEmpty && dictionary(query, excluding: words).isEmpty
    }

    var body: some View {
        let mine = Self.saved(query, in: words)
        let fromDict = query.isEmpty ? [] : Self.dictionary(query, excluding: words, shown: mine.count)
        if !query.isEmpty && mine.isEmpty && fromDict.isEmpty {
            EmptyState(icon: "icon-search-x", title: "No words found", message: "Try adjusting your search, \nor add this word manually.")
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 420)
        } else {
            VStack(alignment: .leading, spacing: 24) {
                if !mine.isEmpty {
                    section("In your words") {
                        ForEach(Array(mine.enumerated()), id: \.element.id) { i, w in
                            if i > 0 { divider }
                            Button { onOpen(w) } label: {
                                WordRow(term: w.term, posLabel: w.posLabel, registerTag: w.register.flatMap { $0 == .common ? nil : $0.label },
                                        meaning: w.translation) {
                                    HStack(spacing: 6) {
                                        Text("Saved").font(.custom(OnestWeight.bold.rawValue, size: 16))
                                        Icon(name: "icon-check-thin", size: 20)
                                    }
                                    .foregroundStyle(Palette.textLink)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if !fromDict.isEmpty {
                    section("From Gaston’s dictionary") {
                        ForEach(Array(fromDict.enumerated()), id: \.element.id) { i, e in
                            if i > 0 { divider }
                            Button { onEdit(e) } label: {
                                WordRow(term: e.display, posLabel: e.posLabel, meaning: e.shortMeaning) {
                                    Button { onAdd(e) } label: {
                                        Icon(name: "icon-plus", size: 20)
                                            .foregroundStyle(.white)
                                            .frame(width: 36, height: 36)
                                            .background(Palette.accentDefault, in: Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Add \(e.display) to my words")
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var divider: some View { Rectangle().fill(Palette.borderDefault).frame(height: 1.5) }

    private func section<C: View>(_ title: String, @ViewBuilder rows: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).textRole(.sectionLabel).foregroundStyle(Palette.textSecondary)
            LazyVStack(spacing: 8) { rows() }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
        }
    }
}
