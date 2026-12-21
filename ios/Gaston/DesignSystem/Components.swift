import SwiftUI

// Base components shared across screens. Values follow the Figma file.

/// Lucide icon from the asset catalog (template, tinted by foregroundStyle).
struct Icon: View {
    let name: String
    var size: CGFloat = 24

    var body: some View {
        Image(name)
            .resizable()
            .renderingMode(.template)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Soft decor circle behind the top-right of a screen (270pt, bg/decor).
struct DecorBackground: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            Palette.bgApp
            Circle()
                .fill(Palette.bgDecor)
                .frame(width: 270, height: 270)
                .offset(x: 215, y: -140)
        }
        .ignoresSafeArea()
    }
}

/// 50×50 round icon button (surface/default or bg/glass).
struct CircleIconButton: View {
    let icon: String
    var iconSize: CGFloat = 24
    var background: Color = Palette.surfaceDefault
    var tint: Color = Palette.textLink
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Icon(name: icon, size: iconSize)
                .foregroundStyle(tint)
                .frame(width: 50, height: 50)
                .background(background, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

enum TagStyle {
    case topic(Topic), known, knownOnBg, knownHigh, knownMid, knownLow
    case progressNew, progressLearning, progressKnown, pack, register

    var background: Color {
        switch self {
        case .topic(let t): t.colors.bg
        case .progressNew: Palette.accentPinkBg
        case .progressLearning: Palette.statusWarningBg
        case .progressKnown: Palette.statusSuccessBg
        case .pack: Palette.surfaceSubtle
        case .register: Palette.surfaceChip
        case .known: Palette.knownBg
        case .knownOnBg: Palette.chipOnBg
        case .knownHigh: Palette.knownHighBg
        case .knownMid: Palette.knownMidBg
        case .knownLow: Palette.knownLowBg
        }
    }

    var foreground: Color {
        switch self {
        case .topic(let t): t.colors.icon
        case .progressNew: Palette.statusError
        case .progressLearning: Palette.statusWarning
        case .progressKnown: Palette.statusSuccess
        case .pack: Palette.textLink
        case .register: Palette.textSecondary
        case .known, .knownOnBg: Palette.knownText
        case .knownHigh: Palette.knownHighText
        case .knownMid: Palette.knownMidText
        case .knownLow: Palette.knownLowText
        }
    }
}

/// Tag: radius 6, 14pt in lists, 16pt on focused screens.
struct Tag: View {
    let text: String
    var style: TagStyle = .known
    var focused = false

    var body: some View {
        Text(text)
            .textRole(focused ? .tagFocused : .tagList)
            .foregroundStyle(style.foreground)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(style.background, in: RoundedRectangle(cornerRadius: Radius.tag))
    }
}

/// Outlined pill button, 52pt tall, 2pt border/focus.
struct OutlinePillButton: View {
    let title: String
    var icon: String? = nil
    var fill: Color = .clear
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let icon { Icon(name: icon) }
                CTATitle(title: title).textRole(.buttonBold)
            }
            .padding(.horizontal, 16)
            .foregroundStyle(Palette.textLink)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(fill, in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.borderFocus, lineWidth: 2))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Two-option pill switch (Posts / News).
struct PillSwitch<Option: Hashable>: View {
    let options: [(Option, String)]
    @Binding var selection: Option

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { option, label in
                let isOn = option == selection
                Button {
                    selection = option
                } label: {
                    Text(label)
                        .textRole(.segment)
                        .foregroundStyle(isOn ? Palette.labelPrimary : Palette.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)

                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        // the white pill slides from one side to the other; the content switches at once
        // (gaston-gui: .3s, ease .2,.9,.3,1)
        .background(alignment: .leading) {
            GeometryReader { g in
                let w = g.size.width / CGFloat(max(options.count, 1))
                let i = CGFloat(options.firstIndex { $0.0 == selection } ?? 0)
                Capsule().fill(Palette.surfaceDefault)
                    .frame(width: w)
                    .offset(x: w * i)
                    .animation(.timingCurve(0.2, 0.9, 0.3, 1, duration: 0.3), value: selection)
            }
        }
        .padding(8)
        .background(Palette.surfaceSelected, in: Capsule())
    }
}

/// One-time hint banner (bg/decor, 1.5pt border/strong, radius md).
struct HintBanner: View {
    let text: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Icon(name: "icon-info").foregroundStyle(Palette.textLink)
            Text(text)
                .textRole(.bodyMedium)
                .foregroundStyle(Palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onDismiss) {
                Text("OK").textRole(.actionExtraBold).foregroundStyle(Palette.accentDefault)
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 16)
        .padding(.trailing, 24)
        .padding(.vertical, 16)
        .background(Palette.bgDecor, in: RoundedRectangle(cornerRadius: Radius.md))
        .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Palette.borderStrong, lineWidth: 1.5))
    }
}
