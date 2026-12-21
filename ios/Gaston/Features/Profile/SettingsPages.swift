import SwiftUI
import UserNotifications

// MARK: - Reviews

struct ReviewsSettingsView: View {
    @AppStorage("newPerDay") private var newPerDay = 5
    @AppStorage("reviewDirection") private var direction: ReviewSettings.Direction = .french
    @AppStorage("reviewMode") private var mode: ReviewSettings.Mode = .flip
    @AppStorage("tolerateTypos") private var typos = true
    @AppStorage("tolerateAccents") private var accents = false
    @AppStorage("autoplayAudio") private var autoplay = true

    var body: some View {
        SettingsPage(title: "Reviews") {
            SettingsSection(title: "New words per day") {
                rows([(5, "Relaxed"), (10, "Steady"), (20, "Intense")]) { n, label in
                    ChoiceRow(title: "\(n) words", subtitle: label, compactTitle: true, isOn: newPerDay == n) { newPerDay = n }
                }
            }
            SettingsSection(title: "Language order") {
                rows([(ReviewSettings.Direction.french, ("See French first", "You recall the English meaning")),
                      (.english, ("See English first", "You recall the exact French word")),
                      (.mix, ("Mix of both", "Your cards alternate between the two"))]) { d, text in
                    ChoiceRow(title: text.0, subtitle: text.1, isOn: direction == d) { direction = d }
                }
            }
            SettingsSection(title: "Answer type") {
                rows([(ReviewSettings.Mode.flip, ("Flip", "See the other side with one tap")),
                      (.type, ("Type", "Manually input your answer")),
                      (.mix, ("Mix of both", "Your cards alternate between the two"))]) { m, text in
                    ChoiceRow(title: text.0, subtitle: text.1, isOn: mode == m) { mode = m }
                }
            }
            SettingsSection(title: "When typing") {
                ToggleRow(title: "Forgive small typos", subtitle: "“maisson” counts for “maison”", isOn: $typos)
                ListDivider()
                ToggleRow(title: "Forgive incorrect accents", subtitle: "“ete” counts for “été”", isOn: $accents)
            }
            SettingsSection(title: "Sound") {
                ToggleRow(title: "Play audio automatically", subtitle: "French words are read aloud", isOn: $autoplay)
            }
        }
    }

    /// Rows with a divider between each.
    @ViewBuilder private func rows<T, U, R: View>(_ items: [(T, U)], @ViewBuilder row: @escaping (T, U) -> R) -> some View {
        ForEach(Array(items.enumerated()), id: \.offset) { i, item in
            if i > 0 { ListDivider() }
            row(item.0, item.1)
        }
    }
}

// MARK: - Daily reminder

struct DailyReminderView: View {
    @AppStorage("reminderOn") private var isOn = false
    @AppStorage("reminderTime") private var time = 20 * 60
    @State private var blocked = ScreenshotMode.screen == "profile-reminder-blocked"
    @Environment(\.scenePhase) private var phase

    var body: some View {
        SettingsPage(title: "Daily reminder") {
            VStack(spacing: 24) {
                RowsCard {
                    ToggleRow(title: "Get a daily reminder", isOn: Binding(get: { isOn && !blocked }, set: setOn))
                    ListDivider()
                    HStack(spacing: 12) {
                        Text("Time").font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                        Spacer(minLength: 0)
                        Text(Reminders.label(time)).font(.onest(.semibold, 16)).foregroundStyle(Palette.textLink)
                            .padding(.horizontal, 12).frame(height: 36)
                            .background(Palette.surfaceSubtle, in: RoundedRectangle(cornerRadius: Radius.sm))
                            // the system time picker sits on the chip, invisible, so a tap opens it
                            .overlay {
                                DatePicker("Time", selection: timeBinding, displayedComponents: .hourAndMinute)
                                    .labelsHidden().colorMultiply(.clear).opacity(0.02)
                            }
                    }
                    .padding(.vertical, 8)
                    .frame(minHeight: 54)
                }
                if blocked {
                    Button(action: openSettings) {
                        HStack(spacing: 12) {
                            Icon(name: "icon-circle-x", size: 24).foregroundStyle(Palette.statusError)
                            Text("Notifications are blocked. You can allow them in your device’s system settings.")
                                .font(.onest(.semibold, 14)).foregroundStyle(Palette.statusError)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(.leading, 16).padding(.trailing, 24).padding(.vertical, 16)
                        .background(Palette.statusErrorBg, in: RoundedRectangle(cornerRadius: Radius.md))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .task { await checkBlocked() }
        .onChange(of: phase) { if phase == .active { Task { await checkBlocked() } } }
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: { Calendar.current.date(bySettingHour: time / 60, minute: time % 60, second: 0, of: .now) ?? .now },
            set: { d in
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                time = (c.hour ?? 20) * 60 + (c.minute ?? 0)
                Reminders.schedule()
            })
    }

    private func setOn(_ on: Bool) {
        if on {
            Task {
                let granted = await Reminders.turnOn()
                isOn = granted
                if !granted { await checkBlocked() }
            }
        } else {
            isOn = false
            Reminders.isOn = false
            Reminders.schedule()
        }
    }

    private func checkBlocked() async {
        guard !ScreenshotMode.isActive else { return }
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        blocked = status == .denied
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
    }
}

// MARK: - Muted words

struct MutedWordsView: View {
    @Environment(ProfileModel.self) private var model
    @AppStorage(MutedWords.key) private var stored = ""
    @State private var draft = ScreenshotMode.screen == "profile-muted" ? "manif" : ""
    @FocusState private var focused: Bool

    private var muted: [String] { MutedWords.list(stored) }

    var body: some View {
        SettingsPage(title: "Muted words") {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    TextField("", text: $draft, prompt: Text("Add a word").foregroundStyle(Palette.textTertiary))
                        .font(.onest(.medium, 16)).foregroundStyle(Palette.textPrimary)
                        .tint(Palette.accentDefault)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit(add)
                    Button(action: add) {
                        Icon(name: "icon-plus", size: 19).foregroundStyle(Palette.textOnCta)
                            .frame(width: 38, height: 38)
                            .background(Palette.ctaPrimaryBg, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Mute this word")
                }
                .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 10)
                .focusRing(focused || ScreenshotMode.screen == "profile-muted")
                Text("Posts, replies and news articles containing muted words will not appear on your feed.")
                    .font(.onest(.medium, 14)).foregroundStyle(Palette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if muted.isEmpty {
                EmptyState(icon: "icon-volume-off", title: "Nothing muted yet",
                           message: "Tired of a certain topic? Add its keywords above to see less of it on your feed.")
                    .padding(.horizontal, 12).padding(.vertical, 32)
            } else {
                SettingsSection(title: muted.count == 1 ? "1 muted word" : "\(muted.count) muted words") {
                    ForEach(Array(muted.enumerated()), id: \.element) { i, word in
                        if i > 0 { ListDivider() }
                        HStack(spacing: 12) {
                            Text(word).font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                            Spacer(minLength: 0)
                            Button { unmute(word) } label: {
                                RoundedRectangle(cornerRadius: 1).fill(Palette.ctaPrimaryBg).frame(width: 11, height: 2.5)
                                    .frame(width: 38, height: 38)
                                    .background(Palette.surfaceSelected, in: Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Unmute \(word)")
                        }
                        .padding(.vertical, 5)
                        .frame(minHeight: 48)
                    }
                }
            }
        }
    }

    private func add() {
        let word = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        switch MutedWords.add(word) {
        case .added:
            withAnimation(.snappy) { stored = UserDefaults.standard.string(forKey: MutedWords.key) ?? "" }
            model.say("“\(word)” was muted from your feed.")
            draft = ""
        case .alreadyMuted:
            model.say("“\(word)” was already muted.")
            draft = ""
        case .empty:
            focused = true
        }
    }

    private func unmute(_ word: String) {
        withAnimation(.snappy) {
            MutedWords.remove(word)
            stored = UserDefaults.standard.string(forKey: MutedWords.key) ?? ""
        }
        model.say("“\(word)” was unmuted from your feed.")
    }
}
