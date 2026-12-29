import FolioCore
import FolioStrings
import SwiftUI

struct NoteListItem<Content: View>: View {
  let model: Workspace
  let note: NoteSummary
  @ViewBuilder let content: (AnyView) -> Content

  private enum Edit { case title, file }
  @State private var edit: Edit?
  @State private var value = ""
  @State private var editingVault: OpenVault?
  @State private var original: NoteSummary?
  @FocusState private var focused: Bool

  private var editingCurrentNote: Bool { edit != nil && original?.path == note.path }

  var body: some View {
    Group {
      if !editingCurrentNote {
        Button {
          model.selectFromList(note.path)
        } label: {
          content(AnyView(title)).contentShape(Rectangle())
        }.buttonStyle(.plain)
          .overlay { NoteRowInput(model: model, path: note.path).accessibilityHidden(true) }
          .accessibilityAddTraits(model.isSelectedInList(note.path) ? .isSelected : [])
      } else {
        content(AnyView(title))
      }
    }
    .contextMenu {
      if !editingCurrentNote, let item = model.activeVault {
        let count = model.isSelectedInList(note.path) ? max(1, model.listSelectionCount) : 1
        if count == 1 {
          if note.path.vaultFileKind == .markdown {
            Button(L("Open in New Tab")) {
              Task {
                if model.activeVault === item { await model.focusedPane.newTab(opening: note.path) }
              }
            }
            Button(L("Open in New Window")) {
              Task { if model.activeVault === item { await model.openNoteWindow(note.path) } }
            }
            Button(L("Open to the Right")) {
              Task { if model.activeVault === item { await model.openOnRight(note.path) } }
            }
            Divider()
          }
          Button(
            model.preferences.opensExternally(note.path)
              ? L("Open in Folio") : L("Open in Default App")
          ) {
            let opening: FileOpening =
              model.preferences.opensExternally(note.path) ? .folio : .defaultApp
            Task {
              if model.activeVault === item { await model.select(note.path, opening: opening) }
            }
          }
          Divider()
          if !note.path.isOtherDocumentPath {
            Button(L("Change Title")) { begin(.title) }
          }
          Button(L("Rename File")) { begin(.file) }
        }
        Button(L("Move to…")) {
          let files = model.selectedDocuments(clicked: note.path)
          if let first = files.first {
            model.fileAction = FileAction(
              kind: .move, item: item, path: first.path, documents: files)
          }
        }
        Button(count == 1 ? L("Copy Path") : L("Copy Paths")) {
          let files = model.selectedDocuments(clicked: note.path)
          model.copyPaths(in: item, paths: files.map(\.path))
        }
        Divider()
        if count == 1 {
          Button(model.pinTitle(note.path)) { model.togglePin(note.path) }
        }
        Button(L("Show in Finder")) {
          let urls = model.selectedDocuments(clicked: note.path).compactMap {
            try? item.vault.documentURL($0.path)
          }
          if !urls.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(urls) }
        }
        Divider()
        Button(role: .destructive) {
          let files = model.selectedDocuments(clicked: note.path)
          Task { await model.changeDocuments(files, in: item, movingTo: nil) }
        } label: {
          Label(model.trashTitle(count: count), systemImage: "trash")
        }
      }
    }
    .onChange(of: focused) { _, isFocused in
      if !isFocused {
        edit = nil
        editingVault = nil
      }
    }
    .onChange(of: note.path) { _, _ in
      edit = nil
      editingVault = nil
      original = nil
    }
    .onChange(of: model.activeVault?.id) { _, _ in
      edit = nil
      editingVault = nil
    }
  }

  @ViewBuilder private var title: some View {
    if editingCurrentNote {
      TextField(edit == .title ? L("Change Title") : L("Rename File"), text: $value)
        .textFieldStyle(.roundedBorder)
        .task {
          await Task.yield()
          if !Task.isCancelled { focused = true }
        }
        .focused($focused)
        .onSubmit { submit() }
        .onExitCommand {
          edit = nil
          editingVault = nil
          focused = false
        }
    } else {
      Text(note.title).lineLimit(1)
    }
  }

  private func begin(_ next: Edit) {
    guard let item = model.activeVault else { return }
    original = note
    editingVault = item
    value = next == .title ? note.title : note.path.noteStem
    edit = next
  }

  private func submit() {
    guard let edit, let item = editingVault, let original, original.path == note.path,
      item === model.activeVault
    else { return }
    let submitted = value
    self.edit = nil
    editingVault = nil
    focused = false
    Task {
      switch edit {
      case .title: await model.changeTitle(of: original, to: submitted, in: item)
      case .file: await model.renameItem(in: item, path: note.path, name: submitted)
      }
    }
  }
}
