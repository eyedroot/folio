import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI

struct VisualEditorView: View {
  let model: Workspace
  let session: NoteSession
  @Bindable var editor: VisualEditing
  @State private var address = ""
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var outline: [OutlineEntry] {
    guard !model.isNoteWindow, model.preferences.outlinePosition != .off else { return [] }
    return editor.document.blocks.compactMap { block in
      guard case .heading(let level, _) = block.kind, !block.content.isEmpty else { return nil }
      return OutlineEntry(target: block.id, level: level, title: block.content)
    }
  }

  var body: some View {
    let blocks = editor.document.blocks
    let folds = HeadingFolds(editor.document)
    let hidden = folds.hidden(model.foldedHeadings(in: session.path))
    ScrollViewReader { proxy in
      NotePage(
        model: model, session: session, writeAtEnd: editor.writeAtEnd,
        clickBlank: { editor.clearTableFocus(in: model.mainWindow) }
      ) {
        ForEach(
          blocks.indices.filter { !hidden.contains($0) }.map { Row(index: $0, block: blocks[$0]) }
        ) {
          row in
          VisualRow(
            model: model, session: session, editor: editor, block: row.block,
            fold: model.fold(row.index, of: folds, in: session.path, reduceMotion: reduceMotion)
          )
          .id(row.id)
        }
        Color.clear.frame(height: NotePage<EmptyView>.bottomMargin)
          .allowsHitTesting(false)
          .anchorPreference(key: NoteEnd.self, value: .top) { $0 }
      }
      .modifier(
        DocumentOutline(model: model, entries: outline) { id in
          guard !editor.controller.isComposing else { return }
          editor.scrollTarget = id
        }
      )
      .onChange(of: editor.scrollTarget, initial: true) { _, id in
        guard let id else { return }
        editor.scrollTarget = nil
        let folded = model.foldedHeadings(in: session.path)
        let above =
          blocks.firstIndex { $0.id == id }.map(folds.headings(above:)) ?? []
        guard !folded.isDisjoint(with: above) else {
          proxy.scrollTo(id)
          return
        }
        model.setFoldedHeadings(folded.subtracting(above), in: session.path)
        Task {
          await Task.yield()
          proxy.scrollTo(id)
        }
      }
    }
    .onChange(of: hidden, initial: true) { _, hidden in
      editor.hiddenBlocks = Set(hidden.map { blocks[$0].id })
    }
    .onChange(
      of: Dictionary(uniqueKeysWithValues: folds.keys.map { (blocks[$0.key].id, $0.value) })
    ) { old, new in
      // A folded heading stays folded while its title changes.
      var folded = model.foldedHeadings(in: session.path)
      let present = Set(new.values)
      for (id, key) in old where folded.contains(key) && !present.contains(key) {
        folded.remove(key)
        if let changed = new[id] { folded.insert(changed) }
      }
      model.setFoldedHeadings(folded, in: session.path)
    }
    .onAppear { [model, editor] in
      SlashCommands.configure(model: model, editor: editor)
      editor.controller.onAttachment = { [weak model] in model?.insertAttachments($0) }
      editor.controller.onPasteImageLink = { [weak editor] in
        editor?.pasteAttachmentBlocks([$0]) == true
      }
    }
    .sheet(isPresented: $editor.showLink) {
      VStack(alignment: .leading, spacing: 14) {
        Text(L("Insert Link")).interfaceFont(.headline)
        TextField(L("URL or path to a note"), text: $address).textFieldStyle(.roundedBorder)
        HStack {
          Spacer()
          Button(L("Cancel")) {
            editor.showLink = false
            address = ""
          }.keyboardShortcut(.cancelAction)
          Button(L("Insert")) {
            editor.insertLink(address)
            editor.showLink = false
            address = ""
          }.keyboardShortcut(.defaultAction).disabled(
            address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }.padding(22).frame(width: 420)
    }
  }
}

private struct Row: Identifiable {
  let index: Int
  let block: VisualBlock
  var id: Int { block.id }
}

private struct VisualRow: View {
  let model: Workspace
  let session: NoteSession
  let editor: VisualEditing
  let block: VisualBlock
  let fold: HeadingFold?

  private var preferences: Preferences { model.preferences }
  private var active: Bool { editor.activeBlock == block.id }

  var body: some View {
    switch block.kind {
    case .heading, .paragraph, .list, .quote:
      let toggle = { editor.edit(block.id, title: L("Change Checklist")) { $0.toggleTask() } }
      TextBlockRow(
        block: block.kind, typography: preferences.typography, tint: preferences.tint,
        toggle: toggle, fold: fold
      ) {
        input(
          font: block.kind.font(preferences.typography), color: block.kind.textColor,
          isStruck: block.kind.isDone
        ).overlay(alignment: .leading) {
          if case .heading(let level, _) = block.kind, block.content.isEmpty {
            Text(L("Title")).font(Font(preferences.typography.headingFont(level)))
              .foregroundStyle(.tertiary).allowsHitTesting(false)
          }
        }
      }
    case .callout(let callout):
      CalloutBox(callout: callout, editing: true) {
        RichTextBlock(
          id: editor.fieldID(block.id, row: -1, column: 0), markdown: block.calloutTitle ?? "",
          controller: editor.controller, font: preferences.typography.calloutTitle,
          typography: preferences.typography, accent: preferences.accent,
          highlight: preferences.marker,
          linkColor: preferences.linkColor, color: callout.kind.color,
          onChange: { title in editor.edit(block.id) { $0.setTitle(title) } },
          onSplit: { _, _ in editor.focus(block.id, offset: 0) },
          onFocus: { _ in editor.focusBlock(block.id) }, onLink: model.follow
        )
        .overlay(alignment: .leading) {
          if block.calloutTitle?.isEmpty != false {
            NoteText(
              markdown: callout.displayTitle, preferences: preferences,
              font: preferences.typography.calloutTitle,
              color: callout.kind.color, onLink: model.follow
            ).allowsHitTesting(false)
          }
        }
      } content: {
        if !active, CalloutBody.holdsBlocks(block.content) {
          preview {
            CalloutBody(
              model: model, session: session, text: block.content, onLink: model.follow)
          }
        } else {
          input()
        }
      }
    case .code:
      let diagram = block.language?.lowercased() == "mermaid"
      CodePanel(
        language: block.language, code: block.content, model: model,
        editsDiagram: diagram && active,
        changeLanguage: block.prefix == "    "
          ? nil
          : { name in
            editor.edit(block.id, title: L("Code Language")) { $0.setCodeLanguage(name) }
          }
      ) {
        CodeText(wraps: preferences.wrapsCode) { width in
          input(
            font: preferences.typography.codeFont, language: block.language ?? "",
            minimumWidth: width)
        }
      }
      .simultaneousGesture(
        TapGesture().onEnded { if diagram, !active { editor.focus(block.id) } })
    case .separator: Divider().padding(.vertical, 15)
    case .image(let target):
      NoteImage(
        target: target, model: model, session: session, placement: block.placement,
        blockID: block.id, resize: resize, menu: AnyView(imageMenu),
        saveToVault: block.canStoreRemoteImage ? saveLinkedImage : nil)
    case .table:
      if let table = block.table {
        NoteTable(
          rowCount: table.rowCount, columnCount: table.columnCount, placement: block.placement,
          format: block.tableFormat, preferences: preferences, align: table.alignment,
          value: table.cell, onLink: model.follow, editor: editor, block: block.id)
      } else {
        input(font: preferences.typography.codeFont, language: "text")
      }
    }
  }

  /// Blocks inside a callout look the way they are read until the callout is edited.
  private func preview(@ViewBuilder _ content: () -> some View) -> some View {
    content().allowsHitTesting(false).frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(Rectangle()).onTapGesture { editor.focus(block.id) }
      .accessibilityAddTraits(.isButton).accessibilityHint(L("Click to edit"))
  }

  private func place(_ choice: MediaAlignment?) {
    editor.focusBlock(block.id)
    editor.edit(block.id, title: L("Change Position")) { $0.place(choice) }
  }

  private func resize(_ width: Int?) {
    editor.focusBlock(block.id)
    editor.edit(block.id, title: L("Resize Image")) { $0.setImageWidth(width) }
  }

  private func saveLinkedImage(_ url: URL, using loader: RemoteImageLoader) async {
    guard let insertion = AttachmentInsertion(model, linkedImage: block) else { return }
    do {
      try await insertion.saveImage(url, using: loader, in: model)
    } catch is CancellationError {
    } catch {
      if insertion.isCurrent(in: model) { model.notice = imageSaveMessage(for: error) }
    }
  }

  private var imageMenu: some View {
    BlockMenu(title: L("Image size and position")) {
      Section(L("Width")) {
        Button(L("Small (320)")) { resize(320) }
        Button(L("Text width")) {
          resize(Int(preferences.contentWidth.points - NoteTypography.horizontalInset * 2))
        }
        Button(L("Wider than the text (1200)")) { resize(1200) }
        Button(L("Original size")) { resize(nil) }.disabled(block.imageWidth == nil)
      }
      PlacementPicker(title: L("Position"), choice: block.placement, select: place).pickerStyle(
        .inline)
    }.background(.regularMaterial, in: RoundedRectangle(cornerRadius: 7))
  }

  private func input(
    font: NSFont? = nil,
    color: NSColor = NoteTypography.textColor, isStruck: Bool = false, language: String? = nil,
    minimumWidth: CGFloat = 0
  ) -> RichTextBlock {
    let split: ((String, String) -> Void)? =
      block.isSimple ? { editor.split(block.id, $0, $1) } : nil
    let join: ((String) -> Void)? = block.isSimple ? { _ in editor.join(block.id) } : nil
    let isList = if case .list = block.kind { true } else { false }
    let exits =
      switch block.kind {
      case .quote, .callout: true
      default: false
      }
    return RichTextBlock(
      id: block.id, markdown: block.content, controller: editor.controller,
      font: font ?? preferences.typography.bodyFont, typography: preferences.typography,
      accent: preferences.accent, highlight: preferences.marker,
      linkColor: preferences.linkColor, color: color,
      isStruck: isStruck, codeLanguage: language, minimumWidth: minimumWidth,
      numbersLines: language != nil && preferences.numbersCode, slashEnabled: block.isSimple,
      onChange: { value in editor.type(block.id, value) },
      onSplit: split, onJoinPrevious: join, onFocus: { _ in editor.focusBlock(block.id) },
      onLink: model.follow, onBoundary: { editor.move(from: block.id, forward: $0) },
      onTab: isList ? { editor.indentList(block.id, deeper: $0) } : nil,
      onExit: exits ? { editor.insertBlock("", after: block.id) } : nil,
      onPasteBlock: { editor.pasteBlock($0, into: block.id) }
    )
  }
}
