import SwiftUI

extension Font {
    static func onest(_ weight: OnestWeight, _ size: CGFloat) -> Font { .custom(weight.rawValue, size: size) }
}

/// Pack icon in a rounded square: 36 in lists, 40 in grids, 60 on a pack's page.
struct PackIconTile: View {
    let icon: String
    let color: PackColor?
    var size: CGFloat = 36

    var body: some View {
        let iconSize: CGFloat = size >= 60 ? 33 : size >= 40 ? 24 : 20
        Icon(name: icon, size: iconSize)
            .foregroundStyle(color?.tint ?? Palette.textTertiary)
            .frame(width: size, height: size)
            .background(color?.background ?? Palette.bgApp, in: RoundedRectangle(cornerRadius: size >= 60 ? Radius.md : Radius.sm))
    }
}

extension PackIconTile {
    init(pack: Pack?, size: CGFloat = 36) {
        self.init(icon: pack?.icon ?? "pack-none-dashed", color: pack?.packColor, size: size)
    }
}

/// "300 words  3 to review"
struct PackCountLine: View {
    let count: Int
    var due = 0
    var body: some View {
        HStack(spacing: 8) {
            Text(PackActions.words(count)).font(.onest(.medium, 14)).foregroundStyle(Palette.textTertiary)
            if due > 0 { Text("\(due) to review").font(.onest(.semibold, 14)).foregroundStyle(Palette.statusError) }
        }
    }
}

/// A pack in a list: 54 pt row, tile, name, count.
struct PackRow<Trailing: View>: View {
    let pack: Pack
    var due = 0
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            PackIconTile(pack: pack)
            VStack(alignment: .leading, spacing: 0) {
                Text(pack.name).font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary).lineLimit(1)
                PackCountLine(count: pack.words.count, due: due)
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.vertical, 8)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}

extension PackRow where Trailing == EmptyView {
    init(pack: Pack, due: Int = 0) { self.init(pack: pack, due: due) { EmptyView() } }
}

/// "Create a new pack" row with a dashed tile.
struct CreatePackRow: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Icon(name: "icon-plus", size: 20)
                    .foregroundStyle(Palette.accentDefault)
                    .frame(width: 36, height: 36)
                    .overlay(RoundedRectangle(cornerRadius: Radius.sm).strokeBorder(Palette.accentHighlight, style: StrokeStyle(lineWidth: 2, dash: [4, 3])))
                Text("Create a new pack").font(.onest(.semibold, 16)).foregroundStyle(Palette.textLink)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ListDivider: View {
    var body: some View { Rectangle().fill(Palette.borderDefault).frame(height: 1.5) }
}

/// White card holding rows separated by dividers (8/16 padding, 8 between rows).
struct RowsCard<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 8) { content }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
    }
}

/// "My packs        See all →"
struct SectionHeader: View {
    let title: String
    var link: String? = "See all"
    var action: (() -> Void)? = nil
    var body: some View {
        HStack {
            Text(title).font(.onest(.bold, 16)).foregroundStyle(Palette.textPrimary)
            Spacer()
            if let link, let action {
                Button(action: action) {
                    HStack(spacing: 4) {
                        Text(link).font(.onest(.bold, 16))
                        Icon(name: "icon-arrow-right", size: 20)
                    }
                    .foregroundStyle(Palette.textLink)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// A Gaston pack in the grid: 40 tile, name, count (or "In your packs").
struct GastonPackCard: View {
    let pack: GastonPack
    let added: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                PackIconTile(icon: pack.icon, color: pack.packColor, size: 40)
                VStack(alignment: .leading, spacing: 0) {
                    Text(pack.name).font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary).lineLimit(1)
                    if added {
                        HStack(spacing: 4) {
                            Icon(name: "icon-check", size: 14)
                            Text("In your packs").font(.onest(.medium, 14))
                        }
                        .foregroundStyle(Palette.textLink)
                    } else {
                        Text(PackActions.words(pack.words.count)).font(.onest(.medium, 14)).foregroundStyle(Palette.textTertiary)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Back button, centred title, and an optional trailing button (pages of the Cards tab).
struct PageHeader<Trailing: View>: View {
    var title: String = ""
    let onBack: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack {
            CircleIconButton(icon: "icon-chevron-left", iconSize: 30, background: Palette.bgGlass, label: "Back", action: onBack)
            Spacer()
            Text(title).textRole(.navTitle).foregroundStyle(Palette.textPrimary)
            Spacer()
            trailing.frame(width: 50, height: 50)
        }
    }
}

extension PageHeader where Trailing == EmptyView {
    init(title: String, onBack: @escaping () -> Void) { self.init(title: title, onBack: onBack) { EmptyView() } }
}

/// Title and subtitle at the top of a sheet, under the close button.
struct SheetHeading: View {
    let title: String
    var subtitle: String? = nil
    var centered = false
    var body: some View {
        VStack(alignment: centered ? .center : .leading, spacing: 4) {
            Text(title).textRole(.sheetTitle).foregroundStyle(Palette.textPrimary)
            if let subtitle { Text(subtitle).textRole(.bodyMedium).foregroundStyle(Palette.textSecondary) }
        }
        .multilineTextAlignment(centered ? .center : .leading)
        .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
    }
}

/// "Name" field with a 20-character counter and an optional error.
struct PackNameField: View {
    var label = "Name"
    var trailingLabel: String? = nil
    @Binding var name: String
    var error: String? = nil
    var placeholder = "e.g. Musical instruments"
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(label).font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                    if let trailingLabel { Text(trailingLabel).font(.onest(.semibold, 14)).foregroundStyle(Palette.textTertiary) }
                }
                HStack(spacing: 10) {
                    TextField("", text: $name, prompt: Text(placeholder).foregroundStyle(Palette.textTertiary))
                        .font(.onest(.medium, 16)).foregroundStyle(Palette.textPrimary)
                        .tint(Palette.accentDefault)
                        .focused($focused)
                        .onChange(of: name) { _, v in if v.count > 20 { name = String(v.prefix(20)) } }
                    Text("\(name.count)/20").font(.onest(.medium, 14)).foregroundStyle(Palette.textTertiary)
                }
                .padding(16)
                .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
                .overlay(RoundedRectangle(cornerRadius: Radius.lg)
                    .strokeBorder(error != nil ? Palette.statusBadge : focused ? Palette.accentDefault : Palette.borderStrong,
                                  lineWidth: focused && error == nil ? 2 : 1.5))
            }
            if let error { Text(error).font(.onest(.semibold, 14)).foregroundStyle(Palette.statusError) }
        }
    }
}

/// Mascot asset with a fallback while the dedicated ones are missing.
struct Mascot: View {
    var name = "mascot-unknown"
    let width: CGFloat
    let height: CGFloat
    var body: some View {
        Image(UIImage(named: name) != nil ? name : "mascot-unknown").resizable().scaledToFit().frame(width: width, height: height)
    }
}
