import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI

struct NoteTable: View {
  let rowCount: Int
  let columnCount: Int
  let placement: MediaAlignment?
  let format: TableFormat
  let preferences: Preferences
  let align: (Int) -> MediaAlignment?
  let value: (Int, Int) -> String
  let onLink: (String) -> Void
  var editor: VisualEditing? = nil
  var block = 0

  @Environment(\.noteMeasure) private var measure
  @State private var containerWidth: CGFloat = 480
  @State private var first: TableCell?
  @State private var editingCell: TableCell?
  @State private var focusAfterEdit: TableCell?
  @State private var last: TableCell?
  @State private var hovered = false
  @State private var inspector = false
  @State private var borderEdit: TableBorderEdit?
  @State private var draft: TableFormat?
  @State private var startWidths: [CGFloat]?
  @State private var draggingDivider: Int?
  @State private var startSize: CGSize?
  @State private var guides: ResizeGuides?
  @State private var dragTracker = TableDragTracker()
  @State private var selectingCells = false
  @State private var moving: TableMovePreview?

  private var selected: TableSpan {
    let start = format.span(at: first ?? TableCell(0, 0))
    guard let last else { return start }
    return TableDragTracker.expanded(
      start.encompassing(format.span(at: last)), merges: format.merges)
  }

  private var active: Bool { editor?.activeBlock == block || inspector || borderEdit != nil }

  private var menuAboveTable: Bool {
    guard active, first != nil, !inspector, borderEdit == nil, !selectingCells else { return false }
    let area = selected
    return area.origin.row <= 1 && (area.rows > 1 || area.columns > 1)
  }

  var body: some View {
    let style = draft ?? borderEdit?.format ?? format
    let column = max(60, measure?.column ?? containerWidth)
    let maximum = max(column, measure?.pane ?? column)
    let natural =
      columnCount > 5 ? CGFloat(columnCount) * 165 : column - (placement == nil ? 0 : 66)
    let requested = CGFloat(style.width ?? Double(natural))
    let width = max(
      60 * CGFloat(columnCount), columnCount > 5 ? requested : min(requested, maximum))
    let viewport = min(width, maximum)
    let widths = TableGeometry.widths(
      count: columnCount, total: width, weights: style.columnWeights)
    let spans = style.visibleSpans(rows: rowCount, columns: columnCount)
    ZStack {
      if width > viewport + 0.5 {
        ScrollView(.horizontal) {
          grid(spans, widths: widths, style: style)
        }.scrollBounceBehavior(.basedOnSize, axes: .horizontal)
      } else {
        grid(spans, widths: widths, style: style)
      }
    }
    .frame(width: viewport)
    .onChange(of: viewport, initial: true) { _, value in
      editor?.setMediaWidth(value, for: block)
    }
    .overlay {
      if editor != nil {
        GeometryReader { geometry in
          if rowCount > 1 {
            rail(.row, widths: widths, size: geometry.size)
              .frame(width: 22, height: geometry.size.height).offset(x: -22)
          }
          if columnCount > 1 {
            rail(.column, widths: widths, size: geometry.size)
              .frame(width: geometry.size.width, height: 18)
              .offset(y: menuAboveTable ? -9 : -18)
          }
        }
      }
    }
    .overlay {
      if let moving { TableMoveGuide(preview: moving, tint: preferences.tint) }
    }
    .overlayPreferenceValue(TableCellBounds.self) { anchors in
      if active, first != nil, !anchors.isEmpty, draggingDivider == nil, startSize == nil,
        moving == nil
      {
        GeometryReader { proxy in
          let bounds = anchors.reduce(CGRect.null) { $0.union(proxy[$1]) }
          let table = CGRect(origin: .zero, size: proxy.size)
          let visible = bounds.intersection(table)
          if borderEdit == nil, !visible.isEmpty {
            selectionOverlay(in: visible, bounds: bounds, proxy: proxy)
          }
          let viewport = table.intersection(proxy.bounds(of: .scrollView(axis: .vertical)) ?? table)
          if !viewport.isEmpty {
            let clipped = visible.intersection(viewport)
            let anchor =
              if clipped.isEmpty {
                viewport
              } else if table.height < 250 {
                CGRect(
                  x: clipped.minX, y: viewport.minY, width: clipped.width, height: viewport.height)
              } else {
                clipped
              }
            Color.clear.allowsHitTesting(false)
              .popover(item: $borderEdit, attachmentAnchor: .rect(.rect(anchor)), arrowEdge: .top) {
                edit in
                TableBorderControls(
                  edit: edit, tint: preferences.tint, cancel: { borderEdit = nil },
                  apply: { applyBorders(edit) })
              }
          }
        }
      }
    }
    .overlay(alignment: .topTrailing) {
      if let editor {
        inspectorButton(editor, width: width, maximum: maximum)
          .offset(x: 27, y: 6)
          .opacity(moving != nil ? 0 : hovered || active ? 1 : 0.42)
      }
    }
    .overlay(alignment: placement == .right ? .bottomLeading : .bottomTrailing) {
      if editor != nil, moving == nil {
        sizeHandle(width: width, maximum: maximum)
      }
    }
    .preference(key: ResizeGuidePreference.self, value: guides)
    .padding(.vertical, 10)
    .onHover { hovered = $0 }
    .onDisappear {
      selectingCells = false
      borderEdit = nil
      editor?.setMediaWidth(nil, for: block)
    }
    .onChange(of: rowCount) { _, _ in validateSelection() }
    .onChange(of: columnCount) { _, _ in validateSelection() }
    .task(id: focusAfterEdit) {
      guard let editor, let cell = focusAfterEdit else { return }
      await Task.yield()
      guard !Task.isCancelled, !editor.controller.isComposing, active, cell == first else { return }
      focusAfterEdit = nil
      editor.controller.focus(id: editor.fieldID(block, row: cell.row, column: cell.column))
    }
    .frame(maxWidth: .infinity, alignment: (placement ?? .center).alignment)
    .padding(.horizontal, -max(0, viewport - column) / 2)
    .onGeometryChange(for: CGFloat.self) {
      $0.size.width
    } action: { width in
      if measure == nil && width > 0 { containerWidth = width }
    }
  }

  private func grid(_ spans: [TableSpan], widths: [CGFloat], style: TableFormat) -> some View {
    let area = active && first != nil ? selected : nil
    return TableGrid(
      spans: spans, rows: rowCount, widths: widths, minimumHeight: CGFloat(style.rowHeight ?? 37)
    ) {
      ForEach(spans, id: \.origin) { span in
        cell(span, widths: widths, highlighted: area?.contains(span.origin) == true)
          .tableBorderAnchor(span, enabled: style.hasCustomBorders)
      }
    }
    .tableBorders(format: style, rows: rowCount, columns: columnCount)
  }

  private func cell(_ span: TableSpan, widths: [CGFloat], highlighted: Bool) -> some View {
    let origin = span.origin
    let header = format.isHeader(origin)
    let fill = format.fill(at: origin)
    let background = header ? 0.062 : format.banded && origin.row.isMultiple(of: 2) ? 0.031 : 0
    let alignment = format.alignment(at: origin) ?? align(origin.column) ?? .left
    return VStack(alignment: .leading, spacing: 4) {
      ForEach(
        span.cells.filter {
          $0 == origin || ($0 == editingCell && active) || !value($0.row, $0.column).isEmpty
        }, id: \.self
      ) {
        index in
        field(index, span: span, header: header, alignment: alignment)
      }
    }
    .padding(.horizontal, 11).padding(.vertical, 9)
    .frame(
      minWidth: 0, maxWidth: .infinity, minHeight: 37, maxHeight: .infinity,
      alignment: alignment.alignment
    )
    .background {
      ZStack {
        Color(nsColor: .textBackgroundColor)
        if let fill {
          fill.color.opacity(header ? 0.26 : 0.17)
        } else {
          Color.primary.opacity(background)
        }
        if let editor {
          TableCellBackground {
            guard !editor.controller.isComposing else { return }
            select(origin)
            editor.controller.focus(
              id: editor.fieldID(block, row: origin.row, column: origin.column))
          } menu: {
            cellMenu(for: span, field: origin)
          } register: { view in
            dragTracker.register(view, for: origin)
          } pointer: { event in
            trackPointer(event, from: origin)
          }
        }
      }
    }
    .overlay(alignment: .trailing) {
      if editor != nil, span.columnRange.upperBound < columnCount {
        divider(span.columnRange.upperBound - 1, widths: widths)
      }
    }
    .anchorPreference(key: TableCellBounds.self, value: .bounds) { highlighted ? [$0] : [] }
  }

  @ViewBuilder private func selectionOverlay(
    in visible: CGRect, bounds: CGRect, proxy: GeometryProxy
  ) -> some View {
    let target = selection(selected)
    RoundedRectangle(cornerRadius: 3)
      .inset(by: format.hasCustomBorders ? 5 : 0)
      .fill(preferences.tint.opacity(selectingCells || last != nil ? 0.10 : 0.055))
      .strokeBorder(preferences.tint.opacity(0.90), lineWidth: 1.5)
      .frame(width: visible.width, height: visible.height)
      .position(x: visible.midX, y: visible.midY)
      .allowsHitTesting(false)
    if !inspector, !selectingCells, let editor, !editor.controller.isComposing {
      if last == nil, let editingCell, target.area.contains(editingCell) {
        if bounds.maxX <= proxy.size.width + 0.5 {
          insertionButton(.addColumnRight, target: target)
            .position(x: bounds.maxX, y: bounds.minY)
        }
        if bounds.minX >= -0.5 {
          insertionButton(.addRowBelow, target: target)
            .position(x: bounds.minX, y: bounds.maxY)
        }
      }
      let canMerge = target.canPerform(.merge)
      let canUnmerge = target.canPerform(.unmerge)
      let top = proxy.frame(in: .scrollView(axis: .vertical)).minY
      if (canMerge || canUnmerge) && top + visible.maxY > 0 {
        let inset = min(canMerge && canUnmerge ? 138 : 96, proxy.size.width / 2)
        let y = menuAboveTable && top >= 38 ? -22 : visible.minY - 16
        ViewThatFits(in: .horizontal) {
          selectionMenu(target, merge: canMerge, unmerge: canUnmerge)
          selectionMenu(target, merge: canMerge, unmerge: canUnmerge).labelStyle(.iconOnly)
        }
        .background(.regularMaterial, in: Capsule())
        .overlay(
          Capsule().strokeBorder(.primary.opacity(0.14), lineWidth: 0.6).allowsHitTesting(false)
        )
        .shadow(color: .black.opacity(0.14), radius: 4, y: 2)
        .position(
          x: min(max(visible.midX, inset), proxy.size.width - inset),
          y: max(y, 16 - top))
      }
    }
  }

  private func selectionMenu(_ target: TableSelection, merge: Bool, unmerge: Bool) -> some View {
    HStack(spacing: 0) {
      if merge {
        mergeButton(.merge, symbol: "arrow.down.right.and.arrow.up.left", target: target)
      }
      if unmerge {
        if merge { Divider().frame(height: 13) }
        mergeButton(.unmerge, symbol: "arrow.up.left.and.arrow.down.right", target: target)
      }
      Divider().frame(height: 13)
      TableAlignmentButtons(selection: target, tint: preferences.tint) { perform($0, in: target) }
        .padding(.leading, 3).padding(.trailing, 6)
    }
    .fixedSize()
  }

  private func mergeButton(_ command: TableCommand, symbol: String, target: TableSelection)
    -> some View
  {
    Button {
      perform(command, in: target)
    } label: {
      Label {
        Text(target.title(command)).font(.system(size: 12, weight: .medium))
      } icon: {
        Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
          .foregroundStyle(preferences.tint)
      }
      .padding(.horizontal, 11).frame(height: 25).contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .help(target.title(command)).accessibilityLabel(target.title(command))
  }

  private func insertionButton(_ command: TableCommand, target: TableSelection) -> some View {
    Button {
      perform(command, in: target)
    } label: {
      Image(systemName: "plus")
        .font(.system(size: 9, weight: .bold))
        .foregroundStyle(Color(nsColor: .textBackgroundColor))
        .frame(width: 17, height: 17)
        .background(preferences.tint, in: Circle())
        .overlay(Circle().stroke(Color(nsColor: .textBackgroundColor), lineWidth: 1.2))
        .shadow(color: .black.opacity(0.1), radius: 1.5, y: 1)
        .frame(width: 22, height: 22)
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .help(target.title(command)).accessibilityLabel(target.title(command))
  }

  @ViewBuilder private func field(
    _ index: TableCell, span: TableSpan, header: Bool, alignment: MediaAlignment
  ) -> some View {
    let row = index.row
    let column = index.column
    let font = NSFont.systemFont(ofSize: NoteTypography.body, weight: header ? .semibold : .regular)
    let markdown = value(row, column)
    if let editor {
      RichTextBlock(
        id: editor.fieldID(block, row: row, column: column), markdown: markdown,
        controller: editor.controller, font: font, accent: preferences.accent,
        highlight: preferences.marker, linkColor: preferences.linkColor,
        alignment: alignment.text,
        onChange: { text in editor.edit(block) { $0.editCell(text, row: row, column: column) } },
        onSplit: { _, _ in
          if span.rowRange.upperBound < rowCount {
            let below = format.span(at: TableCell(span.rowRange.upperBound, span.origin.column))
              .origin
            editor.controller.focus(id: editor.fieldID(block, row: below.row, column: below.column))
          } else {
            editor.writeBelowTable(block)
          }
        },
        onFocus: { _ in
          editingCell = index
          // AppKit may focus the clicked text view before asking it for the context menu.
          if let event = NSApp.currentEvent, active, last != nil, selected.contains(span.origin),
            event.type == .rightMouseDown
              || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
          {
            return
          }
          if active, let first, first != span.origin { dragTracker.rememberAnchor(first) }
          select(span.origin)
        }, onLink: onLink,
        onBoundary: { editor.moveCell(block, row: row, column: column, forward: $0) },
        onTab: { editor.moveCell(block, row: row, column: column, forward: $0) },
        contextMenu: { cellMenu(for: span, field: index) },
        onCellPointer: { trackPointer($0, from: span.origin) })
    } else {
      NoteText(
        markdown: markdown, preferences: preferences, font: font, alignment: alignment.text,
        onLink: onLink)
    }
  }

  private func trackPointer(_ event: NSEvent, from origin: TableCell) -> Bool {
    if event.type == .leftMouseUp {
      selectingCells = false
      return false
    }
    guard let editor, !editor.controller.isComposing, draggingDivider == nil, startSize == nil
    else { return false }
    if event.type == .leftMouseDown {
      guard event.modifierFlags.contains(.shift), !event.modifierFlags.contains(.control),
        active, let first
      else { return false }
      let anchor = first == origin ? dragTracker.anchorBeforeFocus ?? first : first
      self.first = anchor
      last = anchor == origin ? nil : origin
      return true
    }
    guard let cell = dragTracker.cell(at: event) else { return selectingCells }
    guard cell != origin || selectingCells else { return false }
    selectingCells = true
    first = origin
    last = cell == origin ? nil : cell
    return true
  }

  private func select(_ index: TableCell) {
    guard let editor, !editor.controller.isComposing else { return }
    editor.focusBlock(block)
    first = index
    last = nil
  }

  private func validateSelection() {
    if let first, first.row >= rowCount || first.column >= columnCount {
      self.first = nil
      editingCell = nil
      last = nil
    }
    if let last, last.row >= rowCount || last.column >= columnCount { self.last = nil }
  }

  private func selection(_ area: TableSpan) -> TableSelection {
    TableSelection(area: area, format: format, rowCount: rowCount, columnCount: columnCount)
  }

  private func rail(_ axis: TableFormat.Axis, widths: [CGFloat], size: CGSize) -> some View {
    TableReorderRail(
      axis: axis, tracker: dragTracker, rowCount: rowCount, widths: widths, format: format,
      viewport: size, tint: preferences.accent,
      canStart: {
        editor?.controller.isComposing == false && !inspector && borderEdit == nil
          && !selectingCells
          && draggingDivider == nil && startSize == nil
      },
      preview: { moving = $0 }, drop: move,
      select: { group in
        guard let editor else { return }
        let start = axis == .row ? TableCell(group.lowerBound, 0) : TableCell(0, group.lowerBound)
        let end =
          axis == .row
          ? TableCell(group.upperBound - 1, columnCount - 1)
          : TableCell(rowCount - 1, group.upperBound - 1)
        editor.focusBlock(block)
        editor.controller.focus(id: editor.fieldID(block, row: start.row, column: start.column))
        first = start
        last = end == start ? nil : end
      })
  }

  private func move(_ drag: TableMovePreview) {
    guard let editor, !editor.controller.isComposing, let boundary = drag.boundary else { return }
    let row = drag.axis == .row
    let current = active ? editingCell : nil
    var focus: TableCell?
    editor.edit(block, title: row ? L("Move Row") : L("Move Column")) { item in
      guard item.table?.rowCount == rowCount, item.table?.columnCount == columnCount,
        item.tableFormat == format,
        let moved = item.moveTable(drag.axis, from: drag.source.lowerBound, before: boundary)
      else { return }
      let priorIndex = current.map { row ? $0.row : $0.column } ?? -1
      let delta = drag.source.contains(priorIndex) ? priorIndex - drag.source.lowerBound : 0
      let index = moved.lowerBound + delta
      let target =
        row ? TableCell(index, current?.column ?? 0) : TableCell(current?.row ?? 0, index)
      focus = item.tableFormat.span(at: target).origin
    }
    if let focus {
      editor.focusBlock(block)
      first = focus
      last = nil
      editingCell = focus
      focusAfterEdit = focus
    }
  }

  private func cellMenu(for span: TableSpan, field: TableCell) -> NSMenu? {
    guard let editor, !editor.controller.isComposing else { return nil }
    let keepSelection = active && first != nil && selected.contains(span.origin)
    let target = selection(keepSelection ? selected : span)
    if !keepSelection {
      editor.focusBlock(block)
      editor.controller.focus(id: editor.fieldID(block, row: field.row, column: field.column))
      first = span.origin
      last = nil
    }
    return target.menu(
      perform: { perform($0, in: target) },
      inspect: { showInspector($0, for: target) })
  }

  private func showInspector(_ scope: TableBorderScope?, for target: TableSelection) {
    guard let editor, !editor.controller.isComposing else { return }
    inspector = scope == nil
    borderEdit = scope.map { TableBorderEdit(target, scope: $0) }
  }

  private func applyBorders(_ edit: TableBorderEdit) -> Bool {
    guard let editor, !editor.controller.isComposing else { return false }
    var applied = false
    editor.edit(block, title: L("Borders")) { applied = edit.apply(to: &$0) }
    if applied { borderEdit = nil }
    return applied
  }

  private func perform(_ command: TableCommand, in target: TableSelection) {
    guard let editor, !editor.controller.isComposing, target.canPerform(command) else { return }
    var focus: TableCell?
    editor.edit(block, title: target.title(command)) { focus = target.apply(command, to: &$0) }
    if let focus {
      first = focus
      last = nil
      editingCell = focus
      focusAfterEdit = focus
    }
  }

  private func apply(_ next: TableFormat, action: String) {
    guard let editor, !editor.controller.isComposing, next != format else { return }
    editor.edit(block, title: action) { $0.setTableFormat(next) }
  }

  private func inspectorButton(_ editor: VisualEditing, width: CGFloat, maximum: CGFloat)
    -> some View
  {
    Button {
      guard !editor.controller.isComposing else { return }
      if !active || first == nil {
        first = TableCell(0, 0)
        last = nil
      }
      editor.focusBlock(block)
      inspector.toggle()
    } label: {
      Image(systemName: "ellipsis").font(.system(size: 12, weight: .semibold))
        .frame(width: 24, height: 24).contentShape(Rectangle())
    }
    .buttonStyle(.plain).foregroundStyle(.secondary)
    .help(L("Edit table")).accessibilityLabel(L("Edit table"))
    .popover(isPresented: $inspector) {
      let target = selection(selected)
      TableInspector(
        selection: target,
        shownWidth: width, maximumWidth: columnCount > 5 ? 6000 : maximum,
        textWidth: measure?.column ?? containerWidth, placement: placement,
        alignment: align(selected.origin.column),
        tint: preferences.tint, update: { apply($0, action: L("Cell Format")) },
        place: { choice in editor.edit(block, title: L("Change Position")) { $0.place(choice) } },
        align: { choice in
          editor.edit(block, title: L("Align Column")) {
            $0.alignColumn(selected.origin.column, choice)
          }
        },
        perform: { perform($0, in: target) },
        editBorders: { showInspector($0, for: target) })
    }
  }

  private func divider(_ index: Int, widths: [CGFloat]) -> some View {
    MediaResizeHandle { delta in
      guard editor?.controller.isComposing == false else { return }
      if startWidths == nil {
        startWidths = widths
        draggingDivider = index
      }
      var next = format
      next.columnWeights = TableGeometry.resized(
        startWidths ?? widths, divider: index, delta: delta.width
      ).map { Double(($0 * 10).rounded()) / 10 }
      draft = next
    } ended: {
      if let draft { apply(draft, action: L("Resize Column")) }
      startWidths = nil
      draggingDivider = nil
      draft = nil
    }
    .frame(width: 10)
    .background {
      if draggingDivider == index { Rectangle().fill(preferences.tint).frame(width: 2) }
    }
    .offset(x: 5).pointerStyle(.columnResize)
    .help(L("Resize Column")).accessibilityLabel(L("Resize Column"))
  }

  private func sizeHandle(width: CGFloat, maximum: CGFloat) -> some View {
    let leading = placement == .right
    return MediaResizeHandle { delta in
      guard editor?.controller.isComposing == false else { return }
      let start = startSize ?? CGSize(width: width, height: format.rowHeight ?? 37)
      startSize = start
      var active =
        guides
        ?? ResizeGuides(
          measure: measure ?? NoteMeasure(column: maximum, pane: maximum), placement: placement,
          minimum: CGFloat(columnCount * 60), maximum: columnCount > 5 ? 6000 : min(6000, maximum),
          peers: editor?.nearbyWidths(for: block) ?? [])
      let proposed = active.width(
        from: start.width, drag: delta.width, leading: leading,
        bypass: NSEvent.modifierFlags.contains(.option))
      guides = active
      let height = start.height + delta.height / CGFloat(max(1, rowCount))
      var next = format
      if abs(delta.width) > 2 {
        next.width = proposed.rounded()
      }
      if abs(delta.height) > 3 { next.rowHeight = min(200, max(37, height.rounded())) }
      draft = next
    } ended: {
      if let draft { apply(draft, action: L("Resize Table")) }
      guides = nil
      startSize = nil
      draft = nil
    }
    .frame(width: 24, height: 24)
    .background {
      Image(
        systemName: leading
          ? "arrow.up.right.and.arrow.down.left" : "arrow.up.left.and.arrow.down.right"
      )
      .font(.system(size: 10, weight: .bold))
      .foregroundStyle(preferences.tint)
      .frame(width: 18, height: 18).background(.regularMaterial, in: Circle())
      .opacity(hovered || active || startSize != nil ? 1 : 0)
    }
    .offset(x: leading ? -8 : 6, y: leading ? 12 : 6)
    .help(L("Resize Table")).accessibilityLabel(L("Resize Table"))
  }
}

private struct TableCellBounds: PreferenceKey {
  static let defaultValue: [Anchor<CGRect>] = []
  static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) {
    value.append(contentsOf: nextValue())
  }
}
