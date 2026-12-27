import Foundation

public struct TableCell: Hashable, Codable, Sendable {
  public let row: Int
  public let column: Int
  public init(_ row: Int, _ column: Int) {
    self.row = row
    self.column = column
  }
}

public struct TableSpan: Equatable, Sendable, Codable {
  public let origin: TableCell
  public let rows: Int
  public let columns: Int
  public init(origin: TableCell, rows: Int, columns: Int) {
    self.origin = origin
    self.rows = rows
    self.columns = columns
  }
}

public enum TableHeader: String, Codable, CaseIterable, Sendable {
  case horizontal, vertical, both, none
}
public enum TableFill: String, Codable, CaseIterable, Sendable {
  case red, orange, yellow, green, blue, purple, pink, gray
}

public struct TableFormat: Equatable, Sendable {
  public var header: TableHeader = .horizontal
  public var width: Double? {
    didSet {
      if let width, !width.isFinite || !(60...6000).contains(width) { self.width = nil }
    }
  }
  public var columnWeights: [Double] = [] {
    didSet {
      if columnWeights.count > 10000
        || !columnWeights.allSatisfy({ $0.isFinite && $0 > 0 && $0 <= 6000 })
      {
        columnWeights = []
      }
    }
  }
  public var rowHeight: Double? {
    didSet {
      if let rowHeight, !rowHeight.isFinite || !(37...200).contains(rowHeight) {
        self.rowHeight = nil
      }
    }
  }
  public var banded = false
  public var outerBorder = TableBorder()
  public var innerBorder = TableBorder()
  public private(set) var merges: [TableSpan] = []
  private var fills: [TableCell: TableFill] = [:]
  private var alignments: [TableCell: MediaAlignment] = [:]
  private struct CellBorder: Equatable, Sendable {
    let style: TableBorder
    let order: Int
  }
  private var borders: [TableCell: CellBorder] = [:]
  private static let alignmentLimit = 100_000
  private static let borderLimit = 100_000
  private static let commentLimit = 2_000_000
  public init() {}

  public func isHeader(_ cell: TableCell) -> Bool {
    switch header {
    case .horizontal: cell.row == 0
    case .vertical: cell.column == 0
    case .both: cell.row == 0 || cell.column == 0
    case .none: false
    }
  }
  public func span(at cell: TableCell) -> TableSpan {
    merges.first { Self.contains($0, cell) } ?? TableSpan(origin: cell, rows: 1, columns: 1)
  }
  public func fill(at cell: TableCell) -> TableFill? { fills[cell] }
  public func alignment(at cell: TableCell) -> MediaAlignment? { alignments[cell] }
  public var hasCustomBorders: Bool {
    outerBorder != TableBorder() || innerBorder != TableBorder() || !borders.isEmpty
  }
  public func border(at cell: TableCell) -> TableBorder { borders[cell]?.style ?? TableBorder() }
  public func borderOrder(at cell: TableCell) -> Int { borders[cell]?.order ?? 0 }
  public func canSetBorder(in area: TableSpan) -> Bool {
    guard Self.valid(area.origin), area.rows > 0, area.columns > 0,
      area.rows <= 10000 - area.origin.row, area.columns <= 10000 - area.origin.column
    else { return false }
    let remaining = Self.borderLimit - area.rows * area.columns
    if remaining < 0 { return false }
    if borders.count <= remaining { return true }
    return borders.keys.lazy.filter { !Self.contains(area, $0) }.count <= remaining
  }
  public mutating func setBorder(_ border: TableBorder, at cell: TableCell) {
    updateBorders(in: TableSpan(origin: cell, rows: 1, columns: 1)) { $0 = border }
  }

  public mutating func updateBorders(in area: TableSpan, _ change: (inout TableBorder) -> Void) {
    guard canSetBorder(in: area) else { return }
    // A shared edge follows the most recent selection, including a thinner or hidden line.
    let last = borders.lazy.filter { !Self.contains(area, $0.key) }.map(\.value.order).max() ?? -1
    let order = min(last, Int.max - 1) + 1
    for row in area.origin.row..<(area.origin.row + area.rows) {
      for column in area.origin.column..<(area.origin.column + area.columns) {
        let cell = TableCell(row, column)
        var style = border(at: cell)
        change(&style)
        borders[cell] = style == TableBorder() ? nil : CellBorder(style: style, order: order)
      }
    }
  }
  public mutating func clearCellBorders(in area: TableSpan) {
    guard Self.valid(area.origin), area.rows > 0, area.columns > 0,
      area.rows <= 10000 - area.origin.row, area.columns <= 10000 - area.origin.column
    else { return }
    borders = borders.filter { !Self.contains(area, $0.key) }
  }
  public func canAlign(_ area: TableSpan, to alignment: MediaAlignment?) -> Bool {
    guard Self.valid(area.origin), area.rows > 0, area.columns > 0,
      area.rows <= 10000 - area.origin.row, area.columns <= 10000 - area.origin.column
    else { return false }
    if alignment == nil { return true }
    let remaining = Self.alignmentLimit - area.rows * area.columns
    if remaining < 0 { return false }
    if alignments.count <= remaining { return true }
    return alignments.keys.lazy.filter { !Self.contains(area, $0) }.count <= remaining
  }
  public mutating func setAlignment(_ alignment: MediaAlignment?, at cell: TableCell) {
    guard Self.valid(cell),
      alignment == nil || alignments.count < Self.alignmentLimit || alignments[cell] != nil
    else { return }
    alignments[cell] = alignment
  }
  public mutating func setFill(_ fill: TableFill?, at cell: TableCell) {
    guard Self.valid(cell) else { return }
    fills[cell] = fill
  }
  public mutating func merge(_ span: TableSpan) {
    guard Self.valid(span), !merges.contains(where: { Self.overlaps($0, span) }) else { return }
    merges.append(span)
    merges.sort { ($0.origin.row, $0.origin.column) < ($1.origin.row, $1.origin.column) }
  }
  public mutating func unmerge(at cell: TableCell) { merges.removeAll { Self.contains($0, cell) } }

  public enum Axis: Equatable, Sendable { case row, column }

  public func movableRange(_ axis: Axis, containing index: Int) -> Range<Int> {
    guard (0..<10000).contains(index) else { return index..<index }
    var lower = index
    var upper = index + 1
    var previous: Range<Int>
    repeat {
      previous = lower..<upper
      for span in merges {
        let start = axis == .row ? span.origin.row : span.origin.column
        let end = start + (axis == .row ? span.rows : span.columns)
        if start < upper && end > lower {
          lower = min(lower, start)
          upper = max(upper, end)
        }
      }
    } while lower..<upper != previous
    return lower..<upper
  }

  func canMove(_ axis: Axis, range: Range<Int>, before boundary: Int, count: Int) -> Bool {
    guard !range.isEmpty, range.lowerBound >= 0, range.upperBound <= count,
      (0...count).contains(boundary), !(range.lowerBound...range.upperBound).contains(boundary)
    else { return false }
    return !merges.contains { span in
      let start = axis == .row ? span.origin.row : span.origin.column
      let end = start + (axis == .row ? span.rows : span.columns)
      return boundary > start && boundary < end
    }
  }

  mutating func move(_ axis: Axis, range: Range<Int>, before boundary: Int) -> Range<Int> {
    let destination = boundary > range.upperBound ? boundary - range.count : boundary
    func position(_ value: Int) -> Int {
      if range.contains(value) { return destination + value - range.lowerBound }
      if boundary < range.lowerBound, (boundary..<range.lowerBound).contains(value) {
        return value + range.count
      }
      if boundary > range.upperBound, (range.upperBound..<boundary).contains(value) {
        return value - range.count
      }
      return value
    }
    func shifted(_ cell: TableCell) -> TableCell {
      axis == .row
        ? TableCell(position(cell.row), cell.column)
        : TableCell(cell.row, position(cell.column))
    }
    fills = Dictionary(uniqueKeysWithValues: fills.map { (shifted($0.key), $0.value) })
    alignments = Dictionary(uniqueKeysWithValues: alignments.map { (shifted($0.key), $0.value) })
    borders = Dictionary(uniqueKeysWithValues: borders.map { (shifted($0.key), $0.value) })
    merges = merges.map {
      TableSpan(origin: shifted($0.origin), rows: $0.rows, columns: $0.columns)
    }
    .sorted { ($0.origin.row, $0.origin.column) < ($1.origin.row, $1.origin.column) }
    if axis == .column, columnWeights.count >= range.upperBound,
      boundary <= columnWeights.count
    {
      let values = Array(columnWeights[range])
      columnWeights.removeSubrange(range)
      columnWeights.insert(contentsOf: values, at: destination)
    }
    return destination..<(destination + range.count)
  }

  mutating func insert(_ axis: Axis, at index: Int) {
    func shifted(_ cell: TableCell) -> TableCell {
      TableCell(
        cell.row + (axis == .row && cell.row >= index ? 1 : 0),
        cell.column + (axis == .column && cell.column >= index ? 1 : 0))
    }
    fills = Dictionary(uniqueKeysWithValues: fills.map { (shifted($0.key), $0.value) })
    alignments = Dictionary(uniqueKeysWithValues: alignments.map { (shifted($0.key), $0.value) })
    borders = Dictionary(uniqueKeysWithValues: borders.map { (shifted($0.key), $0.value) })
    merges = merges.map { span in
      let first = shifted(span.origin)
      let last = shifted(
        TableCell(span.origin.row + span.rows - 1, span.origin.column + span.columns - 1))
      return TableSpan(
        origin: first, rows: last.row - first.row + 1, columns: last.column - first.column + 1)
    }
    if axis == .column, !columnWeights.isEmpty, index <= columnWeights.count {
      let average = columnWeights.reduce(0, +) / Double(columnWeights.count)
      columnWeights.insert(average, at: index)
    }
  }

  mutating func delete(_ axis: Axis, range: Range<Int>) {
    func position(_ value: Int) -> Int? {
      if range.contains(value) { return nil }
      return value >= range.upperBound ? value - range.count : value
    }
    var remaining: [TableCell: TableFill] = [:]
    for (cell, fill) in fills {
      let value = axis == .row ? cell.row : cell.column
      guard let mapped = position(value) else { continue }
      remaining[axis == .row ? TableCell(mapped, cell.column) : TableCell(cell.row, mapped)] = fill
    }
    fills = remaining
    var remainingAlignments: [TableCell: MediaAlignment] = [:]
    for (cell, alignment) in alignments {
      let value = axis == .row ? cell.row : cell.column
      guard let mapped = position(value) else { continue }
      remainingAlignments[
        axis == .row ? TableCell(mapped, cell.column) : TableCell(cell.row, mapped)] = alignment
    }
    alignments = remainingAlignments
    var remainingBorders: [TableCell: CellBorder] = [:]
    for (cell, border) in borders {
      let value = axis == .row ? cell.row : cell.column
      guard let mapped = position(value) else { continue }
      remainingBorders[
        axis == .row ? TableCell(mapped, cell.column) : TableCell(cell.row, mapped)] = border
    }
    borders = remainingBorders
    merges = merges.compactMap { span in
      let start = axis == .row ? span.origin.row : span.origin.column
      let length = axis == .row ? span.rows : span.columns
      let end = start + length
      let removed = max(0, min(end, range.upperBound) - max(start, range.lowerBound))
      let newLength = length - removed
      guard newLength > 0 else { return nil }
      let newStart = start < range.lowerBound ? start : max(start, range.upperBound) - range.count
      let rows = axis == .row ? newLength : span.rows
      let columns = axis == .column ? newLength : span.columns
      guard rows > 1 || columns > 1 else { return nil }
      let origin =
        axis == .row
        ? TableCell(newStart, span.origin.column) : TableCell(span.origin.row, newStart)
      return TableSpan(origin: origin, rows: rows, columns: columns)
    }
    if axis == .column, range.lowerBound < columnWeights.count {
      columnWeights.removeSubrange(range.lowerBound..<min(range.upperBound, columnWeights.count))
    }
  }

  private static func valid(_ cell: TableCell) -> Bool {
    (0..<10000).contains(cell.row) && (0..<10000).contains(cell.column)
  }
  private static func valid(_ span: TableSpan) -> Bool {
    valid(span.origin) && span.rows > 0 && span.columns > 0
      && span.rows <= 10000 - span.origin.row && span.columns <= 10000 - span.origin.column
      && (span.rows > 1 || span.columns > 1)
  }
  private static func contains(_ span: TableSpan, _ cell: TableCell) -> Bool {
    cell.row >= span.origin.row && cell.row < span.origin.row + span.rows
      && cell.column >= span.origin.column && cell.column < span.origin.column + span.columns
  }
  private static func overlaps(_ a: TableSpan, _ b: TableSpan) -> Bool {
    a.origin.row < b.origin.row + b.rows && b.origin.row < a.origin.row + a.rows
      && a.origin.column < b.origin.column + b.columns
      && b.origin.column < a.origin.column + a.columns
  }

  private struct FillEntry: Codable {
    let cell: TableCell
    let fill: TableFill
    var columns: Int?
  }
  private struct BorderEntry: Codable {
    let cell: TableCell
    let border: TableBorder
    var order: Int?
    var columns: Int?
  }
  private struct Payload: Codable {
    var header: TableHeader?
    var width: Double?
    var columnWeights: [Double]?
    var rowHeight: Double?
    var banded: Bool?
    var merges: [TableSpan]?
    var fills: [FillEntry]?
    // [row, starting column, length] runs keep sparse overrides within the comment size limit.
    var alignments: [String: [[Int]]]?
    var outerBorder: TableBorder?
    var innerBorder: TableBorder?
    var borders: [BorderEntry]?
  }
  private static func validBorderEntries(_ value: Any?) -> Bool {
    guard let value else { return true }
    guard let entries = value as? [[String: Any]] else { return false }
    return entries.allSatisfy { entry in
      guard Set(entry.keys).isSubset(of: ["cell", "border", "columns", "order"]),
        let cell = entry["cell"] as? [String: Any], Set(cell.keys) == ["row", "column"],
        entry["border"] is [String: Any]
      else { return false }
      return true
    }
  }
  static let prefix = "<!-- folio-table: "
  init?(comment: String, rows: Int, columns: Int) {
    guard comment.hasPrefix(Self.prefix), comment.hasSuffix(" -->"),
      comment.utf8.count <= Self.commentLimit,
      let bytes = String(comment.dropFirst(Self.prefix.count).dropLast(4)).data(using: .utf8),
      let object = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
      Set(object.keys).isSubset(of: [
        "header", "width", "columnWeights", "rowHeight", "banded", "merges", "fills", "alignments",
        "outerBorder", "innerBorder", "borders",
      ]),
      Self.validBorderEntries(object["borders"]),
      let payload = try? JSONDecoder().decode(Payload.self, from: bytes)
    else { return nil }
    self.init()
    outerBorder = payload.outerBorder ?? TableBorder()
    innerBorder = payload.innerBorder ?? TableBorder()
    header = payload.header ?? .horizontal
    if let value = payload.width, value.isFinite, (60...6000).contains(value) { width = value }
    if let value = payload.rowHeight, value.isFinite, (37...200).contains(value) {
      rowHeight = value
    }
    if let weights = payload.columnWeights, weights.count <= columns,
      weights.allSatisfy({ $0.isFinite && $0 > 0 && $0 <= 6000 })
    {
      columnWeights = weights
    }
    banded = payload.banded ?? false
    for span in (payload.merges ?? []).prefix(10000) {
      guard Self.valid(span), span.origin.row + span.rows <= rows,
        span.origin.column + span.columns <= columns
      else { continue }
      merge(span)
    }
    for entry in payload.fills ?? [] {
      let count = entry.columns ?? 1
      guard Self.valid(entry.cell), entry.cell.row < rows, count > 0,
        count <= columns - entry.cell.column
      else { continue }
      for column in entry.cell.column..<(entry.cell.column + count) {
        setFill(entry.fill, at: TableCell(entry.cell.row, column))
      }
    }
    var alignmentCount = 0
    for (key, runs) in payload.alignments ?? [:] {
      guard let alignment = MediaAlignment(rawValue: key) else { return nil }
      for run in runs {
        guard run.count == 3 else { return nil }
        let row = run[0]
        let start = run[1]
        let count = run[2]
        guard Self.valid(TableCell(row, start)), row < rows, count > 0,
          count <= min(columns, 10000) - start, count <= Self.alignmentLimit - alignmentCount
        else { return nil }
        alignmentCount += count
        for column in start..<(start + count) {
          let cell = TableCell(row, column)
          guard alignments[cell] == nil else { return nil }
          alignments[cell] = alignment
        }
      }
    }
    var borderCount = 0
    for entry in payload.borders ?? [] {
      let count = entry.columns ?? 1
      let order = entry.order ?? 0
      guard order >= 0, Self.valid(entry.cell), entry.cell.row < rows, count > 0,
        count <= min(columns, 10000) - entry.cell.column,
        count <= Self.borderLimit - borderCount
      else { return nil }
      borderCount += count
      for column in entry.cell.column..<(entry.cell.column + count) {
        let cell = TableCell(entry.cell.row, column)
        guard borders[cell] == nil else { return nil }
        borders[cell] = CellBorder(style: entry.border, order: order)
      }
    }
  }
  var comment: String? {
    guard self != TableFormat() else { return nil }
    var entries: [FillEntry] = []
    for cell in fills.keys.sorted(by: { ($0.row, $0.column) < ($1.row, $1.column) }) {
      guard let fill = fills[cell] else { continue }
      if let last = entries.last, last.fill == fill, last.cell.row == cell.row,
        last.cell.column + (last.columns ?? 1) == cell.column
      {
        entries[entries.count - 1].columns = (last.columns ?? 1) + 1
      } else {
        entries.append(FillEntry(cell: cell, fill: fill))
      }
    }
    var alignmentEntries: [String: [[Int]]] = [:]
    for alignment in MediaAlignment.allCases {
      let cells = alignments.compactMap { $0.value == alignment ? $0.key : nil }
        .sorted { ($0.row, $0.column) < ($1.row, $1.column) }
      guard !cells.isEmpty else { continue }
      var runs: [[Int]] = []
      for cell in cells {
        if let last = runs.last, last[0] == cell.row, last[1] + last[2] == cell.column {
          runs[runs.count - 1][2] += 1
        } else {
          runs.append([cell.row, cell.column, 1])
        }
      }
      alignmentEntries[alignment.rawValue] = runs
    }
    var borderEntries: [BorderEntry] = []
    for cell in borders.keys.sorted(by: { ($0.row, $0.column) < ($1.row, $1.column) }) {
      guard let record = borders[cell] else { continue }
      let order = record.order == 0 ? nil : record.order
      if let last = borderEntries.last, last.border == record.style, last.order == order,
        last.cell.row == cell.row,
        last.cell.column + (last.columns ?? 1) == cell.column
      {
        borderEntries[borderEntries.count - 1].columns = (last.columns ?? 1) + 1
      } else {
        borderEntries.append(BorderEntry(cell: cell, border: record.style, order: order))
      }
    }
    let payload = Payload(
      header: header == .horizontal ? nil : header,
      width: width.flatMap { $0.isFinite && (60...6000).contains($0) ? $0 : nil },
      columnWeights: columnWeights.isEmpty || columnWeights.count > 10000
        || !columnWeights.allSatisfy { $0.isFinite && $0 > 0 && $0 <= 6000 } ? nil : columnWeights,
      rowHeight: rowHeight.flatMap { $0.isFinite && (37...200).contains($0) ? $0 : nil },
      banded: banded ? true : nil, merges: merges.isEmpty ? nil : merges,
      fills: entries.isEmpty ? nil : entries,
      alignments: alignmentEntries.isEmpty ? nil : alignmentEntries,
      outerBorder: outerBorder == TableBorder() ? nil : outerBorder,
      innerBorder: innerBorder == TableBorder() ? nil : innerBorder,
      borders: borderEntries.isEmpty ? nil : borderEntries)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    guard let bytes = try? encoder.encode(payload),
      bytes.count + Self.prefix.utf8.count + 4 <= Self.commentLimit,
      let json = String(data: bytes, encoding: .utf8)
    else { return nil }
    return Self.prefix + json + " -->"
  }
}
