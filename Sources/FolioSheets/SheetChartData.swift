import Foundation

public struct SheetChartSeries: Equatable, Sendable {
  public let name: String?
  public let values: [Double?]
}

public struct SheetChartData: Equatable, Sendable {
  public let categories: [String]
  public let series: [SheetChartSeries]
}

extension SheetChart {
  public func data(values: [CellAddress: SheetValue]) -> SheetChartData? {
    guard isValid else { return nil }
    let firstDataRow = first.row + (hasHeader ? 1 : 0)
    let firstDataColumn = first.column + (hasCategories ? 1 : 0)
    func text(_ value: SheetValue?) -> String {
      switch value {
      case .text(let text): text
      case .number(let number) where number.isFinite:
        String(format: "%.15g", locale: Locale(identifier: "en_US_POSIX"), number)
      case .boolean(let value): value ? "TRUE" : "FALSE"
      default: ""
      }
    }
    let selectedRows = firstDataRow...last.row
    let categories = selectedRows.map { row in
      hasCategories
        ? text(values[CellAddress(row: row, column: first.column)])
        : String(row - firstDataRow + 1)
    }
    let lastDataColumn = kind == .pie ? firstDataColumn : last.column
    let series = (firstDataColumn...lastDataColumn).map { column in
      let header = hasHeader ? text(values[CellAddress(row: first.row, column: column)]) : ""
      let points = selectedRows.map { row -> Double? in
        if case .number(let value) = values[CellAddress(row: row, column: column)], value.isFinite {
          return value
        }
        return nil
      }
      return SheetChartSeries(name: header.isEmpty ? nil : header, values: points)
    }
    return SheetChartData(categories: categories, series: series)
  }
}
