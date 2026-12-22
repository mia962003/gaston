import SwiftUI
import SwiftData
import UniformTypeIdentifiers

// MARK: - Back up and restore

struct BackupView: View {
    @Environment(ProfileModel.self) private var model
    @Query private var words: [SavedWord]
    @State private var shareURL: ShareFile?
    @State private var picking = false
    @State private var wrongFile: String? = ScreenshotMode.screen == "profile-backup-wrong" ? "notes.pdf" : nil

    var body: some View {
        SettingsPage(title: "Back up and restore") {
            SettingsSection(title: "Your words",
                            note: "Imported CSV files should have one column for the French word, and one column for the english meaning(s). Works with Anki exports too.") {
                SettingsLinkRow(icon: "icon-upload", title: "Export as .csv", circle: 38, iconSize: 20) { export() }
                ListDivider()
                SettingsLinkRow(icon: "icon-download", title: "Import as .csv", circle: 38, iconSize: 20) { picking = true }
            }
        }
        .sheet(item: $shareURL) { ShareSheet(url: $0.url).presentationDetents([.medium, .large]) }
        .wordsFileImporter(isPresented: $picking) { url in open(url) }
        .sheet(isPresented: Binding(get: { wrongFile != nil }, set: { if !$0 { wrongFile = nil } })) {
            WrongFileSheet(fileName: wrongFile ?? "") {
                wrongFile = nil
                Task { try? await Task.sleep(for: .milliseconds(350)); picking = true }
            } onClose: { wrongFile = nil }
        }
    }

    private func export() {
        guard !words.isEmpty else { model.say("You have no saved words to export yet.", warning: true); return }
        if let url = WordsCSV.export(words) { shareURL = ShareFile(url: url) } else { model.say("Something went wrong. Try again later.", warning: true) }
    }

    private func open(_ url: URL) {
        if let plan = ImportPlan.read(url) {
            model.importPlan = plan
            model.path.append(.importWords)
        } else {
            wrongFile = url.lastPathComponent
        }
    }
}

struct ShareFile: Identifiable { let url: URL; var id: URL { url } }

/// The system share sheet for a file.
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

extension View {
    /// Picks one file. Any file can be picked, so a wrong one can be explained instead of greyed out.
    func wordsFileImporter(isPresented: Binding<Bool>, onPick: @escaping (URL) -> Void) -> some View {
        fileImporter(isPresented: isPresented, allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText, .item]) { result in
            if case .success(let url) = result { onPick(url) }
        }
    }
}

/// "Gaston couldn’t read this file"
struct WrongFileSheet: View {
    let fileName: String
    let onRetry: () -> Void
    let onClose: () -> Void

    var body: some View {
        ConfirmSheet(icon: "icon-info", iconTint: Palette.statusWarning, iconBackground: Palette.statusWarningBg,
                     title: "Gaston couldn’t read this file",
                     message: "Looks like “\(fileName)” isn’t a CSV.\n\nPick a .csv file with one column for French, and one for English.",
                     primaryTitle: "Choose another file", primaryStyle: .primary, secondaryTitle: "Cancel",
                     onPrimary: onRetry, onSecondary: onClose, onClose: onClose, circle: 80)
    }
}

// MARK: - Import words

struct ImportWordsView: View {
    @Environment(ProfileModel.self) private var model
    @Environment(AppChrome.self) private var chrome
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var words: [SavedWord]
    @Query(sort: \Pack.order) private var packs: [Pack]
    @State private var updateExisting = true
    @State private var packKey: String?
    @State private var picking = false
    @State private var fixing = ScreenshotMode.screen == "profile-import-unreadable"
    @State private var wrongFile: String?

    var body: some View {
        if let plan = model.importPlan {
            let counts = plan.counts(in: words)
            SettingsPage(title: "Import words") {
                VStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Imported file").textRole(.sectionLabel).foregroundStyle(Palette.textSecondary)
                        fileCard(plan)
                        statsCard(counts)
                        if counts.existing > 0 {
                            ToggleRow(title: "Update existing words",
                                      subtitle: counts.existing == 1 ? "1 word will get overwritten" : "\(counts.existing) words will get overwritten",
                                      isOn: $updateExisting)
                                .padding(.horizontal, 16).padding(.vertical, 4)
                                .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
                        }
                    }
                    preview(plan)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Add to pack").textRole(.sectionLabel).foregroundStyle(Palette.textSecondary)
                        packPicker
                    }
                    let n = counts.new
                    PillButton(title: n == 0 ? (updateExisting && counts.existing > 0 ? "Update \(counts.existing) words" : "Nothing new to import")
                                             : n == 1 ? "Import 1 word" : "Import \(n) words",
                               style: n > 0 || (updateExisting && counts.existing > 0) ? .primary : .disabled) {
                        // free accounts keep 5 words of their own
                        if n > 0, !Plus.shared.isPlus, Plus.ownWords(words) + n > Plus.freeWords {
                            chrome.showPaywall(.wordLimit(n == 1 ? "this word" : "these \(n) words")) { importWords(plan) }
                        } else {
                            importWords(plan)
                        }
                    }
                }
            }
            .wordsFileImporter(isPresented: $picking) { url in
                if let p = ImportPlan.read(url) { model.importPlan = p } else { wrongFile = url.lastPathComponent }
            }
            .sheet(isPresented: $fixing) {
                UnreadableRowsSheet(rows: plan.unreadable) { fixed in
                    model.importPlan?.fix(fixed)
                    fixing = false
                } onClose: { fixing = false }
            }
            .sheet(isPresented: Binding(get: { wrongFile != nil }, set: { if !$0 { wrongFile = nil } })) {
                WrongFileSheet(fileName: wrongFile ?? "") {
                    wrongFile = nil
                    Task { try? await Task.sleep(for: .milliseconds(350)); picking = true }
                } onClose: { wrongFile = nil }
            }
        } else {
            Color.clear.onAppear { dismiss() }
        }
    }

    private func fileCard(_ plan: ImportPlan) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                Icon(name: "icon-file", size: 20).foregroundStyle(Palette.borderFocus)
                    .frame(width: 38, height: 38)
                    .background(Palette.surfaceSelected, in: RoundedRectangle(cornerRadius: Radius.sm))
                VStack(alignment: .leading, spacing: 0) {
                    Text(plan.fileName).font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary).lineLimit(1).truncationMode(.middle)
                    Text(plan.rows.count == 1 ? "1 row" : "\(plan.rows.count) rows").font(.onest(.semibold, 16)).foregroundStyle(Palette.textSecondary)
                }
            }
            Spacer(minLength: 0)
            Button { picking = true } label: {
                Text("Change").font(.onest(.bold, 16)).foregroundStyle(Palette.textLink)
                    .padding(.horizontal, 16).frame(height: 40)
                    .background(Palette.surfaceSelected, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
    }

    private func statsCard(_ c: (new: Int, existing: Int, unreadable: Int)) -> some View {
        HStack(spacing: 0) {
            stat(c.new, "new words", Palette.textLink)
            line
            stat(c.existing, "already yours", Palette.textSecondary)
            line
            Button { if c.unreadable > 0 { fixing = true } } label: { stat(c.unreadable, "unreadable", Palette.statusError) }
                .buttonStyle(.plain)
                .disabled(c.unreadable == 0)
                .accessibilityHint(c.unreadable > 0 ? "Fix these rows" : "")
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.md))
    }

    private var line: some View { Rectangle().fill(Palette.surfaceSelected).frame(width: 1.5, height: 42).frame(maxWidth: .infinity) }

    private func stat(_ n: Int, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 0) {
            Text("\(n)").font(.onest(.semibold, 24)).frame(height: 24)
            Text(label).font(.onest(.semibold, 14))
        }
        .foregroundStyle(color)
        .fixedSize()
    }

    private func preview(_ plan: ImportPlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Preview").textRole(.sectionLabel).foregroundStyle(Palette.textSecondary)
                Spacer()
                Button { withAnimation(.snappy) { model.importPlan?.switched.toggle() } } label: {
                    HStack(spacing: 4) {
                        Icon(name: "icon-switch-columns", size: 16)
                        Text("Switch columns").font(.onest(.bold, 16))
                    }
                    .foregroundStyle(Palette.textLink)
                }
                .buttonStyle(.plain)
            }
            VStack(spacing: 16) {
                HStack {
                    Text("French")
                    Spacer()
                    Text("English")
                }
                .font(.onest(.medium, 16)).foregroundStyle(Palette.textTertiary)
                let rows = Array(plan.shown.filter(\.isReadable).prefix(3))
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                    if i > 0 { ListDivider() }
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(r.french).font(.onest(.bold, 18)).foregroundStyle(Palette.textPrimary).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(r.english).font(.onest(.medium, 16)).foregroundStyle(Palette.textSecondary).lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 16)
            .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
        }
    }

    private var packPicker: some View {
        let pack = packs.first { $0.key == packKey }
        return Menu {
            Button("No pack") { packKey = nil }
            ForEach(packs) { p in Button(p.name) { packKey = p.key } }
        } label: {
            HStack(spacing: 12) {
                if let pack {
                    PackIconTile(icon: pack.icon, color: pack.packColor)
                } else {
                    Icon(name: "icon-circle-dashed", size: 20).foregroundStyle(Palette.textTertiary)
                        .frame(width: 36, height: 36)
                        .background(Palette.bgApp, in: RoundedRectangle(cornerRadius: Radius.sm))
                }
                Text(pack?.name ?? "No pack").font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                Spacer(minLength: 0)
                Icon(name: "icon-chevron-down", size: 24).foregroundStyle(Palette.textLink)
            }
            .padding(16)
            .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
            .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(Palette.borderStrong, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    private func importWords(_ plan: ImportPlan) {
        let added = plan.apply(words: words, pack: packs.first { $0.key == packKey }, updateExisting: updateExisting, context: context)
        model.importPlan = nil
        model.path.removeAll()
        model.say(added == 1 ? "1 new word was successfully imported." : added > 0 ? "\(added) new words were successfully imported." : "Your words were updated.")
    }
}

// MARK: - Unreadable rows

struct UnreadableRowsSheet: View {
    @State var rows: [ImportPlan.Row]
    let onAdd: ([ImportPlan.Row]) -> Void
    let onClose: () -> Void

    init(rows: [ImportPlan.Row], onAdd: @escaping ([ImportPlan.Row]) -> Void, onClose: @escaping () -> Void) {
        var r = rows
        if ScreenshotMode.screen == "profile-import-unreadable", !r.isEmpty { r[0].french = "se promener" }
        _rows = State(initialValue: r)
        self.onAdd = onAdd
        self.onClose = onClose
    }

    private var ready: [ImportPlan.Row] { rows.filter(\.isReadable) }

    var body: some View {
        VStack(spacing: 32) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 16) {
                        SheetTopBar(onClose: onClose)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(rows.count == 1 ? "1 unreadable row" : "\(rows.count) unreadable rows").textRole(.sheetTitle).foregroundStyle(Palette.textPrimary)
                            Text("Revise and correct them here so they don’t get left out of your import.")
                                .textRole(.wordMeta).foregroundStyle(Palette.textSecondary)
                        }
                    }
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach($rows) { $row in rowEditor($row) }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            VStack(spacing: 16) {
                PillButton(title: ready.isEmpty ? "Add rows" : ready.count == 1 ? "Add 1 row" : "Add \(ready.count) rows",
                           style: ready.isEmpty ? .disabled : .primary) { onAdd(ready) }
                PillButton(title: "Cancel", style: .outline, action: onClose)
            }
        }
        .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 16)
        .background(Palette.surfaceDefault)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(40)
    }

    private func rowEditor(_ row: Binding<ImportPlan.Row>) -> some View {
        let r = row.wrappedValue
        return VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Row \(r.id)").font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
                HStack(spacing: 6) {
                    field("French word", text: row.french)
                    field("English word", text: row.english)
                }
            }
            if r.isReadable {
                HStack(spacing: 4) {
                    Icon(name: "icon-check", size: 20)
                    Text("Ready to integrate").font(.onest(.semibold, 16))
                }
                .foregroundStyle(Palette.statusSuccess)
            } else {
                Text(r.french.isEmpty ? "The French word is missing." : "The english translation is missing.")
                    .font(.onest(.semibold, 16)).foregroundStyle(Palette.statusError)
            }
        }
    }

    private func field(_ placeholder: String, text: Binding<String>) -> some View {
        let empty = text.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty
        return TextField("", text: text, prompt: Text(placeholder).foregroundStyle(Palette.textTertiary))
            .font(.onest(.semibold, 16)).foregroundStyle(Palette.textLink)
            .tint(Palette.accentDefault)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(.horizontal, 16).frame(height: 50)
            .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
            .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(empty ? Palette.statusBadge : Palette.borderStrong, lineWidth: empty ? 2 : 1.5))
    }
}
