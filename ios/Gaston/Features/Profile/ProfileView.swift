import SwiftUI
import SwiftData

enum ProfileRoute: Hashable {
    case reviews, reminder, muted, help, backup, importWords, signIn, plus, account
}

@MainActor @Observable
final class ProfileModel {
    var path: [ProfileRoute] = []
    var toast: ToastMessage?
    var importPlan: ImportPlan?

    func say(_ text: String, warning: Bool = false) { toast = ToastMessage(text: text, style: warning ? .warning : .info) }
}

struct ProfileView: View {
    @Environment(AppChrome.self) private var chrome
    @Query private var words: [SavedWord]
    @Query private var days: [DayLog]
    @State private var model = ProfileModel()
    @AppStorage("newPerDay") private var newPerDay = 5
    @AppStorage("reminderOn") private var reminderOn = false
    @AppStorage("reminderTime") private var reminderTime = 20 * 60
    @AppStorage(MutedWords.key) private var muted = ""

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.path) {
            ScrollView {
                VStack(spacing: 24) {
                    Text("Profile").textRole(.pageTitle).foregroundStyle(Palette.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(spacing: 12) {
                        ProfileCard(words: words, days: days)
                        if Plus.shared.shownState == .billingIssue { paymentBanner }
                        else if !Account.shared.signedIn { signInBanner }
                    }
                    SettingsSection(title: "Account") {
                        SettingsLinkRow(icon: "icon-sparkle-18", title: "Gaston Plus", value: Plus.shared.profileValue) {
                            model.path.append(.plus)
                        }
                        ListDivider()
                        SettingsLinkRow(icon: "icon-user-round", title: "Account",
                                        value: Account.shared.signedIn ? Account.shared.shownEmail : "Sign in") {
                            model.path.append(Account.shared.signedIn ? .account : .signIn)
                        }
                    }
                    SettingsSection(title: "Learning") {
                        SettingsLinkRow(icon: "icon-copy", title: "Reviews", value: "\(newPerDay) new words a day") { model.path.append(.reviews) }
                        ListDivider()
                        SettingsLinkRow(icon: "icon-bell", title: "Daily reminder", value: reminderOn ? Reminders.label(reminderTime) : "Off") {
                            model.path.append(.reminder)
                        }
                    }
                    SettingsSection(title: "Reading") {
                        let count = MutedWords.list(muted).count
                        SettingsLinkRow(icon: "icon-sound-mute", title: "Muted words", value: count > 0 ? "\(count)" : nil) { model.path.append(.muted) }
                    }
                    SettingsSection(title: "Help") {
                        SettingsLinkRow(icon: "icon-help-circle", title: "Help & feedback") { model.path.append(.help) }
                        ListDivider()
                        SettingsLinkRow(icon: "icon-idea-18", title: "Show tips again") {
                            Tips.reset()
                            model.say("Tips will show again the next time you open each section.")
                        }
                        ListDivider()
                        SettingsLinkRow(icon: "icon-download", title: "Back up & restore") { model.path.append(.backup) }
                    }
                    footer
                }
                .padding(.horizontal, 20)
                .padding(.top, Layout.pageTop)
                .padding(.bottom, 108)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(DecorBackground())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ProfileRoute.self) { route in
                switch route {
                case .reviews: ReviewsSettingsView()
                case .reminder: DailyReminderView()
                case .muted: MutedWordsView()
                case .help: HelpFeedbackView()
                case .backup: BackupView()
                case .importWords: ImportWordsView()
                case .signIn: SignInView()
                case .plus: PlusPage()
                case .account: AccountView()
                }
            }
        }
        .toast($model.toast)
        .onChange(of: model.path) { chrome.hideTabBar = !model.path.isEmpty }
        .onAppear(perform: applyScreenshotState)
        .environment(model)
    }

    private var paymentBanner: some View {
        HStack(spacing: 12) {
            Text("Your subscription couldn’t be renewed.").font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { model.path.append(.plus) } label: {
                Text("Resolve").font(.onest(.bold, 16)).foregroundStyle(Palette.textOnCta)
                    .padding(.horizontal, 16).frame(height: 36)
                    .background(Palette.ctaDestructiveBg, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(Palette.statusErrorBg, in: RoundedRectangle(cornerRadius: Radius.md))
    }

    private var signInBanner: some View {
        HStack(spacing: 12) {
            Text("Sign in to keep your words safe.").font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button { model.path.append(.signIn) } label: {
                Text("Sign in").font(.onest(.bold, 16)).foregroundStyle(Palette.textOnCta)
                    .padding(.horizontal, 16).frame(height: 36)
                    .background(Palette.ctaPrimaryBg, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(Palette.bgDecor, in: RoundedRectangle(cornerRadius: Radius.md))
        .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Palette.borderStrong, lineWidth: 1.5))
    }

    private var footer: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Link(destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!) {
                    Text("Terms of use").underline()
                }
                Circle().fill(Palette.textTertiary).frame(width: 3, height: 3)
                Link(destination: Links.privacy) { Text("Privacy policy").underline() }
            }
            Text("Version \(ProfileInfo.version)")
        }
        .font(.onest(.semibold, 14))
        .foregroundStyle(Palette.textTertiary)
        .frame(maxWidth: .infinity)
    }

    private func applyScreenshotState() {
        guard let s = ScreenshotMode.screen, s.hasPrefix("profile-") else { return }
        switch s {
        case "profile-reviews": model.path = [.reviews]
        case "profile-reminder", "profile-reminder-blocked": model.path = [.reminder]
        case "profile-muted", "profile-muted-empty": model.path = [.muted]
        case "profile-help": model.path = [.help]
        case "profile-backup", "profile-backup-wrong": model.path = [.backup]
        case "profile-import", "profile-import-unreadable":
            model.importPlan = ScreenshotMode.sampleImport()
            model.path = [.backup, .importWords]
        case "profile-signin": model.path = [.signIn]
        case let p where p.hasPrefix("profile-plus"): model.path = [.plus]
        case let p where p.hasPrefix("profile-account"): model.path = [.account]
        default: break
        }
    }
}

enum Links {
    static let privacy = URL(string: "https://gaston.app/privacy")!
    static let feedbackEmail = "hello@gaston.app"
}

extension Reminders {
    /// "20:00" or "8:00 PM", as the phone shows times.
    static func label(_ minutes: Int) -> String {
        let d = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        return d.formatted(date: .omitted, time: .shortened)
    }
}

// MARK: - Profile card

/// The blue card: name, plan, start date, and three numbers.
struct ProfileCard: View {
    let words: [SavedWord]
    let days: [DayLog]
    @Environment(ProfileModel.self) private var model
    @State private var name = ProfileInfo.name
    @State private var editing = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 0) {
                nameRow
                Text(ProfileInfo.sinceLabel(ProfileInfo.since(words: words)))
                    .font(.onest(.medium, 16)).foregroundStyle(Palette.surfaceSelected)
            }
            stats
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background { cardBackground }
    }

    private var nameRow: some View {
        HStack(alignment: .center, spacing: 12) {
            HStack(spacing: 8) {
                nameField
                editButton
            }
            Spacer(minLength: 0)
            if Plus.shared.isPlus {
                PlusTag()
            } else {
                Text("Free").font(.onest(.bold, 14)).foregroundStyle(Palette.textOnCta)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Palette.bgDecor.opacity(0.2), in: RoundedRectangle(cornerRadius: Radius.tag))
                    .overlay(RoundedRectangle(cornerRadius: Radius.tag).strokeBorder(Palette.borderGrabber, lineWidth: 1))
            }
        }
        .frame(minHeight: 31)
    }

    @ViewBuilder private var nameField: some View {
        if editing {
            TextField("", text: $name, prompt: Text("Your name").foregroundStyle(Palette.textOnCta.opacity(0.6)))
                .font(.onest(.semibold, 24))
                .foregroundStyle(Palette.textOnCta)
                .tint(Palette.textOnCta)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit { save() }
        } else {
            Text(name.isEmpty ? "My profile" : name)
                .font(.onest(.semibold, 24))
                .foregroundStyle(Palette.textOnCta)
                .lineLimit(1)
        }
    }

    private var editButton: some View {
        Button {
            if editing { save() } else { startEditing() }
        } label: {
            Icon(name: editing ? "icon-check" : "icon-pencil-small", size: 12)
                .foregroundStyle(Palette.textOnCta)
                .frame(width: 24, height: 24)
                .background(Palette.brandCard, in: Circle())
                .padding(10)
                .contentShape(Rectangle())
                .padding(-10)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(editing ? "Save name" : "Edit name")
    }

    private var stats: some View {
        HStack(alignment: .top, spacing: 0) {
            stat(Review.streak(days), "day streak", width: 64)
            divider
            stat(words.filter { $0.reps > 0 }.count, "words studied", width: 52)
            divider
            stat(words.count, "words saved", width: 52)
        }
        .padding(.horizontal, 16)
    }

    private var cardBackground: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Palette.brandGradientStart, Palette.ctaPrimaryBg], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(Palette.brandCard).frame(width: 176, height: 176).offset(x: -43, y: 52)
            GeometryReader { g in
                Circle().fill(Palette.brandCard).frame(width: 172, height: 172).offset(x: g.size.width - 114, y: -94)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.lg))
    }

    private var divider: some View {
        Rectangle().fill(Palette.brandCardLine).frame(width: 1.5, height: 60).frame(maxWidth: .infinity)
    }

    private func stat(_ n: Int, _ label: String, width: CGFloat) -> some View {
        VStack(spacing: 0) {
            Text("\(n)").font(.onest(.extraBold, 24)).foregroundStyle(Palette.textOnCta).frame(height: 24)
            Text(label).font(.onest(.semibold, 14)).foregroundStyle(Palette.surfaceSelected)
                .multilineTextAlignment(.center).lineLimit(2)
                .frame(width: width)
        }
        .fixedSize()
    }

    private func startEditing() {
        editing = true
        focused = true
    }

    private func save() {
        focused = false
        editing = false
        let new = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard new != ProfileInfo.name else { return }
        ProfileInfo.name = new
        name = new
        model.say("Your name was saved successfully.")
    }
}
