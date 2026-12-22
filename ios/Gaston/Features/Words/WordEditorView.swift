import SwiftUI
import SwiftData

/// New word / Edit word: French word with dictionary matching, meanings, register, pack.
struct WordEditorView: View {
    let route: WordEditorRoute
    let words: [SavedWord]
    let packs: [Pack]
    let onSave: (WordDraft) -> Void

    @State private var draft: WordDraft
    @State private var showPacks = false
    @State private var confirmDiscard = false
    @FocusState private var focus: Field?
    @Environment(\.dismiss) private var dismiss

    enum Field: Hashable { case term, translation(Int), example(Int) }

    init(route: WordEditorRoute, words: [SavedWord], packs: [Pack], onSave: @escaping (WordDraft) -> Void) {
        self.route = route
        self.words = words
        self.packs = packs
        self.onSave = onSave
        _draft = State(initialValue: route.draft)
    }

    private var isEditing: Bool { route.editing != nil }
    private var duplicate: Bool {
        let key = WordGrammar.stripArticle(draft.term)
        return !key.isEmpty && words.contains { $0.matchKey == key && $0.id != route.editing?.id && ($0.pos == nil || draft.pos == nil || $0.pos == draft.pos) }
    }
    private var matches: [DictEntry] {
        guard focus == .term, !draft.filledByGaston, draft.term.count >= 2 else { return [] }
        return GastonDictionary.shared.search(draft.term, limit: 3)
    }
    private var matching: Bool { focus == .term && !draft.filledByGaston && draft.term.count >= 2 }
    private var changed: Bool { draft != route.draft }

    var body: some View { page.paywallHost() }

    @ViewBuilder private var page: some View {
        VStack(spacing: 24) {
            topBar
            ScrollView {
                VStack(spacing: 24) {
                    termField
                    ForEach(draft.meanings.indices, id: \.self) { i in
                        meaningFields(i)
                            .opacity(matching ? 0.3 : 1)
                    }
                    if draft.meanings.count < 4 {
                        Button { draft.meanings.append(Meaning(translation: "")) } label: {
                            HStack(spacing: 4) {
                                Icon(name: "icon-plus", size: 20)
                                Text("Add another meaning").textRole(.label)
                                    .overlay(alignment: .bottom) { Rectangle().frame(height: 1.5).offset(y: 2) }
                            }
                            .foregroundStyle(Palette.textLink)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, -8)
                        .opacity(matching ? 0.3 : 1)
                    }
                    packField.opacity(matching ? 0.3 : 1)
                    PillButton(title: isEditing ? "Save changes" : "Add to my cards", icon: isEditing ? nil : "icon-plus",
                               style: draft.isComplete && !duplicate ? .primary : .disabled) { onSave(draft) }
                }
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .padding(.horizontal, 20)
        .padding(.top, Layout.pageTop)
        .background(DecorBackground())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showPacks) {
            ChoosePackSheet(title: "Choose a pack for “\(WordGrammar.stripArticle(draft.term).isEmpty ? "this word" : WordGrammar.stripArticle(draft.term))”",
                            selectedKey: draft.packKey, packs: packs) { key in
                draft.packKey = key
                draft.packSuggested = false
                showPacks = false
            }
        }
        .sheet(isPresented: $confirmDiscard) {
            ConfirmSheet(icon: "icon-pencil-x", iconTint: Palette.textLink, iconBackground: Palette.bgDecor,
                         title: "Discard this word?", message: "Your changes won’t be saved.",
                         primaryTitle: "Keep editing", primaryStyle: .primary, secondaryTitle: "Discard",
                         onPrimary: { confirmDiscard = false },
                         onSecondary: { confirmDiscard = false; dismiss() },
                         onClose: { confirmDiscard = false })
        }
        .onAppear {
            switch ScreenshotMode.screen {
            case "words-new-matching": focus = .term
            case "words-choose-pack": showPacks = true
            case "words-discard": confirmDiscard = true
            default: break
            }
        }
    }

    private var topBar: some View {
        HStack {
            Button(action: close) {
                Icon(name: "icon-chevron-left", size: 30)
                    .foregroundStyle(Palette.textLink)
                    .frame(width: 50, height: 50)
                    .background(Palette.bgGlass, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back")
            Spacer()
            Text(isEditing ? "Edit word" : "New word").textRole(.navTitle).foregroundStyle(Palette.textPrimary)
            Spacer()
            Color.clear.frame(width: 50, height: 50)
        }
    }

    private func close() {
        if changed { confirmDiscard = true } else { dismiss() }
    }

    // MARK: French word

    private var termField: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                FieldLabel(title: "French word")
                VStack(alignment: .leading, spacing: 4) {
                    InputBox(text: $draft.term, placeholder: "e.g. la pomme", focus: $focus, field: .term,
                             state: duplicate ? .error : (focus == .term ? .focused : .normal))
                        .onChange(of: draft.term) { old, new in
                            if draft.filledByGaston && focus == .term && new != old { draft.filledByGaston = false }
                        }
                    if duplicate {
                        Text("This word is already in My words.").textRole(.captionSemibold).foregroundStyle(Palette.statusError)
                    }
                }
            }
            .overlay(alignment: .topLeading) {
                if matching {
                    matchList.offset(y: 78 + 8).zIndex(1)
                }
            }
            .zIndex(1)
            if draft.filledByGaston {
                HStack(spacing: 12) {
                    HStack(spacing: 6) {
                        Icon(name: "icon-sparkle", size: 20)
                        Text("Filled in with help from Gaston").textRole(.rowLabel)
                    }
                    .foregroundStyle(Palette.textLink)
                    Button("Clear") { withAnimation { draft.clearGastonFill() } }
                        .font(.custom(OnestWeight.semibold.rawValue, size: 16)).tracking(-0.5)
                        .foregroundStyle(Palette.textSecondary)
                        .overlay(alignment: .bottom) { Rectangle().fill(Palette.textSecondary).frame(height: 1).offset(y: 1) }
                        .buttonStyle(.plain)
                }
            }
        }
        .zIndex(1)
    }

    private var matchList: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !matches.isEmpty {
                Text("From Gaston’s dictionary").textRole(.sectionLabel).foregroundStyle(Palette.textSecondary)
                ForEach(Array(matches.enumerated()), id: \.element.id) { i, e in
                    Button {
                        withAnimation { draft.fill(from: e) }
                        focus = nil
                    } label: {
                        WordRow(term: e.display, posLabel: e.posLabel, meaning: e.shortMeaning) { EmptyView() }
                    }
                    .buttonStyle(.plain)
                    Rectangle().fill(Palette.borderDefault).frame(height: 1.5)
                }
            }
            Button { focus = .translation(0) } label: {
                HStack(spacing: 6) {
                    Icon(name: "icon-plus", size: 20)
                    Text("Add “\(draft.term.trimmingCharacters(in: .whitespaces))” myself").textRole(.wordTerm)
                }
                .foregroundStyle(Palette.textLink)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
        .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(Palette.borderDefault, lineWidth: 1))
        .compositingGroup()
        .shadow(color: Palette.textLink.opacity(0.12), radius: 12, y: 8)
    }

    // MARK: Meanings

    private func meaningFields(_ i: Int) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            if i > 0 { Rectangle().fill(Palette.borderDefault).frame(height: 1.5) }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    FieldLabel(title: "English translation")
                    if draft.meanings.count > 1 {
                        Text("Meaning \(i + 1)").textRole(.label).foregroundStyle(Palette.textLink)
                        if i > 0 {
                            Button("Remove") { withAnimation { _ = draft.meanings.remove(at: i) } }
                                .font(.custom(OnestWeight.semibold.rawValue, size: 16))
                                .foregroundStyle(Palette.textSecondary)
                                .overlay(alignment: .bottom) { Rectangle().fill(Palette.textSecondary).frame(height: 1).offset(y: 1) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                InputBox(text: $draft.meanings[i].translation, placeholder: "e.g. apple", focus: $focus, field: .translation(i),
                         state: focus == .translation(i) ? .focused : .normal)
            }
            VStack(alignment: .leading, spacing: 6) {
                FieldLabel(title: "Example sentence", optional: true)
                InputBox(text: Binding(get: { draft.meanings[i].example ?? "" }, set: { draft.meanings[i].example = $0.isEmpty ? nil : $0 }),
                         placeholder: "e.g. J’ai mangé une délicieuse pomme rouge ce midi.", focus: $focus, field: .example(i),
                         state: focus == .example(i) ? .focused : .normal, multiline: true)
            }
            VStack(alignment: .leading, spacing: 8) {
                FieldLabel(title: "Register", optional: true)
                HStack(spacing: 8) {
                    ForEach(Register.allCases) { r in
                        let on = draft.meanings[i].register == r
                        Button { draft.meanings[i].register = on ? nil : r } label: {
                            Text(r.label).textRole(.rowLabel)
                                .foregroundStyle(on ? Palette.textLink : Palette.textSecondary)
                                .frame(maxWidth: .infinity).frame(height: 50)
                                .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.md))
                                .overlay { if on { RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Palette.accentDefault, lineWidth: 1.5) } }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: Pack

    private var packField: some View {
        let pack = packs.first { $0.key == draft.packKey }
        return VStack(alignment: .leading, spacing: 6) {
            FieldLabel(title: "Pack")
            Button { showPacks = true } label: {
                HStack(spacing: 10) {
                    HStack(spacing: 12) {
                        PackTile(pack: pack)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(pack?.name ?? "No pack").textRole(.label).foregroundStyle(Palette.textPrimary)
                            if let pack { Text(PackTile.countLabel(pack)).textRole(.caption).foregroundStyle(Palette.textTertiary) }
                        }
                        if pack != nil && draft.packSuggested {
                            HStack(spacing: 6) {
                                Icon(name: "icon-sparkle", size: 20)
                                Text("suggested").textRole(.rowLabel)
                            }
                            .foregroundStyle(Palette.textLink)
                            .padding(.leading, 12)
                        }
                    }
                    Spacer()
                    Icon(name: "icon-chevron-down", size: 24).foregroundStyle(Palette.textSecondary)
                }
                .padding(16)
                .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Form pieces

struct FieldLabel: View {
    let title: String
    var optional = false

    var body: some View {
        (Text(title).foregroundStyle(Palette.textPrimary)
            + Text(optional ? " (optional)" : "").foregroundStyle(Palette.textTertiary))
            .font(.custom(OnestWeight.semibold.rawValue, size: 16))
    }
}

struct InputBox<F: Hashable>: View {
    enum Look { case normal, focused, error }

    @Binding var text: String
    let placeholder: String
    var focus: FocusState<F?>.Binding
    let field: F
    var state: Look = .normal
    var multiline = false

    var body: some View {
        TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Palette.textTertiary), axis: multiline ? .vertical : .horizontal)
            .font(.custom(OnestWeight.medium.rawValue, size: 16))
            .foregroundStyle(Palette.textPrimary)
            .tint(Palette.accentDefault)
            .lineLimit(multiline ? 3...6 : 1...1)
            .focused(focus, equals: field)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .padding(16)
            .frame(minHeight: multiline ? 95 : 52, alignment: .topLeading)
            .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
            .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(borderColor, lineWidth: state == .focused ? 2 : 1.5))
            .background {
                if state == .focused {
                    RoundedRectangle(cornerRadius: Radius.lg).stroke(Palette.accentHighlight, lineWidth: 4).padding(-1)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { focus.wrappedValue = field }
    }

    private var borderColor: Color {
        switch state {
        case .normal: Palette.borderStrong
        case .focused: Palette.accentDefault
        case .error: Palette.statusBadge
        }
    }
}
