import AppKit
import FolioCore
import FolioSheets
import FolioStrings
import Observation

@MainActor @Observable final class SpreadsheetSession {
  let vault: Vault
  let path: String
  let initialSummary: NoteSummary
  let id = UUID().uuidString
  let undo = UndoManager()
  private(set) var modified: Date
  private(set) var revision = 0
  private(set) var dirty = false
  private(set) var saving = false
  private(set) var issue: String?
  private(set) var values: [CellAddress: SheetValue]
  private(set) var selection = CellAddress(row: 0, column: 0)
  private(set) var anchor = CellAddress(row: 0, column: 0)
  private(set) var activeSheet = 0
  private(set) var selectedAxis: SheetAxis?
  var selectedDrawingID: UUID? {
    didSet { grid?.needsDisplay = true }
  }
  var drawingEditor: SheetDrawing?
  var showingFormat = false
  var gridFocus = 0
  @ObservationIgnored weak var grid: SheetGridDocument? {
    didSet { formulaField?.delegate = grid }
  }
  @ObservationIgnored weak var formulaField: SheetCellField? {
    didSet { formulaField?.delegate = grid }
  }
  /// False when the arrow keys should stay with the list the workbook was opened from.
  @ObservationIgnored var focusesOnOpen = true
  var formula: String
  var notice: String?
  @ObservationIgnored var didSave: (String) -> Void = { _ in }
  @ObservationIgnored private var book: Workbook
  private struct SheetPosition {
    let selection: CellAddress
    let anchor: CellAddress
    let axis: SheetAxis?
    let origin: NSPoint?
  }
  @ObservationIgnored private var positions: [UUID: SheetPosition] = [:]
  @ObservationIgnored private var sheetStructureAllowed: Bool
  @ObservationIgnored private var version: String
  @ObservationIgnored private var savedVersion: String?
  @ObservationIgnored private var pending: Task<Void, Never>?
  @ObservationIgnored private var inFlight: Task<Bool, Never>?
  @ObservationIgnored private var calculation: Task<Void, Never>?
  @ObservationIgnored private var calculationID = 0

  var sheet: Worksheet {
    _ = revision
    return book.sheets[activeSheet]
  }
  var sheetNames: [String] {
    _ = revision
    return book.sheets.map(\.name)
  }
  var supportsFormatting: Bool {
    _ = revision
    return book.usesFolioStyles
  }
  var supportsSheetStructure: Bool { sheetStructureAllowed }
  var pendingInput: Bool { !formula.utf8.elementsEqual((sheet.cells[selection] ?? "").utf8) }
  var selectionLabel: String {
    switch selectedAxis {
    case .rows: "\(topLeft.row + 1):\(bottomRight.row + 1)"
    case .columns:
      "\(CellAddress.columnLabel(topLeft.column)):\(CellAddress.columnLabel(bottomRight.column))"
    case nil: anchor == selection ? selection.description : "\(topLeft):\(bottomRight)"
    }
  }

  var topLeft: CellAddress {
    CellAddress(row: min(selection.row, anchor.row), column: min(selection.column, anchor.column))
  }
  var bottomRight: CellAddress {
    CellAddress(row: max(selection.row, anchor.row), column: max(selection.column, anchor.column))
  }

  init(
    vault: Vault, file: WorkbookFile, book: Workbook,
    initialValues: [CellAddress: SheetValue]? = nil
  ) {
    self.vault = vault
    self.book = book
    sheetStructureAllowed = book.hasEditableSheetStructure
    path = file.path
    initialSummary = NoteSummary(
      path: file.path, title: file.path.noteStem,
      preview: L("Excel workbook"), modified: file.modified, created: file.created,
      fileSize: file.bytes.count)
    modified = file.modified
    version = file.version
    formula = book.sheets[0].cells[CellAddress(row: 0, column: 0)] ?? ""
    values = initialValues ?? SheetCalculator.calculate(book.sheets[0].cells)
    undo.groupsByEvent = false
    undo.levelsOfUndo = 60
  }

  static func create(vault: Vault, path: String) async throws -> SpreadsheetSession {
    let book = Workbook()
    let file = try await Task.detached(priority: .userInitiated) {
      try vault.createWorkbook(path, bytes: XLSXCodec.encode(book))
    }.value
    return SpreadsheetSession(vault: vault, file: file, book: book)
  }

  static func open(vault: Vault, path: String) async throws -> SpreadsheetSession {
    let (file, book, initial) = try await Task.detached(priority: .userInitiated) {
      let file = try vault.readWorkbook(path)
      let book = try XLSXCodec.decode(file.bytes)
      return (file, book, SheetCalculator.calculate(book.sheets[0].cells))
    }.value
    return SpreadsheetSession(vault: vault, file: file, book: book, initialValues: initial)
  }

  func select(_ target: CellAddress, extending: Bool = false) {
    guard commitFormula() else { return }
    let next = CellAddress(
      row: min(max(target.row, 0), CellAddress.rowCount - 1),
      column: min(max(target.column, 0), CellAddress.columnCount - 1))
    selectedAxis = nil
    selectedDrawingID = nil
    selection = next
    if !extending { anchor = next }
    cancelFormula()
  }

  @discardableResult
  func commitFormula() -> Bool {
    guard pendingInput else { return true }
    guard grid?.activeText?.hasMarkedText() != true else { return false }
    guard formula.utf16.count <= 32_767 else {
      notice = L("A cell holds up to 32,767 characters.")
      return false
    }
    guard !FormulaReferences.isIncomplete(formula) else {
      notice = L("Finish the formula or press Esc to cancel.")
      return false
    }
    apply(Edit(inputs: [selection: formula]), name: L("Cell Entry"))
    return true
  }

  func cancelFormula() {
    formula = sheet.cells[selection] ?? ""
  }

  func useSheet(_ index: Int) {
    guard book.sheets.indices.contains(index) else { return }
    guard commitFormula() else { return }
    activateSheet(index, leaving: sheet.id)
  }

  var scrollOrigin: NSPoint? { positions[sheet.id]?.origin }

  private func activateSheet(_ index: Int, leaving previousID: UUID) {
    if positions.count >= 256 {
      let existing = Set(book.sheets.map(\.id))
      positions = positions.filter { existing.contains($0.key) }
    }
    positions[previousID] = SheetPosition(
      selection: selection, anchor: anchor, axis: selectedAxis,
      origin: grid?.enclosingScrollView?.contentView.bounds.origin)
    activeSheet = index
    let position = positions[sheet.id]
    selectedAxis = position?.axis
    selectedDrawingID = nil
    drawingEditor = nil
    selection = position?.selection ?? CellAddress(row: 0, column: 0)
    anchor = position?.anchor ?? selection
    cancelFormula()
    recalculate()
    gridFocus += 1
  }

  func addSheet() {
    guard supportsSheetStructure, book.sheets.count < 256, commitFormula() else { return }
    var number = book.sheets.count + 1
    while !isAvailable("Sheet\(number)") { number += 1 }
    insertSheet(
      Worksheet(name: "Sheet\(number)"), at: book.sheets.count,
      selecting: book.sheets.count, action: L("Add worksheet"))
  }

  private func isAvailable(_ name: String) -> Bool {
    !book.sheets.contains { $0.name.caseInsensitiveCompare(name) == .orderedSame }
  }

  func duplicateSheet(_ index: Int) {
    guard supportsSheetStructure, book.sheets.indices.contains(index),
      book.sheets.count < 256, commitFormula(), book.canEditSheetStructure
    else { return }
    let source = book.sheets[index]
    var number = 2
    var name: String
    repeat {
      let suffix = " (\(number))"
      var stem = source.name
      while stem.utf16.count + suffix.utf16.count > 31 { stem.removeLast() }
      name = stem + suffix
      number += 1
    } while !isAvailable(name)
    var copy = Worksheet(name: name, cells: source.cells)
    copy.styles = source.styles
    copy.columnWidths = source.columnWidths
    copy.rowHeights = source.rowHeights
    copy.drawings = source.drawings.map { $0.duplicate(offset: 0) }
    insertSheet(copy, at: index + 1, selecting: index + 1, action: L("Duplicate"))
  }

  func deleteSheet(_ index: Int) {
    guard supportsSheetStructure, book.sheets.indices.contains(index),
      book.sheets.count > 1, commitFormula()
    else { return }
    let next =
      activeSheet == index
      ? min(index, book.sheets.count - 2)
      : activeSheet - (index < activeSheet ? 1 : 0)
    removeSheet(at: index, selecting: next, action: L("Delete"))
  }

  private func insertSheet(
    _ item: Worksheet, at index: Int, selecting next: Int, action: String
  ) {
    let previous = activeSheet
    let current = sheet.id
    guard book.restoreSheet(item, at: index) else {
      notice = L("This part of the Excel file cannot be changed safely.")
      return
    }
    if book.sheets[next].id == current {
      activeSheet = next
    } else {
      activateSheet(next, leaving: current)
    }
    registerUndo(action) { $0.removeSheet(at: index, selecting: previous, action: action) }
    changed()
  }

  private func removeSheet(at index: Int, selecting next: Int, action: String) {
    let previous = activeSheet
    let current = sheet.id
    guard let removed = book.removeSheet(at: index) else {
      notice = L("This part of the Excel file cannot be changed safely.")
      return
    }
    if book.sheets[next].id == current {
      activeSheet = next
    } else {
      activateSheet(next, leaving: current)
    }
    registerUndo(action) { $0.insertSheet(removed, at: index, selecting: previous, action: action) }
    changed()
  }

  func canRenameSheet(_ index: Int, to name: String) -> Bool {
    book.sheets.indices.contains(index) && XLSXCodec.validNewSheetName(name)
      && !book.sheets.enumerated().contains {
        $0.offset != index && $0.element.name.caseInsensitiveCompare(name) == .orderedSame
      }
  }

  @discardableResult
  func renameSheet(_ index: Int, to name: String) -> Bool {
    guard supportsSheetStructure, canRenameSheet(index, to: name), commitFormula(),
      book.canEditSheetStructure
    else { return false }
    setSheetName(index, to: name)
    return true
  }

  private func setSheetName(_ index: Int, to name: String) {
    let previous = book.sheets[index].name
    guard previous != name else { return }
    book.sheets[index].name = name
    registerUndo(L("Rename")) { $0.setSheetName(index, to: previous) }
    changed()
  }

  @discardableResult
  func moveSheet(from source: Int, to destination: Int) -> Bool {
    guard supportsSheetStructure, book.sheets.indices.contains(source),
      book.sheets.indices.contains(destination), commitFormula(), book.canEditSheetStructure
    else { return false }
    guard source != destination else { return true }
    let moved = book.sheets.remove(at: source)
    book.sheets.insert(moved, at: destination)
    if activeSheet == source {
      activeSheet = destination
    } else if source < activeSheet && activeSheet <= destination {
      activeSheet -= 1
    } else if destination <= activeSheet && activeSheet < source {
      activeSheet += 1
    }
    registerUndo(L("Move")) { _ = $0.moveSheet(from: destination, to: source) }
    changed()
    return true
  }

  func format(at address: CellAddress) -> SheetFormat {
    guard supportsFormatting else { return SheetFormat() }
    return book.format(for: sheet.styles[address] ?? 0)
  }

  func display(at address: CellAddress) -> String {
    format(at: address).display(values[address] ?? .blank)
  }

  func move(rows: Int = 0, columns: Int = 0, extending: Bool = false) {
    select(
      CellAddress(row: selection.row + rows, column: selection.column + columns),
      extending: extending)
  }

  func go(to label: String) -> Bool {
    guard let (first, last) = CellAddress.endpoints(label), commitFormula() else { return false }
    select(first)
    if first != last { select(last, extending: true) }
    return true
  }

  func selectUsedRange() {
    let last = lastUsedCell
    select(CellAddress(row: 0, column: 0))
    select(last, extending: true)
  }

  func selectedIndices(_ axis: SheetAxis) -> ClosedRange<Int> {
    axis == .rows ? topLeft.row...bottomRight.row : topLeft.column...bottomRight.column
  }

  func selectHeader(_ axis: SheetAxis, index: Int, extending: Bool = false) {
    let limit = axis == .rows ? CellAddress.rowCount : CellAddress.columnCount
    guard (0..<limit).contains(index) else { return }
    guard commitFormula() else { return }
    selectedDrawingID = nil
    let start = extending ? (axis == .rows ? anchor.row : anchor.column) : index
    let used = lastUsedCell
    if axis == .rows {
      anchor = CellAddress(row: start, column: used.column)
      selection = CellAddress(row: index, column: 0)
    } else {
      anchor = CellAddress(row: used.row, column: start)
      selection = CellAddress(row: 0, column: index)
    }
    selectedAxis = axis
    cancelFormula()
  }

  var lastUsedCell: CellAddress {
    let current = sheet
    var row = 0
    var column = 0
    for address in current.cells.keys {
      row = max(row, address.row)
      column = max(column, address.column)
    }
    for address in current.styles.keys {
      row = max(row, address.row)
      column = max(column, address.column)
    }
    return CellAddress(row: row, column: column)
  }

  func containsSelection(_ address: CellAddress) -> Bool {
    (selectedAxis == .columns || selectedIndices(.rows).contains(address.row))
      && (selectedAxis == .rows || selectedIndices(.columns).contains(address.column))
  }

  func changeSelection(_ axis: SheetAxis, inserting: Bool, after: Bool = false) {
    guard commitFormula() else { return }
    let indices = selectedIndices(axis)
    let index = inserting && after ? indices.upperBound + 1 : indices.lowerBound
    do {
      guard supportsSheetStructure, book.canEditSheetStructure else {
        throw XLSXError.unsupportedEdit
      }
      var replacement = sheet
      try replacement.change(axis, at: index, count: indices.count, inserting: inserting)
      let name =
        axis == .rows
        ? (inserting ? (after ? L("Add Row Below") : L("Add Row Above")) : L("Delete Row"))
        : (inserting
          ? (after ? L("Add Column to the Right") : L("Add Column to the Left"))
          : L("Delete Column"))
      replaceSheet(replacement, name: name)
      selectHeader(axis, index: index)
      if inserting && indices.count > 1 {
        selectHeader(axis, index: index + indices.count - 1, extending: true)
      }
    } catch SheetStructureError.chartSource {
      notice = L("Delete the chart or change its data range first.")
    } catch {
      notice = L("This part of the Excel file cannot be changed safely.")
    }
  }

  private func replaceSheet(_ next: Worksheet, name: String) {
    guard let index = book.sheets.firstIndex(where: { $0.id == next.id }) else { return }
    if activeSheet != index { useSheet(index) }
    let original = book.sheets[index]
    book.sheets[index] = next
    registerUndo(name) { $0.replaceSheet(original, name: name) }
    changed()
    cancelFormula()
    recalculate()
  }

  func resizeRow(_ index: Int, height: Double) {
    guard supportsFormatting, (0..<CellAddress.rowCount).contains(index), height.isFinite else {
      return
    }
    guard commitFormula() else { return }
    let range =
      selectedAxis == .rows && selectedIndices(.rows).contains(index)
      ? selectedIndices(.rows) : index...index
    guard range.count <= 100_000 else {
      notice = L("You can edit up to 100,000 cells at a time.")
      return
    }
    let value = min(400, max(16, height))
    apply(
      Edit(heights: Dictionary(uniqueKeysWithValues: range.map { ($0, value) })),
      name: L("Row Height"))
  }

  func resetSize(_ axis: SheetAxis) {
    guard supportsFormatting else { return }
    guard commitFormula() else { return }
    let selected = selectedIndices(axis)
    let sizes = axis == .rows ? sheet.rowHeights : sheet.columnWidths
    let reset = sizes.filter { selected.contains($0.key) }.mapValues { _ in 0.0 }
    if axis == .rows {
      apply(Edit(heights: reset), name: L("Row Height"))
    } else {
      apply(Edit(widths: reset), name: L("Column Width"))
    }
  }

  func resizeColumns(_ widths: [Int: Double]) {
    guard widths.keys.allSatisfy({ (0..<CellAddress.columnCount).contains($0) }),
      widths.values.allSatisfy(\.isFinite)
    else { return }
    guard commitFormula() else { return }
    apply(Edit(widths: widths.mapValues { min(255, max(2, $0)) }), name: L("Column Width"))
  }

  var selectedDrawing: SheetDrawing? {
    guard let selectedDrawingID else { return nil }
    return sheet.drawings.first { $0.id == selectedDrawingID }
  }

  var supportsDrawings: Bool { supportsFormatting && !sheet.hasForeignDrawing }

  func editDrawing(_ id: UUID) {
    guard let item = sheet.drawings.first(where: { $0.id == id }) else { return }
    selectedDrawingID = id
    drawingEditor = item
  }

  func updateDrawing(_ item: SheetDrawing) {
    guard item.isValid, supportsDrawings else {
      notice = L("This part of the Excel file cannot be changed safely.")
      return
    }
    guard commitFormula() else { return }
    var drawings = sheet.drawings
    if let index = drawings.firstIndex(where: { $0.id == item.id }) {
      drawings[index] = item
    } else {
      drawings.append(item)
    }
    apply(Edit(drawings: drawings), name: item.title)
    selectedDrawingID = item.id
    grid?.needsDisplay = true
  }

  func removeDrawing() {
    guard let id = selectedDrawingID, supportsDrawings else { return }
    apply(Edit(drawings: sheet.drawings.filter { $0.id != id }), name: L("Delete"))
    selectedDrawingID = nil
  }

  func reorderDrawing(toFront: Bool) {
    guard let drawing = selectedDrawing, supportsDrawings else { return }
    var drawings = sheet.drawings.filter { $0.id != drawing.id }
    drawings.insert(drawing, at: toFront ? drawings.endIndex : drawings.startIndex)
    apply(Edit(drawings: drawings), name: toFront ? L("Bring to Front") : L("Send to Back"))
  }

  func duplicateDrawing() {
    guard let item = selectedDrawing else { return }
    updateDrawing(item.duplicate())
    focusObject()
  }

  // A mixed range follows the active cell, so one press never leaves it mixed.
  func toggleBold() {
    let bold = !format(at: selection).bold
    setFormat { $0.bold = bold }
  }

  func toggleItalic() {
    let italic = !format(at: selection).italic
    setFormat { $0.italic = italic }
  }

  func toggleNumber(_ number: SheetFormat.Number) {
    let next = format(at: selection).number == number ? .automatic : number
    setFormat { $0.number = next }
  }

  private func canUseRange() -> Bool {
    if (bottomRight.row - topLeft.row + 1) * (bottomRight.column - topLeft.column + 1) > 100_000 {
      notice = L("You can edit up to 100,000 cells at a time.")
      return false
    }
    return true
  }

  private func forSelection(_ body: (CellAddress) -> Void) {
    for row in topLeft.row...bottomRight.row {
      for column in topLeft.column...bottomRight.column {
        body(CellAddress(row: row, column: column))
      }
    }
  }

  func setFormat(_ change: (inout SheetFormat) -> Void) {
    formatRange { style, _ in change(&style) }
  }

  @discardableResult
  func formatRange(_ change: (inout SheetFormat, CellAddress) -> Void) -> Bool {
    guard supportsFormatting, canUseRange(), grid?.activeText?.hasMarkedText() != true,
      commitFormula()
    else { return false }
    var edit = Edit()
    forSelection { address in
      var style = format(at: address)
      change(&style, address)
      edit.styles[address] = book.styleIndex(for: style)
    }
    apply(edit, name: L("Cell Format"))
    return true
  }

  func resizeColumn(_ index: Int, width: Double) {
    guard (0..<CellAddress.columnCount).contains(index), width.isFinite else { return }
    let columns =
      selectedAxis == .columns && selectedIndices(.columns).contains(index)
      ? selectedIndices(.columns) : index...index
    resizeColumns(Dictionary(uniqueKeysWithValues: columns.map { ($0, width) }))
  }

  func fill(to target: CellAddress) {
    guard target.isValid, selectedAxis == nil, !containsSelection(target), canUseRange() else {
      return
    }
    let first = topLeft
    let last = bottomRight
    let vertical = (first.column...last.column).contains(target.column)
    guard vertical || (first.row...last.row).contains(target.row) else { return }
    let start = CellAddress(
      row: min(first.row, target.row), column: min(first.column, target.column))
    let end = CellAddress(row: max(last.row, target.row), column: max(last.column, target.column))
    guard (end.row - start.row + 1) * (end.column - start.column + 1) <= 100_000 else {
      notice = L("You can edit up to 100,000 cells at a time.")
      return
    }
    guard commitFormula() else { return }
    var edit = Edit()
    let rows = last.row - first.row + 1
    let columns = last.column - first.column + 1
    let length = vertical ? rows : columns
    var series: [Int: SheetFillSeries] = [:]
    if length > 1 {
      for track in vertical ? first.column...last.column : first.row...last.row {
        series[track] = SheetFillSeries(length: length) { offset in
          let address =
            vertical
            ? CellAddress(row: first.row + offset, column: track)
            : CellAddress(row: track, column: first.column + offset)
          return sheet.cells[address]
        }
      }
    }
    for row in start.row...end.row {
      for column in start.column...end.column {
        let address = CellAddress(row: row, column: column)
        guard !containsSelection(address) else { continue }
        let original = CellAddress(
          row: first.row + ((row - first.row) % rows + rows) % rows,
          column: first.column + ((column - first.column) % columns + columns) % columns)
        let offset = vertical ? row - first.row : column - first.column
        let next = series[vertical ? column : row]?.value(at: offset)
        guard
          let input = next
            ?? FormulaReferences.translated(
              sheet.cells[original] ?? "", rows: row - original.row,
              columns: column - original.column
            )
        else {
          notice = L("This part of the Excel file cannot be changed safely.")
          return
        }
        guard input.utf16.count <= 32_767 else {
          notice = L("A cell holds up to 32,767 characters.")
          return
        }
        edit.inputs[address] = input
        if supportsFormatting { edit.styles[address] = sheet.styles[original] ?? 0 }
      }
    }
    apply(edit, name: L("Cell Entry"))
    select(start)
    select(end, extending: true)
  }

  func autoSum() {
    guard selectedAxis == nil, selectedDrawingID == nil, grid?.activeText == nil else { return }
    let first = topLeft
    let last = bottomRight
    func numeric(_ row: Int, _ column: Int) -> Bool {
      if case .number = values[CellAddress(row: row, column: column)] { return true }
      return false
    }
    if first != last {
      guard canUseRange() else { return }
      let horizontal = first.row == last.row
      let leading = horizontal ? first.row : first.column
      let trailing = horizontal ? last.row : last.column
      var edit = Edit()
      for index in leading...trailing {
        let begin = horizontal ? first : CellAddress(row: first.row, column: index)
        var end = horizontal ? last : CellAddress(row: last.row, column: index)
        var sum = end
        if sheet.cells[end] == nil {
          end = CellAddress(
            row: end.row - (horizontal ? 0 : 1), column: end.column - (horizontal ? 1 : 0))
        } else {
          sum = CellAddress(
            row: end.row + (horizontal ? 0 : 1), column: end.column + (horizontal ? 1 : 0))
        }
        guard sum.isValid, sheet.cells[sum] == nil else {
          NSSound.beep()
          return
        }
        let hasNumbers =
          horizontal
          ? (begin.column...end.column).contains(where: { numeric(begin.row, $0) })
          : (begin.row...end.row).contains(where: { numeric($0, begin.column) })
        if hasNumbers { edit.inputs[sum] = "=SUM(\(begin):\(end))" }
      }
      guard !edit.inputs.isEmpty else {
        NSSound.beep()
        return
      }
      apply(edit, name: L("AutoSum"))
      cancelFormula()
      return
    }
    guard let grid else { return }
    var range = ""
    if numeric(first.row - 1, first.column) {
      var row = first.row - 1
      while row > 0 && numeric(row - 1, first.column) { row -= 1 }
      range =
        "\(CellAddress(row: row, column: first.column)):\(CellAddress(row: first.row - 1, column: first.column))"
    } else if numeric(first.row, first.column - 1) {
      var column = first.column - 1
      while column > 0 && numeric(first.row, column - 1) { column -= 1 }
      range =
        "\(CellAddress(row: first.row, column: column)):\(CellAddress(row: first.row, column: first.column - 1))"
    }
    grid.beginEditing(replace: true)
    if let editor = grid.activeText {
      editor.insertText("=SUM(\(range))", replacementRange: editor.selectedRange())
      editor.setSelectedRange(NSRange(location: 5, length: range.utf16.count))
    }
  }

  func clearSelection() {
    var edit = Edit()
    if selectedAxis != nil {
      for address in sheet.cells.keys where containsSelection(address) { edit.inputs[address] = "" }
      guard edit.inputs.count <= 100_000 else {
        notice = L("You can edit up to 100,000 cells at a time.")
        return
      }
    } else {
      guard canUseRange() else { return }
      forSelection { edit.inputs[$0] = "" }
    }
    apply(edit, name: L("Clear Contents"))
    cancelFormula()
  }

  func copySelection() -> String {
    guard canUseRange() else { return "" }
    return (topLeft.row...bottomRight.row).map { row in
      (topLeft.column...bottomRight.column).map { col in
        sheet.cells[CellAddress(row: row, column: col)] ?? ""
      }.joined(separator: "\t")
    }.joined(separator: "\n")
  }

  @discardableResult
  func copy(to pasteboard: NSPasteboard, cut: Bool = false) -> Bool {
    if let item = selectedDrawing {
      guard let bytes = try? PropertyListEncoder().encode(item) else { return false }
      pasteboard.clearContents()
      guard pasteboard.setData(bytes, forType: SheetClipboard.drawingType) else { return false }
      if case .image(let png) = item.content { pasteboard.setData(png, forType: .png) }
      if cut { removeDrawing() }
      return true
    }
    guard canUseRange() else { return false }
    guard commitFormula() else { return false }
    let origin = topLeft
    let rows = bottomRight.row - origin.row + 1
    let columns = bottomRight.column - origin.column + 1
    var cells: [SheetClipboard.Cell] = []
    var formats: [SheetFormat] = []
    var formatIndexes: [SheetFormat: Int] = [:]
    var textSize = rows * columns - 1
    cells.reserveCapacity(rows * columns)
    forSelection { address in
      let input = sheet.cells[address] ?? ""
      textSize += input.utf8.count
      guard textSize <= SheetClipboard.maximumBytes else { return }
      var formatIndex: Int?
      if supportsFormatting {
        let format = format(at: address)
        if format != SheetFormat() {
          if let existing = formatIndexes[format] {
            formatIndex = existing
          } else {
            formatIndex = formats.count
            formatIndexes[format] = formats.count
            formats.append(format)
          }
        }
      }
      cells.append(
        SheetClipboard.Cell(
          row: address.row - origin.row, column: address.column - origin.column,
          input: input, formatIndex: formatIndex))
    }
    guard textSize <= SheetClipboard.maximumBytes else {
      notice = L("You can paste up to 8 MiB at a time.")
      return false
    }
    let text = copySelection()
    let content = SheetClipboard(
      row: origin.row, column: origin.column, rows: rows, columns: columns, cut: cut,
      formats: supportsFormatting ? formats : nil, cells: cells)
    guard let encoded = try? JSONEncoder().encode(content),
      encoded.count <= SheetClipboard.maximumBytes
    else {
      notice = L("You can paste up to 8 MiB at a time.")
      return false
    }
    pasteboard.clearContents()
    guard pasteboard.setString(text, forType: .string),
      pasteboard.setData(encoded, forType: SheetClipboard.type)
    else { return false }
    if cut {
      var edit = Edit()
      forSelection { address in
        edit.inputs[address] = ""
        if supportsFormatting { edit.styles[address] = 0 }
      }
      apply(edit, name: L("Clear Contents"))
      cancelFormula()
    }
    return true
  }

  @discardableResult
  func paste(from pasteboard: NSPasteboard) -> Bool {
    if supportsDrawings, let bytes = pasteboard.data(forType: SheetClipboard.drawingType),
      bytes.count <= 13 * 1024 * 1024,
      let item = try? PropertyListDecoder().decode(SheetDrawing.self, from: bytes), item.isValid
    {
      var placed = item.duplicate()
      if selectedDrawing == nil, let grid {
        placed.frame.origin = grid.metrics.cellRect(selection).origin
      }
      guard placed.isValid, commitFormula() else { return false }
      updateDrawing(placed)
      focusObject()
      return true
    }
    if let data = pasteboard.data(forType: SheetClipboard.type),
      data.count <= SheetClipboard.maximumBytes,
      let content = try? JSONDecoder().decode(SheetClipboard.self, from: data), content.isValid
    {
      return paste(content)
    }
    guard let text = pasteboard.string(forType: .string) else { return false }
    return paste(text)
  }

  private func paste(_ content: SheetClipboard) -> Bool {
    let origin = topLeft
    guard content.rows <= CellAddress.rowCount - origin.row,
      content.columns <= CellAddress.columnCount - origin.column
    else {
      notice = L("The pasted content is too large for the sheet or a cell.")
      return false
    }
    var edit = Edit()
    for cell in content.cells {
      let address = CellAddress(row: origin.row + cell.row, column: origin.column + cell.column)
      let input =
        content.cut
        ? cell.input
        : FormulaReferences.translated(
          cell.input, rows: origin.row - content.row, columns: origin.column - content.column)
      guard let input, !FormulaReferences.isIncomplete(input) else {
        notice = L("This part of the Excel file cannot be changed safely.")
        return false
      }
      guard input.utf16.count <= 32_767 else {
        notice = L("The pasted content is too large for the sheet or a cell.")
        return false
      }
      edit.inputs[address] = input
    }
    if supportsFormatting, let formats = content.formats {
      let styles = formats.map { book.styleIndex(for: $0) }
      for cell in content.cells {
        let address = CellAddress(row: origin.row + cell.row, column: origin.column + cell.column)
        edit.styles[address] = cell.formatIndex.map { styles[$0] } ?? 0
      }
    }
    selectedDrawingID = nil
    apply(edit, name: L("Paste"))
    cancelFormula()
    return true
  }

  @discardableResult
  func paste(_ text: String) -> Bool {
    guard text.utf8.count <= SheetClipboard.maximumBytes else {
      notice = L("You can paste up to 8 MiB at a time.")
      return false
    }
    var lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    if lines.count > 1, lines.last?.isEmpty == true { lines.removeLast() }
    let origin = topLeft
    var edit = Edit()
    for (r, line) in lines.enumerated() {
      for (c, field) in line.split(separator: "\t", omittingEmptySubsequences: false).enumerated() {
        let address = CellAddress(row: origin.row + r, column: origin.column + c)
        guard address.isValid, field.utf16.count <= 32_767,
          edit.inputs.count < SheetClipboard.maximumCells
        else {
          notice = L("The pasted content is too large for the sheet or a cell.")
          return false
        }
        let input = String(field)
        guard !FormulaReferences.isIncomplete(input) else {
          notice = L("Finish the formula or press Esc to cancel.")
          return false
        }
        edit.inputs[address] = input
      }
    }
    selectedDrawingID = nil
    apply(edit, name: L("Paste"))
    cancelFormula()
    return true
  }

  private struct Edit: Sendable {
    var inputs: [CellAddress: String] = [:]
    var styles: [CellAddress: Int] = [:]
    var widths: [Int: Double] = [:]
    var heights: [Int: Double] = [:]
    var drawings: [SheetDrawing]?
  }

  private func apply(_ edit: Edit, name: String) {
    let index = activeSheet
    var previous = Edit()
    for (address, input) in edit.inputs {
      let old = book.sheets[index].cells[address] ?? ""
      if old.utf8.elementsEqual(input.utf8) { continue }
      previous.inputs[address] = old
      book.sheets[index].cells[address] = input.isEmpty ? nil : input
    }
    for (address, style) in edit.styles {
      let old = book.sheets[index].styles[address] ?? 0
      if old == style { continue }
      previous.styles[address] = old
      book.sheets[index].styles[address] = style == 0 ? nil : style
    }
    for (column, width) in edit.widths {
      let old = book.sheets[index].columnWidths[column] ?? 0
      if old == width { continue }
      previous.widths[column] = old
      book.sheets[index].columnWidths[column] = width == 0 ? nil : width
    }
    for (row, height) in edit.heights {
      let old = book.sheets[index].rowHeights[row] ?? 0
      if old == height { continue }
      previous.heights[row] = old
      book.sheets[index].rowHeights[row] = height == 0 ? nil : height
    }
    if let drawings = edit.drawings, drawings != book.sheets[index].drawings {
      previous.drawings = book.sheets[index].drawings
      book.sheets[index].drawings = drawings
      if selectedDrawing == nil { selectedDrawingID = nil }
    }
    guard
      !previous.inputs.isEmpty || !previous.styles.isEmpty || !previous.widths.isEmpty
        || !previous.heights.isEmpty || previous.drawings != nil
    else { return }
    registerUndo(name) { [previous] target in
      if target.activeSheet != index { target.useSheet(index) }
      target.apply(previous, name: name)
      target.cancelFormula()
    }
    changed()
    if !previous.inputs.isEmpty { recalculate() }
  }

  private func registerUndo(
    _ name: String, action: @escaping @MainActor @Sendable (SpreadsheetSession) -> Void
  ) {
    let startGroup = !undo.isUndoing && !undo.isRedoing
    if startGroup { undo.beginUndoGrouping() }
    undo.registerUndo(withTarget: self) { target in
      MainActor.assumeIsolated { action(target) }
    }
    undo.setActionName(name)
    if startGroup { undo.endUndoGrouping() }
  }

  private func recalculate() {
    calculation?.cancel()
    calculationID += 1
    let id = calculationID
    let inputs = sheet.cells
    if inputs.count <= 256
      && !inputs.values.contains(where: { $0.hasPrefix("=") && $0.contains(":") && $0.count > 18 })
    {
      values = SheetCalculator.calculate(inputs)
      return
    }
    values = [:]
    calculation = Task { [weak self] in
      let computed = await Task.detached(priority: .userInitiated) {
        SheetCalculator.calculate(inputs)
      }.value
      guard !Task.isCancelled, let self, self.calculationID == id else { return }
      values = computed
    }
  }

  private func changed() {
    revision += 1
    dirty = true
    pending?.cancel()
    pending = Task { [weak self] in
      do { try await Task.sleep(for: .milliseconds(750)) } catch { return }
      _ = await self?.saveChanges()
    }
  }

  func flush() async -> Bool {
    guard commitFormula() else { return false }
    return await saveChanges()
  }

  private func saveChanges() async -> Bool {
    pending?.cancel()
    if let inFlight, !(await inFlight.value) { return false }
    while dirty {
      if let inFlight {
        guard await inFlight.value else { return false }
        continue
      }
      let snapshot = book
      let expected = version
      let continuing = savedVersion == version
      let start = revision
      saving = true
      let operation = Task { @MainActor [self, path, vault] in
        defer {
          saving = false
          inFlight = nil
        }
        do {
          let saved = try await Task.detached(priority: .userInitiated) {
            let data = try XLSXCodec.encode(snapshot)
            let lock = try vault.acquireEditLock(path)
            return try withExtendedLifetime(lock) {
              try vault.saveWorkbook(
                path, bytes: data, expectedVersion: expected, continuing: continuing)
            }
          }.value
          version = saved.version
          savedVersion = saved.version
          modified = saved.modified
          dirty = start != revision
          issue = nil
          didSave(path)
          return true
        } catch {
          issue = message(for: error)
          return false
        }
      }
      inFlight = operation
      guard await operation.value else { return false }
    }
    return true
  }

  func saveAsCopy() async throws -> SpreadsheetSession {
    guard commitFormula() else { throw XLSXError.unsupportedEdit }
    if let inFlight { _ = await inFlight.value }
    pending?.cancel()
    let copy = book
    let file = try await Task.detached(priority: .userInitiated) { [vault, path] in
      let data = try XLSXCodec.encode(copy)
      let stem = (path as NSString).deletingPathExtension
      for index in 1...1000 {
        let suffix = index == 1 ? "" : " \(index)"
        do {
          return try vault.createWorkbook(
            stem + (" " + L("Recovered")) + suffix + ".xlsx", bytes: data)
        } catch VaultError.exists { continue }
      }
      throw VaultError.exists
    }.value
    return SpreadsheetSession(vault: vault, file: file, book: copy)
  }

  func restore(_ entry: NoteHistory.Entry, from history: NoteHistory) async throws {
    guard !dirty, !pendingInput, !saving else { throw VaultError.conflict }
    let expected = version
    let (saved, restored) = try await Task.detached(priority: .userInitiated) { [vault, path] in
      guard try history.entries(vault: vault, path: path).contains(entry) else {
        throw VaultError.notFound
      }
      let data = try history.bytes(for: entry)
      let restored = try XLSXCodec.decode(data)
      let lock = try vault.acquireEditLock(path)
      let file = try withExtendedLifetime(lock) {
        try vault.saveWorkbook(path, bytes: data, expectedVersion: expected)
      }
      return (file, restored)
    }.value
    replace(with: restored, file: saved)
    didSave(path)
  }

  func reloadIfNeeded(modified: Date) async {
    guard !dirty, !pendingInput, !saving, modified != self.modified else { return }
    let snapshot = revision
    do {
      let (file, replacement) = try await Task.detached(priority: .utility) { [vault, path] in
        let file = try vault.readWorkbook(path)
        return (file, try XLSXCodec.decode(file.bytes))
      }.value
      guard revision == snapshot, !dirty, !pendingInput, !saving, file.version != version else {
        return
      }
      replace(with: replacement, file: file)
    } catch {
      if revision == snapshot { issue = message(for: error) }
    }
  }

  private func replace(with book: Workbook, file: WorkbookFile) {
    self.book = book
    sheetStructureAllowed = book.hasEditableSheetStructure
    version = file.version
    modified = file.modified
    dirty = false
    issue = nil
    undo.removeAllActions()
    positions.removeAll()
    revision += 1
    activeSheet = min(activeSheet, book.sheets.count - 1)
    cancelFormula()
    recalculate()
  }
}

extension SheetFormat {
  func display(_ value: SheetValue) -> String {
    switch value {
    case .blank: return ""
    case .error(let message), .text(let message): return message
    case .boolean(let truth): return truth ? "TRUE" : "FALSE"
    case .number(let value):
      switch number {
      case .automatic:
        if abs(value) >= 1e14 || (value != 0 && abs(value) < 1e-9) {
          return String(format: "%.9g", value)
        }
        return value.formatted(
          .number.grouping(.never).precision(.significantDigits(1...14)).locale(Language.locale))
      case .number:
        return value.formatted(.number.precision(.fractionLength(2)).locale(Language.locale))
      case .percent:
        return value.formatted(
          .percent.precision(.fractionLength(0...2)).locale(Language.locale))
      case .currency:
        return value.formatted(.currency(code: "KRW").locale(Locale(identifier: "ko_KR")))
      case .integer:
        return value.rounded(.toNearestOrAwayFromZero).formatted(
          .number.precision(.fractionLength(0)).locale(Language.locale))
      case .scientific:
        return String(format: "%.2E", locale: Language.locale, value)
      case .date, .time, .dateTime:
        return SheetDateFormat.display(value, format: number, locale: Language.locale)
      }
    }
  }
}
