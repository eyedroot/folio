import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI

struct VisualEditorView: View {
  let model: Workspace
  let session: NoteSession
  @Bindable var editor: VisualEditing
  @State private var address = ""

  var body: some View {
    ScrollViewReader { proxy in
      NotePage(model: model, session: session) {
        FileTitle(path: session.path, blocks: editor.document.blocks.lazy.map(\.kind))
        ForEach(editor.document.blocks) { block in
          VisualRow(model: model, session: session, editor: editor, block: block)
            .id(block.id)
        }
        Button {
          editor.insertBlock("", after: editor.document.blocks.last?.id)
        } label: {
          Color.clear.frame(height: NotePage<EmptyView>.bottomMargin).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(L("Add a paragraph at the end"))
      }
      .onChange(of: editor.scrollTarget, initial: true) { _, id in
        guard let id else { return }
        proxy.scrollTo(id)
        editor.scrollTarget = nil
      }
    }
    .onAppear { SlashCommands.configure(model: model, editor: editor) }
    .sheet(isPresented: $editor.showLink) {
      VStack(alignment: .leading, spacing: 14) {
        Text(L("Insert Link")).font(.headline)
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

private struct VisualRow: View {
  let model: Workspace
  let session: NoteSession
  let editor: VisualEditing
  let block: VisualBlock
  @State private var hovered = false

  private var preferences: Preferences { model.preferences }
  private var active: Bool { editor.activeBlock == block.id }

  var body: some View {
    switch block.kind {
    case .heading, .paragraph, .list, .quote:
      let toggle = { editor.edit(block.id, title: L("Change Checklist")) { $0.toggleTask() } }
      TextBlockRow(block: block.kind, tint: preferences.tint, toggle: toggle) {
        input(
          font: block.kind.font, color: block.kind.textColor, isStruck: block.kind.isDone
        ).overlay(alignment: .leading) {
          if case .heading(let level, _) = block.kind, block.content.isEmpty {
            Text(L("Title")).font(.system(size: NoteTypography.heading(level), weight: .bold))
              .foregroundStyle(.tertiary).allowsHitTesting(false)
          }
        }
      }
    case .callout(let callout):
      CalloutBox(callout: callout, editing: true) {
        RichTextBlock(
          id: editor.fieldID(block.id, row: -1, column: 0), markdown: block.calloutTitle ?? "",
          controller: editor.controller, font: CalloutStyle.font,
          accent: preferences.accent, highlight: preferences.marker, color: callout.kind.color,
          onChange: { title in editor.edit(block.id) { $0.setTitle(title) } },
          onSplit: { _, _ in editor.focus(block.id, offset: 0) },
          onFocus: { _ in editor.focusBlock(block.id) }, onLink: model.follow
        )
        .overlay(alignment: .leading) {
          if block.calloutTitle?.isEmpty != false {
            NoteText(
              markdown: callout.displayTitle, preferences: preferences, font: CalloutStyle.font,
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
        language: block.language, code: block.content, preferences: preferences,
        editsDiagram: diagram && active,
        changeLanguage: block.prefix == "    "
          ? nil
          : { name in
            editor.edit(block.id, title: L("Code Language")) { $0.setCodeLanguage(name) }
          }
      ) {
        CodeText(wraps: preferences.wrapsCode) { width in
          input(font: CodeStyle.font, language: block.language ?? "", minimumWidth: width)
        }
      }
      .simultaneousGesture(
        TapGesture().onEnded { if diagram, !active { editor.focus(block.id) } })
    case .separator: Divider().padding(.vertical, 15)
    case .image(let target):
      NoteImage(
        target: target, model: model, session: session, placement: block.placement,
        resize: resize, menu: AnyView(imageMenu))
    case .table:
      if let table = block.table {
        NoteTable(
          rowCount: table.rowCount, columnCount: table.columnCount, placement: block.placement,
          align: table.alignment
        ) { r, c in
          RichTextBlock(
            id: editor.fieldID(block.id, row: r, column: c), markdown: table.cell(r, c),
            controller: editor.controller, font: TableStyle.font(row: r),
            accent: preferences.accent, highlight: preferences.marker,
            alignment: (table.alignment(c) ?? .left).text,
            onChange: { value in editor.edit(block.id) { $0.editCell(value, row: r, column: c) } },
            onSplit: { _, _ in
              if r + 1 < table.rowCount {
                editor.controller.focus(id: editor.fieldID(block.id, row: r + 1, column: c))
              } else {
                editor.insertBlock("", after: block.id)
              }
            },
            onFocus: { _ in editor.focusBlock(block.id) }, onLink: model.follow,
            onBoundary: { editor.moveCell(block.id, row: r, column: c, forward: $0) },
            onTab: { editor.moveCell(block.id, row: r, column: c, forward: $0) }
          )
        }
        .overlay(alignment: .topTrailing) {
          tableMenu(table).opacity(hovered || active ? 1 : 0.35).offset(x: 27, y: 17)
        }
        .onHover { hovered = $0 }
      } else {
        input(font: CodeStyle.font, language: "text")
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

  private func tableMenu(_ table: MarkdownTable) -> some View {
    BlockMenu(title: L("Edit table")) {
      Button(L("Add Row Below")) { editor.edit(block.id, title: L("Add Row")) { $0.addTableRow() } }
      Button(L("Add Column to the Right")) {
        editor.edit(block.id, title: L("Add Column")) { $0.addTableColumn() }
      }
      Divider()
      ForEach(0..<table.columnCount, id: \.self) { column in
        PlacementPicker(
          title: L("Alignment of column \(column + 1)"), choice: table.alignment(column),
          select: { choice in
            editor.edit(block.id, title: L("Align Column")) { $0.alignColumn(column, choice) }
          }
        ).pickerStyle(.menu)
      }
      Divider()
      PlacementPicker(title: L("Table Position"), choice: block.placement, select: place)
        .pickerStyle(.menu)
    }
  }

  private func input(
    font: NSFont = .systemFont(ofSize: NoteTypography.body),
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
      font: font, accent: preferences.accent, highlight: preferences.marker, color: color,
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
