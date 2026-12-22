import SwiftUI

/// Account, when nobody is signed in: Gaston asks who you are.
struct SignInView: View {
    @Environment(ProfileModel.self) private var model
    @Environment(AppChrome.self) private var chrome
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SettingsPage(title: "Account") {
            VStack(spacing: 32) {
                VStack(spacing: 30) {
                    Text("Who... are you?").font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                        .padding(16)
                        .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
                        .overlay(alignment: .bottom) {
                            BubbleTail().fill(Palette.surfaceDefault).frame(width: 35, height: 17).offset(y: 16)
                        }
                    Image("mascot-who").resizable().scaledToFit().frame(width: 134, height: 123)
                        .accessibilityHidden(true)
                }
                VStack(spacing: 24) {
                    VStack(spacing: 8) {
                        Text("Sign in to Gaston").textRole(.pageTitle).foregroundStyle(Palette.textPrimary)
                        Text("Keep all your progress safe\nby tying it to an account.").textRole(.wordMeta).foregroundStyle(Palette.textSecondary)
                    }
                    .multilineTextAlignment(.center)
                    VStack(spacing: 12) {
                        SignInButton(kind: .apple) { Task { await apple() } }
                        // Google: before launch (it needs a Google Cloud project and its sign-in library)
                        SignInButton(kind: .email) { chrome.signIn = .email }
                    }
                }
                .padding(.horizontal, 8)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func apple() async {
        guard let token = await AppleSignIn.identityToken() else { return }
        do {
            let s = try await Account.shared.signInWithApple(identityToken: token, context: context)
            model.say(s.created ? "Signed in successfully. The words on this device were added to your account." : "Welcome back! Everything is just as you left it.")
            dismiss()
        } catch {
            model.say("Something went wrong. Try again later.", warning: true)
        }
    }
}

/// The rounded point under a speech bubble.
struct BubbleTail: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.midX + 3, y: r.maxY - 2), control: CGPoint(x: r.midX + 6, y: r.midY + 2))
        p.addQuadCurve(to: CGPoint(x: r.midX - 3, y: r.maxY - 2), control: CGPoint(x: r.midX, y: r.maxY + 1))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY), control: CGPoint(x: r.midX - 6, y: r.midY + 2))
        p.closeSubpath()
        return p
    }
}
