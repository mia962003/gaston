import SwiftUI
import SwiftData

/// All of the user's packs, with a search.
struct MyPacksView: View {
    @Environment(CardsModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Pack.order) private var allPacks: [Pack]
    @State private var query = ""
    @FocusState private var searching: Bool

    private var packs: [Pack] { ScreenshotMode.screen == "cards-my-packs-empty" ? [] : allPacks.filter(\.isChosen) }

    var body: some View {
        let q = WordGrammar.fold(query)
        let shown = q.isEmpty ? packs : packs.filter { WordGrammar.fold($0.name).contains(q) }
        ScrollView {
            VStack(spacing: 24) {
                PageHeader(title: "My packs") { dismiss() }
                if packs.isEmpty {
                    VStack(spacing: 32) {
                        VStack(spacing: 8) {
                            VStack(spacing: 4) {
                                Icon(name: "icon-folder-open", size: 24).foregroundStyle(Palette.textLink)
                                    .frame(width: 50, height: 50).background(Palette.bgDecor, in: Circle())
                                Text("No packs yet").textRole(.emptyTitle).foregroundStyle(Palette.textPrimary)
                            }
                            Text("Create a pack from scratch, or explore one of Gaston’s pre-made packs.")
                                .textRole(.wordMeta).foregroundStyle(Palette.textTertiary)
                        }
                        .multilineTextAlignment(.center)
                        VStack(spacing: 16) {
                            PillButton(title: "Browse Gaston’s packs") { model.path.append(.gastonPacks) }
                            PillButton(title: "Create a pack", icon: "icon-plus", style: .outline, fill: Palette.bgApp) { model.sheet = .create }
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 32)
                    .frame(minHeight: 520)
                } else {
                    SearchField(placeholder: "Search for one of your packs", text: $query, focused: $searching)
                    RowsCard {
                        ForEach(shown) { pack in
                            Button { model.path.append(.pack(pack.key)) } label: {
                                PackRow(pack: pack, due: pack.words.filter { $0.isDue() }.count)
                            }
                            .buttonStyle(.plain)
                            ListDivider()
                        }
                        CreatePackRow { model.sheet = .create }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, Layout.pageTop).padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .background(DecorBackground())
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// Gaston's ready-made packs: the essentials, then by topic.
struct GastonPacksView: View {
    @Environment(CardsModel.self) private var model
    @Environment(AppChrome.self) private var chrome
    @Environment(\.dismiss) private var dismiss
    @Query private var packs: [Pack]
    private var free: Bool { !Plus.shared.isPlus }

    var body: some View {
        let added = GastonPack.added
        let grid = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(spacing: 16) {
                    PageHeader(title: "Gaston packs") { dismiss() }
                    if free { GastonSays(text: "My packs come with Gaston Plus. Try it out.") }
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Essentials").font(.onest(.bold, 16)).foregroundStyle(Palette.textPrimary)
                    LazyVGrid(columns: grid, spacing: 12) {
                        ForEach(GastonPack.essentials) { gp in
                            GastonPackCard(pack: gp, added: added.contains(gp.key)) { model.sheet = .preview(gp) }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("By topic").font(.onest(.bold, 16)).foregroundStyle(Palette.textPrimary)
                    LazyVGrid(columns: grid, spacing: 12) {
                        ForEach(GastonPack.topics) { gp in
                            GastonPackCard(pack: gp, added: added.contains(gp.key)) { model.sheet = .preview(gp) }
                        }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, Layout.pageTop).padding(.bottom, free ? 200 : 40)
        }
        .scrollIndicators(.hidden)
        .overlay(alignment: .bottom) {
            if free {
                VStack(spacing: 16) {
                    PillButton(title: "Try Gaston Plus free for 7 days") { chrome.showPaywall(.packs) }
                    Text("Plans from \(PlusPrices().yearlyMonthly.replacingOccurrences(of: "/mo", with: "/month")).\nCancel anytime.")
                        .font(.onest(.semibold, 16)).foregroundStyle(Palette.textTertiary).multilineTextAlignment(.center)
                }
                .padding(.horizontal, 20).padding(.top, 48).padding(.bottom, 24)
                .background(LinearGradient(colors: [Palette.bgApp.opacity(0), Palette.bgApp, Palette.bgApp],
                                           startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            }
        }
        .background(DecorBackground())
        .toolbar(.hidden, for: .navigationBar)
        .id(packs.count) // refresh "In your packs" after adding
    }
}

/// Words picked from My words to add to a pack (a word is in one pack at a time).
struct AddWordsView: View {
    let packKey: String
    @Environment(CardsModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \SavedWord.createdAt, order: .reverse) private var words: [SavedWord]
    @Query private var packs: [Pack]
    @State private var selection: Set<UUID> = []

    var body: some View {
        let pack = packs.first { $0.key == packKey }
        let candidates = words.filter { $0.pack?.key != packKey }
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PageHeader(title: "Add words") { dismiss() }
                    if candidates.isEmpty {
                        EmptyState(icon: "icon-book-a", title: "Nothing to add",
                                   message: "All your words are already in this pack.")
                            .padding(.top, 60)
                    } else {
                        Text("A word can only be in one pack: if it’s already in another, it will move.")
                            .textRole(.bodyMedium).foregroundStyle(Palette.textTertiary)
                        RowsCard {
                            ForEach(Array(candidates.enumerated()), id: \.element.id) { i, w in
                                if i > 0 { ListDivider() }
                                Button { toggle(w) } label: {
                                    PackWordRow(word: w, selected: selection.contains(w.id), packName: w.pack?.name)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.top, Layout.pageTop).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
            if !candidates.isEmpty {
                PillButton(title: selection.isEmpty ? "Choose words" : "Add \(PackActions.words(selection.count))", icon: "icon-plus",
                           style: selection.isEmpty ? .disabled : .primary) {
                    for w in candidates where selection.contains(w.id) { w.pack = pack }
                    try? context.save()
                    model.say("\(PackActions.words(selection.count)) \(selection.count == 1 ? "was" : "were") added to “\(pack?.name ?? "")”.")
                    dismiss()
                }
                .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 32)
                .background(.ultraThinMaterial.opacity(0.9))
            }
        }
        .background(DecorBackground())
        .toolbar(.hidden, for: .navigationBar)
        .ignoresSafeArea(edges: .bottom)
    }

    private func toggle(_ w: SavedWord) {
        if selection.contains(w.id) { selection.remove(w.id) } else { selection.insert(w.id) }
    }
}

/// A word in a pack: term and type, translation; a checkbox when selecting.
struct PackWordRow: View {
    let word: SavedWord
    var selected: Bool? = nil
    var packName: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(word.term).font(.onest(.bold, 16)).foregroundStyle(Palette.textPrimary).lineLimit(1)
                    if !word.posLabel.isEmpty { Text(word.posLabel).font(.onest(.medium, 16)).foregroundStyle(Palette.textTertiary).lineLimit(1) }
                }
                Text(word.translation).font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if let packName { Tag(text: packName, style: .pack) }
            if let selected { Checkbox(isOn: selected) }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}
