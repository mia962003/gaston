import SwiftUI
import SwiftData

/// Home: greeting, today's review, the week's streak, a way into search, and the word of the day.
struct HomeView: View {
    @Environment(AppChrome.self) private var chrome
    @Environment(\.modelContext) private var context
    @Query private var words: [SavedWord]
    @Query private var days: [DayLog]
    @State private var review: ReviewRequest?
    @State private var toast: ToastMessage?
    @State private var wordOfTheDay: WordOfTheDay?

    private var today: DayLog? { days.first { $0.date == DayLog.key() } }
    private var queue: ReviewQueue { ReviewQueue.today(words: words, day: today) }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                reviewCard
                StreakCard(days: days)
                searchButton
                if let w = wordOfTheDay {
                    WordOfTheDayCard(word: w, saved: isSaved(w)) { add(w) }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, Layout.pageTop)
            .padding(.bottom, 108)
        }
        .scrollIndicators(.hidden)
        .background(DecorBackground())
        .toast($toast)
        .fullScreenCover(item: $review) { request in
            ReviewView(request: request) { result in
                review = nil
                if let result { toast = ToastMessage(text: result) }
            }
        }
        .onAppear {
            wordOfTheDay = WordOfTheDay.today(saved: words)
            if ScreenshotMode.screen == "home-review" { review = ReviewRequest() }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Greeting.title(name: ProfileInfo.name))
                .font(.onest(.bold, 24)).tracking(-0.5).foregroundStyle(Palette.textPrimary)
            Text(Date.now.formatted(.dateTime.month(.wide).day().locale(Locale(identifier: "en_US"))))
                .font(.onest(.semibold, 16)).foregroundStyle(Palette.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Today's review

    @ViewBuilder private var reviewCard: some View {
        let q = queue
        let reviewed = today?.reviewed ?? 0
        if q.total > 0 {
            let progress = reviewed == 0 ? 0 : Double(reviewed) / Double(reviewed + q.total)
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Today’s review").font(.onest(.bold, 20)).tracking(-0.4).foregroundStyle(Palette.textPrimary)
                    Text("\(q.total == 1 ? "1 card" : "\(q.total) cards") · about \(Self.minutes(q.total)) min")
                        .font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary)
                }
                HStack(spacing: 12) {
                    ProgressRing(progress: progress)
                    PillButton(title: reviewed > 0 ? "Continue reviewing" : "Start reviewing", icon: "icon-play") {
                        review = ReviewRequest()
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 32)
                    .fill(LinearGradient(colors: [Color(hex: 0xE2EAFF), Color(hex: 0xC4D4FF)],
                                         startPoint: UnitPoint(x: 0.36, y: -0.28), endPoint: UnitPoint(x: 0.64, y: 1.27)))
                    .shadow(color: Color(hex: 0x19339E, opacity: 0.10), radius: 12, y: 8)
            )
            .overlay(alignment: .topTrailing) {
                Image("mascot-home").resizable().scaledToFit().frame(width: 113, height: 104)
                    .rotationEffect(.degrees(1))
                    .offset(x: -41, y: -29)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        } else {
            HomeRestCard(doneToday: today?.done == true || reviewed > 0)
        }
    }

    /// About 16 seconds a card, rounded up.
    static func minutes(_ cards: Int) -> Int { max(1, Int((Double(cards) * 16 / 60).rounded(.up))) }

    // MARK: Search

    private var searchButton: some View {
        Button {
            chrome.focusWordsSearch = true
            chrome.tab = .words
        } label: {
            HStack(spacing: 12) {
                Icon(name: "icon-search", size: 22).foregroundStyle(Palette.textTertiary)
                Text("Search for a word").font(.onest(.medium, 16)).foregroundStyle(Palette.textTertiary)
                Spacer(minLength: 0)
                Icon(name: "icon-arrow-right", size: 24).foregroundStyle(Palette.textOnCta)
                    .frame(width: 44, height: 44)
                    .background(Palette.ctaPrimaryBg, in: Circle())
            }
            .padding(.leading, 20).padding(.trailing, 10).padding(.vertical, 8)
            .background(Palette.surfaceDefault, in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.borderDefault, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Search for a word")
    }

    // MARK: Word of the day

    private func isSaved(_ w: WordOfTheDay) -> Bool {
        words.contains { WordGrammar.fold(WordGrammar.stripArticle($0.term)) == WordGrammar.fold(WordGrammar.stripArticle(w.fr)) }
    }

    private func add(_ w: WordOfTheDay) {
        guard !isSaved(w) else { return }
        chrome.saveNewWord(w.fr, context: context) { save(w) }
    }

    private func save(_ w: WordOfTheDay) {
        let packKey = PackCatalog.suggestedKey(forPos: w.pos)
        let pack = (try? context.fetch(FetchDescriptor<Pack>()))?.first { $0.key == packKey }
        let entry = GastonDictionary.shared.lookup(w.fr).first
        let word = SavedWord(term: w.fr, pos: w.pos, gender: w.gender,
                             meanings: [Meaning(translation: w.en, example: w.example, register: nil)],
                             pack: pack, dictionaryId: entry?.id)
        word.source = "word-of-the-day"
        context.insert(word)
        try? context.save()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        toast = ToastMessage(text: "“\(w.fr)” was added to your cards.")
    }
}

// MARK: - Greeting

enum Greeting {
    /// "Bon vendredi, Mia !", or "Bon vendredi !" with no name. French spacing before the "!".
    static func title(name: String, date: Date = .now) -> String {
        let day = date.formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "fr_FR")))
        let who = name.trimmingCharacters(in: .whitespaces)
        return who.isEmpty ? "Bon \(day)\u{202F}!" : "Bon \(day), \(who)\u{202F}!"
    }
}

// MARK: - Progress ring

/// 52 pt ring: blue share of today's cards done, the percentage in the middle.
struct ProgressRing: View {
    let progress: Double

    var body: some View {
        ZStack {
            Circle().fill(Palette.borderFocus.opacity(0.14))
            PieSlice(progress: progress).fill(Palette.ctaPrimaryBg)
            Circle().fill(Palette.surfaceSubtle).frame(width: 41, height: 41)
            Text("\(Int((progress * 100).rounded()))%")
                .font(.onest(.bold, progress >= 0.995 ? 14 : 16)).foregroundStyle(Palette.textLink)
                .monospacedDigit()
        }
        .frame(width: 52, height: 52)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int((progress * 100).rounded())) percent of today’s review done")
    }
}

struct PieSlice: Shape {
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    func path(in r: CGRect) -> Path {
        var p = Path()
        guard progress > 0 else { return p }
        let c = CGPoint(x: r.midX, y: r.midY)
        p.move(to: c)
        p.addArc(center: c, radius: r.width / 2, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * min(progress, 1)), clockwise: false)
        p.closeSubpath()
        return p
    }
}

// MARK: - Nothing (left) to review

/// Shown in place of today's review once it's done, or when there's nothing to review.
struct HomeRestCard: View {
    let doneToday: Bool
    var body: some View {
        HStack(spacing: 20) {
            Image("mascot-nothing").resizable().scaledToFit().frame(width: 89, height: 81)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(doneToday ? "You’re good for today." : "Bon. Nothing to review.")
                    .font(.onest(.bold, 18)).tracking(-0.5).foregroundStyle(Palette.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Text(doneToday ? "You can still add new words or study your packs." : "Read posts and articles or add a pack to find new words.")
                    .font(.onest(.medium, 16)).foregroundStyle(Palette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(24)
        .background(Palette.bgDecor, in: RoundedRectangle(cornerRadius: Radius.lg))
        .overlay(RoundedRectangle(cornerRadius: Radius.lg)
            .strokeBorder(LinearGradient(colors: [Color(hex: 0xDBE5FF), Color(hex: 0xC4D4FF)], startPoint: .leading, endPoint: .trailing), lineWidth: 2))
    }
}

// MARK: - Streak

/// The croissant, the streak, and this week Monday to Sunday.
struct StreakCard: View {
    let days: [DayLog]

    var body: some View {
        let streak = Review.streak(days)
        let done = Set(days.filter(\.done).map(\.date))
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image("streak-croissant").resizable().scaledToFit().frame(width: 36, height: 21.47)
                    .accessibilityHidden(true)
                Text(streak == 0 ? "Get your streak started" : streak == 1 ? "1 day streak" : "\(streak) day streak")
                    .font(.onest(.semibold, 16)).tracking(-0.32).foregroundStyle(Palette.textPrimary)
            }
            HStack(spacing: 4) {
                ForEach(Self.week(), id: \.self) { date in
                    dayDot(date, done: done.contains(DayLog.key(date)))
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.xl))
        .overlay(RoundedRectangle(cornerRadius: Radius.xl).strokeBorder(Palette.borderDefault, lineWidth: 1))
    }

    private func dayDot(_ date: Date, done: Bool) -> some View {
        let isToday = Calendar.current.isDateInToday(date)
        return VStack(spacing: 6) {
            ZStack {
                Circle().fill(isToday && done ? Palette.accentDefault : done ? Palette.surfaceSelected : Palette.surfaceSubtle)
                if done || isToday {
                    Circle().strokeBorder(Palette.accentDefault, lineWidth: 2)
                }
                if done {
                    Icon(name: "icon-check", size: 16).foregroundStyle(isToday ? Palette.textOnCta : Palette.accentDefault)
                }
            }
            .frame(width: 34, height: 34)
            Text(date.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "en_US"))))
                .font(.onest(isToday ? .semibold : .medium, 14))
                .foregroundStyle(isToday ? Palette.textPrimary : Palette.textTertiary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide)) + (done ? ", reviewed" : ""))
    }

    /// Monday to Sunday of this week.
    static func week(_ now: Date = .now) -> [Date] {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        let start = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }
}

// MARK: - Word of the day

struct WordOfTheDay: Decodable, Equatable {
    let fr: String
    let pos: String?
    let gender: String?
    let en: String
    let example: String?

    static let all: [WordOfTheDay] = {
        guard let url = Bundle.main.url(forResource: "words-of-the-day", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([WordOfTheDay].self, from: data) else { return [] }
        return list
    }()

    static let placeholder = WordOfTheDay(fr: "la flemme", pos: "noun", gender: "f", en: "not feeling like it",
                                          example: "J’ai la flemme de sortir ce soir.")

    /// Same word all day. Skips words already in the packs or saved; shown words aren't picked again until the list runs out.
    static func today(saved: [SavedWord], date: Date = .now) -> WordOfTheDay {
        let defaults = UserDefaults.standard
        let key = DayLog.key(date)
        if defaults.string(forKey: "wotdDate") == key, let fr = defaults.string(forKey: "wotdWord"),
           let w = all.first(where: { $0.fr == fr }) {
            return w
        }
        let fold = { (s: String) in WordGrammar.fold(WordGrammar.stripArticle(s)) }
        let mine = Set(saved.map { fold($0.term) })
        let inPacks = Set(GastonPack.all.flatMap { $0.words.map { fold($0.fr) } })
        let shown = Set(defaults.stringArray(forKey: "wotdShown") ?? [])
        let free = all.filter { !mine.contains(fold($0.fr)) && !inPacks.contains(fold($0.fr)) }
        let fresh = free.filter { !shown.contains($0.fr) }
        let pool = !fresh.isEmpty ? fresh : !free.isEmpty ? free : all
        guard !pool.isEmpty else { return placeholder }
        var h: UInt32 = 0
        for c in key.unicodeScalars { h = h &* 31 &+ c.value }
        let word = pool[Int(h % UInt32(pool.count))]
        defaults.set(key, forKey: "wotdDate")
        defaults.set(word.fr, forKey: "wotdWord")
        defaults.set((fresh.isEmpty ? [] : Array(shown)) + [word.fr], forKey: "wotdShown")
        return word
    }

    var posLabel: String { WordGrammar.posLabel(pos: pos, gender: gender) }
}

struct WordOfTheDayCard: View {
    let word: WordOfTheDay
    let saved: Bool
    let onAdd: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                VStack(alignment: .leading, spacing: -6) {
                    Text("Word of the day").font(.onest(.semibold, 16)).foregroundStyle(Palette.textTertiary)
                    HStack(spacing: 12) {
                        Text(word.fr).font(.onest(.semibold, 25)).tracking(-0.5).foregroundStyle(Palette.accentDefault)
                            .lineLimit(2).minimumScaleFactor(0.7)
                        Button { Speech.shared.say(word.fr) } label: {
                            Icon(name: "icon-volume", size: 24).foregroundStyle(Palette.textLink)
                                .frame(width: 50, height: 50)
                                .background(Palette.surfaceSubtle, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Hear “\(word.fr)”")
                    }
                }
                if !word.posLabel.isEmpty {
                    Text(word.posLabel).font(.onest(.medium, 16)).foregroundStyle(Palette.textTertiary)
                }
            }
            HStack(spacing: 10) {
                Text("EN").font(.onest(.bold, 14)).tracking(0.4).foregroundStyle(Palette.textSecondary)
                    .padding(.horizontal, 6).frame(height: 24)
                    .background(Palette.surfaceChip, in: RoundedRectangle(cornerRadius: Radius.tag))
                Text(word.en).font(.onest(.medium, 18)).foregroundStyle(Palette.textPrimary)
            }
            if let example = word.example {
                Self.example(example, word: word.fr)
                    .font(.onest(.medium, 16)).foregroundStyle(Palette.textPrimary)
                    .lineSpacing(4)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.bgApp, in: RoundedRectangle(cornerRadius: Radius.lg))
            }
            if saved {
                PillButton(title: "In your cards", icon: "icon-check", style: .disabled) {}
            } else {
                PillButton(title: "Add to my cards", icon: "icon-plus", action: onAdd)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.xl))
        .overlay(RoundedRectangle(cornerRadius: Radius.xl).strokeBorder(Palette.borderDefault, lineWidth: 1))
    }

    /// The sentence with the word (in whatever form it takes there) in bold.
    static func example(_ sentence: String, word: String) -> Text {
        guard let parts = Blank.out(sentence, word: word), parts.contains(.blank) else { return Text(sentence) }
        var before = "", after = "", seenBlank = false
        for p in parts {
            switch p {
            case .blank: seenBlank = true
            case .text(let t): if seenBlank { after += t } else { before += t }
            }
        }
        guard sentence.count >= before.count + after.count else { return Text(sentence) }
        let middle = String(sentence.dropFirst(before.count).dropLast(after.count))
        return Text(before) + Text(middle).font(.onest(.bold, 16)) + Text(after)
    }
}
