import AppKit
import FolioCore
import FolioSheets
import FolioStrings
import Observation

@MainActor @Observable final class SpreadsheetSession {
  let vault: Vault
  let path: String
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
  var gridFocus = 0
  /// False when the arrow keys should stay with the list the workbook was opened from.
  @ObservationIgnored var focusesOnOpen = true
  var formula: String
  var notice: String?
  @ObservationIgnored var didSave: (String) -> Void = { _ in }
  @ObservationIgnored private var book: Workbook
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
  var pendingInput: Bool { formula != (sheet.cells[selection] ?? "") }
  var selectionLabel: String {
    anchor == selection ? selection.description : "\(topLeft):\(bottomRight)"
  }

  private var topLeft: CellAddress {
    CellAddress(row: min(selection.row, anchor.row), column: min(selection.column, anchor.column))
  }
  private var bottomRight: CellAddress {
    CellAddress(row: max(selection.row, anchor.row), column: max(selection.column, anchor.column))
  }

  init(
    vault: Vault, file: WorkbookFile, book: Workbook,
    initialValues: [CellAddress: SheetValue]? = nil
  ) {
    self.vault = vault
    self.book = book
    path = file.path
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
    commitFormula()
    let next = CellAddress(
      row: min(max(target.row, 0), CellAddress.rowCount - 1),
      column: min(max(target.column, 0), CellAddress.columnCount - 1))
    selection = next
    if !extending { anchor = next }
    cancelFormula()
  }

  func commitFormula() {
    guard pendingInput else { return }
    guard formula.utf16.count <= 32_767 else {
      notice = L("A cell holds up to 32,767 characters.")
      cancelFormula()
      return
    }
    apply(Edit(inputs: [selection: formula]), name: L("Cell Entry"))
  }

  func cancelFormula() {
    formula = sheet.cells[selection] ?? ""
  }

  func useSheet(_ index: Int) {
    guard book.sheets.indices.contains(index) else { return }
    commitFormula()
    activeSheet = index
    selection = CellAddress(row: 0, column: 0)
    anchor = selection
    cancelFormula()
    recalculate()
    gridFocus += 1
  }

  func addSheet() {
    guard supportsFormatting, book.sheets.count < 256 else { return }
    commitFormula()
    var n = book.sheets.count + 1
    while book.sheets.contains(where: {
      $0.name.caseInsensitiveCompare("Sheet\(n)") == .orderedSame
    }) {
      n += 1
    }
    book.sheets.append(Worksheet(name: "Sheet\(n)"))
    changed()
    useSheet(book.sheets.count - 1)
  }

  func format(at address: CellAddress) -> SheetFormat {
    guard supportsFormatting else { return SheetFormat() }
    return SheetFormat(index: sheet.styles[address] ?? 0)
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
    let parts = label.trimmingCharacters(in: .whitespaces)
      .split(separator: ":", omittingEmptySubsequences: false)
    guard (1...2).contains(parts.count), let first = CellAddress(String(parts[0])),
      let last = CellAddress(String(parts[parts.count - 1]))
    else { return false }
    select(first)
    if parts.count == 2 { select(last, extending: true) }
    return true
  }

  func selectUsedRange() {
    let used = sheet.cells.keys
    select(CellAddress(row: 0, column: 0))
    select(
      CellAddress(
        row: used.lazy.map(\.row).max() ?? 0, column: used.lazy.map(\.column).max() ?? 0),
      extending: true)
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
    guard supportsFormatting, canUseRange() else { return }
    commitFormula()
    var edit = Edit()
    forSelection { address in
      var style = format(at: address)
      change(&style)
      edit.styles[address] = style.index
    }
    apply(edit, name: L("Cell Format"))
  }

  func resizeColumn(_ index: Int, width: Double) {
    guard (0..<CellAddress.columnCount).contains(index), width.isFinite else { return }
    commitFormula()
    apply(Edit(widths: [index: min(255, max(2, width))]), name: L("Column Width"))
  }

  func clearSelection() {
    guard canUseRange() else { return }
    var edit = Edit()
    forSelection { edit.inputs[$0] = "" }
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

  func paste(_ text: String) {
    guard text.utf8.count <= 8 * 1024 * 1024 else {
      notice = L("You can paste up to 8 MiB at a time.")
      return
    }
    var lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    if lines.count > 1, lines.last?.isEmpty == true { lines.removeLast() }
    let origin = topLeft
    var edit = Edit()
    for (r, line) in lines.enumerated() {
      for (c, field) in line.split(separator: "\t", omittingEmptySubsequences: false).enumerated() {
        let address = CellAddress(row: origin.row + r, column: origin.column + c)
        guard address.isValid, field.utf16.count <= 32_767, edit.inputs.count < 100_000 else {
          notice = L("The pasted content is too large for the sheet or a cell.")
          return
        }
        edit.inputs[address] = String(field)
      }
    }
    apply(edit, name: L("Paste"))
    cancelFormula()
  }

  private struct Edit: Sendable {
    var inputs: [CellAddress: String] = [:]
    var styles: [CellAddress: Int] = [:]
    var widths: [Int: Double] = [:]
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
    guard !previous.inputs.isEmpty || !previous.styles.isEmpty || !previous.widths.isEmpty else {
      return
    }
    let startGroup = !undo.isUndoing && !undo.isRedoing
    if startGroup { undo.beginUndoGrouping() }
    undo.registerUndo(withTarget: self) { [previous] target in
      MainActor.assumeIsolated {
        if target.activeSheet != index { target.useSheet(index) }
        target.apply(previous, name: name)
        target.cancelFormula()
      }
    }
    undo.setActionName(name)
    if startGroup { undo.endUndoGrouping() }
    changed()
    if !previous.inputs.isEmpty { recalculate() }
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
    commitFormula()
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
    commitFormula()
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
    version = file.version
    modified = file.modified
    dirty = false
    issue = nil
    undo.removeAllActions()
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
      }
    }
  }
}
