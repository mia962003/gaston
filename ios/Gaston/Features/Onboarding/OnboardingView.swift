import SwiftUI
import SwiftData

/// First launch: welcome, your level, press a word, your first card, then Gaston Plus.
struct OnboardingView: View {
    /// subscribed: they started the free week (then they're asked to sign in).
    let onFinish: (_ subscribed: Bool) -> Void
    let onSignIn: () -> Void

    enum Step: Int { case welcome, level, press, saved, paywall }
    @State private var step: Step = OnboardingView.startStep
    @State private var level: FrenchLevel = FrenchLevel.current
    @State private var picker = WordPicker()
    @State private var toast: ToastMessage?
    @State private var savedID: PersistentIdentifier?
    @Query(sort: \SavedWord.createdAt, order: .reverse) private var words: [SavedWord]

    static var startStep: Step {
        switch ScreenshotMode.screen {
        case "onboarding-level": .level
        case "onboarding-press": .press
        case "onboarding-saved": .saved
        default: .welcome
        }
    }

    var body: some View {
        ZStack {
            switch step {
            case .welcome: welcome.transition(.opacity)
            case .level, .press, .saved:
                stepPage.transition(.opacity)
            case .paywall:
                PaywallView(kind: .onboarding) { onFinish($0) }.transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: step)
        .wordLookup(picker: picker, toast: $toast)
        .onChange(of: words.first?.persistentModelID) { _, id in
            // the word they saved from Camille's post
            if step == .press, let id { savedID = id; step = .saved }
        }
    }

    // MARK: Welcome

    private var welcome: some View {
        VStack(spacing: 0) {
            SpeechBubble(tail: .down, radius: Radius.xl) {
                VStack(alignment: .center, spacing: 4) {
                    Text("Psst.").font(.onest(.bold, 24)).foregroundStyle(Palette.textPrimary)
                    Text("Wanna learn how to speak French like an actual French person?")
                        .font(.onest(.semibold, 18)).foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.center)
                .frame(width: 267)
            }
            .padding(.top, 70)
            Spacer(minLength: 16)
            Image("mascot-welcome").resizable().scaledToFit().frame(width: 312, height: 240)
                .accessibilityHidden(true)
            Spacer(minLength: 16)
            VStack(spacing: 32) {
                Text("Read what French people actually post, and press any word you don’t get.")
                    .font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.center)
                VStack(spacing: 16) {
                    PillButton(title: "Oui, let’s get started") { step = .level }
                    Button("I already have an account", action: onSignIn)
                        .font(.onest(.semibold, 16)).foregroundStyle(Palette.textLink).buttonStyle(.plain)
                }
            }
            .padding(32)
            .frame(maxWidth: .infinity)
            .background(
                UnevenRoundedRectangle(topLeadingRadius: Radius.xl, topTrailingRadius: Radius.xl)
                    .fill(Palette.surfaceDefault)
                    .shadow(color: Color(hex: 0x19339E, opacity: 0.10), radius: 7, y: -1)
                    .ignoresSafeArea(edges: .bottom)
            )
        }
        .background(ConfettiBackground())
    }

    // MARK: Steps 1–3

    private var stepPage: some View {
        VStack(spacing: 36) {
            nav
            VStack(spacing: 32) {
                switch step {
                case .level: levelStep
                case .press: pressStep
                default: savedStep
                }
                Spacer(minLength: 0)
                if step != .press {
                    PillButton(title: "Continue") {
                        if step == .level { FrenchLevel.current = level; step = .press } else { step = .paywall }
                    }
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .background(ConfettiBackground(dashes: false))
        .toast($toast)
    }

    private var nav: some View {
        HStack {
            CircleIconButton(icon: "icon-chevron-left", iconSize: 30, background: Palette.bgGlass, label: "Back") {
                step = Step(rawValue: step.rawValue - 1) ?? .welcome
            }
            .frame(width: 40, height: 40)
            Spacer()
            HStack(spacing: 8) {
                ForEach(1...3, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 8)
                        .fill(step.rawValue >= i ? Palette.ctaPrimaryBg : Palette.borderGrabber)
                        .frame(width: 66, height: 6)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(step.rawValue) of 3")
            Spacer()
            Color.clear.frame(width: 40, height: 40)
        }
        .frame(height: 50)
    }

    private var levelStep: some View {
        VStack(spacing: 32) {
            GastonSays(text: "How’s your French right now? Be honest.")
            VStack(spacing: 16) {
                ForEach(FrenchLevel.allCases, id: \.self) { l in
                    ChoiceCard(title: l.title, detail: l.detail, on: level == l) { level = l }
                }
            }
        }
    }

    private var pressStep: some View {
        VStack(spacing: 32) {
            GastonSays(text: "Go on, press a word. Any word.")
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 8) {
                        ZStack {
                            Circle().fill(Palette.accentDefault)
                            Text("C").font(.onest(.semibold, 27)).foregroundStyle(Palette.textOnCta)
                        }
                        .frame(width: 50, height: 50)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Camille").font(.onest(.semibold, 20)).foregroundStyle(Palette.textPrimary)
                            HStack(spacing: 6) {
                                Text("@camille.parle")
                                Circle().frame(width: 3, height: 3)
                                Text("2h")
                            }
                            .font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    PressableText(text: Self.post, index: 9001, role: .articleBody, picker: picker)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
                Text("Press and hold a word to see its meaning.")
                    .font(.onest(.semibold, 14)).foregroundStyle(Palette.textSecondary)
            }
        }
    }

    static let post = "Je suis actuellement en terrasse avec un café, et franchement, lundi peut attendre."

    private var savedWord: SavedWord? {
        if let savedID, let w = words.first(where: { $0.persistentModelID == savedID }) { return w }
        return words.first
    }

    private var savedStep: some View {
        let term = savedWord.map { WordGrammar.stripArticle($0.term) } ?? "actuellement"
        let meaning = savedWord?.meanings.first?.translation ?? "currently, right now"
        return VStack(spacing: 32) {
            GastonSays(text: "Et voilà ! You just saved your first word.")
            VStack(spacing: 32) {
                HStack(spacing: 8) {
                    Icon(name: "icon-check-circle-2", size: 20)
                    Text("“\(term)” is now in your words.").font(.onest(.semibold, 16))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(Palette.textLink)
                .padding(.leading, 14).padding(.trailing, 16).padding(.vertical, 13)
                .background(Palette.bgDecor, in: RoundedRectangle(cornerRadius: Radius.md))
                .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Palette.borderGrabber, lineWidth: 1.5))
                VStack(spacing: 40) {
                    Text("First card").font(.onest(.medium, 16)).foregroundStyle(Palette.textTertiary)
                    VStack(spacing: 12) {
                        Text(term).font(.onest(.semibold, 30)).foregroundStyle(Palette.accentDefault)
                        Text(meaning).font(.onest(.semibold, 20)).foregroundStyle(Palette.textPrimary)
                    }
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                    Text("New").font(.onest(.bold, 18)).foregroundStyle(Palette.statusError)
                        .padding(.horizontal, 16).padding(.vertical, 4)
                        .background(Palette.accentPinkBg, in: RoundedRectangle(cornerRadius: Radius.sm))
                }
                .padding(.horizontal, 20).padding(.vertical, 32)
                .frame(width: 240, height: 274)
                .background(RoundedRectangle(cornerRadius: Radius.lg).fill(Palette.surfaceDefault)
                    .shadow(color: Color(hex: 0x19339E, opacity: 0.15), radius: 9, y: 3))
                .rotationEffect(.degrees(1))
            }
        }
    }
}

/// A big choice row with a title, a line of detail and a round check (level, plans).
struct ChoiceCard: View {
    let title: String
    let detail: String
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.onest(.bold, 18)).foregroundStyle(Palette.textPrimary)
                    Text(detail).font(.onest(.medium, 14)).foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ZStack {
                    if on {
                        Circle().fill(Palette.accentDefault)
                        Icon(name: "icon-check-bold", size: 16).foregroundStyle(Palette.textOnCta)
                    } else {
                        Circle().fill(Palette.surfaceDefault)
                        Circle().strokeBorder(Palette.borderStrong, lineWidth: 2.17)
                    }
                }
                .frame(width: 26, height: 26)
            }
            .padding(16)
            .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
            .overlay { if on { RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(Palette.accentDefault, lineWidth: 2.5) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
