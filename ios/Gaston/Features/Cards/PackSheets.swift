import SwiftUI
import SwiftData

extension View {
    /// The sheets of the Cards tab: Gaston pack preview and its prompts, removing a pack, creating one.
    func cardsSheets() -> some View { modifier(CardsSheetsModifier()) }
}

private struct CardsSheetsModifier: ViewModifier {
    @Environment(CardsModel.self) private var model
    @Environment(AppChrome.self) private var chrome
    @Environment(\.modelContext) private var context
    @Query(sort: \Pack.order) private var packs: [Pack]
    @Query private var words: [SavedWord]

    func body(content: Content) -> some View {
        @Bindable var model = model
        content.sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .preview(let gp):
                PackPreviewSheet(pack: gp, added: GastonPack.added.contains(gp.key)) {
                    if Plus.shared.isPlus { startAdding(gp); return }
                    model.sheet = nil
                    Task {
                        try? await Task.sleep(for: .milliseconds(400))   // let the sheet go first
                        chrome.showPaywall(.packs) { model.sheet = .preview(gp) }
                    }
                } onRemove: {
                    model.sheet = .remove(gp)
                }
            case .slowDown(let gp, let newCount):
                SlowDownSheet(adding: gp.words.count, waiting: newCount) { askMerge(gp) }
            case .merge(let gp, let pack):
                MergePromptSheet(gaston: gp, mine: pack) { merge in
                    model.sheet = nil
                    // separate: the starter pack is left out, so the words get a pack of their own
                    let target = PackActions.add(gp, into: merge ? pack : nil,
                                                 packs: merge ? packs : packs.filter { $0.key != gp.into }, words: words, context: context)
                    model.say("“\(target.name)” was added to your packs.")
                }
            case .remove(let gp):
                ConfirmSheet(icon: "icon-trash", iconTint: Palette.statusError, iconBackground: Palette.statusErrorBg,
                             title: "Remove “\(gp.name)”?",
                             message: "Its words will be deleted from your cards, with their review progress. Words you added yourself stay in My words.",
                             primaryTitle: "Remove pack", primaryStyle: .destructive, secondaryTitle: "Cancel",
                             onPrimary: {
                                 model.sheet = nil
                                 PackActions.remove(gp, packs: packs, context: context)
                                 model.say("“\(gp.name)” was removed from your packs.")
                             },
                             onSecondary: { model.sheet = nil }, onClose: { model.sheet = nil })
            case .create:
                CreatePackSheet(packs: packs) { name in
                    model.sheet = nil
                    let pack = PackActions.create(name: name, packs: packs, context: context)
                    model.say("Your “\(pack.name)” pack was created successfully.")
                    model.path.append(.pack(pack.key))
                }
            }
        }
    }

    /// Adding a lot of words while many new ones are still waiting: say so first.
    private func startAdding(_ gp: GastonPack) {
        let waiting = words.filter(\.isNew).count
        if !ReviewSettings.hideSlowDown && waiting >= ReviewSettings.newPerDay * 14 {
            model.sheet = .slowDown(gp, newCount: waiting)
        } else {
            askMerge(gp)
        }
    }

    /// An essential pack whose starter pack the user renamed and filled: merge, or keep apart?
    private func askMerge(_ gp: GastonPack) {
        if let into = gp.into, let mine = packs.first(where: { $0.key == into }), !mine.words.isEmpty,
           WordGrammar.fold(mine.name) != WordGrammar.fold(gp.name) {
            model.sheet = .merge(gp, mine)
            return
        }
        model.sheet = nil
        let pack = PackActions.add(gp, packs: packs, words: words, context: context)
        model.say("“\(gp.isEssential ? gp.name : pack.name)” was added to your packs.")
    }
}

/// A Gaston pack before adding it: description and the list of its words.
struct PackPreviewSheet: View {
    let pack: GastonPack
    let added: Bool
    let onAdd: () -> Void
    let onRemove: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FittedSheet {
            VStack(spacing: 32) {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 0) {
                        SheetTopBar { dismiss() }
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 12) {
                                PackIconTile(icon: pack.icon, color: pack.packColor, size: 60)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(pack.name).font(.onest(.bold, 18)).foregroundStyle(Palette.textPrimary)
                                    Text(PackActions.words(pack.words.count)).font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary)
                                }
                            }
                            Text(pack.description).textRole(.bodyMedium).foregroundStyle(Palette.textSecondary)
                        }
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(Array(pack.words.enumerated()), id: \.offset) { i, w in
                                if i > 0 { ListDivider() }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(w.fr).font(.onest(.bold, 16)).foregroundStyle(Palette.textPrimary)
                                    Text(w.en).font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(16)
                    }
                    .scrollIndicators(.hidden)
                    .frame(height: 297)
                    .overlay(alignment: .bottom) {
                        LinearGradient(colors: [Palette.surfaceDefault.opacity(0), Palette.surfaceDefault], startPoint: .top, endPoint: .bottom)
                            .frame(height: 40).allowsHitTesting(false)
                            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: Radius.lg, bottomTrailingRadius: Radius.lg))
                    }
                    .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(Palette.borderStrong, lineWidth: 1.5))
                }
                if added {
                    PillButton(title: "In your packs", icon: "icon-check", style: .outline, action: onRemove)
                } else if !Plus.shared.isPlus {
                    // Gaston's packs come with Gaston Plus
                    VStack(spacing: 16) {
                        PillButton(title: "Try Gaston Plus free for 7 days", action: onAdd)
                        Button("Maybe later") { dismiss() }
                            .font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary).buttonStyle(.plain)
                    }
                } else {
                    PillButton(title: "Add this pack", icon: "icon-plus", action: onAdd)
                }
            }
        }
    }
}

/// "Wouah... you’re adding a lot of new words at once."
struct SlowDownSheet: View {
    let adding: Int
    let waiting: Int
    let onAdd: () -> Void
    @State private var dontShow = false
    @Environment(\.dismiss) private var dismiss

    private var duration: String {
        let days = Double(waiting) / Double(max(ReviewSettings.newPerDay, 1))
        switch days {
        case ..<10: return "about a week"
        case ..<18: return "about two weeks"
        case ..<25: return "about three weeks"
        case ..<45: return "about a month"
        default: return "about \(Int((days / 30).rounded())) months"
        }
    }

    var body: some View {
        FittedSheet {
            VStack(spacing: 32) {
                VStack(spacing: 32) {
                    VStack(spacing: 16) {
                        VStack(spacing: 0) {
                            SheetTopBar { dismiss() }
                            Mascot(width: 117, height: 107)
                        }
                        VStack(spacing: 8) {
                            Text("Wouah... you’re adding a lot of new words at once.")
                                .font(.onest(.bold, 24)).tracking(-0.5).foregroundStyle(Palette.textPrimary)
                            (Text("Just a heads up: you already have ") + Text("\(waiting) new words").font(.onest(.bold, 16))
                             + Text(" waiting. At your pace, those will take \(duration) of reviews to learn.\n\nAre you sure you want to add \(adding) more?"))
                                .textRole(.bodyMedium).foregroundStyle(Palette.textSecondary)
                        }
                        .multilineTextAlignment(.center)
                    }
                    Button { dontShow.toggle() } label: {
                        HStack(spacing: 12) {
                            Checkbox(isOn: dontShow)
                            Text("Don’t show this again").font(.onest(.semibold, 16)).foregroundStyle(Palette.labelPrimary)
                        }
                    }
                    .buttonStyle(.plain)
                }
                VStack(spacing: 16) {
                    PillButton(title: "Add anyway", icon: "icon-plus") {
                        ReviewSettings.hideSlowDown = dontShow
                        onAdd()
                    }
                    PillButton(title: "Never mind", style: .outline) {
                        ReviewSettings.hideSlowDown = dontShow
                        dismiss()
                    }
                }
            }
        }
    }
}

/// "Merge similar packs?" when an essential pack meets the starter pack the user made their own.
struct MergePromptSheet: View {
    let gaston: GastonPack
    let mine: Pack
    let onChoose: (Bool) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FittedSheet {
            VStack(spacing: 32) {
                VStack(spacing: 0) {
                    SheetTopBar { dismiss() }
                    VStack(spacing: 24) {
                        HStack(spacing: 16) {
                            tile(PackIconTile(icon: gaston.icon, color: gaston.packColor, size: 60), gaston.name)
                            Icon(name: "icon-merge", size: 30).foregroundStyle(Palette.textSecondary).frame(height: 60)
                            tile(PackIconTile(pack: mine, size: 60), mine.name)
                        }
                        VStack(spacing: 8) {
                            Text("Merge similar packs?").font(.onest(.bold, 24)).tracking(-0.5).foregroundStyle(Palette.textPrimary)
                            (Text("Your “") + Text("\(mine.name)”").font(.onest(.bold, 16)) + Text(" pack looks a lot like this “")
                             + Text(gaston.name).font(.onest(.bold, 16))
                             + Text("” pack you’re about to save.\n\nMerge them to keep all similar words in one place."))
                                .textRole(.bodyMedium).foregroundStyle(Palette.textSecondary)
                        }
                        .multilineTextAlignment(.center)
                    }
                }
                VStack(spacing: 16) {
                    PillButton(title: "Merge into one pack") { onChoose(true) }
                    PillButton(title: "Save “\(gaston.name)” separately", style: .outline) { onChoose(false) }
                }
            }
        }
    }

    private func tile(_ t: PackIconTile, _ name: String) -> some View {
        VStack(spacing: 4) {
            t
            Text(name).font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary).lineLimit(1)
        }
        .frame(width: 90)
    }
}

/// "Create a new pack": name, 20 characters, not one the user already has.
struct CreatePackSheet: View {
    let packs: [Pack]
    let onCreate: (String) -> Void
    @State private var name = ScreenshotMode.screen == "cards-create-pack-error" ? "Verbs" : ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let taken = PackActions.nameTaken(trimmed, packs: packs)
        FittedSheet {
            VStack(spacing: 32) {
                VStack(alignment: .leading, spacing: 32) {
                    VStack(alignment: .leading, spacing: 16) {
                        SheetTopBar { dismiss() }
                        SheetHeading(title: "Create a new pack",
                                     subtitle: "Your pack will start empty. You’ll be able to add new or existing words to it.")
                    }
                    PackNameField(name: $name, error: taken ? "You already have a pack with this name." : nil)
                }
                VStack(spacing: 16) {
                    PillButton(title: "Create pack", style: trimmed.isEmpty || taken ? .disabled : .primary) { onCreate(trimmed) }
                    PillButton(title: "Cancel", style: .outline) { dismiss() }
                }
            }
        }
    }
}
