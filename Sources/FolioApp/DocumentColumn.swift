import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI

struct DocumentColumn: View {
  let model: Workspace
  let showsLibraryTools: Bool
  let windowInset: CGFloat
  @State private var toolbarTitle: String?
  @State private var rightTitle: String?
  @State private var proportion: CGFloat = 0.5

  var body: some View {
    VStack(spacing: 0) {
      if !model.isNoteWindow || model.session?.isOpen == true || model.spreadsheet != nil {
        DocumentToolbar(
          model: model.focusedPane, showsLibraryTools: showsLibraryTools, windowInset: windowInset,
          toolbarTitle: model.rightFocused ? rightTitle : toolbarTitle)
      }
      GeometryReader { geometry in
        let width = max(0, geometry.size.width)
        let layout = SplitLayout(width: width, proportion: proportion)
        HStack(spacing: 0) {
          DocumentPane(model: model, toolbarTitle: $toolbarTitle)
            .frame(width: model.rightPane == nil ? width : layout.left)
          if let right = model.rightPane {
            SplitDivider(proportion: $proportion, layout: layout, accent: model.preferences.accent)
              .frame(width: min(width, SplitLayout.dividerWidth))
            DocumentPane(model: right, toolbarTitle: $rightTitle)
              .modifier(AuxiliaryPresentation(model: right))
              .frame(width: layout.available - layout.left)
          }
        }
        .overlay { if model.draggingNote != nil { NoteSplitDrop(model: model) } }
      }
    }
  }
}

private struct DocumentPane: View {
  let model: Workspace
  @Binding var toolbarTitle: String?

  var body: some View {
    VStack(spacing: 0) {
      if model.showsTabs { DocumentTabBar(model: model) }
      document.id(model.currentTab.id)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background { if model.showsTabs { PaneRegion(model: model) } }
    .overlay {
      if model.showsTabs, let drag = model.library.draggingTab, let destination = drag.destination {
        let origin = model.tabs.contains { $0.id == drag.id }
        if !model.split || (destination == .window) == origin {
          TabDragHint(model: model, destination: destination)
        }
      }
    }
    .clipped()
    .onChange(of: model.current) { toolbarTitle = nil }
    .onDisappear { toolbarTitle = nil }
  }

  private var document: some View {
    VStack(spacing: 0) {
      if let spreadsheet = model.spreadsheet {
        SpreadsheetView(model: model, session: spreadsheet)
      } else if let page = model.page {
        WebPageView(model: model, page: page).id(ObjectIdentifier(page))
      } else if let preview = model.preview {
        DocumentPreviewView(model: model, preview: preview).id(preview.id)
      } else if let session = model.session, session.isOpen {
        if let issue = session.issue ?? session.journalIssue {
          HStack {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
            Text(issue).lineLimit(2).interfaceFont(.callout)
            Spacer()
            if session.dirty {
              Button(L("Compare and Recover")) { model.showComparison = true }
            } else {
              Button(L("Check Again")) {
                if let path = session.path { Task { await model.select(path) } }
              }
            }
          }.padding(12).background(.orange.opacity(0.11))
        }
        if model.mode == .source {
          NoteLocationLine(model: model, session: session)
            .padding(.horizontal, NoteTypography.horizontalInset).padding(.top, 6.5)
        }
        ZStack {
          if let visual = model.visual {
            VisualEditorView(model: model, session: session, editor: visual)
              .id(visual.id).disabled(model.switching)
          } else if model.reading {
            ReadingView(model: model, session: session, toolbarTitle: $toolbarTitle)
          } else {
            MarkdownEditor(
              controller: model.editor, documentID: session.documentID,
              text: session.text, isEditable: !model.switching && model.mode == .source,
              columnWidth: model.preferences.contentWidth.points,
              typography: model.preferences.typography,
              accent: model.preferences.accent, highlight: model.preferences.marker,
              linkColor: model.preferences.linkColor,
              onChange: { [id = session.documentID] text in
                if id == session.documentID && model.visual == nil { session.edit(text) }
              }, onLink: model.follow
            )
            .modifier(SourceOutline(model: model, session: session))
            .onAppear { [model] in
              model.editor.interfaceFont = { [preferences = model.preferences] in
                preferences.interfaceFont
              }
              model.editor.slashProvider = { [weak model] query in
                guard let model else { return [] }
                return SlashCommands.items(
                  query, notes: model.snapshot.notes, current: model.current)
              }
            }
          }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
          .modifier(AttachmentDrop(model: model, documentID: session.documentID))
          .onChange(of: session.documentID) { toolbarTitle = nil }
          .onChange(of: model.mode) { toolbarTitle = nil }
        Divider()
        StatusBar(model: model, session: session)
      } else {
        Spacer()
        if model.indexing || model.switching {
          ProgressView().controlSize(.small)
        } else if model.showsTabs {
          Image(systemName: "doc.text").font(.system(size: 32, weight: .light)).foregroundStyle(
            .tertiary)
          Text(L("Select a note from the list.")).foregroundStyle(.secondary).padding(.vertical, 12)
          Button(model.preferences.help(.quick)) { model.library.perform(.quick) }
        } else if !model.isNoteWindow {
          Image(systemName: "square.and.pencil").font(.system(size: 38, weight: .light))
            .foregroundStyle(.tertiary)
          Text(L("Choose a note or write a new one.")).foregroundStyle(.secondary).padding(
            .vertical, 13)
          Button(model.preferences.help(.newNote)) { model.perform(.newNote) }
          Button(model.preferences.help(.newWorkbook)) { model.perform(.newWorkbook) }
            .padding(.top, 4)
        }
        Spacer()
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

private struct DocumentToolbar: View {
  let model: Workspace
  let showsLibraryTools: Bool
  let windowInset: CGFloat
  let toolbarTitle: String?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var body: some View {
    GeometryReader { geometry in
      let width = geometry.size.width - windowInset
      let editing = !model.reading || model.spreadsheet != nil
      let compact = width < 640
      let itemWidth: CGFloat = editing && compact ? 28 : ToolbarMetrics.button
      ToolbarGlass {
        HStack(spacing: 0) {
          if showsLibraryTools {
            NewFileMenu(model: model.library).padding(.trailing, ToolbarMetrics.spacing)
          }
          if model.library.focusMode && !model.isNoteWindow {
            Button {
              model.library.perform(.focus)
            } label: {
              Label(L("Leave Focus Mode"), systemImage: "arrow.down.right.and.arrow.up.left")
                .interfaceFont(13, weight: .medium).padding(.horizontal, 13)
                .frame(height: ToolbarMetrics.button).contentShape(Capsule())
            }
            .buttonStyle(.plain).fixedSize().toolbarGlass()
            .shortcutTip(
              L("Leave Focus Mode") + "  " + model.preferences.shortcut(.focus).display + " "
                + L("or Esc")
            )
            .padding(.trailing, ToolbarMetrics.spacing)
          }
          if !model.isNoteWindow {
            HStack(spacing: 0) {
              if !model.library.focusMode {
                ToolButton("rectangle.expand.vertical", model.preferences.help(.focus)) {
                  model.library.perform(.focus)
                }
              }
              // The narrowest editing toolbar has no room; the list and View menu still offer it.
              if !editing || !compact {
                ToolButton("clock", model.preferences.help(.recent)) {
                  model.library.perform(.recent)
                }
              }
            }
            .environment(\.toolbarGlyphWidth, itemWidth)
            .toolbarCapsule()
          }
          Spacer(minLength: ToolbarMetrics.spacing)
          if let spreadsheet = model.spreadsheet {
            SheetTools(model: model, session: spreadsheet, itemWidth: itemWidth)
            Spacer(minLength: ToolbarMetrics.spacing)
          } else if !model.reading, model.session?.isOpen == true {
            editingTools(itemWidth: itemWidth)
            Spacer(minLength: ToolbarMetrics.spacing)
          }
          documentActions
            .environment(\.toolbarGlyphWidth, itemWidth)
            .toolbarCapsule()
          if showsLibraryTools {
            if !editing, toolbarTitle == nil, !compact {
              NoteSearchButton(model: model.library)
                .frame(width: min(326, width * 0.40))
                .padding(.leading, ToolbarMetrics.spacing)
            } else {
              ToolButton("magnifyingglass", model.preferences.help(.quick)) {
                model.library.perform(.quick)
              }.toolbarGlass().padding(.leading, ToolbarMetrics.spacing)
            }
          }
        }
        .padding(.horizontal, ToolbarMetrics.spacing)
        .padding(.leading, windowInset)
        .frame(height: ToolbarMetrics.height)
      }
    }
    .frame(height: ToolbarMetrics.height)
    .background(WindowHandle())
    .overlay {
      if model.reading, let toolbarTitle {
        Text(toolbarTitle)
          .interfaceFont(13, weight: .semibold).lineLimit(1).truncationMode(.tail)
          .overlay(WindowHandle())
          .padding(.horizontal, showsLibraryTools || model.library.focusMode ? 240 : 196)
          .padding(.leading, windowInset)
          .help(toolbarTitle).accessibilityIdentifier("reading-toolbar-title")
          .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 6)))
      }
    }
    .overlay(alignment: .bottom) { if model.reading && toolbarTitle != nil { Divider() } }
    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: toolbarTitle)
  }

  private func editingTools(itemWidth: CGFloat) -> some View {
    HStack(spacing: 0) {
      format("bold", .bold)
      format("italic", .italic)
      Menu {
        ForEach([FolioAction.paragraph, .h1, .h2, .h3, .h4, .h5, .h6], id: \.self) { action in
          Button(model.preferences.help(action)) { model.perform(action) }
        }
        Divider()
        Button(L("Bulleted List")) { model.performEditor(.bulletList) }
        Button(L("Numbered List")) { model.performEditor(.numberedList) }
        Button(L("Quote")) { model.performEditor(.quote) }
        Button(L("Code Block")) { model.performEditor(.codeBlock) }
        if let visual = model.visual {
          Button(L("Insert Table")) { visual.insertTable() }
          Button(L("Mermaid Diagram")) { visual.insertDiagram() }
          Menu(L("Callout")) {
            ForEach(ObsidianCallout.Kind.allCases, id: \.self) { kind in
              Button {
                let name = kind == .abstract ? "summary" : kind.rawValue
                visual.insertBlock("> [!\(name)]" + visual.document.newline + "> ")
              } label: {
                Label(kind.title, systemImage: kind.symbol)
              }
            }
          }
          Button(L("Add Paragraph")) { visual.insertBlock("") }
        }
        Button(model.preferences.help(.strike)) { model.perform(.strike) }
      } label: {
        ToolbarGlyph(symbol: "list.bullet")
      }
      .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).frame(
        width: itemWidth, height: ToolbarMetrics.button
      ).shortcutTip(L("Paragraph Style")).accessibilityLabel(L("Paragraph Style"))
      format("checklist", .checkbox)
      format("highlighter", .highlight).foregroundStyle(model.preferences.tint)
      format("link", .link)
      ToolButton("paperclip", L("Add attachment")) { model.attach() }
    }
    .environment(\.toolbarGlyphWidth, itemWidth)
    .toolbarCapsule()
  }

  private var documentActions: some View {
    HStack(spacing: 0) {
      if !model.isNoteWindow, let path = model.current {
        let pinned = model.state.pins.contains(path)
        ToolButton(
          pinned ? "pin.fill" : "pin",
          model.pinTitle(path) + "  " + model.preferences.shortcut(.pin).display
        ) {
          model.perform(.pin)
        }
        .foregroundStyle(pinned ? model.preferences.tint : Color(nsColor: .labelColor))
      }
      if model.spreadsheet == nil, model.session?.isOpen == true {
        ModeSwitch(model: model)
      }
      if !model.isNoteWindow {
        ToolButton("gearshape", model.preferences.help(.preferences)) {
          model.library.openSettings()
        }
      }
    }
  }

  private func format(_ symbol: String, _ action: FolioAction) -> some View {
    ToolButton(symbol, model.preferences.help(action)) { model.perform(action) }
  }
}

/// The three modes keep their places, so the highlighted one shows how the note is open.
private struct ModeSwitch: View {
  let model: Workspace
  @Environment(\.toolbarGlyphWidth) private var width
  var body: some View {
    HStack(spacing: 0) {
      ForEach(DocumentMode.allCases.filter { !model.isNoteWindow || $0 != .reading }) { mode in
        let selected = model.mode == mode
        Button {
          if !selected { model.setMode(mode) }
        } label: {
          Image(systemName: mode.symbol)
            .font(.system(size: mode == .source ? 12 : 14, weight: selected ? .semibold : .regular))
            .foregroundStyle(selected ? model.preferences.tint : Color(nsColor: .labelColor))
            .frame(width: min(width, 32), height: 28)
            .background(
              model.preferences.tint.opacity(selected ? 0.17 : 0),
              in: RoundedRectangle(cornerRadius: 14)
            )
            .frame(height: ToolbarMetrics.button).contentShape(Rectangle())
        }
        .buttonStyle(.plain).shortcutTip(help(mode)).accessibilityLabel(mode.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
      }
    }.padding(.horizontal, 2)
  }

  private func help(_ mode: DocumentMode) -> String {
    let label = L("\(mode.title) mode")
    if mode == .source && model.mode != .source {
      return label + " " + model.preferences.shortcut(.source).display
    }
    if (mode == .visual && model.mode == .reading)
      || (mode == .reading && model.mode != .reading)
    {
      return label + " " + model.preferences.shortcut(.preview).display
    }
    if mode == .visual && model.mode == .source {
      return label + " " + model.preferences.shortcut(.source).display
    }
    return label
  }
}

private struct StatusBar: View {
  @Bindable var model: Workspace
  let session: NoteSession
  @State private var count: Int?
  var body: some View {
    let compact = model.split || model.isNoteWindow
    HStack(spacing: compact ? 5 : 7) {
      if !compact { Image(systemName: "folder") }
      Text(
        session.path ?? (session.folder.isEmpty ? model.name : session.folder) + " / "
          + L("New Note")
      )
      .lineLimit(1).truncationMode(.middle)
      Spacer()
      if session.saving {
        Text(L("Saving…"))
      } else if session.dirty {
        Text(L("Not saved")).foregroundStyle(.orange)
      } else if session.path != nil {
        Image(systemName: "checkmark.circle").help(L("Saved on this Mac"))
      }
      if let count {
        if session.saving || session.dirty || session.path != nil { statusSeparator }
        Text(L("Characters: \(count.formatted(.number.locale(Language.locale)))"))
          .monospacedDigit().fixedSize()
      }
      if let path = session.path {
        statusSeparator
        Button {
          Task { await model.showHistory() }
        } label: {
          actionLabel(L("Revision History"), symbol: "clock.arrow.circlepath")
        }
        .buttonStyle(.plain)
        .shortcutTip(model.preferences.help(.history))
        .accessibilityHint(L("See earlier versions of this note")).disabled(model.switching)
        if !model.isNoteWindow {
          statusSeparator
          Button {
            model.showLinks = true
          } label: {
            actionLabel(L("Links"), symbol: "arrow.triangle.branch")
          }.buttonStyle(.plain).shortcutTip(L("Links")).popover(isPresented: $model.showLinks) {
            LinksView(model: model, path: path)
          }
        }
      }
      if !compact {
        if count != nil || session.path != nil || session.saving || session.dirty {
          statusSeparator
        }
        Menu {
          ForEach(DocumentMode.allCases) { mode in
            Button {
              model.setMode(mode)
            } label: {
              Label(mode.title, systemImage: model.mode == mode ? "checkmark" : mode.symbol)
            }
          }
        } label: {
          HStack(spacing: 3) {
            Image(systemName: model.mode.symbol)
            Text(model.mode.title)
            Image(systemName: "chevron.down").interfaceFont(9, weight: .bold)
          }.interfaceFont(13, weight: .semibold).foregroundStyle(model.preferences.tint)
            .contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().help(
          L("Choose reading or editing"))
      }
    }
    .interfaceFont(12).foregroundStyle(.secondary).padding(.horizontal, compact ? 12 : 23).frame(
      height: ToolbarMetrics.footer
    )
    .task(id: session.revision) {
      let text = session.text
      do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
      let n = await Task.detached { text.count }.value
      if !Task.isCancelled { count = n }
    }
  }

  private var statusSeparator: some View {
    Rectangle().fill(Color(nsColor: .separatorColor)).frame(width: 1, height: 12)
      .accessibilityHidden(true)
  }

  private func actionLabel(_ title: String, symbol: String) -> some View {
    ViewThatFits(in: .horizontal) {
      if !model.split {
        HStack(spacing: 3) {
          Image(systemName: symbol)
          Text(title)
        }.fixedSize()
      }
      Image(systemName: symbol).frame(width: 18)
    }
    .hitTarget(6).accessibilityLabel(title)
  }
}

private struct LinksView: View {
  let model: Workspace
  let path: String
  @State var links: NoteLinks?
  @State var error: String?
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if let links {
        section(L("Links to this note"), links.backlinks)
        section(L("Linked notes"), links.outgoing)
        if !links.unresolved.isEmpty {
          Text(L("Links to check")).bold()
          ForEach(links.unresolved.prefix(12), id: \.self) { Text($0).foregroundStyle(.secondary) }
        }
      } else if let error {
        Text(error)
      } else {
        ProgressView()
      }
    }.frame(width: 280, alignment: .leading).padding(18)
      .task {
        do { links = try await model.browser?.links(path) } catch {
          self.error = message(for: error)
        }
      }
  }

  private func section(_ title: String, _ paths: [String]) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title).bold()
      if paths.isEmpty { Text(L("None")).foregroundStyle(.secondary) }
      ForEach(paths.prefix(12), id: \.self) { target in
        Button(target) {
          model.showLinks = false
          Task { await model.select(target) }
        }.lineLimit(1).buttonStyle(.link)
      }
    }
  }
}

struct ComparisonView: View {
  @Bindable var model: Workspace
  @State private var error: String?
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      if let session = model.session {
        Text(L("Unsaved Edits")).interfaceFont(.title2, weight: .bold)
        Text(error ?? session.issue ?? L("The file cannot be saved.")).foregroundStyle(.secondary)
        HStack {
          column(L("Original on disk"), text: session.diskText ?? L("The original cannot be read."))
          column(L("My edits"), text: session.text)
        }
        HStack {
          Button(L("Discard Edits"), role: .destructive) { model.confirmDiscard = true }
          Spacer()
          Button(L("Save to Another Folder…")) {
            let panel = NSSavePanel()
            panel.nameFieldStringValue =
              NoteMetadata.newFileStem(from: session.text) + (" " + L("Recovered.md"))
            panel.message = L("Save with a new name. Existing files are not overwritten.")
            panel.canCreateDirectories = true
            guard panel.runModal() == .OK, let url = panel.url else { return }
            Task {
              do {
                try await session.exportCopy(to: url)
                model.showSuccess(L("Copy saved"))
                model.showComparison = false
                model.refresh()
              } catch { self.error = message(for: error) }
            }
          }
          Button(L("Keep Editing")) { model.showComparison = false }.keyboardShortcut(.cancelAction)
          Button(L("Save as Copy")) {
            Task {
              if await session.saveCopy() {
                model.showSuccess(L("Copy saved"))
                model.showComparison = false
              } else {
                error = session.issue
              }
            }
          }.keyboardShortcut(.defaultAction)
        }.disabled(session.saving)
      }
    }.padding(22).frame(width: 740, height: 470)
      .confirmationDialog(L("Discard your edits?"), isPresented: $model.confirmDiscard) {
        Button(L("Discard Edits"), role: .destructive) {
          let path = model.current
          model.session?.discardAfterConfirmation()
          model.showComparison = false
          if let path { Task { await model.select(path) } }
        }
      } message: {
        Text(L("This cannot be undone. The original on disk stays as it is."))
      }
  }

  private func column(_ title: String, text: String) -> some View {
    VStack(alignment: .leading) {
      Text(title).bold()
      ScrollView {
        Text(text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
      }.padding(12).background(.background, in: RoundedRectangle(cornerRadius: 10))
    }.frame(maxWidth: .infinity)
  }
}
