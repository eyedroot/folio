import FolioAgent
import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI

enum SettingsPage: String, CaseIterable {
  case colors, files, agent, keys, history

  var title: String {
    switch self {
    case .colors: L("View and Appearance")
    case .files: L("File Opening")
    case .agent: L("Agent Connections")
    case .keys: L("Keyboard Shortcuts")
    case .history: L("Revision History")
    }
  }
  var symbol: String {
    switch self {
    case .colors: "paintpalette"
    case .files: "doc"
    case .agent: "point.3.connected.trianglepath.dotted"
    case .keys: "keyboard"
    case .history: "clock.arrow.circlepath"
    }
  }
  var summary: String {
    switch self {
    case .colors:
      L(
        "Choose the language, how notes open, the text width, how lists and code blocks look, and the colors."
      )
    case .files: L("Choose where to open each file type.")
    case .agent: L("Let coding agents read and write the notes in this vault through MCP.")
    case .keys: L("Click a shortcut, then press the new keys. Esc cancels.")
    case .history: L("Keeps earlier versions of your notes on this Mac.")
    }
  }
}

struct SettingsView: View {
  let model: Workspace
  let installer: AgentInstaller
  @State var page = SettingsPage.colors

  private var prefs: Preferences { model.preferences }

  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 4) {
        ForEach(SettingsPage.allCases, id: \.self) { item in
          Button {
            prefs.recording = nil
            prefs.shortcutError = nil
            page = item
          } label: {
            HStack(spacing: 9) {
              Image(systemName: item.symbol).frame(width: 20).foregroundStyle(prefs.tint)
              Text(item.title)
            }.interfaceFont(13, weight: page == item ? .semibold : .regular)
              .padding(.horizontal, 9).frame(
                maxWidth: .infinity, minHeight: 34, alignment: .leading
              )
              .background(
                .primary.opacity(page == item ? 0.085 : 0), in: RoundedRectangle(cornerRadius: 8)
              )
              .contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityAddTraits(page == item ? .isSelected : [])
        }
        Spacer()
      }.padding(.horizontal, 10).padding(.top, 52).frame(width: 216)
        .background(Color(nsColor: .windowBackgroundColor))
      Divider()
      VStack(alignment: .leading, spacing: 0) {
        VStack(alignment: .leading, spacing: 4) {
          Text(page.title).interfaceFont(20, weight: .bold)
          Text(page.summary).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }.padding(.horizontal, 24).padding(.top, 26).padding(.bottom, 4)
        switch page {
        case .colors: ColorSettings(prefs: prefs, updates: model.updates)
        case .files: FileOpeningSettings(prefs: prefs)
        case .agent: AgentSettings(model: model, installer: installer).id(model.activeVault?.id)
        case .keys: ShortcutSettings(prefs: prefs)
        case .history: HistorySettings(model: model)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(Color(nsColor: .textBackgroundColor))
    }
    .tint(prefs.tint).frame(maxWidth: .infinity, maxHeight: .infinity).ignoresSafeArea()
  }
}

struct FileOpeningSettings: View {
  let prefs: Preferences

  var body: some View {
    Form {
      Section(L("Edit")) {
        rows(for: [.workbook])
      }
      Section(L("Read only")) {
        rows(for: Preferences.configurableKinds.filter { $0 != .workbook })
      }
      Button(L("Reset to Defaults")) { prefs.resetFileOpening() }
        .disabled(
          !Preferences.configurableKinds.contains {
            prefs.opensExternally("file." + $0.primaryExtension)
          })
    }.formStyle(.grouped).scrollContentBackground(.hidden)
  }

  private func rows(for kinds: [VaultFileKind]) -> some View {
    ForEach(kinds, id: \.self) { kind in
      let ext = kind.primaryExtension
      let suffixes = kind.extensions.map { "." + $0 }.joined(separator: ", ")
      let path = "file." + ext
      let name: String =
        switch kind {
        case .markdown: "Markdown"
        case .workbook: "Excel"
        case .xls: "Excel 97–2003"
        case .webPage: "HTML"
        default: ext.uppercased()
        }
      Picker(
        selection: Binding(
          get: { prefs.opensExternally(path) },
          set: { prefs.setOpensExternally($0, forExtension: ext) })
      ) {
        Text(verbatim: "Folio").tag(false)
        Text(L("Default App")).tag(true)
      } label: {
        HStack(spacing: 9) {
          Image(systemName: path.documentSymbol).foregroundStyle(prefs.tint)
            .frame(width: 18).accessibilityHidden(true)
          Text(verbatim: name)
          Text(verbatim: suffixes).foregroundStyle(.secondary)
        }
      }
      .accessibilityLabel(Text(verbatim: name + " " + suffixes))
    }
  }
}

private struct ColorSettings: View {
  @Bindable var prefs: Preferences
  @Bindable var updates: Updates
  var body: some View {
    Form {
      Section {
        Picker(L("Appearance"), selection: $prefs.appearance) {
          ForEach(AppAppearance.allCases, id: \.self) { Text($0.title).tag($0) }
        }.pickerStyle(.segmented)
        Picker(L("Language"), selection: $prefs.language) {
          Text(L("Same as this Mac")).tag(String?.none)
          Divider()
          ForEach(Language.codes, id: \.self) { Text(Language.name($0)).tag(Optional($0)) }
        }
      } footer: {
        Text(L("Menus and panels that macOS adds change after you reopen Folio."))
          .foregroundStyle(.secondary)
      }
      Section(L("Interface")) {
        FontRows(use: .interface, choice: $prefs.interfaceText)
      }
      Section {
        FontRows(use: .content, choice: $prefs.contentText)
        Picker(L("Open notes in"), selection: $prefs.defaultMode) {
          ForEach(DocumentMode.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
        }
        Picker(L("Table of Contents"), selection: $prefs.outlinePosition) {
          ForEach(OutlinePosition.allCases, id: \.self) { Text($0.title).tag($0) }
        }.pickerStyle(.segmented)
        Picker(L("Content width"), selection: $prefs.contentWidth) {
          ForEach(ContentWidth.allCases, id: \.self) { Text($0.title).tag($0) }
        }.pickerStyle(.segmented)
      } header: {
        Text(L("Document"))
      } footer: {
        Text(
          L(
            "\(prefs.shortcut(.preview).display) switches between reading and visual editing. An image with a set width can be wider than the text."
          )
        )
        .foregroundStyle(.secondary)
      }
      Section {
        Toggle(L("Show success messages"), isOn: $prefs.showSuccessMessages)
        Toggle(L("Load external images in notes"), isOn: $prefs.loadRemoteImages)
      }
      Section {
        Picker(L("Sidebar Position"), selection: $prefs.sidebarOnRight) {
          Text(L("Left")).tag(false)
          Text(L("Right")).tag(true)
        }.pickerStyle(.segmented)
      }
      Section(L("Note List")) {
        Picker(L("Lines of preview"), selection: $prefs.previewLines) {
          ForEach(Array(Preferences.previewLineRange), id: \.self) { Text(String($0)).tag($0) }
        }.pickerStyle(.segmented)
        Toggle(L("Show folder paths"), isOn: $prefs.showFolderPaths)
      }
      Section(L("Code Block")) {
        FontRows(use: .code, choice: $prefs.codeText)
        Toggle(L("Show line numbers"), isOn: $prefs.numbersCode)
        Toggle(L("Wrap long lines"), isOn: $prefs.wrapsCode)
      }
      Section(L("Accent Color")) {
        swatches(Preferences.accents, selected: prefs.accentID) { prefs.accentID = $0 }
      }
      Section(L("Highlight Color")) {
        swatches(Preferences.markers, selected: prefs.markerID) { prefs.markerID = $0 }
      }
      Section(L("Note Link Color")) {
        Toggle(
          L("Match Accent Color"),
          isOn: Binding(
            get: { prefs.linkColorID == nil },
            set: { prefs.linkColorID = $0 ? nil : prefs.accentID }
          ))
        swatches(Preferences.accents, selected: prefs.linkColorID ?? prefs.accentID) {
          prefs.linkColorID = $0
        }
      }
      Section(L("Preview")) {
        HStack(spacing: 12) {
          Text(L("Text in a note"))
          Text(L("highlighted text")).padding(.horizontal, 2).background(
            Color(nsColor: prefs.marker).opacity(0.46), in: RoundedRectangle(cornerRadius: 3))
          Text(L("link to a note")).foregroundStyle(Color(nsColor: prefs.linkColor)).underline()
        }.font(Font(prefs.typography.bodyFont)).padding(.vertical, 8)
        Text(verbatim: "let folio = [1, 2, 3] // 0O 1lI").font(Font(prefs.typography.codeFont))
          .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
        Button(L("Reset Fonts")) { prefs.resetFonts() }.disabled(prefs.usesStandardFonts)
      }
      if updates.isActive {
        Section(L("Updates")) {
          Toggle(L("Check for updates automatically"), isOn: $updates.checksAutomatically)
          Toggle(L("Download updates automatically"), isOn: $updates.downloadsAutomatically)
            .disabled(!updates.checksAutomatically)
          Button(L("Check for Updates…")) { updates.check() }
        }
      }
    }.formStyle(.grouped).scrollContentBackground(.hidden)
  }

  private func swatches(
    _ choices: [Swatch], selected: String, onSelect: @escaping (String) -> Void
  ) -> some View {
    HStack(spacing: 10) {
      ForEach(choices) { item in
        Button {
          onSelect(item.id)
        } label: {
          Circle().fill(Color(nsColor: item.color)).frame(width: 26, height: 26)
            .overlay {
              if item.id == selected {
                Image(systemName: "checkmark").interfaceFont(12, weight: .bold)
                  .foregroundStyle(.white).shadow(color: .black.opacity(0.32), radius: 1)
              }
            }
            .padding(3).overlay(
              Circle().stroke(item.id == selected ? prefs.tint : Color.clear, lineWidth: 2)
            )
            .hitTarget(4)
        }.buttonStyle(.plain).help(L(item.name)).accessibilityLabel(L(item.name))
          .accessibilityAddTraits(item.id == selected ? .isSelected : [])
      }
      Spacer(minLength: 8)
      Text(choices.first { $0.id == selected }.map { L($0.name) } ?? "").foregroundStyle(.secondary)
    }.padding(.vertical, 4)
  }
}

private struct ShortcutSettings: View {
  let prefs: Preferences
  @State private var query = ""

  private static let groups: [(String, [FolioAction])] = [
    (
      L("Files and Vault"),
      [
        .newNote, .newWorkbook, .openNote, .newVault, .openVault, .save, .history, .pin, .trash,
        .preferences,
      ]
    ),
    (
      L("View and Navigate"),
      [
        .back, .forward, .quick, .recent, .vaultSearch, .folderSearch, .folders, .focus, .preview,
        .source,
        .pdfZoomIn, .pdfZoomOut,
      ]
    ),
    (
      L("Edit"),
      [
        .find, .next, .previous, .bold, .italic, .strike, .highlight, .link, .checkbox, .indent,
        .outdent,
      ]
    ),
    (L("Spreadsheet"), [.cellFormat, .absoluteReference]),
    (L("Paragraph"), [.paragraph, .h1, .h2, .h3, .h4, .h5, .h6]),
    (L("Tabs"), [.newTab] + FolioAction.numberedTabs),
  ]

  var body: some View {
    let needle = query.trimmingCharacters(in: .whitespaces)
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        TextField(L("Search actions or keys"), text: $query).textFieldStyle(.roundedBorder)
        Button(L("Reset All")) { prefs.resetAll() }
      }.padding(.horizontal, 24).padding(.top, 10)
      if let error = prefs.shortcutError {
        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
          .interfaceFont(.callout).frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 24).padding(.top, 8)
      }
      Form {
        ForEach(Self.groups, id: \.0) { title, actions in
          let shown = actions.filter {
            needle.isEmpty || $0.title.localizedCaseInsensitiveContains(needle)
              || prefs.shortcut($0).display.localizedCaseInsensitiveContains(needle)
          }
          if !shown.isEmpty {
            Section(title) { ForEach(shown, id: \.self, content: row) }
          }
        }
      }.formStyle(.grouped).scrollContentBackground(.hidden)
    }
  }

  private func row(_ action: FolioAction) -> some View {
    let key = prefs.shortcut(action)
    let active = prefs.recording == action
    return HStack(spacing: 10) {
      Text(action.title)
      Spacer()
      if key != action.standard {
        Button {
          prefs.assign(action.standard, to: action)
        } label: {
          Image(systemName: "arrow.counterclockwise").foregroundStyle(.secondary).hitTarget(7)
        }.buttonStyle(.plain).help(L("Reset to \(action.standard.display)"))
          .accessibilityLabel(L("Reset the shortcut for \(action.title)"))
      }
      Button {
        prefs.recording = active ? nil : action
        prefs.shortcutError = nil
      } label: {
        Text(active ? L("Press keys…") : key.display)
          .frame(minWidth: 64).padding(.horizontal, 8).padding(.vertical, 4)
          .foregroundStyle(active ? prefs.tint : Color.primary)
          .background(
            active ? prefs.tint.opacity(0.16) : Color.primary.opacity(0.06),
            in: RoundedRectangle(cornerRadius: 6)
          )
          .overlay(
            RoundedRectangle(cornerRadius: 6).stroke(active ? prefs.tint : Color.clear)
          )
          .hitTarget(5)
      }.buttonStyle(.plain).accessibilityLabel(L("Change the shortcut for \(action.title)"))
        .accessibilityValue(key.display)
    }
  }
}

private struct HistorySettings: View {
  let model: Workspace
  @State private var limit = ""
  @State private var saved: Int?
  @State private var interval: Int?
  @State private var problem: String?
  @State private var busy = false
  @State private var confirm = false

  private var entered: Int? {
    Int(limit).flatMap { NoteHistory.limitRange.contains($0) ? $0 : nil }
  }

  var body: some View {
    Form {
      Section {
        LabeledContent(L("Revisions per note")) {
          HStack(spacing: 8) {
            TextField("", text: $limit).labelsHidden().textFieldStyle(.roundedBorder)
              .multilineTextAlignment(.trailing).frame(width: 64)
              .accessibilityLabel(L("Number of revisions kept per note"))
            Stepper(
              L("Number to keep"),
              value: Binding(
                get: { entered ?? saved ?? NoteHistory.defaultLimit },
                set: { limit = String($0) }), in: NoteHistory.limitRange
            ).labelsHidden()
          }
        }
        HStack {
          if let problem {
            Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
          } else if entered == nil, saved != nil {
            Text(L("Enter a number from 1 to 999.")).foregroundStyle(.orange)
          }
          Spacer()
          if busy { ProgressView().controlSize(.small) }
          Button(L("Default")) { limit = String(NoteHistory.defaultLimit) }
          Button(L("Apply")) {
            if let entered, let saved, entered < saved { confirm = true } else { save() }
          }.buttonStyle(.borderedProminent).disabled(entered == nil || entered == saved)
        }
      } footer: {
        Text(L("The default is 20. You can choose from 1 to 999.")).foregroundStyle(.secondary)
      }.disabled(busy || saved == nil)
      Section {
        Picker(
          L("Time between revisions"),
          selection: Binding(get: { interval ?? NoteHistory.defaultInterval }, set: setInterval)
        ) {
          ForEach(NoteHistory.intervals, id: \.self) { minutes in
            Text(
              minutes == 0
                ? L("Every save")
                : Duration.seconds(minutes * 60).formatted(
                  .units(allowed: [.hours, .minutes], width: .wide).locale(Language.locale))
            ).tag(minutes)
          }
        }
      } footer: {
        Text(
          L(
            "While you keep typing, a new revision is made after this time. Restoring, agents, changes from other apps and large deletions always make one."
          )
        ).foregroundStyle(.secondary)
      }.disabled(busy || interval == nil)
      Section {
        LabeledContent(L("Location")) {
          HStack(spacing: 8) {
            Text(
              model.history.directory.path.replacingOccurrences(
                of: NSHomeDirectory(), with: "~", options: [.anchored])
            )
            .interfaceFont(11, design: .monospaced).textSelection(.enabled)
            .lineLimit(1).truncationMode(.middle)
            Button(L("Show in Finder")) { NSWorkspace.shared.open(model.history.directory) }
          }
        }
      } footer: {
        Text(L("Revisions stay on this Mac and are not added to the Markdown files in your vault."))
          .foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped).scrollContentBackground(.hidden)
    .task { await load() }
    .confirmationDialog(L("Keep fewer revisions?"), isPresented: $confirm) {
      Button(L("Keep Fewer"), role: .destructive) { save() }
      Button(L("Cancel"), role: .cancel) {}
    } message: {
      Text(L("Older revisions above this number are deleted for every note."))
    }
  }

  private func load() async {
    do {
      let history = model.history
      let (value, minutes) = try await Task.detached {
        (try history.limit(), try history.interval())
      }.value
      interval = minutes
      saved = value
      limit = String(value)
    } catch { problem = L("Could not read the settings.") + " " + message(for: error) }
  }

  private func setInterval(_ minutes: Int) {
    let previous = interval
    interval = minutes
    problem = nil
    Task {
      do {
        let history = model.history
        try await Task.detached { try history.setInterval(minutes) }.value
      } catch {
        interval = previous
        problem = L("Could not save the settings.") + " " + message(for: error)
      }
    }
  }

  private func save() {
    guard let count = entered else { return }
    busy = true
    problem = nil
    Task {
      defer { busy = false }
      do {
        let history = model.history
        try await Task.detached { try history.setLimit(count) }.value
        saved = count
      } catch { problem = L("Could not save the settings.") + " " + message(for: error) }
    }
  }
}
