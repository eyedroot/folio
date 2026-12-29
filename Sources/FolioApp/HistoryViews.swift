import FolioCore
import FolioStrings
import SwiftUI

struct NoteHistoryView: View {
  let model: Workspace
  let session: NoteSession
  let path: String
  let documentID: String
  @Environment(\.dismiss) private var dismiss
  @State private var entries: [NoteHistory.Entry] = []
  @State private var selected: NoteHistory.Entry?
  @State private var previewed: NoteHistory.Entry?
  @State private var preview: RevisionDiff?
  @State private var counts: [String: RevisionCounts] = [:]
  @State private var current: Data?
  @State private var againstCurrent = false
  @State var rendered = false
  @State private var listError: String?
  @State private var previewError: String?
  @State private var restoreError: String?
  @State private var loadingList = true
  @State private var loadingPreview = false
  @State private var restoring = false
  @State private var confirmRestore = false

  private struct Comparison: Hashable {
    let entry: NoteHistory.Entry?
    let againstCurrent: Bool
  }

  private var currentDocument: Bool {
    model.session === session && model.current == path
      && (model.spreadsheet?.id ?? session.documentID) == documentID
  }

  /// Most of the window the sheet belongs to, so long lines can be compared without wrapping.
  private var size: CGSize {
    let window = model.mainWindow?.frame.size ?? CGSize(width: 1100, height: 760)
    return CGSize(
      width: min(1280, max(800, window.width - 90)),
      height: min(960, max(500, window.height - 80)))
  }

  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 0) {
        VStack(alignment: .leading, spacing: 3) {
          Text(L("Revision History")).interfaceFont(17, weight: .bold)
          Text(path).interfaceFont(11).foregroundStyle(.secondary)
            .lineLimit(1).truncationMode(.middle).help(path)
        }.padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 10)
        historyList
      }
      .frame(width: 236).frame(maxHeight: .infinity)
      .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 18))
      VStack(spacing: 10) {
        controls
        previewPane
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          .background(
            Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 18)
          )
          .clipShape(RoundedRectangle(cornerRadius: 18))
          .overlay {
            RoundedRectangle(cornerRadius: 18).strokeBorder(.primary.opacity(0.08))
              .allowsHitTesting(false)
          }
        restoreBar
      }
    }
    .padding(12)
    .frame(width: size.width, height: size.height)
    .shortcutTips()
    .background {
      Group {
        Button(L("Previous Revision")) { move(-1) }.keyboardShortcut(.upArrow, modifiers: [])
        Button(L("Next Revision")) { move(1) }.keyboardShortcut(.downArrow, modifiers: [])
      }.opacity(0).accessibilityHidden(true)
    }
    .task { await loadEntries() }
    .task(id: Comparison(entry: selected, againstCurrent: againstCurrent)) { await loadPreview() }
    .confirmationDialog(
      L("Restore the text from before this change?"), isPresented: $confirmRestore
    ) {
      Button(L("Restore")) { restore() }
      Button(L("Cancel"), role: .cancel) {}
    } message: {
      Text(
        L(
          "The current text goes into the revision history first, then the chosen text is restored."
        ))
    }
  }

  private var controls: some View {
    ToolbarGlass {
      HStack(spacing: ToolbarMetrics.spacing) {
        GlassChoice(
          label: L("Compare with"), options: [L("This Save"), L("Current Version")],
          tint: model.preferences.tint,
          selection: Binding(
            get: { againstCurrent ? 1 : 0 }, set: { againstCurrent = $0 == 1 }))
        if let preview {
          RevisionCountsLabel(
            counts: RevisionCounts(added: preview.lines.added, removed: preview.lines.removed)
          ).padding(.horizontal, 6)
        }
        Spacer(minLength: 0)
        GlassChoice(
          label: L("View"),
          options: path.isWorkbookPath
            ? [L("Changed Cells"), L("Table Before")] : ["Markdown", L("Viewer")],
          tint: model.preferences.tint,
          selection: Binding(get: { rendered ? 1 : 0 }, set: { rendered = $0 == 1 }))
        ToolButton("xmark", L("Close (Esc)")) { dismiss() }.toolbarGlass()
          .keyboardShortcut(.cancelAction).disabled(restoring)
      }
    }.frame(height: ToolbarMetrics.button)
  }

  private var restoreBar: some View {
    HStack {
      Group {
        if let restoreError {
          Text(restoreError).foregroundStyle(.orange).lineLimit(2)
        } else if !currentDocument {
          Text(L("The document has changed, so it cannot be restored."))
        } else {
          Text(L("The current text is kept in the revision history before restoring."))
        }
      }.foregroundStyle(.secondary).interfaceFont(.callout).padding(.leading, 6)
      Spacer()
      if restoring { ProgressView().controlSize(.small) }
      Button(L("Restore Earlier Text…")) { confirmRestore = true }
        .glassProminentButton().tint(model.preferences.tint)
        .disabled(
          !currentDocument || selected == nil || previewed != selected || preview == nil
            || loadingPreview || restoring)
    }
  }

  private var historyList: some View {
    Group {
      if loadingList {
        ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if let listError {
        Text(listError).foregroundStyle(.secondary).interfaceFont(.callout)
          .frame(maxWidth: .infinity, maxHeight: .infinity).padding(16)
      } else if entries.isEmpty {
        Text(L("There are no revisions yet.")).foregroundStyle(.secondary).interfaceFont(.callout)
          .frame(maxWidth: .infinity, maxHeight: .infinity).padding(16)
      } else {
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 3) {
            ForEach(entries) { entry in
              Button {
                selected = entry
              } label: {
                VStack(alignment: .leading, spacing: 3) {
                  Text(entry.date, format: .dateTime.year().month().day().hour().minute())
                    .interfaceFont(13, weight: selected == entry ? .semibold : .regular)
                  HStack(spacing: 6) {
                    if let counts = counts[entry.id] { RevisionCountsLabel(counts: counts) }
                    Text(
                      ByteCountFormatter.string(fromByteCount: Int64(entry.size), countStyle: .file)
                    )
                    .interfaceFont(11).foregroundStyle(.secondary)
                  }.frame(height: 14)
                }.frame(maxWidth: .infinity, alignment: .leading)
                  .padding(.horizontal, 10).padding(.vertical, 10)
                  .background(
                    model.preferences.tint.opacity(selected == entry ? 0.16 : 0),
                    in: RoundedRectangle(cornerRadius: 11)
                  )
                  .contentShape(Rectangle())
              }.buttonStyle(.plain).task { await loadCounts(entry) }
            }
          }.padding(.horizontal, 8).padding(.bottom, 8)
        }
      }
    }
  }

  private var previewPane: some View {
    Group {
      if let previewError {
        Text(previewError).foregroundStyle(.secondary).interfaceFont(.callout)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if let preview, previewed == selected {
        comparison(preview).id(Comparison(entry: selected, againstCurrent: againstCurrent))
      } else if loadingPreview {
        ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        Text(L("Choose a revision on the left.")).foregroundStyle(.secondary).interfaceFont(
          .callout
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }.padding(16)
  }

  @ViewBuilder private func comparison(_ preview: RevisionDiff) -> some View {
    if rendered, let workbook = preview.workbook {
      WorkbookPreviewView(preview: workbook)
    } else if preview.lines.added + preview.lines.removed == 0 {
      Text(
        path.isWorkbookPath
          ? L("Values and formulas are the same. Formats or column widths may have changed.")
          : L("The text is the same.")
      )
      .foregroundStyle(.secondary).interfaceFont(.callout)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if rendered {
      DiffBlocksView(model: model, session: session, blocks: preview.blocks)
    } else {
      DiffLinesView(diff: preview.lines)
    }
  }

  private func move(_ step: Int) {
    guard !restoring, let selected, let index = entries.firstIndex(of: selected),
      entries.indices.contains(index + step)
    else { return }
    self.selected = entries[index + step]
  }

  // An entry holds the content a save replaced, so the entry above it shows what that save wrote.
  private func newer(than entry: NoteHistory.Entry) -> NoteHistory.Entry? {
    guard let index = entries.firstIndex(of: entry), index > 0 else { return nil }
    return entries[index - 1]
  }

  private func loadCounts(_ entry: NoteHistory.Entry) async {
    guard counts[entry.id] == nil, let current else { return }
    let history = model.history
    let next = newer(than: entry)
    let isWorkbook = path.isWorkbookPath
    let task = Task.detached(priority: .utility) {
      try RevisionDiff.counts(
        old: history.bytes(for: entry), new: next.map { try history.bytes(for: $0) } ?? current,
        isWorkbook: isWorkbook)
    }
    if let result = try? await task.value, !Task.isCancelled { counts[entry.id] = result }
  }

  private func loadEntries() async {
    loadingList = true
    listError = nil
    do {
      let history = model.history
      let vault = session.vault
      let selectedPath = path
      let isWorkbook = path.isWorkbookPath
      let (entries, current) = try await Task.detached {
        (
          try history.entries(vault: vault, path: selectedPath),
          isWorkbook
            ? try vault.readWorkbook(selectedPath).bytes
            : Data(try vault.read(selectedPath).text.utf8)
        )
      }.value
      guard !Task.isCancelled else { return }
      self.current = current
      self.entries = entries
      selected = entries.first
    } catch {
      guard !Task.isCancelled else { return }
      listError = L("Could not read the revision history.") + " " + message(for: error)
    }
    loadingList = false
  }

  private func loadPreview() async {
    preview = nil
    previewed = nil
    previewError = nil
    guard let selected, let current else {
      loadingPreview = false
      return
    }
    loadingPreview = true
    do {
      let history = model.history
      let isWorkbook = path.isWorkbookPath
      let next = againstCurrent ? nil : newer(than: selected)
      let content = try await Task.detached {
        try RevisionDiff(
          old: history.bytes(for: selected),
          new: next.map { try history.bytes(for: $0) } ?? current,
          isWorkbook: isWorkbook)
      }.value
      guard !Task.isCancelled, self.selected == selected else { return }
      preview = content
      previewed = selected
    } catch {
      guard !Task.isCancelled, self.selected == selected else { return }
      previewError = L("Could not read this version.") + " " + message(for: error)
    }
    loadingPreview = false
  }

  private func restore() {
    guard currentDocument, let selected, previewed == selected, preview != nil else { return }
    restoring = true
    restoreError = nil
    Task {
      defer { restoring = false }
      do {
        try await model.restoreRevision(selected, documentID: documentID)
        dismiss()
      } catch {
        restoreError = L("Could not restore.") + " " + message(for: error)
      }
    }
  }
}
