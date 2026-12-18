import SwiftUI

/// Sort and filter for My words.
struct WordsFilterSheet: View {
    let packs: [Pack]
    let onApply: (WordFilters) -> Void
    @State private var filters: WordFilters
    @Environment(\.dismiss) private var dismiss

    init(filters: WordFilters, packs: [Pack], onApply: @escaping (WordFilters) -> Void) {
        self.packs = packs
        self.onApply = onApply
        _filters = State(initialValue: filters)
    }

    var body: some View {
        VStack(spacing: 32) {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    VStack(alignment: .leading, spacing: 16) {
                        SheetTopBar { dismiss() }
                        HStack(alignment: .lastTextBaseline) {
                            Text("Sort and filter").textRole(.sheetTitle).foregroundStyle(Palette.textPrimary)
                            Spacer()
                            Button("Reset") { filters = WordFilters() }
                                .font(.custom(OnestWeight.semibold.rawValue, size: 16))
                                .foregroundStyle(Palette.textSecondary)
                                .padding(.bottom, 1)
                                .overlay(alignment: .bottom) { Rectangle().fill(Palette.textSecondary).frame(height: 1.5) }
                                .buttonStyle(.plain)
                        }
                    }
                    group("Sort by") {
                        ForEach(WordSort.allCases) { s in
                            row(s.label, trailing: RadioButton(isOn: filters.sort == s)) { filters.sort = s }
                        }
                    }
                    divider
                    group("Progress") {
                        ForEach(Progress.allCases) { p in
                            row(p.label, trailing: Checkbox(isOn: filters.progress.contains(p))) { filters.progress.formSymmetricDifference([p]) }
                        }
                    }
                    divider
                    group("Register") {
                        ForEach(Register.allCases) { r in
                            row(r.label, trailing: Checkbox(isOn: filters.registers.contains(r))) { filters.registers.formSymmetricDifference([r]) }
                        }
                    }
                    divider
                    group("Packs") {
                        row("All packs", trailing: Checkbox(isOn: filters.packKeys.isEmpty)) { filters.packKeys = [] }
                        ForEach(packs) { p in
                            row(p.name, trailing: Checkbox(isOn: filters.packKeys.contains(p.key))) { filters.packKeys.formSymmetricDifference([p.key]) }
                        }
                    }
                }
                .padding(.top, 20)
            }
            .scrollIndicators(.hidden)
            PillButton(title: filters.activeCount > 0 ? "Apply filters (\(filters.activeCount))" : "Apply filters") {
                onApply(filters)
                dismiss()
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
        .background(Palette.surfaceDefault)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(40)
    }

    private var divider: some View { Rectangle().fill(Palette.borderDefault).frame(height: 1.5) }

    private func group<C: View>(_ title: String, @ViewBuilder rows: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).textRole(.sectionTitle).foregroundStyle(Palette.textLink)
            VStack(spacing: 20) { rows() }
        }
    }

    private func row<T: View>(_ label: String, trailing: T, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 24) {
                Text(label).textRole(.rowLabel).foregroundStyle(Palette.labelPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// "Choose a pack for …": radio list of packs, plus No pack.
struct ChoosePackSheet: View {
    let title: String
    let packs: [Pack]
    let onChoose: (String?) -> Void
    @State private var selected: String?
    @Environment(\.dismiss) private var dismiss

    init(title: String, selectedKey: String?, packs: [Pack], onChoose: @escaping (String?) -> Void) {
        self.title = title
        self.packs = packs
        self.onChoose = onChoose
        _selected = State(initialValue: selectedKey)
    }

    var body: some View {
        VStack(spacing: 24) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 16) {
                        SheetTopBar { dismiss() }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(title).textRole(.sheetTitle).foregroundStyle(Palette.textPrimary)
                            Text("A word can only belong to one pack.").textRole(.bodyMedium).foregroundStyle(Palette.textSecondary)
                        }
                    }
                    VStack(spacing: 8) {
                        packRow(nil)
                        ForEach(packs) { p in
                            Rectangle().fill(Palette.borderDefault).frame(height: 1.5)
                            packRow(p)
                        }
                    }
                }
                .padding(.top, 20)
            }
            .scrollIndicators(.hidden)
            HStack(spacing: 16) {
                PillButton(title: "Cancel", style: .outline) { dismiss() }.frame(width: 141)
                PillButton(title: "Choose this pack") { onChoose(selected) }
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
        .background(Palette.surfaceDefault)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(40)
    }

    private func packRow(_ pack: Pack?) -> some View {
        Button { selected = pack?.key } label: {
            HStack(spacing: 12) {
                PackTile(pack: pack)
                VStack(alignment: .leading, spacing: 0) {
                    Text(pack?.name ?? "No pack").textRole(.label).foregroundStyle(Palette.textPrimary)
                    if let pack { Text(PackTile.countLabel(pack)).textRole(.caption).foregroundStyle(Palette.textTertiary) }
                }
                Spacer()
                RadioButton(isOn: selected == pack?.key)
            }
            .frame(height: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 36pt rounded tile with the pack's icon (dashed circle for No pack).
struct PackTile: View {
    let pack: Pack?

    var body: some View {
        Icon(name: pack?.icon ?? "pack-none", size: 20)
            .foregroundStyle(pack?.packColor.tint ?? Palette.textTertiary)
            .frame(width: 36, height: 36)
            .background(pack?.packColor.background ?? Palette.bgApp, in: RoundedRectangle(cornerRadius: Radius.sm))
    }

    static func countLabel(_ pack: Pack) -> String {
        pack.words.count == 1 ? "1 word" : "\(pack.words.count) words"
    }
}
