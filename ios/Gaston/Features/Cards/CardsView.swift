import SwiftUI
import SwiftData

enum CardsRoute: Hashable {
    case myPacks, gastonPacks, pack(String), addWords(String)
}

/// A review to run: today's cards, or one pack's.
struct ReviewRequest: Identifiable, Equatable {
    let id = UUID()
    var packKey: String?
}

/// Sheets shown over the Cards tab (one at a time).
enum CardsSheet: Identifiable {
    case preview(GastonPack), slowDown(GastonPack, newCount: Int), merge(GastonPack, Pack), remove(GastonPack), create
    var id: String {
        switch self {
        case .preview(let g): "preview-\(g.key)"
        case .slowDown(let g, _): "slow-\(g.key)"
        case .merge(let g, _): "merge-\(g.key)"
        case .remove(let g): "remove-\(g.key)"
        case .create: "create"
        }
    }
}

@MainActor @Observable
final class CardsModel {
    var path: [CardsRoute] = []
    var toast: ToastMessage?
    var sheet: CardsSheet?
    var review: ReviewRequest?

    func say(_ text: String) { toast = ToastMessage(text: text) }
}

struct CardsView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppChrome.self) private var chrome
    @Query(sort: \Pack.order) private var packs: [Pack]
    @Query private var words: [SavedWord]
    @Query private var days: [DayLog]
    @State private var model = CardsModel()
    @State private var guideStep = ScreenshotMode.screen == "cards-tips-2" ? 1 : 0
    @State private var showGuide = !Tips.seen(Tips.cardsGuide)

    private var today: DayLog? { days.first { $0.date == DayLog.key() } }

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.path) {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    header.id("top")
                    hero.tipTarget("review")
                    myPacks
                    gastonPacks.tipTarget("packs").id("packs")
                }
                .padding(.horizontal, 20)
                .padding(.top, Layout.pageTop)
                .padding(.bottom, 108)
            }
            .scrollIndicators(.hidden)
            .scrollDisabled(showGuide && chrome.tab == .cards)
            .overlayPreferenceValue(TipTargets.self) { anchors in
                if showGuide && chrome.tab == .cards && model.path.isEmpty {
                    GuideOverlay(steps: Self.guide.filter { anchors[$0.target] != nil }, anchors: anchors, index: $guideStep,
                                 onStep: { step in
                                     chrome.hideTabBar = true
                                     withAnimation { proxy.scrollTo(step.target == "packs" ? "packs" : "top", anchor: step.target == "packs" ? .center : .top) }
                                 },
                                 onFinish: {
                                     Tips.markSeen(Tips.cardsGuide)
                                     withAnimation { showGuide = false }
                                     chrome.hideTabBar = false
                                     withAnimation { proxy.scrollTo("top", anchor: .top) }
                                 })
                }
            }
            }
            .background(DecorBackground())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: CardsRoute.self) { route in
                switch route {
                case .myPacks: MyPacksView()
                case .gastonPacks: GastonPacksView()
                case .pack(let key): PackView(packKey: key)
                case .addWords(let key): AddWordsView(packKey: key)
                }
            }
        }
        .toast($model.toast)
        .cardsSheets()
        .fullScreenCover(item: $model.review) { request in
            ReviewView(request: request) { result in
                model.review = nil
                if let toast = result { model.say(toast) }
            }
        }
        .onChange(of: model.path) { chrome.hideTabBar = !model.path.isEmpty }
        .onAppear(perform: applyScreenshotState)
        .environment(model) // outermost, so the sheets and pages above can read it
    }

    static let guide = [
        GuideStep(target: "review", title: "Today’s review",
                  text: "Review these cards once a day to remember your words. It only takes a few minutes."),
        GuideStep(target: "packs", title: "Gaston’s packs",
                  text: "These are collections of words already sorted into topics for you. Add a pack and the words inside it will join your review sessions."),
    ]

    // MARK: Header

    private var header: some View {
        let q = ReviewQueue.today(words: words, day: today)
        return VStack(alignment: .leading, spacing: 2) {
            Text("My cards").textRole(.pageTitle).foregroundStyle(Palette.textPrimary)
            Text(q.total == 0 ? "0 cards to review" : q.total == 1 ? "1 card to review today" : "\(q.total) cards to review today")
                .textRole(.pageSubtitle).foregroundStyle(Palette.textTertiary)
        }
    }

    // MARK: Today's review

    @ViewBuilder private var hero: some View {
        let q = ReviewQueue.today(words: words, day: today)
        if q.total > 0 {
            VStack(spacing: 24) {
                ZStack {
                    RoundedRectangle(cornerRadius: Radius.lg).fill(Palette.bgApp)
                        .frame(width: 200, height: 190)
                        .rotationEffect(.degrees(-0.86))
                        .offset(x: -9, y: 7)
                    VStack(spacing: 24) {
                        VStack(spacing: 4) {
                            Text("Today’s review").font(.onest(.bold, 16)).foregroundStyle(Palette.textPrimary)
                            Text(q.total == 1 ? "1 card" : "\(q.total) cards").font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary)
                        }
                        .tracking(-0.5)
                        VStack(spacing: 12) {
                            if q.reviews > 0 { chip("\(q.reviews) to review", dot: Palette.statusWarning) }
                            if q.news > 0 { chip("\(q.news) new", dot: Palette.accentPink) }
                        }
                    }
                    .frame(width: 200, height: 190)
                    .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
                }
                .padding(.top, 6)
                PillButton(title: (today?.reviewed ?? 0) > 0 ? "Continue reviewing" : "Start reviewing", icon: "icon-play") {
                    model.review = ReviewRequest()
                }
            }
            .padding(32)
            .frame(maxWidth: .infinity)
            .background(LinearGradient(colors: [Color(hex: 0xE2EAFF), Color(hex: 0xC4D4FF)], startPoint: UnitPoint(x: 0.36, y: -0.28), endPoint: UnitPoint(x: 0.64, y: 1.27)),
                        in: RoundedRectangle(cornerRadius: Radius.lg))
        } else {
            NothingToReviewCard(doneToday: (today?.reviewed ?? 0) > 0, hasPackWords: packs.contains { !$0.words.isEmpty })
        }
    }

    private func chip(_ text: String, dot: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(dot).frame(width: 5, height: 5)
            Text(text).font(.onest(.semibold, 14)).tracking(-0.5).foregroundStyle(Palette.textSecondary)
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Palette.surfaceChip, in: RoundedRectangle(cornerRadius: Radius.tag))
    }

    // MARK: Packs

    private var myPacks: some View {
        VStack(alignment: .leading, spacing: 12) {
            let mine = packs.filter(\.isChosen)
            if mine.isEmpty {
                SectionHeader(title: "My packs", link: nil)
            } else {
                SectionHeader(title: "My packs") { model.path.append(.myPacks) }
            }
            RowsCard {
                ForEach(Array(mine.prefix(3))) { pack in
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

    private var gastonPacks: some View {
        let added = GastonPack.added
        let shown = Array(GastonPack.topics.sorted { (added.contains($0.key) ? 1 : 0) < (added.contains($1.key) ? 1 : 0) }.prefix(4))
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Gaston’s packs") { model.path.append(.gastonPacks) }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(shown) { gp in
                    GastonPackCard(pack: gp, added: added.contains(gp.key)) { model.sheet = .preview(gp) }
                }
            }
        }
    }

    private func applyScreenshotState() {
        guard let screen = ScreenshotMode.screen else { return }
        switch screen {
        case "cards-my-packs", "cards-my-packs-empty": model.path = [.myPacks]
        case "cards-gaston-packs": model.path = [.gastonPacks]
        case "cards-pack-preview": model.path = [.gastonPacks]; model.sheet = GastonPack.named("animals").map { .preview($0) }
        case "cards-slow-down": model.path = [.gastonPacks]; model.sheet = GastonPack.named("animals").map { .slowDown($0, newCount: 300) }
        case "cards-merge-prompt":
            if let gp = GastonPack.named("verbs-300"), let p = packs.first(where: { $0.key == "verbs" }) { model.sheet = .merge(gp, p) }
        case "cards-create-pack": model.sheet = .create
        case _ where screen.hasPrefix("cards-pack"): model.path = [.pack(packs.first { !$0.words.isEmpty }?.key ?? "verbs")]
        case "cards-add-words": model.path = [.pack("expressions"), .addWords("expressions")]
        case _ where screen.hasPrefix("review"): model.review = ReviewRequest()
        default: break
        }
    }
}

/// "Bon. Nothing to review." / "You’re good for today."
struct NothingToReviewCard: View {
    let doneToday: Bool
    let hasPackWords: Bool

    var body: some View {
        HStack(spacing: 16) {
            Mascot(name: "mascot-nothing", width: 89, height: 81)
            VStack(alignment: .leading, spacing: 0) {
                Text(doneToday ? "You’re good for today." : "Bon. Nothing to review.")
                    .font(.onest(.bold, 18)).foregroundStyle(Palette.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Text(message).font(.onest(.medium, 16)).foregroundStyle(Palette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(24)
        .background(LinearGradient(colors: [Color(hex: 0xDBE5FF), Color(hex: 0xC4D4FF)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: Radius.lg))
        .overlay(RoundedRectangle(cornerRadius: Radius.lg)
            .strokeBorder(LinearGradient(colors: [Palette.surfaceDefault, Palette.accentHighlight], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2))
    }

    private var message: String {
        switch (doneToday, hasPackWords) {
        case (false, true): "Try adding some new words, or reviewing your packs."
        case (false, false): "Try adding new words by reading or looking them up."
        case (true, true): "You can still add new words or study your packs."
        case (true, false): "You can still do some reading and add some new words."
        }
    }
}
