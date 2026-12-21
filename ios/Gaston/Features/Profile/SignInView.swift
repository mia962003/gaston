import SwiftUI

/// Account, when nobody is signed in: Gaston asks who you are.
struct SignInView: View {
    @Environment(ProfileModel.self) private var model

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
                        signInButton("Continue with Apple", logo: "logo-apple", logoSize: CGSize(width: 15, height: 19),
                                     fg: Palette.textOnCta, bg: Palette.appleBlack, stroke: nil)
                        signInButton("Continue with Google", logo: "logo-google", logoSize: CGSize(width: 18, height: 18),
                                     fg: Palette.googleText, bg: Palette.surfaceDefault, stroke: Palette.borderStrong)
                        signInButton("Continue with email", logo: "icon-mail", logoSize: CGSize(width: 18, height: 18),
                                     fg: Palette.googleText, bg: Palette.surfaceDefault, stroke: Palette.borderStrong)
                    }
                }
                .padding(.horizontal, 8)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func signInButton(_ title: String, logo: String, logoSize: CGSize, fg: Color, bg: Color, stroke: Color?) -> some View {
        Button { model.say("Signing in arrives in a coming update.") } label: {
            HStack(spacing: 10) {
                Image(logo).renderingMode(logo == "logo-google" ? .original : .template)
                    .resizable().scaledToFit().frame(width: logoSize.width, height: logoSize.height)
                Text(title).font(.onest(.bold, 16))
            }
            .foregroundStyle(fg)
            .frame(maxWidth: .infinity).frame(height: 52)
            .background(bg, in: Capsule())
            .overlay { if let stroke { Capsule().strokeBorder(stroke, lineWidth: 2) } }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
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
