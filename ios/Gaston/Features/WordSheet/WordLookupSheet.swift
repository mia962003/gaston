import SwiftUI
import SwiftData

/// The sheet that opens when a word is pressed while reading: meaning, example,
/// faux ami note, pack, "Add to my cards". Words missing from the dictionary get the
/// "Oups… I don't know this one." version.
struct WordLookupSheet: View {
    let lookup: WordLookup
    let onAdded: (String) -> Void          // toast text
    let onAddManually: (String) -> Void    // opens New word with this text
    let onFeedbackSent: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppChrome.self) private var chrome
    @Query private var words: [SavedWord]
    @Query(sort: \Pack.order) private var packs: [Pack]

    @State private var matches: [GastonDictionary.Match] = []
    @State private var reading = 0
    private var match: GastonDictionary.Match? { matches.indices.contains(reading) ? matches[reading] : nil }
    @State private var resolved = false
    @State private var meaning = 0
    @State private var meaningsOpen = false
    @State private var packKey: String?
    @State private var packSuggested = false
    @State private var showPacks = false
    @State private var showFeedback = false

    var body: some View { page.paywallHost() }

    @ViewBuilder private var page: some View {
        Group {
            if let match {
                found(match.entry)
            } else if resolved {
                unknown
            } else {
                Color.clear.frame(height: 300)
            }
        }
        .task {
            guard !resolved else { return }
            matches = GastonDictionary.shared.lookupAllInContext(lookup.text, sentence: lookup.sentence)
            resolved = true
            suggestPack()
            if match == nil, !ScreenshotMode.isActive {
                try? await APIClient.live.send(.init(kind: "unknown", word: lookup.text, context: lookup.sentence))
            }
            switch ScreenshotMode.screen {
            case "word-sheet-meanings-open": meaningsOpen = true
            case "word-sheet-packs": showPacks = true
            case "word-sheet-wrong": showFeedback = true
            default: break
            }
        }
    }

    private func suggestPack() {
        if let e = match?.entry, let key = PackCatalog.suggestedKey(forPos: e.pos) {
            packKey = key
            packSuggested = true
        } else {
            packKey = nil
            packSuggested = false
        }
    }

    /// When a word has several readings ("touche": la touche, toucher), one chip each.
    private var readingChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(matches.indices, id: \.self) { k in
                    let e = matches[k].entry
                    let on = k == reading
                    Button {
                        reading = k
                        meaning = 0
                        meaningsOpen = false
                        suggestPack()
                    } label: {
                        HStack(spacing: 4) {
                            Text(e.display).font(.custom((on ? OnestWeight.semibold : OnestWeight.medium).rawValue, size: 14))
                                .foregroundStyle(on ? Palette.textLink : Palette.textSecondary)
                            Text(e.posLabel).font(.custom(OnestWeight.medium.rawValue, size: 14))
                                .foregroundStyle(Palette.textTertiary)
                        }
                        .padding(.horizontal, 12).frame(height: 32)
                        .background(on ? Palette.surfaceSubtle : Palette.surfaceDefault, in: Capsule())
                        .overlay(Capsule().strokeBorder(on ? Palette.accentDefault : Palette.borderDefault, lineWidth: on ? 1.5 : 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    // MARK: Found

    private func found(_ entry: DictEntry) -> some View {
        let saved = words.first { $0.dictionaryId == entry.id || ($0.matchKey == WordGrammar.stripArticle(entry.display) && $0.pos == entry.pos) }
        let senses = Array(entry.senses.prefix(4))
        let sense = senses.indices.contains(meaning) ? senses[meaning] : senses.first
        let register = Register(dictionary: sense?.register ?? entry.register)
        return FittedSheet {
            VStack(spacing: 32) {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 0) {
                            SheetTopBar { dismiss() }
                            if matches.count > 1 { readingChips.padding(.bottom, 12) }
                            header(entry)
                        }
                        if let register, register != .common {
                            Tag(text: register.label, style: .register)
                        }
                        if senses.count > 1 {
                            meaningPicker(senses)
                        } else if let sense {
                            enRow(shortGloss(sense.gloss))
                        }
                        if let note = FauxAmis.note(for: entry.word) { fauxAmi(note) }
                        if let example = sense?.example, !example.isEmpty {
                            Text(WordSheet.highlight(example, word: WordGrammar.stripArticle(entry.word)))
                                .textRole(.bodyMedium)
                                .foregroundStyle(Palette.textSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16).padding(.vertical, 12)
                                .background(Palette.bgApp, in: RoundedRectangle(cornerRadius: Radius.lg))
                        }
                    }
                    .zIndex(1)
                    Rectangle().fill(Palette.borderDefault).frame(height: 1.5)
                    packField(saved: saved)
                }
                VStack(spacing: 16) {
                    if saved != nil {
                        PillButton(title: "Already in My words", icon: "icon-check-thin", style: .outline, fill: Palette.surfaceSubtle) {}
                            .allowsHitTesting(false)
                    } else {
                        PillButton(title: "Add to my cards", icon: "icon-plus") { add(entry, sense: sense, register: register) }
                    }
                    Button { showFeedback = true } label: {
                        Text("Something wrong with this word?").textRole(.label)
                            .foregroundStyle(Palette.textSecondary)
                            .overlay(alignment: .bottom) { Rectangle().fill(Palette.textSecondary).frame(height: 1.5).offset(y: 2) }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .sheet(isPresented: $showPacks) {
            ChoosePackSheet(title: "Choose a pack for “\(WordGrammar.stripArticle(entry.word))”", selectedKey: packKey, packs: packs) { key in
                packKey = key
                packSuggested = false
                showPacks = false
            }
        }
        .sheet(isPresented: $showFeedback) {
            WordFeedbackSheet(word: WordGrammar.stripArticle(entry.word), entryId: entry.id, context: lookup.sentence) {
                showFeedback = false
                dismiss()
                onFeedbackSent()
            }
        }
    }

    private func header(_ entry: DictEntry) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text(entry.word).textRole(.sheetWord).foregroundStyle(Palette.textPrimary)
                Button { Speech.shared.say(entry.word) } label: {
                    Icon(name: "icon-volume", size: 24)
                        .foregroundStyle(Palette.textLink)
                        .frame(width: 50, height: 50)
                        .background(Palette.surfaceSubtle, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hear \(entry.word)")
            }
            .padding(.bottom, -8)
            if !entry.posLabel.isEmpty {
                Text(entry.posLabel).textRole(.bodyMedium).foregroundStyle(Palette.textTertiary)
            }
            if let label = WordGrammar.formLabel(tags: match?.formTags, pos: entry.pos),
               WordGrammar.fold(lookup.text) != WordGrammar.fold(entry.word) {
                (Text("Here in its \(label): ").foregroundStyle(Palette.textTertiary)
                    + Text(lookup.text).font(.custom(OnestWeight.semibold.rawValue, size: 16)).foregroundStyle(Palette.textSecondary))
                    .textRole(.bodyMedium)
            }
        }
    }

    private func enRow(_ meaning: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            enChip
            Text(meaning).textRole(.translationLarge).foregroundStyle(Palette.textPrimary)
        }
    }

    private var enChip: some View {
        Text("EN").font(.custom(OnestWeight.bold.rawValue, size: 14)).tracking(0.4)
            .foregroundStyle(Palette.textSecondary)
            .padding(.horizontal, 6).frame(height: 24)
            .background(Palette.surfaceChip, in: RoundedRectangle(cornerRadius: Radius.tag))
    }

    private func meaningPicker(_ senses: [DictEntry.Sense]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("Meaning").textRole(.label).foregroundStyle(Palette.textPrimary)
                Text("\(meaning + 1) of \(senses.count)").textRole(.label).foregroundStyle(Palette.textLink)
            }
            Button { withAnimation(.snappy) { meaningsOpen.toggle() } } label: {
                HStack(spacing: 10) {
                    HStack(spacing: 10) {
                        enChip
                        Text(shortGloss(senses[meaning].gloss)).textRole(.translationLarge).foregroundStyle(Palette.textPrimary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Icon(name: "icon-chevron-down", size: 24).foregroundStyle(Palette.textTertiary)
                        .rotationEffect(.degrees(meaningsOpen ? 180 : 0))
                }
                .padding(.leading, 12).padding(.trailing, 16).padding(.vertical, 12)
                .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
                .overlay(RoundedRectangle(cornerRadius: Radius.lg)
                    .strokeBorder(meaningsOpen ? Palette.accentDefault : Palette.borderStrong, lineWidth: meaningsOpen ? 2 : 1.5))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .overlay(alignment: .topLeading) {
                if meaningsOpen {
                    VStack(spacing: 0) {
                        ForEach(senses.indices, id: \.self) { i in
                            if i > 0 { Rectangle().fill(Palette.borderDefault).frame(height: 1.5).padding(.horizontal, 0) }
                            Button {
                                meaning = i
                                withAnimation(.snappy) { meaningsOpen = false }
                            } label: {
                                Text(shortGloss(senses[i].gloss)).textRole(.label)
                                    .foregroundStyle(i == meaning ? Palette.textLink : Palette.textPrimary)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 12).frame(height: 48)
                                    .background(i == meaning ? Palette.bgDecor : .clear, in: RoundedRectangle(cornerRadius: Radius.sm))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                    .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
                    .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(Palette.borderStrong, lineWidth: 1.5))
                    .compositingGroup()
                    .shadow(color: Palette.textLink.opacity(0.12), radius: 12, y: 8)
                    .offset(y: 52 + 8)
                    .transition(.opacity)
                }
            }
        }
        .zIndex(2)
    }

    private func fauxAmi(_ note: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Icon(name: "icon-idea", size: 20)
                Text("Faux ami").font(.custom(OnestWeight.bold.rawValue, size: 16))
            }
            .foregroundStyle(Palette.statusError)
            Text(note).textRole(.bodyMedium).foregroundStyle(Palette.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Palette.accentPinkBg, in: RoundedRectangle(cornerRadius: Radius.lg))
    }

    private func packField(saved: SavedWord?) -> some View {
        let pack = packs.first { $0.key == (saved?.pack?.key ?? packKey) }
        return VStack(alignment: .leading, spacing: 6) {
            Text("Pack").textRole(.label).foregroundStyle(Palette.textPrimary)
            Button { if saved == nil { showPacks = true } } label: {
                HStack(spacing: 10) {
                    HStack(spacing: 12) {
                        PackTile(pack: pack)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(pack?.name ?? "No pack").textRole(.label).foregroundStyle(Palette.textPrimary)
                            if let pack { Text(PackTile.countLabel(pack)).textRole(.caption).foregroundStyle(Palette.textTertiary) }
                        }
                        if pack != nil && packSuggested && saved == nil {
                            HStack(spacing: 6) {
                                Icon(name: "icon-sparkle", size: 20)
                                Text("suggested").textRole(.label)
                            }
                            .foregroundStyle(Palette.textLink)
                            .padding(.leading, 12)
                        }
                    }
                    Spacer(minLength: 0)
                    Icon(name: "icon-chevron-down", size: 24).foregroundStyle(Palette.textTertiary)
                }
                .padding(.leading, 12).padding(.trailing, 16).padding(.vertical, 12)
                .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
                .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(Palette.borderStrong, lineWidth: 1.5))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func add(_ entry: DictEntry, sense: DictEntry.Sense?, register: Register?) {
        var draft = WordDraft()
        draft.term = entry.display
        draft.pos = entry.pos
        draft.gender = entry.gender
        draft.dictionaryId = entry.id
        draft.packKey = packKey
        draft.meanings = [Meaning(translation: shortGloss(sense?.gloss ?? entry.shortMeaning),
                                  example: sense?.example ?? (lookup.sentence.isEmpty ? nil : lookup.sentence),
                                  register: register)]
        chrome.saveNewWord(draft.term, context: context) {
            let toast = WordsModel.store(draft, editing: nil, packs: packs, context: context)
            dismiss()
            onAdded(toast)
        }
    }

    private func shortGloss(_ g: String) -> String {
        let t = g.replacingOccurrences(of: #"\s*\([^)]*\)"#, with: "", options: .regularExpression)
        return t.isEmpty ? g : t
    }

    // MARK: Unknown

    private var unknown: some View {
        FittedSheet {
            VStack(spacing: 32) {
                VStack(spacing: 16) {
                    VStack(spacing: 0) {
                        SheetTopBar { dismiss() }
                        Image("mascot-unknown").resizable().scaledToFit().frame(width: 117, height: 107)
                    }
                    VStack(spacing: 8) {
                        Text("Oups… I don’t know this one.").textRole(.sheetTitle).foregroundStyle(Palette.textPrimary)
                        (Text("“") + Text(lookup.text).font(.custom(OnestWeight.bold.rawValue, size: 16))
                            + Text("” isn’t in my dictionary yet; the team has been notified. In the meantime, you can still add it yourself."))
                            .textRole(.bodyMedium)
                            .foregroundStyle(Palette.textSecondary)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                }
                VStack(spacing: 16) {
                    PillButton(title: "Add it manually", icon: "icon-plus") {
                        dismiss()
                        onAddManually(lookup.text)
                    }
                    PillButton(title: "Close", style: .outline) { dismiss() }
                }
            }
        }
    }
}

/// "Is something wrong with “toucher”?": reason, optional note, Send feedback.
struct WordFeedbackSheet: View {
    let word: String
    let entryId: Int?
    let context: String
    let onSent: () -> Void

    enum Reason: String, CaseIterable, Identifiable {
        case wrong_translation, missing_meaning, wrong_example, wrong_pronunciation, other
        var id: String { rawValue }
        var label: String {
            switch self {
            case .wrong_translation: "Wrong translation"
            case .missing_meaning: "Missing meaning"
            case .wrong_example: "Wrong example or note"
            case .wrong_pronunciation: "Wrong pronunciation"
            case .other: "Something else"
            }
        }
    }

    @State private var reason: Reason = .wrong_translation
    @State private var note = ""
    @State private var sending = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FittedSheet {
            VStack(spacing: 32) {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 16) {
                        SheetTopBar { dismiss() }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Is something wrong with “\(word)”?").textRole(.sheetTitle).foregroundStyle(Palette.textPrimary)
                            Text("Please tell us more so we can fix it.").textRole(.bodyMedium).foregroundStyle(Palette.textSecondary)
                        }
                    }
                    VStack(spacing: 8) {
                        ForEach(Array(Reason.allCases.enumerated()), id: \.element) { i, r in
                            if i > 0 { Rectangle().fill(Palette.borderDefault).frame(height: 1.5) }
                            Button { reason = r } label: {
                                HStack(spacing: 24) {
                                    Text(r.label).textRole(.label).foregroundStyle(Palette.textPrimary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    CheckCircle(isOn: reason == r)
                                }
                                .frame(height: 40)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    TextField("", text: $note, prompt: Text("Tell us more (optional)").foregroundStyle(Palette.textSecondary), axis: .vertical)
                        .font(.custom(OnestWeight.medium.rawValue, size: 16))
                        .foregroundStyle(Palette.textPrimary)
                        .lineLimit(3...5)
                        .padding(12)
                        .frame(minHeight: 84, alignment: .topLeading)
                        .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
                        .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(Palette.borderStrong, lineWidth: 1.5))
                }
                PillButton(title: sending ? "Sending…" : "Send feedback", style: sending ? .disabled : .primary) {
                    sending = true
                    Task {
                        try? await APIClient.live.send(.init(kind: "feedback", word: word, reason: reason.rawValue,
                                                             note: note.isEmpty ? nil : note, entryId: entryId, context: context))
                        onSent()
                    }
                }
            }
        }
    }
}
