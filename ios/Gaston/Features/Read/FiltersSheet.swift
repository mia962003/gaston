import SwiftUI

/// News - Filters (bottom sheet). Topics are on by default; unchecking one hides it.
struct FiltersSheet: View {
    let onApply: (Set<Topic>) -> Void
    @State private var hidden: Set<Topic>
    @Environment(\.dismiss) private var dismiss

    init(hidden: Set<Topic>, onApply: @escaping (Set<Topic>) -> Void) {
        self.onApply = onApply
        _hidden = State(initialValue: hidden)
    }

    var body: some View {
        VStack(spacing: 32) {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    header
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Topics").textRole(.sectionTitle).foregroundStyle(Palette.textLink)
                        VStack(spacing: 16) {
                            ForEach(Topic.allCases) { topic in row(topic) }
                        }
                    }
                    Rectangle().fill(Palette.borderDefault).frame(height: 1.5)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Hide").textRole(.sectionTitle).foregroundStyle(Palette.textLink)
                        HStack {
                            Text("Muted words").textRole(.rowLabel).foregroundStyle(Palette.labelPrimary)
                            Spacer()
                            Text("0").font(.custom(OnestWeight.semibold.rawValue, size: 14)).tracking(-0.5)
                                .foregroundStyle(Palette.textTertiary)
                            Icon(name: "icon-chevron-right", size: 20).foregroundStyle(Palette.textTertiary)
                        }
                        .frame(height: 24)
                        .opacity(0.5) // muted words: not built yet
                    }
                }
                .padding(.top, 20)
            }
            .scrollIndicators(.hidden)

            Button {
                onApply(hidden)
                dismiss()
            } label: {
                Text(hidden.isEmpty ? "Apply filters" : "Apply filters (\(hidden.count))")
                    .textRole(.buttonBold)
                    .foregroundStyle(Palette.textOnCta)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Palette.ctaPrimaryBg, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
        .background(Palette.surfaceDefault)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(40)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            Capsule().fill(Palette.borderGrabber).frame(width: 50, height: 4)
                .frame(maxWidth: .infinity)
                .padding(.top, -12)
            HStack {
                Spacer()
                Button { dismiss() } label: {
                    Icon(name: "icon-x", size: 30)
                        .foregroundStyle(Palette.textPrimary)
                        .frame(width: 50, height: 50)
                        .background(Palette.bgApp, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
            HStack(alignment: .lastTextBaseline) {
                Text("Filter articles").textRole(.sheetTitle).foregroundStyle(Palette.textPrimary)
                Spacer()
                Button("Reset") { hidden = [] }
                    .font(.custom(OnestWeight.semibold.rawValue, size: 16))
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.bottom, 1)
                    .overlay(alignment: .bottom) { Rectangle().fill(Palette.textSecondary).frame(height: 1.5) }
                    .buttonStyle(.plain)
            }
        }
    }

    private func row(_ topic: Topic) -> some View {
        let on = !hidden.contains(topic)
        return Button {
            if on { hidden.insert(topic) } else { hidden.remove(topic) }
        } label: {
            HStack(spacing: 12) {
                TopicTile(topic: topic)
                Text(topic.label).textRole(.rowLabel).foregroundStyle(Palette.labelPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                checkbox(on)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func checkbox(_ on: Bool) -> some View {
        ZStack {
            if on {
                RoundedRectangle(cornerRadius: Radius.tag).fill(Palette.accentDefault)
                Icon(name: "icon-check", size: 14.77).foregroundStyle(.white)
            } else {
                RoundedRectangle(cornerRadius: Radius.tag).strokeBorder(Palette.borderStrong, lineWidth: 2)
            }
        }
        .frame(width: 24, height: 24)
    }
}
