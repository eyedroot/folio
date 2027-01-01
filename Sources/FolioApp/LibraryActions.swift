import AppKit
import FolioCore
import FolioStrings
import SwiftUI

struct FileAction: Identifiable {
  enum Kind { case rename, move }
  let id = UUID()
  let kind: Kind
  let item: OpenVault
  let path: String
  var documents: [NoteSummary] = []
}

extension NoteSummary {
  func relocated(by move: VaultMove) -> NoteSummary {
    let next = move.relocated(path)
    guard next != path else { return self }
    return NoteSummary(
      path: next, title: title, preview: preview, modified: modified, created: created,
      downloadRequired: downloadRequired, aliases: aliases, attachments: attachments, tags: tags,
      isClaudeArtifact: isClaudeArtifact, fileSize: fileSize)
  }
}

extension VaultSettings {
  mutating func apply(_ move: VaultMove) {
    func remap<Value>(_ entries: [String: Value]) -> [String: Value] {
      var result = entries
      for (key, value) in entries {
        let next = move.relocated(key)
        if key != next {
          result[key] = nil
          result[next] = value
        }
      }
      return result
    }

    pins = Set(pins.map(move.relocated))
    recent = recent.filter { $0 != move.destination && !$0.hasPrefix(move.destination + "/") }
      .map(move.relocated)
    lastNote = lastNote.map(move.relocated)
    currentFolder = currentFolder.map(move.relocated)
    expandedFolders = Set(expandedFolders.map(move.relocated))
    if move.isDirectory {
      let parent = (move.source as NSString).deletingLastPathComponent
      folderOrder = remap(folderOrder).mapValues { $0.map(move.relocated) }
      if parent != (move.destination as NSString).deletingLastPathComponent {
        folderOrder[parent]?.removeAll { $0 == move.destination }
      }
    }
    appearances = remap(appearances)
    foldedHeadings = remap(foldedHeadings)
    for (key, options) in folderOptions where key.hasPrefix("folder:") {
      let folder = String(key.dropFirst("folder:".count))
      let next = move.relocated(folder)
      if folder != next {
        folderOptions[key] = nil
        folderOptions[FolderScope.folder(next).settingsKey] = options
      }
    }
    // Never grant a page permissions left by an unrelated file at its new or old path.
    pageAccess = pageAccess.filter {
      $0.key != move.destination && !$0.key.hasPrefix(move.destination + "/")
    }
    pagePreviews = remap(pagePreviews)
    pageAccess = remap(pageAccess)
  }
}

extension Workspace {
  enum NewItemKind { case note, workbook, folder }

  func createHere(_ kind: NewItemKind, in item: OpenVault, path: String) async {
    await selectVault(item, folder: path.isEmpty ? nil : path)
    guard item === activeVault, !switching, !showComparison else { return }
    if path.isEmpty { await selectScope(.all) }
    guard filter.path == path, !showComparison else { return }
    switch kind {
    case .note: await newNote()
    case .workbook: perform(.newWorkbook)
    case .folder: newFolder = true
    }
  }

  func showMovePicker(in item: OpenVault, path: String) {
    fileAction = FileAction(kind: .move, item: item, path: path)
  }

  func copyPath(in item: OpenVault, path: String) {
    copyPaths(in: item, paths: [path])
  }

  func copyPaths(in item: OpenVault, paths: [String]) {
    guard !paths.isEmpty else { return }
    let text = paths.map {
      $0.isEmpty ? item.vault.root.path : item.vault.root.appending(path: $0).path
    }.joined(separator: "\n")
    NSPasteboard.general.clearContents()
    if NSPasteboard.general.setString(text, forType: .string) {
      showSuccess(L("Copied"), symbol: "doc.on.doc")
    }
  }

  func setAppearance(_ appearance: FolderAppearance, for path: String, in item: OpenVault) {
    guard openVaults.contains(where: { $0 === item }) else { return }
    item.settings.appearances[path] = appearance == FolderAppearance() ? nil : appearance
    item.persist(in: preferences.defaults)
  }

  func renameItem(in item: OpenVault, path: String, name: String) async {
    guard !switching, openVaults.contains(where: { $0 === item }) else { return }
    let stem = name.trimmingCharacters(in: .whitespacesAndNewlines)
      .precomposedStringWithCanonicalMapping
    guard !stem.isEmpty, !stem.hasPrefix("."), !stem.hasPrefix("~$"),
      stem.rangeOfCharacter(from: CharacterSet(charactersIn: "/\\:").union(.controlCharacters))
        == nil
    else {
      notice = L("Enter a valid name.")
      return
    }
    if path.isEmpty {
      item.settings.displayName = stem == item.vault.root.lastPathComponent ? nil : stem
      item.persist(in: preferences.defaults)
      showSuccess(L("Name changed"))
      return
    }
    let folder = (path as NSString).deletingLastPathComponent
    let isFolder =
      item.folders.contains(path) || (item === activeVault && snapshot.folders.contains(path))
    let suffix = "." + (path as NSString).pathExtension
    let name = isFolder || stem.lowercased().hasSuffix(suffix.lowercased()) ? stem : stem + suffix
    guard name.utf8.count <= 255 else {
      notice = L("Enter a valid name.")
      return
    }
    let destination = folder.isEmpty ? name : folder + "/" + name
    await relocate(in: item, source: path, destination: destination)
  }

  func moveItem(in item: OpenVault, path: String, toFolder folder: String) async {
    guard !path.isEmpty else { return }
    let name = (path as NSString).lastPathComponent
    let destination = folder.isEmpty ? name : folder + "/" + name
    await relocate(in: item, source: path, destination: destination)
  }

}

struct FolderItem: View {
  let model: Workspace
  let item: OpenVault
  let path: String
  @State private var choosingIcon = false

  var body: some View {
    let active = item === model.activeVault
    let counts = active ? model.rows.folderCounts : item.folderCounts
    let pending = model.pendingFolder?.vaultID == item.id ? model.pendingFolder : nil
    let original = pending?.original(path) ?? path
    let appearance = item.settings.appearances[original] ?? FolderAppearance()
    FolderButton(
      path: path, count: counts[original] ?? 0,
      selected: active && model.filter == .folder(original),
      tint: appearance.tint(model.preferences), symbol: appearance.symbol, model: model, item: item
    ) {
      Task { await model.selectVault(item, folder: path) }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .contextMenu {
      CreateHere(model: model, item: item, path: path)
      Divider()
      Button(L("Rename Folder…")) {
        model.fileAction = FileAction(kind: .rename, item: item, path: path)
      }
      Button(L("Change Icon and Color…")) { choosingIcon = true }
      Button(L("Move to…")) { model.showMovePicker(in: item, path: path) }
      if FolderDrop.accepts(source: path, destination: "") {
        Button(L("Move to Top Level")) {
          Task { await model.moveItem(in: item, path: path, toFolder: "") }
        }
      }
      Divider()
      Button(L("Copy Path")) { model.copyPath(in: item, path: path) }
      Button(L("Show in Finder")) {
        NSWorkspace.shared.activateFileViewerSelecting([item.vault.root.appending(path: path)])
      }
    }
    .popover(isPresented: $choosingIcon, arrowEdge: .trailing) {
      FolderAppearancePicker(
        appearance: Binding(
          get: { item.settings.appearances[path] ?? FolderAppearance() },
          set: { model.setAppearance($0, for: path, in: item) }
        ), preferences: model.preferences)
    }
  }
}

struct VaultContextActions: View {
  let model: Workspace
  let item: OpenVault

  var body: some View {
    CreateHere(model: model, item: item, path: "")
    Divider()
    Button(L("Rename Vault…")) {
      model.fileAction = FileAction(kind: .rename, item: item, path: "")
    }
    VaultSettingsSyncActions(model: model, item: item)
    if let undo = item.latestUndo, model.activeVault === item || item.lastMove != nil {
      Button(undo.title) { Task { await model.undoMove(in: item, id: undo.id) } }
    }
    Button(L("Copy Path")) { model.copyPath(in: item, path: "") }
    Button(L("Show in Finder")) { NSWorkspace.shared.open(item.vault.root) }
    Divider()
    Button(L("Close Vault")) { Task { await model.closeVault(item) } }
  }
}

struct VaultSettingsSyncActions: View {
  let model: Workspace
  let item: OpenVault

  var body: some View {
    Toggle(
      L("Sync Vault Settings"),
      isOn: Binding(get: { item.syncEnabled }, set: { item.setSyncEnabled($0) })
    )
    if item.syncFailed {
      Button(L("Settings Sync Failed. Retry")) { item.retrySettingsSync() }
    }
    if item.canRestoreSettings {
      Button(L("Restore Previous Vault Settings…")) {
        Task {
          let alert = NSAlert()
          alert.messageText = L("Restore previous vault settings?")
          alert.informativeText = L("This restores the last backup of the vault settings.")
          alert.addButton(withTitle: L("Restore"))
          alert.addButton(withTitle: L("Cancel"))
          guard let window = model.mainWindow, window.attachedSheet == nil,
            await alert.beginSheetModal(for: window) == .alertFirstButtonReturn
          else { return }
          item.restoreSettings()
        }
      }
    }
  }
}

private struct CreateHere: View {
  let model: Workspace
  let item: OpenVault
  let path: String

  var body: some View {
    Button(L("New Note")) { create(.note) }
    Button(L("New Spreadsheet…")) { create(.workbook) }
    Button(L("New Folder…")) { create(.folder) }
  }

  private func create(_ kind: Workspace.NewItemKind) {
    Task {
      await model.createHere(kind, in: item, path: path)
    }
  }
}

struct FileActionSheet: View {
  let model: Workspace
  let request: FileAction
  @State private var name = ""
  @State private var destination: String?
  @Environment(\.dismiss) private var dismiss
  @FocusState private var focused: Bool

  var body: some View {
    let item = request.item
    let path = request.path
    let isMove = request.kind == .move
    let multiple = request.documents.count > 1
    let original = path.isEmpty ? item.name : (path as NSString).lastPathComponent
    VStack(alignment: .leading, spacing: 14) {
      Text(
        multiple
          ? L("Move Selected Files")
          : isMove ? L("Move") : path.isEmpty ? L("Rename Vault…") : L("Rename Folder…")
      )
      .interfaceFont(.title2, weight: .bold)
      if isMove {
        Text(
          multiple
            ? L("Selected: \(request.documents.count.formatted(.number.locale(Language.locale)))")
            : path
        ).lineLimit(1).truncationMode(.middle)
        TextField(L("Search folder names or paths"), text: $name).focused($focused)
          .textFieldStyle(.roundedBorder)
        let folders = (item === model.activeVault ? model.snapshot.folders : item.folders)
        let matches = ([""] + folders).filter { folder in
          (request.documents.isEmpty
            ? FolderDrop.accepts(source: path, destination: folder)
            : request.documents.contains { $0.folder != folder })
            && (name.isEmpty
              || (folder.isEmpty ? item.name : folder).localizedStandardContains(name))
        }
        List(matches, id: \.self, selection: $destination) { folder in
          Label(
            folder.isEmpty ? item.name : folder,
            systemImage: folder.isEmpty ? FolderSymbol.vault : "folder"
          )
          .lineLimit(1).truncationMode(.middle)
        }.frame(height: 238)
          .onChange(of: name) { _, _ in destination = nil }
          .overlay {
            if matches.isEmpty { Text(L("No matching folders.")).foregroundStyle(.secondary) }
          }
      } else {
        TextField(original, text: $name).focused($focused).textFieldStyle(.roundedBorder)
      }
      Text(
        path.isEmpty
          ? L("Only the name in Folio changes.") : L("Links to the old path may stop working.")
      )
      .foregroundStyle(.secondary).interfaceFont(.callout)
      HStack {
        Spacer()
        Button(L("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
        Button(isMove ? L("Move") : L("Rename")) {
          let value = name
          let target = destination
          dismiss()
          Task {
            if let target, isMove {
              if request.documents.isEmpty {
                await model.moveItem(in: item, path: path, toFolder: target)
              } else {
                await model.changeDocuments(request.documents, in: item, movingTo: target)
              }
            } else if !isMove {
              await model.renameItem(in: item, path: path, name: value)
            }
          }
        }.keyboardShortcut(.defaultAction)
          .disabled(
            isMove
              ? destination == nil
              : name == original || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
    }.padding(22).frame(width: 410).tint(model.preferences.tint)
      .onAppear {
        if !isMove { name = original }
        focused = true
      }
  }
}
