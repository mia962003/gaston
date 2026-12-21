import SwiftUI

// MARK: - Buttons

enum PillStyle {
    case primary, outline, destructive, disabled

    var background: Color {
        switch self {
        case .primary: Palette.ctaPrimaryBg
        case .outline: .clear
        case .destructive: Palette.statusErrorBg
        case .disabled: Palette.ctaDisabledBg
        }
    }

    var foreground: Color {
        switch self {
        case .primary, .disabled: Palette.textOnCta
        case .outline: Palette.textLink
        case .destructive: Palette.statusError
        }
    }
}

/// 52pt pill button ("Buttons" component in Figma).
struct PillButton: View {
    let title: String
    var icon: String? = nil
    var style: PillStyle = .primary
    var fill: Color? = nil            // background for outline buttons on busy backgrounds
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let icon { Icon(name: icon) }
                CTATitle(title: title).textRole(.buttonBold)
            }
            .foregroundStyle(style.foreground)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(fill ?? style.background, in: Capsule())
            .overlay {
                if style == .outline { Capsule().strokeBorder(Palette.borderFocus, lineWidth: 2) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(style == .disabled)
    }
}

/// A button title on one line, never two. A quoted part (“…”) is the part that shortens,
/// so "Add “anticonstitutionnellement” myself" becomes "Add “anticonstitu…” myself".
struct CTATitle: View {
    let title: String

    var body: some View {
        if let open = title.firstIndex(of: "“"), let close = title[open...].firstIndex(of: "”") {
            let start = title.index(after: open)
            HStack(spacing: 0) {
                Text(title[...open]).fixedSize()
                Text(title[start..<close]).lineLimit(1).truncationMode(.tail)
                Text(title[close...]).fixedSize()
            }
        } else {
            Text(title).lineLimit(1).truncationMode(.tail)
        }
    }
}

// MARK: - Checkbox and radio

struct Checkbox: View {
    let isOn: Bool

    var body: some View {
        ZStack {
            if isOn {
                RoundedRectangle(cornerRadius: Radius.tag).fill(Palette.accentDefault)
                Icon(name: "icon-check", size: 14.77).foregroundStyle(.white)
            } else {
                RoundedRectangle(cornerRadius: Radius.tag).strokeBorder(Palette.borderStrong, lineWidth: 2)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }
}

/// Filled blue circle with a white dot when on; white with a grey ring when off.
struct RadioButton: View {
    let isOn: Bool

    var body: some View {
        ZStack {
            if isOn {
                Circle().fill(Palette.accentDefault)
                Circle().fill(Palette.surfaceDefault).frame(width: 7, height: 7)
            } else {
                Circle().fill(Palette.surfaceDefault)
                Circle().strokeBorder(Palette.borderStrong, lineWidth: 2)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }
}

/// Filled blue circle with a check when on (single-choice lists with a check).
struct CheckCircle: View {
    let isOn: Bool

    var body: some View {
        ZStack {
            if isOn {
                Circle().fill(Palette.accentDefault)
                Icon(name: "icon-check", size: 14.77).foregroundStyle(.white)
            } else {
                Circle().fill(Palette.surfaceDefault)
                Circle().strokeBorder(Palette.borderStrong, lineWidth: 2)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }
}

// MARK: - Sheets

/// Grabber + close button, shared by the bottom sheets.
struct SheetTopBar: View {
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Capsule().fill(Palette.borderGrabber).frame(width: 50, height: 4)
            HStack {
                Spacer()
                Button(action: onClose) {
                    Icon(name: "icon-x", size: 30)
                        .foregroundStyle(Palette.textIconMuted)
                        .frame(width: 50, height: 50)
                        .background(Palette.bgApp, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
        }
    }
}

/// Sheet that sizes itself to its content (white, 40pt corners, custom grabber).
struct FittedSheet<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 400

    var body: some View {
        content
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 16)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Palette.surfaceDefault)
            .presentationDetents([.height(height)])
            .presentationDragIndicator(.hidden)
            .presentationCornerRadius(40)
    }
}

/// Confirmation sheet: icon in a 97pt circle with the title and message centred below it, two buttons.
struct ConfirmSheet: View {
    let icon: String
    let iconTint: Color
    let iconBackground: Color
    let title: String
    let message: String
    let primaryTitle: String
    let primaryStyle: PillStyle
    let secondaryTitle: String
    let onPrimary: () -> Void
    let onSecondary: () -> Void
    let onClose: () -> Void
    var circle: CGFloat = 97

    var body: some View {
        FittedSheet {
            VStack(spacing: 32) {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(spacing: 0) {
                        SheetTopBar(onClose: onClose)
                        Icon(name: icon, size: circle / 2)
                            .foregroundStyle(iconTint)
                            .frame(width: circle, height: circle)
                            .background(iconBackground, in: Circle())
                    }
                    VStack(spacing: 4) {
                        Text(title).textRole(.sheetTitle).foregroundStyle(Palette.textPrimary)
                        Text(message).textRole(.wordMeta).foregroundStyle(Palette.textSecondary)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                }
                VStack(spacing: 16) {
                    PillButton(title: primaryTitle, style: primaryStyle, action: onPrimary)
                    PillButton(title: secondaryTitle, style: .outline, action: onSecondary)
                }
            }
        }
    }
}

// MARK: - Toast

struct ToastMessage: Equatable, Identifiable {
    enum Style { case info, warning }
    let id = UUID()
    let text: String
    var style: Style = .info
}

struct ToastView: View {
    let message: ToastMessage

    var body: some View {
        let warning = message.style == .warning
        HStack(alignment: .top, spacing: 8) {
            Icon(name: warning ? "icon-circle-alert" : "icon-check-circle", size: 20)
            Text(message.text).textRole(.label).frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(warning ? Palette.statusWarning : Palette.textLink)
        .padding(.leading, 12).padding(.trailing, 16).padding(.vertical, 16)
        .background(warning ? Palette.statusWarningBg : Palette.bgDecor, in: RoundedRectangle(cornerRadius: Radius.md))
        .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(warning ? Palette.statusWarningLine : Palette.borderGrabber, lineWidth: 1.5))
        .compositingGroup()
        .shadow(color: Color(hex: 0x19339E, opacity: 0.18), radius: 15, y: 10)
        .padding(.horizontal, 20)
    }
}

extension View {
    /// Shows a toast at the top of the screen for 2.5 seconds.
    func toast(_ message: Binding<ToastMessage?>) -> some View {
        overlay(alignment: .top) {
            if let m = message.wrappedValue {
                // drops in from the top (gaston-gui: 24 pt, scale .96, .35 s in, .25 s out)
                ToastView(message: m)
                    .padding(.top, 12)
                    .id(m.id)
                    .transition(.asymmetric(
                        insertion: .offset(y: -24).combined(with: .scale(scale: 0.96, anchor: .top)).combined(with: .opacity)
                            .animation(.timingCurve(0.2, 0.9, 0.3, 1, duration: 0.35)),
                        removal: .offset(y: -24).combined(with: .scale(scale: 0.96, anchor: .top)).combined(with: .opacity)
                            .animation(.easeIn(duration: 0.25))))
                    .task(id: m.id) {
                        try? await Task.sleep(for: .seconds(ScreenshotMode.isActive ? 60 : 2.6))
                        withAnimation { if message.wrappedValue?.id == m.id { message.wrappedValue = nil } }
                    }
                    .onTapGesture { withAnimation { message.wrappedValue = nil } }
            }
        }
        .animation(.timingCurve(0.2, 0.9, 0.3, 1, duration: 0.35), value: message.wrappedValue?.id)
    }
}

// MARK: - Search field

struct SearchField: View {
    let placeholder: String
    @Binding var text: String
    var focused: FocusState<Bool>.Binding
    var onClear: () -> Void = {}

    var body: some View {
        let active = focused.wrappedValue || !text.isEmpty
        HStack(spacing: 12) {
            Icon(name: "icon-search", size: 22).foregroundStyle(Palette.textLink)
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Palette.textTertiary))
                .font(.custom(OnestWeight.medium.rawValue, size: 16))
                .foregroundStyle(Palette.textPrimary)
                .tint(Palette.accentDefault)
                .focused(focused)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
            if active && !text.isEmpty {
                Button {
                    text = ""
                    onClear()
                } label: {
                    Icon(name: "icon-x-small", size: 19)
                        .foregroundStyle(Palette.textLink)
                        .frame(width: 38, height: 38)
                        .background(Palette.surfaceSubtle, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, active && !text.isEmpty ? 6 : 10)
        .frame(height: 52)
        .background(Palette.surfaceDefault, in: Capsule())
        .overlay(Capsule().strokeBorder(active ? Palette.accentDefault : Palette.borderDefault, lineWidth: active ? 2 : 1))
        .contentShape(Capsule())
        .onTapGesture { focused.wrappedValue = true }
    }
}

/// "Sort and filter" / "Filter" chip button; highlighted with a count when filters are on.
struct FilterChipButton: View {
    let title: String
    var activeCount: Int = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: activeCount > 0 ? 8 : 10) {
                Icon(name: "icon-filter", size: 20)
                Text(title).textRole(.linkSemibold)
                if activeCount > 0 {
                    Text("\(activeCount)")
                        .font(.custom(OnestWeight.bold.rawValue, size: 12))
                        .foregroundStyle(Palette.ctaPrimaryBg)
                        .frame(width: 20, height: 20)
                        .background(Palette.surfaceDefault, in: Circle())
                }
            }
            .foregroundStyle(Palette.textLink)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(activeCount > 0 ? Palette.surfaceSelected : Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.sm))
            .overlay(RoundedRectangle(cornerRadius: Radius.sm)
                .strokeBorder(activeCount > 0 ? Palette.borderFocus : Palette.borderDefault, lineWidth: activeCount > 0 ? 1.5 : 1))
        }
        .buttonStyle(.plain)
    }
}

/// Icon in a 64pt circle, title and message (empty states).
struct EmptyState: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 8) {
                Icon(name: icon, size: 30.72)
                    .foregroundStyle(Palette.textLink)
                    .frame(width: 64, height: 64)
                    .background(Palette.bgDecor, in: Circle())
                Text(title).textRole(.emptyTitle).foregroundStyle(Palette.textPrimary)
            }
            Text(message).textRole(.wordMeta).foregroundStyle(Palette.textTertiary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}
