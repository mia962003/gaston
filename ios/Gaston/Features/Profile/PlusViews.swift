import SwiftUI
import StoreKit
import SwiftData

/// The gold "Gaston Plus" tag.
struct PlusTag: View {
    var body: some View {
        Text("Gaston Plus").font(.onest(.bold, 14)).foregroundStyle(Palette.textOnCta)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(LinearGradient(colors: [Palette.plusGoldEdge, Palette.plusGoldMid, Palette.plusGoldEdge],
                                       startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: Radius.tag))
    }
}

extension Plus {
    /// What Profile shows next to "Gaston Plus".
    var profileValue: String {
        switch shownState {
        case .free: "Get 7 days free"
        case .trial: "Free trial"
        case .active: "Active"
        case .cancelled: "Ends " + (shownRenewal.formatted(.dateTime.month(.wide).day()))
        case .billingIssue: "Payment issue"
        }
    }
    var shownRenewal: Date { ScreenshotMode.isActive ? Date(timeIntervalSince1970: 1_796_342_400) : (renewsOn ?? .now) }
    var shownYearly: Bool { ScreenshotMode.isActive ? !(ScreenshotMode.screen ?? "").contains("monthly") : plan != Plus.monthlyID }
}

/// Profile > Gaston Plus: the paywall when free, the current plan otherwise.
struct PlusPage: View {
    @State private var plus = Plus.shared
    @State private var restored: Bool?
    @State private var busy = false
    @Environment(ProfileModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if plus.isPlus { current } else { free }
        }
        .sheet(item: Binding(get: { restored.map { RestoreResult(ok: $0) } }, set: { if $0 == nil { restored = nil } })) { r in
            if r.ok {
                ConfirmSheet(icon: "icon-check", iconTint: Palette.textLink, iconBackground: Palette.surfaceSelected,
                             title: "Gaston Plus restored",
                             message: "Your \(plus.shownYearly ? "yearly" : "monthly") plan is active on this device.",
                             primaryTitle: "Done", primaryStyle: .primary, secondaryTitle: "",
                             onPrimary: { restored = nil }, onSecondary: {}, onClose: { restored = nil }, circle: 80)
            } else {
                ConfirmSheet(icon: "icon-circle-alert", iconTint: Palette.textLink, iconBackground: Palette.surfaceSelected,
                             title: "Nothing to restore...",
                             message: "We didn’t find a Gaston Plus purchase linked to this Apple Account.\n\nSubscribed with another Apple Account? Switch to it in your device’s settings, then try again.",
                             primaryTitle: "Got it", primaryStyle: .primary, secondaryTitle: "Contact us",
                             onPrimary: { restored = nil },
                             onSecondary: { restored = nil; model.path.append(.help) },
                             onClose: { restored = nil }, circle: 80)
            }
        }
        .task { await plus.load(); await plus.refresh() }
    }

    private struct RestoreResult: Identifiable { let ok: Bool; var id: Bool { ok } }

    // MARK: Free: the paywall, with restore

    private var free: some View {
        PaywallView(kind: .profile, embedded: true, onBack: { dismiss() }, onRestore: {
            Task {
                busy = true
                restored = await plus.restore()
                busy = false
            }
        }) { subscribed in
            if subscribed { model.say(plus.shownState == .trial ? "Merci! Your free week starts now." : "Merci! Your Gaston Plus subscription is now active.") }
        }
    }

    // MARK: Subscribed

    private var current: some View {
        let prices = PlusPrices(plus)
        let state = plus.shownState
        let yearly = plus.shownYearly
        let date = plus.shownRenewal.formatted(.dateTime.month(.wide).day().year())
        return SettingsPage(title: "Gaston Plus") {
            VStack(spacing: 32) {
                if state == .billingIssue {
                    HStack(spacing: 12) {
                        Text("Your subscription couldn’t be renewed.").font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Resolve", action: manage)
                            .font(.onest(.bold, 16)).foregroundStyle(Palette.textOnCta)
                            .padding(.horizontal, 16).frame(height: 36)
                            .background(Palette.ctaDestructiveBg, in: Capsule()).buttonStyle(.plain)
                    }
                    .padding(16)
                    .background(Palette.statusErrorBg, in: RoundedRectangle(cornerRadius: Radius.md))
                } else {
                    GastonSays(text: "Save an unlimited number of words and access all my packs.")
                }
                VStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 16) {
                            PlusTag()
                            if state == .billingIssue {
                                Text("Payment issue").font(.onest(.bold, 16)).foregroundStyle(Palette.statusError)
                            } else {
                                Text("Current plan").font(.onest(.semibold, 16)).foregroundStyle(Palette.textTertiary)
                            }
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 24) {
                            Text(yearly ? "Yearly" : "Monthly").font(.onest(.bold, 24))
                            Spacer(minLength: 0)
                            (Text(yearly ? prices.yearly : prices.monthly).font(.onest(.bold, 20))
                             + Text(yearly ? "/year" : "/month").font(.onest(.semibold, 16)))
                        }
                        .foregroundStyle(Palette.textLink)
                        ListDivider()
                        VStack(spacing: 24) {
                            if state == .trial {
                                row("Free trial", "Active")
                                row("First payment", date)
                            } else if state == .billingIssue {
                                row("Active until", date)
                            } else {
                                row("Status", state == .cancelled ? "Cancelled" : "Active")
                                row(state == .cancelled ? "Expires" : "Renewal date", date)
                            }
                        }
                    }
                    .padding(16)
                    .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
                    .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(Palette.accentDefault, lineWidth: 2.5))

                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(yearly ? "Monthly" : "Yearly").font(.onest(.bold, 20)).foregroundStyle(Palette.textLink)
                            Text(yearly ? "\(prices.monthly)/month" : "\(prices.yearly) (\(prices.yearlyMonthly.replacingOccurrences(of: "/mo", with: "/month")))")
                                .font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary)
                        }
                        Spacer(minLength: 0)
                        Button("Switch") { Task { await switchPlan(toYearly: !yearly) } }
                            .font(.onest(.bold, 16)).foregroundStyle(Palette.textLink)
                            .padding(.horizontal, 16).frame(height: 40)
                            .background(Palette.bgDecor, in: Capsule()).buttonStyle(.plain)
                            .disabled(busy)
                    }
                    .padding(16)
                    .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))

                    if state == .billingIssue {
                        Text("Apple will keep trying your card over the next few days. If the payment still fails then, your Gaston Plus subscription will be paused until it goes through.")
                            .font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if state == .cancelled {
                    Button("Renew subscription") { Task { await switchPlan(toYearly: yearly) } }
                        .font(.onest(.semibold, 16)).foregroundStyle(Palette.textLink).underline().buttonStyle(.plain)
                } else {
                    Button("Cancel subscription", action: manage)
                        .font(.onest(.semibold, 16)).foregroundStyle(Palette.textLink).underline().buttonStyle(.plain)
                }
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(spacing: 24) {
            Text(label).foregroundStyle(Palette.textSecondary)
            Spacer(minLength: 0)
            Text(value).foregroundStyle(Palette.textPrimary)
        }
        .font(.onest(.semibold, 16))
    }

    /// Apple's own subscription sheet: cancel, payment method.
    private func manage() {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        Task {
            try? await AppStore.showManageSubscriptions(in: scene)
            await plus.refresh()
        }
    }

    private func switchPlan(toYearly: Bool) async {
        guard let product = toYearly ? plus.yearly : plus.monthly else {
            model.say("Something went wrong. Try again later.", warning: true); return
        }
        busy = true
        defer { busy = false }
        switch await plus.purchase(product) {
        case .done:
            let starts = plus.shownRenewal.formatted(.dateTime.month(.wide).day())
            model.say(toYearly == plus.shownYearly && plus.shownState != .cancelled
                      ? "Merci! Your Gaston Plus subscription is now active."
                      : "Your plan was successfully switched to \(toYearly ? "Yearly" : "Monthly"). It will start on \(starts).")
        case .failed: model.say("Your purchase didn’t go through. You weren’t charged.", warning: true)
        case .pending, .cancelled: break
        }
    }
}

// MARK: - Account (signed in)

struct AccountView: View {
    @Environment(ProfileModel.self) private var model
    @Environment(AppChrome.self) private var chrome
    @Environment(\.modelContext) private var context
    @AppStorage("profileName") private var name = ""
    @AppStorage("account.method") private var method = "email"
    private let account = Account.shared

    enum Sheet: String, Identifiable { case signOut, deleteInfo, deleteEmail, deleteCode, deleted, signedOut; var id: String { rawValue } }
    @State private var sheet: Sheet?
    @State private var code = ""
    @State private var codeError = false
    @State private var busy = false

    var body: some View {
        SettingsPage(title: "Account") {
            VStack(spacing: 24) {
                SettingsSection(title: "Your card", note: "Shown in your profile. Only you can see it.") {
                        HStack {
                            Text("Name").font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                            Spacer()
                            Text(name.isEmpty ? "Add your name" : name).font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary)
                        }
                        .padding(.vertical, 8)
                }
                SettingsSection(title: "Signed in") {
                    VStack(spacing: 8) {
                        valueRow("Email", account.shownEmail)
                        ListDivider()
                        valueRow("Account", method == "apple" ? "Apple" : "Email")
                    }
                }
            }
            VStack(spacing: 32) {
                PillButton(title: "Sign out", style: .outline, fill: Palette.bgApp) { sheet = .signOut }
                Button("Delete my account") { sheet = .deleteInfo }
                    .font(.onest(.semibold, 16)).foregroundStyle(Palette.statusError).underline().buttonStyle(.plain)
            }
        }
        .sheet(item: $sheet) { s in sheetView(s) }
        .onAppear {
            switch ScreenshotMode.screen {
            case "profile-account-signout-signedin": sheet = .signOut
            case "profile-account-delete-signedin": sheet = .deleteInfo
            default: break
            }
        }
    }

    private func valueRow(_ label: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Text(label).font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
            Spacer(minLength: 0)
            Text(value).font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary).lineLimit(1)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 54)
    }

    @ViewBuilder private func sheetView(_ s: Sheet) -> some View {
        switch s {
        case .signOut:
            ConfirmSheet(icon: "icon-exit", iconTint: Palette.textLink, iconBackground: Palette.bgDecor,
                         title: "Sign out on this device?", message: "You’ll have to log in again.",
                         primaryTitle: "Yes, sign out", primaryStyle: .primary, secondaryTitle: "Cancel",
                         onPrimary: { Task { await account.backUp(context: context); await account.signOut(); sheet = .signedOut } },
                         onSecondary: { sheet = nil }, onClose: { sheet = nil })
        case .deleteInfo:
            DeleteInfoSheet(subscribed: Plus.shared.isPlus, onDelete: { Task { await confirmIdentity() } }, onClose: { sheet = nil })
        case .deleteEmail, .deleteCode:
            DeleteCodeSheet(email: account.shownEmail, sent: s == .deleteCode, code: $code, error: codeError, busy: busy,
                            onSend: { Task { await sendCode() } }, onConfirm: { Task { await deleteWithCode() } },
                            onClose: { sheet = nil })
        case .deleted, .signedOut:
            ByeSheet(deleted: s == .deleted) {
                sheet = nil
                model.path.removeAll()
                chrome.signIn = .existing
            }
        }
    }

    /// Apple accounts confirm with Apple; email accounts with a new code.
    private func confirmIdentity() async {
        if method == "apple" {
            guard let token = await AppleSignIn.identityToken() else { return }
            do {
                _ = try await account.signInWithApple(identityToken: token, context: context)
                try await account.deleteAccount()
                wipeLocal()
                sheet = .deleted
            } catch {
                model.say("Something went wrong. Try again later.", warning: true); sheet = nil
            }
        } else {
            sheet = .deleteEmail
        }
    }

    /// "You’ll lose everything": the words, packs and history on this phone go too.
    private func wipeLocal() {
        try? context.delete(model: SavedWord.self)
        try? context.delete(model: DayLog.self)
        for p in (try? context.fetch(FetchDescriptor<Pack>())) ?? [] where p.isGaston { context.delete(p) }
        try? context.save()
    }

    private func sendCode() async {
        guard let email = account.email else { return }
        busy = true; defer { busy = false }
        do { try await account.sendCode(to: email); code = ""; codeError = false; sheet = .deleteCode }
        catch { model.say("You’re disconnected. Try again later.", warning: true) }
    }

    private func deleteWithCode() async {
        guard let email = account.email, code.count == 6 else { return }
        busy = true; defer { busy = false }
        do {
            _ = try await account.verify(email: email, code: code, context: context, restoring: false)
            try await account.deleteAccount()
            wipeLocal()
            sheet = .deleted
        } catch Account.Failure.wrongCode {
            codeError = true
        } catch {
            model.say("Something went wrong. Try again later.", warning: true)
        }
    }
}

private struct DeleteInfoSheet: View {
    let subscribed: Bool
    let onDelete: () -> Void
    let onClose: () -> Void

    var body: some View {
        FittedSheet {
            VStack(spacing: 32) {
                VStack(alignment: .leading, spacing: 32) {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(spacing: 0) {
                            SheetTopBar(onClose: onClose)
                            Icon(name: "icon-trash", size: 49).foregroundStyle(Palette.statusError)
                                .frame(width: 97, height: 97).background(Palette.statusErrorBg, in: Circle())
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Are you sure you want to delete your account?").font(.onest(.bold, 24)).foregroundStyle(Palette.textPrimary)
                            Text("You’ll lose everything you worked on so far : streak, review history, saved words...")
                                .font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    if subscribed {
                        HStack(alignment: .top, spacing: 16) {
                            Icon(name: "icon-alert-triangle", size: 24).foregroundStyle(Palette.statusError)
                            Text("Your active Gaston Plus subscription will continue being renewed unless you cancel it here or in the App Store.")
                                .font(.onest(.semibold, 16)).foregroundStyle(Palette.statusError)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(16)
                        .background(Color(hex: 0xFEEFEF), in: RoundedRectangle(cornerRadius: Radius.lg))
                    }
                }
                VStack(spacing: 16) {
                    PillButton(title: "Yes, delete my account", style: .destructiveSolid, action: onDelete)
                    PillButton(title: "Cancel", style: .outline, action: onClose)
                }
            }
        }
    }
}

private struct DeleteCodeSheet: View {
    let email: String
    let sent: Bool
    @Binding var code: String
    let error: Bool
    let busy: Bool
    let onSend: () -> Void
    let onConfirm: () -> Void
    let onClose: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        FittedSheet {
            VStack(spacing: 32) {
                VStack(alignment: .leading, spacing: 32) {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(spacing: 0) {
                            SheetTopBar(onClose: onClose)
                            Icon(name: "icon-trash", size: 49).foregroundStyle(Palette.statusError)
                                .frame(width: 97, height: 97).background(Palette.statusErrorBg, in: Circle())
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Confirm it’s really you").font(.onest(.bold, 24)).foregroundStyle(Palette.textPrimary)
                            Text(sent ? "We sent a code to \(email). Don’t forget to check your spam folder."
                                      : "You’ll receive a code to be able to go through to account deletion.")
                                .font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    if sent {
                        CodeBoxes(code: $code, error: error, focused: $focused)
                    } else {
                        Text(email).font(.onest(.medium, 16)).foregroundStyle(Palette.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(Palette.borderStrong, lineWidth: 1.5))
                    }
                }
                if sent {
                    VStack(spacing: 16) {
                        PillButton(title: "Confirm and delete account", style: code.count == 6 && !busy ? .destructiveSolid : .disabled, action: onConfirm)
                        Button("Resend code", action: onSend)
                            .font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary).underline().buttonStyle(.plain)
                    }
                } else {
                    PillButton(title: busy ? "Sending…" : "Send a code", style: busy ? .disabled : .primary, action: onSend)
                }
            }
        }
        .onAppear { focused = sent }
    }
}

/// Six boxes over a hidden number field (login and account deletion).
struct CodeBoxes: View {
    @Binding var code: String
    var error = false
    var focused: FocusState<Bool>.Binding

    var body: some View {
        ZStack {
            TextField("", text: $code)
                .keyboardType(.numberPad).textContentType(.oneTimeCode)
                .focused(focused)
                .foregroundStyle(.clear).tint(.clear)
                .onChange(of: code) { _, v in
                    let digits = String(v.filter(\.isNumber).prefix(6))
                    if digits != v { code = digits }
                }
                .accessibilityLabel("Confirmation code")
            HStack(spacing: 8) { ForEach(0..<6, id: \.self) { box($0) } }
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onTapGesture { focused.wrappedValue = true }
    }

    private func box(_ i: Int) -> some View {
        let chars = Array(code)
        let filled = i < chars.count
        let active = focused.wrappedValue && i == chars.count
        let stroke: Color = error ? Palette.statusBadge : active ? Palette.accentDefault : filled ? Palette.textTertiary : Palette.borderStrong
        return Text(filled ? String(chars[i]) : "")
            .font(.onest(.semibold, 24)).foregroundStyle(Palette.textPrimary)
            .frame(maxWidth: .infinity).frame(height: 55)
            .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
            .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(stroke, lineWidth: filled || active || error ? 2 : 1.5))
    }
}

private struct ByeSheet: View {
    let deleted: Bool
    let onDone: () -> Void

    var body: some View {
        FittedSheet {
            VStack(spacing: 32) {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 0) {
                        SheetTopBar(onClose: onDone)
                        Image(deleted ? "mascot-bye" : "mascot-signedout").resizable().scaledToFit()
                            .frame(width: 117, height: 107).accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(deleted ? "Dommage... Au revoir!" : "À plus dans le bus!").font(.onest(.bold, 24)).foregroundStyle(Palette.textPrimary)
                        Text(deleted ? "Your account, and all data associated to it, has been deleted successfully."
                                     : "You’ve been signed out successfully.")
                            .font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                PillButton(title: "Return to login screen", action: onDone)
            }
        }
        .interactiveDismissDisabled()
    }
}
