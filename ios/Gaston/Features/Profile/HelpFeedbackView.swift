import SwiftUI
import MessageUI

struct HelpFeedbackView: View {
    @Environment(ProfileModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var topic: FeedbackTopic? = ScreenshotMode.screen == "profile-help" ? .broken : nil
    @State private var details = ScreenshotMode.screen == "profile-help" ? "Every time I try to edit one of my saved words, the app crashes" : ""
    @State private var composing = false
    @FocusState private var focused: Bool

    private var ready: Bool { topic != nil && !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        SettingsPage(title: "Help and feedback") {
            VStack(spacing: 24) {
                SettingsSection(title: "What’s it about?") {
                    ForEach(Array(FeedbackTopic.allCases.enumerated()), id: \.element) { i, t in
                        if i > 0 { ListDivider() }
                        ChoiceRow(title: t.rawValue, isOn: topic == t) { topic = t }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Tell us more about the issue").textRole(.sectionLabel).foregroundStyle(Palette.textSecondary)
                    TextField("", text: $details, prompt: Text("What happened?").foregroundStyle(Palette.textTertiary), axis: .vertical)
                        .font(.onest(.medium, 16)).foregroundStyle(Palette.textPrimary)
                        .tint(Palette.accentDefault)
                        .lineLimit(3...10)
                        .focused($focused)
                        .padding(16)
                        .frame(minHeight: 96, alignment: .topLeading)
                        .focusRing(focused || ScreenshotMode.screen == "profile-help", radius: Radius.lg)
                }
                VStack(spacing: 12) {
                    PillButton(title: "Send to our team", style: ready ? .primary : .disabled, action: send)
                    note
                }
            }
        }
        .sheet(isPresented: $composing) {
            MailComposer(to: Links.feedbackEmail, subject: "Gaston: \(topic?.rawValue ?? "Feedback")", body: mailBody) { sent in
                composing = false
                if sent {
                    topic = nil
                    details = ""
                    model.say("Merci! Your feedback was sent successfully.")
                }
            }
            .ignoresSafeArea()
        }
    }

    private var note: some View {
        var link = AttributedString(Links.feedbackEmail)
        link.link = URL(string: "mailto:\(Links.feedbackEmail)")
        link.foregroundColor = Palette.textLink
        link.font = .onest(.semibold, 14)
        return (Text("We’ll reply within 48h.\nYou can also write directly to ") + Text(link) + Text("."))
            .font(.onest(.medium, 14)).foregroundStyle(Palette.textTertiary)
            .tint(Palette.textLink)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }

    private var mailBody: String {
        let device = UIDevice.current
        return details + "\n\n—\nGaston \(ProfileInfo.version) · \(device.systemName) \(device.systemVersion)"
    }

    private func send() {
        focused = false
        if MFMailComposeViewController.canSendMail() {
            composing = true
        } else {
            // no Mail account on the phone: hand it to whatever mail app there is
            var c = URLComponents()
            c.scheme = "mailto"
            c.path = Links.feedbackEmail
            c.queryItems = [URLQueryItem(name: "subject", value: "Gaston: \(topic?.rawValue ?? "Feedback")"), URLQueryItem(name: "body", value: mailBody)]
            if let url = c.url { openURL(url) }
        }
    }
}

/// The system mail sheet, filled in.
struct MailComposer: UIViewControllerRepresentable {
    let to: String
    let subject: String
    let body: String
    let onFinish: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let vc = MFMailComposeViewController()
        vc.mailComposeDelegate = context.coordinator
        vc.setToRecipients([to])
        vc.setSubject(subject)
        vc.setMessageBody(body, isHTML: false)
        return vc
    }

    func updateUIViewController(_ vc: MFMailComposeViewController, context: Context) {}

    @MainActor final class Coordinator: NSObject, @preconcurrency MFMailComposeViewControllerDelegate {
        let onFinish: (Bool) -> Void
        init(onFinish: @escaping (Bool) -> Void) { self.onFinish = onFinish }
        func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
            onFinish(result == .sent)
        }
    }
}
