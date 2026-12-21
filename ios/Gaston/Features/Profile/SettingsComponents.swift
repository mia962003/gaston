import SwiftUI

/// "Account" over a white card of rows (Profile and its settings pages).
struct SettingsSection<Content: View>: View {
    let title: String
    var note: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).textRole(.sectionLabel).foregroundStyle(Palette.textSecondary)
            RowsCard { content }
            if let note { SettingsNote(text: note) }
        }
    }
}

/// Grey helper text under a card.
struct SettingsNote: View {
    let text: String
    var body: some View {
        Text(text).font(.onest(.semibold, 14)).foregroundStyle(Palette.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Icon in a circle, a blue label, a grey value and a chevron (Profile's rows).
struct SettingsLinkRow: View {
    let icon: String
    let title: String
    var value: String? = nil
    var circle: CGFloat = 36
    var iconSize: CGFloat = 18
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                HStack(spacing: 12) {
                    Icon(name: icon, size: iconSize).foregroundStyle(Palette.borderFocus)
                        .frame(width: circle, height: circle)
                        .background(Palette.surfaceSelected, in: Circle())
                    Text(title).font(.onest(.semibold, 16)).foregroundStyle(Palette.textLink).lineLimit(1)
                }
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    if let value { Text(value).font(.onest(.semibold, 14)).foregroundStyle(Palette.textTertiary).lineLimit(1) }
                    Icon(name: "icon-chevron-right", size: 20).foregroundStyle(Palette.textTertiary)
                }
            }
            .padding(.vertical, 8)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// One option of a single choice, with a radio button on the right.
struct ChoiceRow: View {
    let title: String
    var subtitle: String? = nil
    var compactTitle = false        // "5 words / Relaxed": 14 pt label over a 16 pt grey word
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    if compactTitle {
                        Text(title).font(.onest(.semibold, 14)).foregroundStyle(Palette.textPrimary)
                        if let subtitle { Text(subtitle).font(.onest(.medium, 16)).foregroundStyle(Palette.textTertiary) }
                    } else {
                        Text(title).font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                        if let subtitle { Text(subtitle).font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary).lineLimit(1).minimumScaleFactor(0.85) }
                    }
                }
                Spacer(minLength: 0)
                RadioButton(isOn: isOn)
            }
            .padding(.vertical, 8)
            .frame(minHeight: subtitle == nil ? 48 : 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}

/// A label (and grey example) with a switch on the right.
struct ToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        Button { withAnimation(.snappy(duration: 0.2)) { isOn.toggle() } } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                    if let subtitle { Text(subtitle).font(.onest(.semibold, 16)).foregroundStyle(Palette.textTertiary) }
                }
                Spacer(minLength: 0)
                GastonSwitch(isOn: isOn)
            }
            .padding(.vertical, 8)
            .frame(minHeight: subtitle == nil ? 48 : 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
    }
}

/// 40 × 24 switch: blue when on, grey when off.
struct GastonSwitch: View {
    let isOn: Bool
    var body: some View {
        Capsule().fill(isOn ? Palette.accentDefault : Palette.textTertiary)
            .frame(width: 40, height: 24)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle().fill(Palette.surfaceDefault).frame(width: 18, height: 18).padding(3)
            }
            .accessibilityHidden(true)
    }
}

/// Settings pages: back button and centred title, then the content.
struct SettingsPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                PageHeader(title: title) { dismiss() }
                content
            }
            .padding(.horizontal, 20)
            .padding(.top, Layout.pageTop)
            .padding(.bottom, 48)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(DecorBackground())
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden()
    }
}

/// A text box with the blue focus ring (Muted words, Help and feedback).
struct FocusRing: ViewModifier {
    let focused: Bool
    var radius: CGFloat = Radius.md
    func body(content: Content) -> some View {
        content
            .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(focused ? Palette.accentDefault : Palette.borderStrong, lineWidth: 2))
            .background {
                if focused { RoundedRectangle(cornerRadius: radius + 2).fill(Palette.accentHighlight).padding(-2) }
            }
    }
}

extension View {
    func focusRing(_ focused: Bool, radius: CGFloat = Radius.md) -> some View { modifier(FocusRing(focused: focused, radius: radius)) }
}
