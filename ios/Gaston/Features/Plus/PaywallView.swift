import SwiftUI
import StoreKit
import SwiftData

/// What the paywall is for.
enum PaywallKind: Equatable {
    case onboarding                 // "Bon. Want the full experience?"
    case wordLimit(String)          // "Keep “la flemme” too?" (the word, already in quotes, or "these 12 words")
    case packs                      // Gaston packs are Plus
    case profile                    // from Profile > Gaston Plus
}

/// Gaston Plus: two plans, the free week, and a way out.
struct PaywallView: View {
    let kind: PaywallKind
    /// Inside Profile: a page with a back button and "Restore purchases".
    var embedded = false
    var onBack: () -> Void = {}
    var onRestore: () -> Void = {}
    /// Called with true once the user subscribed, false when they left without.
    let onFinish: (Bool) -> Void

    @State private var plus = Plus.shared
    @State private var yearly = true
    @State private var buying = false
    @State private var error: String?
    @Query(sort: \SavedWord.createdAt) private var words: [SavedWord]

    var body: some View {
        let prices = PlusPrices(plus)
        VStack(spacing: 0) {
            if embedded {
                PageHeader(title: "Gaston Plus", onBack: onBack)
                    .padding(.horizontal, 20).padding(.top, Layout.pageTop)
            }
            ScrollView {
                VStack(spacing: 24) {
                    header
                    VStack(spacing: 16) {
                        plan(title: "Yearly", detail: prices.yearlyMonthly, price: prices.yearly, badge: "Save \(prices.savePercent)%", on: yearly) { yearly = true }
                        plan(title: "Monthly", detail: nil, price: prices.monthly, badge: nil, on: !yearly) { yearly = false }
                    }
                    Text(terms(prices))
                        .font(.onest(.semibold, 14)).foregroundStyle(Palette.textTertiary)
                        .multilineTextAlignment(.center)
                    if let error {
                        Text(error).font(.onest(.semibold, 14)).foregroundStyle(Palette.statusError).multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)
            }
            .scrollIndicators(.hidden)
            VStack(spacing: 16) {
                PillButton(title: buying ? "One moment…" : (plus.trialEligible ? "Start my free week" : "Subscribe"),
                           style: buying ? .disabled : .primary, action: buy)
                if embedded {
                    Button("Restore purchases", action: onRestore)
                        .font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary)
                        .buttonStyle(.plain)
                } else {
                    Button(kind == .onboarding ? "Look around first" : "Maybe later") { onFinish(false) }
                        .font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary)
                        .buttonStyle(.plain)
                }
                HStack(spacing: 4) {
                    Link("Terms of use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    Circle().frame(width: 2, height: 2)
                    Link("Privacy policy", destination: Links.privacy)
                }
                .font(.onest(.bold, 12)).foregroundStyle(Palette.textTertiary).tint(Palette.textTertiary)
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 8)
        }
        .background { if embedded { DecorBackground() } else { ConfettiBackground() } }
        .toolbar(.hidden, for: .navigationBar)
        .task { await plus.load() }
    }

    // MARK: Header

    @ViewBuilder private var header: some View {
        switch kind {
        case .wordLimit(let word):
            VStack(spacing: 24) {
                GastonSays(text: "Seems like you’re enjoying this so far.")
                WordChips(words: Array(words.filter { $0.source != "pack" }.prefix(Plus.freeWords).map(\.term)))
                VStack(spacing: 4) {
                    (Text("Keep ") + Text(word).foregroundStyle(Palette.accentDefault) + Text(" too?"))
                        .font(.onest(.bold, 26)).foregroundStyle(Palette.textPrimary)
                        .multilineTextAlignment(.center)
                    Text("Upgrade to Gaston Plus to keep saving words, with no limits.")
                        .font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary)
                        .multilineTextAlignment(.center).padding(.horizontal, 24)
                }
            }
        default:
            VStack(spacing: 16) {
                VStack(spacing: 26) {
                    SpeechBubble(tail: .down) {
                        Text(kind == .packs ? "My packs come with Gaston Plus. Try it out." : "Bon. Want the full experience?")
                            .font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                    }
                    Image("mascot-who").resizable().scaledToFit().frame(width: 134, height: 123).accessibilityHidden(true)
                }
                VStack(spacing: 8) {
                    Text("Gaston Plus").font(.onest(.bold, 30)).foregroundStyle(Palette.textPrimary)
                    Text("Save every word you meet and review them right before they slip away.")
                        .font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary)
                        .multilineTextAlignment(.center).padding(.horizontal, 24)
                }
            }
        }
    }

    // MARK: Plans

    private func plan(title: String, detail: String?, price: String, badge: String?, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    if on {
                        Circle().fill(Palette.accentDefault)
                        Circle().fill(Palette.surfaceDefault).frame(width: 8, height: 8)
                    } else {
                        Circle().fill(Palette.surfaceDefault)
                        Circle().strokeBorder(Palette.borderStrong, lineWidth: 2.17)
                    }
                }
                .frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.onest(.bold, 18)).foregroundStyle(Palette.textPrimary)
                    if let detail { Text(detail).font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary) }
                }
                Spacer(minLength: 0)
                Text(price).font(.onest(.bold, 20)).foregroundStyle(Palette.textPrimary)
            }
            .padding(.horizontal, 16).padding(.vertical, 20)
            .frame(minHeight: 85)
            .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
            .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(on ? Palette.accentDefault : Palette.surfaceSelected, lineWidth: on ? 2.5 : 2))
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge).font(.onest(.bold, 13)).foregroundStyle(Palette.textOnCta)
                        .padding(.horizontal, 14).padding(.vertical, 5)
                        .background(Palette.accentDefault, in: Capsule())
                        .offset(x: -16, y: -13)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func terms(_ p: PlusPrices) -> String {
        let after = yearly ? "\(p.yearly) a year" : "\(p.monthly) a month"
        return plus.trialEligible
            ? "Free for 7 days, then \(after).\nRenews automatically until you cancel."
            : "\(after.prefix(1).uppercased() + after.dropFirst()).\nRenews automatically until you cancel."
    }

    // MARK: Buying

    private func buy() {
        guard let product = yearly ? plus.yearly : plus.monthly else {
            error = "The App Store isn’t answering. Check your connection and try again."
            return
        }
        buying = true
        error = nil
        Task {
            switch await plus.purchase(product) {
            case .done: onFinish(true)
            case .pending: error = "Your purchase is waiting for approval. Gaston Plus starts as soon as it’s approved."
            case .failed: error = "The purchase didn’t go through. You haven’t been charged."
            case .cancelled: break
            }
            buying = false
        }
    }

    private func restore() async {
        buying = true
        if await plus.restore() { onFinish(true) } else { error = "No Gaston Plus subscription was found for this Apple account." }
        buying = false
    }
}

/// The five saved words, as slightly tilted cards.
struct WordChips: View {
    let words: [String]
    private let tilts: [Double] = [1, -1, 2, 0, -1]

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) { ForEach(Array(words.prefix(2).enumerated()), id: \.offset) { chip($0.offset, $0.element) } }
            HStack(spacing: 10) { ForEach(Array(words.dropFirst(2).enumerated()), id: \.offset) { chip($0.offset + 2, $0.element) } }
        }
        .accessibilityElement(children: .combine)
    }

    private func chip(_ i: Int, _ word: String) -> some View {
        HStack(spacing: 5) {
            Text("\(i + 1)").font(.onest(.semibold, 13)).foregroundStyle(Palette.textTertiary)
            Text(word).font(.onest(.semibold, 16.8)).foregroundStyle(Palette.textLink).lineLimit(1)
        }
        .padding(.horizontal, 16.8).padding(.vertical, 9.3)
        .background(RoundedRectangle(cornerRadius: Radius.lg).fill(Palette.surfaceDefault)
            .shadow(color: Color(hex: 0x19339E, opacity: 0.05), radius: 8, y: 2.8))
        .rotationEffect(.degrees(tilts[i % tilts.count]))
    }
}
