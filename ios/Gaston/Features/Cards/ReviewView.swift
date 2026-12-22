import SwiftUI
import SwiftData

/// A review session: today's cards or one pack's. Flip the card, or type the answer;
/// rate it, and FSRS decides when it comes back (gaston-gui's Revision).
struct ReviewView: View {
    let request: ReviewRequest
    let onClose: (String?) -> Void

    enum Side { case front, back }
    struct Result: Equatable { var verdict: Verdict; var closest: String }

    @Environment(\.modelContext) private var context
    @Query private var words: [SavedWord]
    @Query(sort: \Pack.order) private var packs: [Pack]
    @Query private var days: [DayLog]

    @State private var queue: [SavedWord] = []
    @State private var built = false
    @State private var index = 0
    @State private var side: Side = .front
    @State private var typed = ""
    @State private var result: Result?
    @State private var corrected = false
    @State private var picked: Rating?
    @State private var next: [Rating: CardSchedule] = [:]
    @State private var shownAt = Date.now
    @State private var write = false
    @State private var reverse = false
    @State private var counts: [Rating: Int] = [:]
    @State private var repeats: [UUID: Int] = [:]
    @State private var angle: Double = 0
    @State private var lift: CGFloat = 1
    @State private var busy = false
    @State private var showSettings = false
    @State private var openWord: SavedWord?
    @State private var confirmDelete: SavedWord?
    @State private var editor: WordEditorRoute?
    @State private var finished: EndOfReviewView.Summary?
    @State private var showTip = !Tips.seen(Tips.firstReview)
    @FocusState private var answerFocused: Bool

    private var word: SavedWord? { queue.indices.contains(index) ? queue[index] : nil }

    var body: some View {
        ZStack {
            if let finished {
                EndOfReviewView(summary: finished, days: days) { onClose(nil) }
                    .transition(.opacity)
            } else {
                session
            }
        }
        .background(ReviewBackground())
        .onAppear(perform: build)
        .sheet(isPresented: $showSettings) { ReviewSettingsSheet() }
        .sheet(item: $openWord) { w in
            WordSheet(word: w) { openWord = nil; confirmDelete = w } onEdit: {
                openWord = nil
                editor = WordEditorRoute(draft: WordDraft(word: w), editing: w)
            }
        }
        .sheet(item: $confirmDelete) { w in
            ConfirmSheet(icon: "icon-trash", iconTint: Palette.statusError, iconBackground: Palette.statusErrorBg,
                         title: "Delete “\(w.matchKey)”?",
                         message: "Any review progress will also disappear.\nYou’d have to add it again and start over.",
                         primaryTitle: "Yes, delete it", primaryStyle: .destructive, secondaryTitle: "Cancel",
                         onPrimary: { confirmDelete = nil; delete(w) },
                         onSecondary: { confirmDelete = nil }, onClose: { confirmDelete = nil })
        }
        .fullScreenCover(item: $editor) { route in
            NavigationStack {
                WordEditorView(route: route, words: words, packs: packs) { draft in
                    _ = WordsModel.store(draft, editing: route.editing, packs: packs, context: context)
                    editor = nil
                }
            }
        }
    }

    // MARK: Session

    @ViewBuilder private var session: some View {
        if let word {
            VStack(spacing: 32) {
                header
                card(word)
                    .id(index)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                below(word)
                if showTip && !write { ReviewTip(flipped: side == .back) }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, Layout.pageTop)
        } else {
            Color.clear
        }
    }

    private var header: some View {
        HStack(spacing: 32) {
            CircleIconButton(icon: "icon-x", iconSize: 30, label: "Stop reviewing", action: quit)
            HStack(spacing: 12) {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Palette.borderGrabber)
                        Capsule().fill(Palette.ctaPrimaryBg)
                            .frame(width: g.size.width * Double(min(index + 1, queue.count)) / Double(max(queue.count, 1)))
                            .animation(.timingCurve(0.32, 0.72, 0, 1, duration: 0.5), value: index)
                    }
                }
                .frame(height: 6)
                Text("\(min(index + 1, queue.count))/\(queue.count)").font(.onest(.bold, 14)).foregroundStyle(Palette.textTertiary)
                    .monospacedDigit()
            }
            CircleIconButton(icon: "icon-sliders", label: "Review settings") { showSettings = true }
        }
    }

    // MARK: Card

    private func card(_ w: SavedWord) -> some View {
        // Tags at the top, the word in the middle, the example (and hint) at the bottom.
        VStack(spacing: 0) {
            tags(w)
            Spacer(minLength: 12)
            if side == .front { frontWord(w) } else { backWord(w) }
            Spacer(minLength: 12)
            if side == .front { frontBottom(w) } else { backBottom(w) }
        }
        .padding(24)
        .frame(maxWidth: 330)
        .frame(height: 400)
        // the shadow belongs to the card's shape only, not to what sits on it
        .background(
            RoundedRectangle(cornerRadius: Radius.xl)
                .fill(Palette.surfaceDefault)
                .shadow(color: Color(hex: 0x19339E, opacity: lift > 1 ? 0.22 : 0.15), radius: lift > 1 ? 24 : 13, y: lift > 1 ? 12 : 2)
        )
        .scaleEffect(lift)
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        .contentShape(Rectangle())
        .onTapGesture { if !write && side == .front { flip() } }
        // hold the card: the word's sheet (edit, pack, delete) instead of flipping
        .onLongPressGesture(minimumDuration: 0.6) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            openWord = w
        }
    }

    private func tags(_ w: SavedWord) -> some View {
        HStack(spacing: 8) {
            if w.isNew { Tag(text: "New", style: .progressNew, focused: true) }
            if let pack = w.pack { Tag(text: pack.name, style: .pack, focused: true) }
            if let r = w.register, r != .common { Tag(text: r.label, style: .register, focused: true) }
        }
    }

    private func frontWord(_ w: SavedWord) -> some View {
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text(reverse ? w.translation : w.term)
                    .font(.onest(.bold, 32)).tracking(-0.5).foregroundStyle(Palette.textPrimary)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6)
                if !w.posLabel.isEmpty { Text(w.posLabel).font(.onest(.semibold, 20)).foregroundStyle(Palette.textTertiary) }
            }
            if !reverse { speaker(w) }
        }
    }

    private func frontBottom(_ w: SavedWord) -> some View {
        VStack(spacing: 12) {
            example(w, blank: reverse)
            if !write {
                Text("Tap the card to flip it").font(.onest(.semibold, 16)).foregroundStyle(Palette.textTertiary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func backWord(_ w: SavedWord) -> some View {
        VStack(spacing: 12) {
            VStack(spacing: 4) {
                HStack(spacing: 8) {
                    Text(w.term).font(.onest(.semibold, 18)).tracking(-0.5).foregroundStyle(Palette.textSecondary)
                    if reverse { speaker(w, small: true) }
                }
                if !w.posLabel.isEmpty { Text(w.posLabel).font(.onest(.medium, 16)).foregroundStyle(Palette.textTertiary) }
            }
            HStack(spacing: 8) {
                Text("EN").font(.onest(.bold, 16)).tracking(0.49).foregroundStyle(Palette.textSecondary)
                    .padding(.horizontal, 7.35).frame(height: 29.4)
                    .background(Palette.surfaceChip, in: RoundedRectangle(cornerRadius: Radius.tag))
                Text(w.translation).font(.onest(.bold, 32)).tracking(-0.5).foregroundStyle(Palette.textPrimary)
                    .lineLimit(2).minimumScaleFactor(0.5).multilineTextAlignment(.center)
            }
        }
    }

    @ViewBuilder private func backBottom(_ w: SavedWord) -> some View {
        VStack(spacing: 12) {
            if let result { verdict(result) } else { example(w, blank: false) }
        }
    }

    private func speaker(_ w: SavedWord, small: Bool = false) -> some View {
        Button { Speech.shared.say(w.term) } label: {
            Icon(name: "icon-volume", size: small ? 18 : 24).foregroundStyle(Palette.textLink)
                .frame(width: small ? 34 : 50, height: small ? 34 : 50)
                .background(Palette.surfaceSubtle, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Hear \(w.term)")
    }

    @ViewBuilder private func example(_ w: SavedWord, blank: Bool) -> some View {
        if let sentence = w.meanings.compactMap(\.example).first(where: { !$0.isEmpty }) {
            if blank {
                if let parts = Blank.out(sentence, word: w.term) {
                    exampleBox(parts.reduce(Text("")) { t, p in
                        switch p {
                        case .text(let s): t + Text(s)
                        case .blank: t + Text("─────").font(.onest(.extraBold, 16))
                        }
                    })
                }
            } else {
                exampleBox(Text(WordSheet.highlight(sentence, word: w.matchKey)))
            }
        }
    }

    private func exampleBox(_ text: Text) -> some View {
        text.textRole(.bodyMedium).foregroundStyle(Palette.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(Palette.bgApp, in: RoundedRectangle(cornerRadius: Radius.lg))
    }

    @ViewBuilder private func verdict(_ r: Result) -> some View {
        let (icon, title, tint, bg) = verdictLook(r.verdict)
        HStack(alignment: .top, spacing: 6) {
            Icon(name: icon, size: 20).foregroundStyle(tint).padding(.top, 2)
            (Text(title).font(.onest(.bold, 16)).foregroundStyle(tint)
             + Text(r.verdict == .bad && !corrected ? " " : ". ").foregroundStyle(tint)
             + (typed.isEmpty ? Text("No answer this time.").foregroundStyle(Palette.textPrimary)
                : Text("You wrote “").foregroundStyle(Palette.textPrimary) + Text(typed).font(.onest(.bold, 16)).foregroundStyle(Palette.textPrimary)
                  + Text("”.").foregroundStyle(Palette.textPrimary)))
                .textRole(.bodyMedium)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(bg, in: RoundedRectangle(cornerRadius: Radius.lg))
        if r.verdict != .ok && !corrected && !typed.isEmpty {
            Button("It was correct") {
                corrected = true
                picked = .good
            }
            .font(.onest(.semibold, 16)).foregroundStyle(Palette.textTertiary)
            .frame(maxWidth: .infinity)
        }
    }

    private func verdictLook(_ v: Verdict) -> (String, String, Color, Color) {
        if corrected { return ("icon-check-circle-2", "Counted as correct", Palette.textSecondary, Palette.statusSuccessBg) }
        switch v {
        case .ok: return ("icon-check-circle-2", "Exactly", Palette.textSecondary, Palette.statusSuccessBg)
        case .near: return ("icon-circle-alert", "Almost", Palette.textSecondary, Palette.statusWarningBg)
        case .bad: return ("icon-circle-x", "Oh non...", Palette.statusError, Palette.accentPinkBg)
        }
    }

    // MARK: Below the card

    @ViewBuilder private func below(_ w: SavedWord) -> some View {
        if side == .front {
            if write { AnswerField(text: $typed, placeholder: reverse ? "Type the word in French" : "Type the word in English",
                                   focused: $answerFocused, onSubmit: submit) }
        } else {
            VStack(spacing: 32) {
                HStack(spacing: 12) {
                    ForEach(Rating.allCases) { r in ratingButton(r) }
                }
                .frame(maxWidth: 330)
                if write {
                    PillButton(title: "Continue", style: picked == nil ? .disabled : .primary) { if let picked { rate(picked) } }
                        .frame(maxWidth: 330)
                }
            }
            .transition(.opacity.combined(with: .offset(y: 6)))
        }
    }

    private func ratingButton(_ r: Rating) -> some View {
        let color: Color = switch r {
        case .again: Palette.statusError
        case .hard: Palette.statusWarning
        case .good: Palette.statusSuccess
        case .easy: Palette.accentDefault
        }
        let on = picked == r
        return Button { if write { picked = r } else { rate(r) } } label: {
            VStack(spacing: 4) {
                Text(r.label).font(.onest(.bold, 16)).foregroundStyle(color)
                Text(next[r].map { FSRS.label(from: shownAt, to: $0.due) } ?? "").font(.onest(.semibold, 16)).foregroundStyle(Palette.textTertiary)
            }
            .tracking(-0.5)
            .padding(12)
            .frame(maxWidth: .infinity)
            .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.md))
            .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(r == .again ? Palette.statusBadge : color, lineWidth: on ? 1.5 : 0))
        }
        .buttonStyle(.plain)
    }

    // MARK: Actions

    private func build() {
        guard !built else { return }
        built = true
        let pack = request.packKey.flatMap { key in packs.first { $0.key == key } }
        var q = Review.session(words: words, pack: pack, day: Review.day(context))
        if ScreenshotMode.isActive {
            // the mockups show "la boulangerie" (or "le boulot") as the 4th of 12 cards
            let focus = ScreenshotMode.screen == "review-register" ? "le boulot" : "la boulangerie"
            q.removeAll { $0.term == focus }
            q = Array(q.prefix(11))
            if let w = words.first(where: { $0.term == focus }) { q.insert(w, at: min(3, q.count)) }
        }
        queue = q
        if ScreenshotMode.isActive { index = min(3, max(q.count - 1, 0)) }
        guard !queue.isEmpty else { onClose(nil); return }
        startCard()
        applyScreenshotState()
    }

    private func startCard() {
        guard let w = word else { return }
        let mode = ReviewSettings.mode, dir = ReviewSettings.direction
        // Mix: new words are turned over, words already reviewed are typed
        write = mode == .type || (mode == .mix && !w.isNew)
        // Mix: a new word is always shown in French first; a reviewed one goes either way
        reverse = dir == .english || (dir == .mix && !w.isNew && Bool.random())
        shownAt = .now
        next = FSRS.preview(w.schedule, now: shownAt, retention: ReviewSettings.retention)
        side = .front; typed = ""; result = nil; picked = nil; corrected = false
        angle = 0; lift = 1
        if !reverse { readAloud(w) }
        if write {
            Task { try? await Task.sleep(for: .milliseconds(350)); answerFocused = true }
        }
    }

    private func readAloud(_ w: SavedWord) {
        guard ReviewSettings.autoplayAudio, !ScreenshotMode.isActive else { return }
        Speech.shared.say(w.term)
    }

    /// One continuous turn: the first half speeds up, the face changes at 90°, the second half settles.
    private func flip() {
        guard !busy, side == .front else { return }
        busy = true
        answerFocused = false
        withAnimation(.timingCurve(0.45, 0, 0.85, 0.55, duration: 0.23)) { angle = 90; lift = 1.06 } completion: {
            side = .back
            if reverse, let w = word { readAloud(w) }
            angle = -90
            withAnimation(.timingCurve(0.12, 0.59, 0.25, 1, duration: 0.38)) { angle = 0; lift = 1 } completion: { busy = false }
        }
    }

    private func submit() {
        guard let w = word, side == .front else { return }
        let answer = typed.trimmingCharacters(in: .whitespaces)
        typed = answer
        var r: (Verdict, String)
        if reverse {
            r = AnswerCheck.checkFrench(answer, word: w.term, tolerateTypos: ReviewSettings.tolerateTypos, tolerateAccents: ReviewSettings.tolerateAccents)
        } else {
            let more = w.dictionaryId.flatMap { GastonDictionary.shared.entry($0) }?.senses.map(\.gloss) ?? []
            r = AnswerCheck.checkEnglish(answer, translation: w.translation, more: more, tolerateTypos: ReviewSettings.tolerateTypos)
        }
        result = Result(verdict: r.0, closest: r.1)
        picked = r.0 == .ok ? .good : r.0 == .near ? .hard : .again
        flip()
    }

    private func rate(_ g: Rating) {
        guard !busy, let w = word, let card = next[g] else { return }
        if showTip { Tips.markSeen(Tips.firstReview); withAnimation { showTip = false } }
        counts[g, default: 0] += 1
        Review.rate(w, card, context: context)
        // cards due again within the hour come back at the end of this session
        let r = repeats[w.id] ?? 0
        if card.due.timeIntervalSinceNow < 3600 && r < 3 {
            repeats[w.id] = r + 1
            queue.append(w)
        }
        if index + 1 >= queue.count {
            finish()
        } else {
            withAnimation(.timingCurve(0.32, 0.72, 0, 1, duration: 0.38)) {
                index += 1
                startCard()
            }
        }
    }

    private func finish() {
        let finishedDay = Review.finishDayIfDone(words: words, context: context)
        withAnimation(.easeInOut(duration: 0.3)) {
            finished = .init(counts: counts, finishedDay: finishedDay, practice: request.packKey != nil)
        }
    }

    private func quit() {
        // a session stopped halfway still counts as done if nothing is left for today
        _ = Review.finishDayIfDone(words: words, context: context)
        onClose(nil)
    }

    private func delete(_ w: SavedWord) {
        let wasCurrent = word?.id == w.id
        queue.removeAll { $0.id == w.id }
        context.delete(w)
        try? context.save()
        if queue.isEmpty { onClose("“\(w.matchKey)” was deleted."); return }
        if wasCurrent { index = min(index, queue.count - 1); startCard() }
    }

    private func applyScreenshotState() {
        guard let screen = ScreenshotMode.screen, screen.hasPrefix("review") else { return }
        switch screen {
        case "review-flip-back", "review-register", "review-tip-back": side = .back
        case "review-type-front": write = true; answerFocused = false
        case "review-type-active": write = true; typed = "bakery"
        case "review-english": write = true; reverse = true
        case "review-type-good", "review-type-hard", "review-type-again", "review-type-corrected":
            write = true
            typed = screen == "review-type-good" ? "bakery" : screen == "review-type-again" ? "library" : "bakey"
            let v: Verdict = screen == "review-type-good" ? .ok : screen == "review-type-again" ? .bad : .near
            result = Result(verdict: v, closest: "bakery")
            corrected = screen == "review-type-corrected"
            picked = corrected ? .good : v == .ok ? .good : v == .near ? .hard : .again
            side = .back
        case "review-settings": showSettings = true
        case "review-end", "review-reminder":
            finished = .init(counts: [.again: 1, .hard: 2, .good: 7, .easy: 2], finishedDay: true, practice: false)
        default: break
        }
    }
}

/// Answer box with the send button (accent when there's text).
struct AnswerField: View {
    @Binding var text: String
    let placeholder: String
    var focused: FocusState<Bool>.Binding
    let onSubmit: () -> Void

    var body: some View {
        let has = !text.trimmingCharacters(in: .whitespaces).isEmpty
        VStack(spacing: 12) {
            HStack(spacing: 0) {
                TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Palette.textTertiary))
                    .font(.onest(.medium, 16)).foregroundStyle(Palette.textPrimary)
                    .tint(Palette.accentDefault)
                    .focused(focused)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { if has { onSubmit() } }
                Button(action: onSubmit) {
                    Icon(name: "icon-arrow-up", size: 24).foregroundStyle(Palette.textOnCta)
                        .frame(width: 44, height: 44)
                        .background(has ? Palette.accentDefault : Palette.borderGrabber, in: RoundedRectangle(cornerRadius: Radius.md))
                }
                .buttonStyle(.plain)
                .disabled(!has)
                .accessibilityLabel("Check my answer")
            }
            .padding(.leading, 16).padding(.trailing, 8).frame(height: 63)
            .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
            .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(Palette.accentDefault, lineWidth: 2))
            .background(RoundedRectangle(cornerRadius: Radius.lg + 2).fill(Palette.accentHighlight).padding(-2))
            .frame(maxWidth: 330)
            Button("I don’t know") { text = ""; onSubmit() }
                .font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary)
        }
    }
}

/// bg/app with three slow decor circles.
struct ReviewBackground: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            Palette.bgApp
            ForEach([(-85.0, 403.0), (225.0, 603.0), (215.0, -140.0)], id: \.0) { x, y in
                Circle().fill(Palette.bgDecor).frame(width: 270, height: 270).offset(x: x, y: y)
            }
        }
        .ignoresSafeArea()
    }
}

/// "Review settings": answer type and language order, applied from the next card.
struct ReviewSettingsSheet: View {
    @State private var mode = ReviewSettings.mode
    @State private var direction = ReviewSettings.direction
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FittedSheet {
            VStack(spacing: 32) {
                VStack(alignment: .leading, spacing: 32) {
                    VStack(alignment: .leading, spacing: 16) {
                        SheetTopBar { dismiss() }
                        SheetHeading(title: "Review settings", subtitle: "Your changes will apply from the next card.")
                    }
                    group("Answer type", [("Flip the card", ReviewSettings.Mode.flip), ("Type the answer", .type), ("Mix of both", .mix)], $mode)
                    group("Language order", [("French first", ReviewSettings.Direction.french), ("English first", .english), ("Mix of both", .mix)], $direction)
                }
                PillButton(title: "Save changes") {
                    ReviewSettings.mode = mode
                    ReviewSettings.direction = direction
                    dismiss()
                }
            }
        }
    }

    private func group<V: Hashable>(_ title: String, _ options: [(String, V)], _ value: Binding<V>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary)
            VStack(spacing: 12) {
                ForEach(options, id: \.0) { label, v in
                    let on = value.wrappedValue == v
                    Button { value.wrappedValue = v } label: {
                        HStack(spacing: 12) {
                            Text(label).font(.onest(on ? .semibold : .medium, 16)).foregroundStyle(Palette.textPrimary)
                            Spacer()
                            ZStack {
                                Circle().fill(Palette.surfaceDefault)
                                Circle().strokeBorder(on ? Palette.accentDefault : Palette.borderStrong, lineWidth: 2.17)
                                if on { Circle().fill(Palette.accentDefault).frame(width: 13, height: 13) }
                            }
                            .frame(width: 26, height: 26)
                        }
                        .padding(16)
                        .background(on ? Palette.bgApp : Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
                        .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(on ? Palette.accentDefault : Palette.borderDefault, lineWidth: on ? 2.5 : 1.5))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
