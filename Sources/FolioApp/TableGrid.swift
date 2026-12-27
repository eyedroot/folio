import FolioCore
import SwiftUI

enum TableGeometry {
  static func widths(count: Int, total: CGFloat, weights: [Double]) -> [CGFloat] {
    guard count > 0 else { return [] }
    let target = max(total.isFinite ? total : 0, CGFloat(count) * 60)
    let valid = weights.count == count && weights.allSatisfy { $0.isFinite && $0 > 0 }
    let values = valid ? weights : Array(repeating: 1, count: count)
    var result = Array(repeating: CGFloat.zero, count: count)
    var remaining = Array(0..<count)
    var available = target
    while !remaining.isEmpty {
      let sum = remaining.reduce(0.0) { $0 + values[$1] }
      let tooSmall = remaining.filter { available * CGFloat(values[$0] / sum) < 60 }
      if tooSmall.isEmpty {
        for index in remaining { result[index] = available * CGFloat(values[index] / sum) }
        break
      }
      for index in tooSmall {
        result[index] = 60
        available -= 60
      }
      remaining.removeAll { tooSmall.contains($0) }
    }
    return result
  }

  static func resized(_ widths: [CGFloat], divider: Int, delta: CGFloat) -> [CGFloat] {
    guard divider >= 0, divider + 1 < widths.count, delta.isFinite else { return widths }
    let pair = widths[divider] + widths[divider + 1]
    guard pair >= 120 else { return widths }
    var result = widths
    result[divider] = min(max(widths[divider] + delta, 60), pair - 60)
    result[divider + 1] = pair - result[divider]
    return result
  }
}

struct TableGrid: Layout {
  let spans: [TableSpan]
  let rows: Int
  let widths: [CGFloat]
  let minimumHeight: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let heights = rowHeights(subviews)
    return CGSize(
      width: widths.reduce(0, +), height: heights.reduce(0, +) + CGFloat(max(0, heights.count - 1)))
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    let heights = rowHeights(subviews)
    var left: [CGFloat] = [0]
    var top: [CGFloat] = [0]
    for width in widths { left.append((left.last ?? 0) + width) }
    for height in heights { top.append((top.last ?? 0) + height + 1) }
    for (span, view) in zip(spans, subviews) {
      guard valid(span) else { continue }
      let x = left[span.origin.column]
      let y = top[span.origin.row]
      let height =
        heights[span.origin.row..<(span.origin.row + span.rows)].reduce(0, +)
        + CGFloat(span.rows - 1)
      view.place(
        at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), anchor: .topLeading,
        proposal: ProposedViewSize(width: spanWidth(span), height: height))
    }
  }

  private func valid(_ span: TableSpan) -> Bool {
    span.origin.row >= 0 && span.origin.column >= 0 && span.rows > 0 && span.columns > 0
      && span.rows <= rows - span.origin.row && span.columns <= widths.count - span.origin.column
  }

  private func spanWidth(_ span: TableSpan) -> CGFloat {
    let end = span.origin.column + span.columns
    return max(0, widths[span.origin.column..<end].reduce(0, +) - (end < widths.count ? 1 : 0))
  }

  private func rowHeights(_ subviews: Subviews) -> [CGFloat] {
    var heights = Array(repeating: max(0, minimumHeight), count: max(0, rows))
    let measured = zip(spans, subviews).compactMap { span, view -> (TableSpan, CGFloat)? in
      guard valid(span) else { return nil }
      return (span, view.sizeThatFits(ProposedViewSize(width: spanWidth(span), height: nil)).height)
    }
    for (span, height) in measured.sorted(by: { $0.0.rows < $1.0.rows }) {
      let range = span.origin.row..<(span.origin.row + span.rows)
      let current = heights[range].reduce(0, +) + CGFloat(span.rows - 1)
      let extra = max(0, height - current) / CGFloat(span.rows)
      for row in range { heights[row] += extra }
    }
    return heights
  }
}
