import SwiftUI
import SwiftData

/// One of the user's packs: review it, fill it, manage it, and its words.
struct PackView: View {
    let packKey: String

    enum Sheet: Identifiable {
        case manage, rename, mergePick, merge(Pack), delete, move, word(SavedWord), deleteWords([SavedWord])
        var id: String {
            switch self {
            case .manage: "manage"
            case .rename: "rename"
            case .mergePick: "mergePick"
            case .merge(let p): "merge-\(p.key)"
            case .delete: "delete"
            case .move: "move"
            case .word(let w): "word-\(w.id)"
            case .deleteWords: "deleteWords"
            }
        }
    }

    @Environment(CardsModel.self) private var model
    @Environment(AppChrome.self) private var chrome
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Pack.order) private var packs: [Pack]
    @Query private var allWords: [SavedWord]
    @State private var sheet: Sheet?
    @State private var selecting = false
    @State private var selection: Set<UUID> = []
    @State private var editor: WordEditorRoute?

    private var pack: Pack? { packs.first { $0.key == packKey } }

    var body: some View {
        Group {
            if let pack {
                content(pack)
            } else {
                Color.clear.onAppear { dismiss() }
            }
        }
        .background(DecorBackground())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $sheet) { s in sheetView(s) }
        .fullScreenCover(item: $editor) { route in
            NavigationStack {
                WordEditorView(route: route, words: allWords, packs: packs) { draft in
                    let save = {
                        model.say(WordsModel.store(draft, editing: route.editing, packs: packs, context: context))
                        editor = nil
                    }
                    if route.editing == nil { chrome.saveNewWord(draft.term, context: context, save: save) } else { save() }
                }
            }
        }
        .onAppear(perform: applyScreenshotState)
    }

    private func content(_ pack: Pack) -> some View {
        let words = pack.words.sorted { $0.createdAt > $1.createdAt }
        let essential = GastonPack.essentials.first { $0.into == pack.key && !GastonPack.added.contains($0.key) }
        return ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if selecting {
                        selectHeader(words)
                    } else {
                        VStack(alignment: .leading, spacing: 16) {
                            PageHeader(onBack: { dismiss() }) {
                                CircleIconButton(icon: "icon-more-h", background: Palette.bgGlass, label: "Manage this pack") { sheet = .manage }
                            }
                            HStack(spacing: 12) {
                                PackIconTile(pack: pack, size: 60)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(pack.name).font(.onest(.bold, 18)).foregroundStyle(Palette.textPrimary)
                                    Text(PackActions.words(words.count)).font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary)
                                }
                            }
                        }
                        if !words.isEmpty {
                            PillButton(title: "Review this pack", icon: "icon-play") { model.review = ReviewRequest(packKey: pack.key) }
                        }
                        if let essential { fill(essential, have: words) }
                    }
                    if words.isEmpty {
                        emptyState
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            if !selecting {
                                HStack {
                                    Text("Words").font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary)
                                    Spacer()
                                    Button("Select") { withAnimation { selecting = true } }
                                        .font(.onest(.bold, 16)).foregroundStyle(Palette.textLink)
                                }
                            }
                            RowsCard {
                                ForEach(Array(words.enumerated()), id: \.element.id) { i, w in
                                    if i > 0 { ListDivider() }
                                    Button {
                                        if selecting { toggle(w) } else { sheet = .word(w) }
                                    } label: {
                                        PackWordRow(word: w, selected: selecting ? selection.contains(w.id) : nil)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.top, Layout.pageTop).padding(.bottom, selecting ? 120 : 40)
            }
            .scrollIndicators(.hidden)
            if selecting { selectBar(words) }
        }
        .ignoresSafeArea(edges: selecting ? .bottom : [])
    }

    // MARK: Fill from Gaston

    private func fill(_ gp: GastonPack, have: [SavedWord]) -> some View {
        let keys = Set(allWords.map { WordGrammar.fold($0.matchKey) })
        let fresh = gp.words.filter { !keys.contains(WordGrammar.fold(WordGrammar.stripArticle($0.fr))) }.count
        return VStack(alignment: .leading, spacing: 12) {
            Text("Fill this pack").font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary)
            Button { model.sheet = .preview(gp) } label: {
                HStack(spacing: 4) {
                    HStack(spacing: 12) {
                        PackIconTile(icon: gp.icon, color: gp.packColor)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(gp.name).font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                            Text("\(fresh) new words").font(.onest(.medium, 16)).foregroundStyle(Palette.textTertiary)
                        }
                    }
                    Spacer()
                    Icon(name: "icon-plus", size: 20).foregroundStyle(Palette.borderFocus)
                        .frame(width: 36, height: 36).background(Palette.surfaceSelected, in: Circle())
                }
                .padding(.trailing, 4)
                .padding(16)
                .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 32) {
            EmptyState(icon: "icon-book-a", title: "This pack is empty",
                       message: "Add words you already saved, or start searching for new words around this theme.")
            VStack(spacing: 16) {
                PillButton(title: "Add from My words", icon: "icon-plus") { model.path.append(.addWords(packKey)) }
                PillButton(title: "Search for a new word", icon: "icon-search", style: .outline, fill: Palette.bgApp) {
                    chrome.tab = .words
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 32)
        .frame(maxWidth: .infinity)
    }

    // MARK: Select

    private func selectHeader(_ words: [SavedWord]) -> some View {
        HStack(spacing: 12) {
            CircleIconButton(icon: "icon-x", iconSize: 30, background: Palette.bgGlass, tint: Palette.textSecondary, label: "Stop selecting") {
                withAnimation { selecting = false; selection.removeAll() }
            }
            Spacer()
            Text("\(selection.count) selected").textRole(.navTitleSmall).foregroundStyle(Palette.textPrimary)
            Spacer()
            Button(selection.count == words.count ? "Select none" : "Select all") {
                selection = selection.count == words.count ? [] : Set(words.map(\.id))
            }
            .font(.onest(.bold, 16)).foregroundStyle(Palette.textLink)
        }
    }

    private func selectBar(_ words: [SavedWord]) -> some View {
        let picked = words.filter { selection.contains($0.id) }
        return HStack(spacing: 12) {
            PillButton(title: "Delete", icon: "icon-trash", style: picked.isEmpty ? .disabled : .destructive) { sheet = .deleteWords(picked) }
            PillButton(title: "Move", icon: "icon-move", style: picked.isEmpty ? .disabled : .primary) { sheet = .move }
        }
        .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 32)
        .background(.ultraThinMaterial)
    }

    private func toggle(_ w: SavedWord) {
        if selection.contains(w.id) { selection.remove(w.id) } else { selection.insert(w.id) }
    }

    // MARK: Sheets

    @ViewBuilder private func sheetView(_ s: Sheet) -> some View {
        if let pack {
            switch s {
            case .manage:
                ManagePackSheet { action in
                    switch action {
                    case .add: sheet = nil; model.path.append(.addWords(pack.key))
                    case .rename: sheet = .rename
                    case .merge: sheet = .mergePick
                    case .delete: sheet = .delete
                    }
                }
            case .rename:
                RenamePackSheet(pack: pack, packs: packs) { name in
                    sheet = nil
                    pack.name = name
                    try? context.save()
                    model.say("Your pack was renamed to “\(name)”.")
                }
            case .mergePick:
                MergePickSheet(pack: pack, packs: packs) { other in sheet = .merge(other) }
            case .merge(let other):
                MergePacksSheet(pack: pack, other: other, packs: packs) { name in
                    sheet = nil
                    let names = (pack.name, other.name)
                    PackActions.merge(pack, into: other, name: name, context: context)
                    model.say("“\(names.0)” and “\(names.1)” were merged into one pack.")
                    model.path.removeLast()
                    model.path.append(.pack(other.key))
                }
            case .delete:
                DeletePackSheet(pack: pack) { withWords in
                    sheet = nil
                    let (name, n) = (pack.name, pack.words.count)
                    PackActions.delete(pack, withWords: withWords, context: context)
                    model.say(withWords ? "“\(name)” and its \(PackActions.words(n)) were deleted." : "“\(name)” was deleted. Its words are still in My words.")
                    dismiss()
                }
            case .move:
                let picked = pack.words.filter { selection.contains($0.id) }
                MoveWordsSheet(count: picked.count, packs: packs.filter { $0.key != pack.key }) { target in
                    sheet = nil
                    picked.forEach { $0.pack = target }
                    try? context.save()
                    model.say("\(PackActions.words(picked.count)) \(picked.count == 1 ? "was" : "were") moved to “\(target?.name ?? "No pack")”.")
                    selecting = false; selection.removeAll()
                }
            case .word(let w):
                WordSheet(word: w) { sheet = .deleteWords([w]) } onEdit: {
                    sheet = nil
                    editor = WordEditorRoute(draft: WordDraft(word: w), editing: w)
                }
            case .deleteWords(let targets):
                ConfirmSheet(icon: "icon-trash", iconTint: Palette.statusError, iconBackground: Palette.statusErrorBg,
                             title: targets.count == 1 ? "Delete “\(targets[0].matchKey)”?" : "Delete \(targets.count) words?",
                             message: "Any review progress will also disappear.\nYou’d have to add \(targets.count == 1 ? "it" : "them") again and start over.",
                             primaryTitle: "Yes, delete \(targets.count == 1 ? "it" : "them")", primaryStyle: .destructive, secondaryTitle: "Cancel",
                             onPrimary: {
                                 sheet = nil
                                 targets.forEach(context.delete)
                                 try? context.save()
                                 model.say(targets.count == 1 ? "“\(targets[0].matchKey)” was deleted." : "\(targets.count) words were deleted.")
                                 selecting = false; selection.removeAll()
                             },
                             onSecondary: { sheet = nil }, onClose: { sheet = nil })
            }
        }
    }

    private func applyScreenshotState() {
        guard let screen = ScreenshotMode.screen, let pack else { return }
        let ids = pack.words.sorted { $0.createdAt > $1.createdAt }.map(\.id)
        switch screen {
        case "cards-pack-selected": selecting = true; selection = Set(ids.enumerated().filter { [0, 3, 5].contains($0.offset) }.map(\.element))
        case "cards-pack-move": selecting = true; selection = Set(ids.prefix(3)); sheet = .move
        case "cards-pack-manage": sheet = .manage
        case "cards-pack-rename": sheet = .rename
        case "cards-pack-merge-pick": sheet = .mergePick
        case "cards-pack-merge": if let other = packs.first(where: { $0.key != pack.key && !$0.words.isEmpty }) { sheet = .merge(other) }
        case "cards-pack-delete": sheet = .delete
        default: break
        }
    }
}

// MARK: - Pack sheets

enum ManageAction { case add, rename, merge, delete }

/// "Manage this pack"
struct ManagePackSheet: View {
    let onPick: (ManageAction) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FittedSheet {
            VStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar { dismiss() }
                    SheetHeading(title: "Manage this pack")
                }
                VStack(spacing: 16) {
                    VStack(spacing: 8) {
                        row("icon-plus", "Add words from My words", .add)
                        ListDivider()
                        row("icon-pencil", "Rename", .rename)
                        ListDivider()
                        row("icon-merge", "Merge with another pack", .merge)
                        ListDivider()
                        row("icon-trash", "Delete pack", .delete, danger: true)
                    }
                    Button("Cancel") { dismiss() }
                        .font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary).underline()
                }
            }
        }
    }

    private func row(_ icon: String, _ title: String, _ action: ManageAction, danger: Bool = false) -> some View {
        Button { onPick(action) } label: {
            HStack(spacing: 12) {
                Icon(name: icon, size: 18)
                    .frame(width: 36, height: 36)
                    .background(danger ? Palette.statusErrorBg : Palette.surfaceSelected, in: Circle())
                Text(title).font(.onest(.semibold, 16))
                Spacer()
            }
            .foregroundStyle(danger ? Palette.statusError : Palette.textLink)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// "Rename this pack"
struct RenamePackSheet: View {
    let pack: Pack
    let packs: [Pack]
    let onSave: (String) -> Void
    @State private var name: String
    @Environment(\.dismiss) private var dismiss

    init(pack: Pack, packs: [Pack], onSave: @escaping (String) -> Void) {
        self.pack = pack; self.packs = packs; self.onSave = onSave
        _name = State(initialValue: pack.name)
    }

    var body: some View {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let taken = PackActions.nameTaken(trimmed, packs: packs, except: pack)
        FittedSheet {
            VStack(spacing: 32) {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 16) {
                        SheetTopBar { dismiss() }
                        SheetHeading(title: "Rename this pack", subtitle: "The words within it won’t be affected.")
                    }
                    PackNameField(name: $name, error: taken ? "You already have a pack with this name." : nil, placeholder: "Pack name")
                }
                VStack(spacing: 16) {
                    PillButton(title: "Save", style: trimmed.isEmpty || taken ? .disabled : .primary) { onSave(trimmed) }
                    PillButton(title: "Cancel", style: .outline) { dismiss() }
                }
            }
        }
    }
}

/// "Merge this pack with another": pick the other pack.
struct MergePickSheet: View {
    let pack: Pack
    let packs: [Pack]
    let onPick: (Pack) -> Void
    @State private var query = ""
    @FocusState private var searching: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let q = WordGrammar.fold(query)
        let others = packs.filter { $0.key != pack.key && (q.isEmpty || WordGrammar.fold($0.name).contains(q)) }
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 16) {
                SheetTopBar { dismiss() }
                SheetHeading(title: "Merge this pack with another",
                             subtitle: "The words in both packs will end up together, with none of your progress affected.")
            }
            HStack(spacing: 12) {
                Icon(name: "icon-search", size: 22).foregroundStyle(Palette.textSecondary)
                TextField("", text: $query, prompt: Text("Search for one of your packs").foregroundStyle(Palette.textSecondary))
                    .font(.onest(.medium, 16)).foregroundStyle(Palette.textPrimary).focused($searching)
            }
            .padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 12)
            .background(Palette.surfaceSubtle, in: RoundedRectangle(cornerRadius: Radius.md))
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(Array(others.enumerated()), id: \.element.key) { i, p in
                        if i > 0 { ListDivider() }
                        Button { onPick(p) } label: {
                            PackRow(pack: p) { Icon(name: "icon-chevron-right", size: 24).foregroundStyle(Palette.borderGrabber) }
                                .padding(.trailing, 8)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 24).padding(.top, 20)
        .background(Palette.surfaceDefault)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(40)
    }
}

/// "Combine packs": name of the merged pack.
struct MergePacksSheet: View {
    let pack: Pack
    let other: Pack
    let packs: [Pack]
    let onMerge: (String) -> Void
    @State private var name: String
    @Environment(\.dismiss) private var dismiss

    init(pack: Pack, other: Pack, packs: [Pack], onMerge: @escaping (String) -> Void) {
        self.pack = pack; self.other = other; self.packs = packs; self.onMerge = onMerge
        _name = State(initialValue: pack.name)
    }

    var body: some View {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let taken = PackActions.nameTaken(trimmed, packs: packs.filter { $0 !== pack && $0 !== other })
        FittedSheet {
            VStack(spacing: 32) {
                VStack(spacing: 32) {
                    VStack(spacing: 24) {
                        VStack(spacing: 16) {
                            SheetTopBar { dismiss() }
                            SheetHeading(title: "Combine packs", centered: true)
                        }
                        HStack(spacing: 12) {
                            tile(pack)
                            Icon(name: "icon-merge", size: 30).foregroundStyle(Palette.textSecondary).frame(height: 60)
                            tile(other)
                        }
                    }
                    PackNameField(label: "Name of the merged pack", trailingLabel: PackActions.words(pack.words.count + other.words.count),
                                  name: $name, error: taken ? "You already have a pack with this name." : nil, placeholder: "Pack name")
                }
                VStack(spacing: 16) {
                    PillButton(title: "Merge", style: trimmed.isEmpty || taken ? .disabled : .primary) { onMerge(trimmed) }
                    PillButton(title: "Cancel", style: .outline) { dismiss() }
                }
            }
        }
    }

    private func tile(_ p: Pack) -> some View {
        VStack(spacing: 4) {
            PackIconTile(pack: p, size: 60)
            VStack(spacing: 0) {
                Text(p.name).font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary).lineLimit(1)
                Text(PackActions.words(p.words.count)).font(.onest(.semibold, 14)).foregroundStyle(Palette.textTertiary)
            }
        }
        .frame(width: 117)
    }
}

/// "Delete this pack?" with the choice of deleting its words too.
struct DeletePackSheet: View {
    let pack: Pack
    let onDelete: (Bool) -> Void
    @State private var withWords = ScreenshotMode.screen == "cards-pack-delete-words"
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FittedSheet {
            VStack(spacing: 32) {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 16) {
                        SheetTopBar { dismiss() }
                        SheetHeading(title: "Delete this pack?", subtitle: "You choose what happens to the words within it.")
                    }
                    if !pack.words.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Button { withWords.toggle() } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        if withWords {
                                            RoundedRectangle(cornerRadius: Radius.tag).fill(Palette.statusError)
                                            Icon(name: "icon-check-bold", size: 15).foregroundStyle(.white)
                                        } else {
                                            RoundedRectangle(cornerRadius: Radius.tag).fill(Palette.surfaceDefault)
                                            RoundedRectangle(cornerRadius: Radius.tag).strokeBorder(Palette.borderStrong, lineWidth: 2)
                                        }
                                    }
                                    .frame(width: 24, height: 24)
                                    Text("Also delete its \(PackActions.words(pack.words.count))").font(.onest(.semibold, 16))
                                        .foregroundStyle(withWords ? Palette.statusError : Palette.textPrimary)
                                    Spacer()
                                }
                                .padding(.horizontal, 16).padding(.vertical, 20)
                                .background(Palette.bgApp, in: RoundedRectangle(cornerRadius: Radius.md))
                            }
                            .buttonStyle(.plain)
                            Text(withWords ? "The words in the pack, and all the review progress attached to them, will be deleted."
                                           : "The words in it will stay in My words, without a pack.")
                                .textRole(.bodyMedium).foregroundStyle(Palette.textSecondary)
                        }
                    }
                }
                VStack(spacing: 16) {
                    PillButton(title: "Delete this pack", fill: Palette.statusError) { onDelete(withWords) }
                    PillButton(title: "Cancel", style: .outline) { dismiss() }
                }
            }
        }
    }
}

/// "Move 3 words to..."
struct MoveWordsSheet: View {
    let count: Int
    let packs: [Pack]
    let onMove: (Pack?) -> Void
    @State private var selected: String? = ScreenshotMode.screen == "cards-pack-move" ? "adjectives" : nil
    @State private var picked = ScreenshotMode.screen == "cards-pack-move"
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 32) {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar { dismiss() }
                    SheetHeading(title: "Move \(PackActions.words(count)) to...", subtitle: "You can only transfer words to one pack at a time.")
                }
                ScrollView {
                    VStack(spacing: 8) {
                        row(nil)
                        ForEach(packs) { p in
                            ListDivider()
                            row(p)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            HStack(spacing: 16) {
                PillButton(title: "Cancel", style: .outline) { dismiss() }.frame(width: 140)
                PillButton(title: "Confirm", style: picked ? .primary : .disabled) { onMove(packs.first { $0.key == selected }) }
            }
        }
        .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 16)
        .background(Palette.surfaceDefault)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(40)
    }

    private func row(_ p: Pack?) -> some View {
        Button { selected = p?.key; picked = true } label: {
            HStack(spacing: 24) {
                if let p { PackRow(pack: p) } else {
                    HStack(spacing: 12) {
                        PackIconTile(pack: nil)
                        Text("No pack").font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                        Spacer()
                    }
                    .padding(.vertical, 8).frame(minHeight: 54)
                }
                RadioButton(isOn: picked && selected == p?.key)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
