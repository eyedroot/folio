import FolioCore
import SwiftUI

struct TableBorderFrame {
  let span: TableSpan
  let rect: CGRect
}

private struct TableBorderAnchor {
  let span: TableSpan
  let bounds: Anchor<CGRect>
}

private struct TableBorderAnchors: PreferenceKey {
  static let defaultValue: [TableBorderAnchor] = []
  static func reduce(value: inout [TableBorderAnchor], nextValue: () -> [TableBorderAnchor]) {
    value.append(contentsOf: nextValue())
  }
}

extension View {
  func tableBorderAnchor(_ span: TableSpan, enabled: Bool) -> some View {
    anchorPreference(key: TableBorderAnchors.self, value: .bounds) {
      enabled ? [TableBorderAnchor(span: span, bounds: $0)] : []
    }
  }

  func tableBorders(format: TableFormat, rows: Int, columns: Int) -> some View {
    background(
      format.hasCustomBorders
        ? Color(nsColor: .textBackgroundColor) : Color(nsColor: .separatorColor)
    )
    .clipShape(RoundedRectangle(cornerRadius: 7))
    .overlayPreferenceValue(TableBorderAnchors.self) { anchors in
      if format.hasCustomBorders {
        GeometryReader { proxy in
          let bounds = CGRect(origin: .zero, size: proxy.size)
          let visible = bounds.intersection(
            proxy.bounds(of: .scrollView(axis: .horizontal)) ?? bounds
          )
          .intersection(proxy.bounds(of: .scrollView(axis: .vertical)) ?? bounds)
          if !visible.isEmpty {
            let nearby = visible.insetBy(dx: -8, dy: -8)
            let frames = anchors.compactMap { anchor -> TableBorderFrame? in
              let rect = proxy[anchor.bounds]
              return nearby.intersects(rect) ? TableBorderFrame(span: anchor.span, rect: rect) : nil
            }
            Canvas { context, _ in
              context.translateBy(x: -visible.minX, y: -visible.minY)
              context.clip(to: Path(roundedRect: bounds, cornerRadius: 7))
              let segments = TableBorderDrawing.segments(
                frames: frames, rows: rows, columns: columns, format: format)
              let paths = TableBorderDrawing.paths(segments: segments, size: bounds.size)
              for style in paths.keys.sorted(by: TableBorderDrawing.drawsBefore) {
                guard let path = paths[style] else { continue }
                let color: Color =
                  if let custom = style.color { custom.color } else if style.outer {
                    Color.primary.opacity(0.16)
                  } else { Color(nsColor: .separatorColor) }
                context.stroke(
                  path, with: .color(color),
                  style: StrokeStyle(lineWidth: style.width, lineCap: .round))
              }
            }
            .frame(width: visible.width, height: visible.height)
            .offset(x: visible.minX, y: visible.minY)
          }
        }
        .allowsHitTesting(false)
      } else {
        RoundedRectangle(cornerRadius: 7).strokeBorder(.primary.opacity(0.16))
          .allowsHitTesting(false)
      }
    }
  }
}

enum TableBorderDrawing {
  enum Axis: Hashable { case horizontal, vertical }
  struct Style: Hashable {
    let color: TableBorderColor?
    let width: CGFloat
    let outer: Bool
  }
  struct Segment: Equatable {
    let start: CGPoint
    let end: CGPoint
    let style: Style
    let axis: Axis
    let boundary: Int
  }

  private struct Boundary: Hashable {
    let axis: Axis
    let index: Int
    let outer: Bool
  }
  private struct Fragment {
    let lower: CGFloat
    let upper: CGFloat
    let coordinate: CGFloat
    let cell: TableCell
    let after: Bool
  }
  private struct Event {
    let position: CGFloat
    let starts: Bool
    let fragment: Fragment
  }

  static func segments(
    frames: [TableBorderFrame], rows: Int, columns: Int, format: TableFormat
  ) -> [Segment] {
    guard rows > 0, columns > 0 else { return [] }
    var boundaries: [Boundary: [Fragment]] = [:]
    func append(
      axis: Axis, index: Int, outer: Bool, lower: CGFloat, upper: CGFloat,
      coordinate: CGFloat, cell: TableCell, after: Bool
    ) {
      guard lower.isFinite, upper.isFinite, coordinate.isFinite, upper > lower else { return }
      boundaries[Boundary(axis: axis, index: index, outer: outer), default: []].append(
        Fragment(lower: lower, upper: upper, coordinate: coordinate, cell: cell, after: after))
    }
    for frame in frames {
      let span = frame.span
      let box = frame.rect
      guard span.rows > 0, span.columns > 0, span.origin.row >= 0, span.origin.column >= 0,
        span.rows <= rows - span.origin.row, span.columns <= columns - span.origin.column,
        !box.isNull, !box.isEmpty
      else { continue }
      let row = span.origin.row
      let column = span.origin.column
      let bottom = row + span.rows
      let right = column + span.columns
      let leftX = box.minX - (column == 0 ? 0 : 0.5)
      let rightX = box.maxX + (right == columns ? 0 : 0.5)
      let topY = box.minY - (row == 0 ? 0 : 0.5)
      let bottomY = box.maxY + (bottom == rows ? 0 : 0.5)
      append(
        axis: .horizontal, index: row, outer: row == 0, lower: leftX, upper: rightX,
        coordinate: topY, cell: span.origin, after: true)
      append(
        axis: .horizontal, index: bottom, outer: bottom == rows, lower: leftX, upper: rightX,
        coordinate: bottomY, cell: span.origin, after: false)
      append(
        axis: .vertical, index: column, outer: column == 0, lower: topY, upper: bottomY,
        coordinate: leftX, cell: span.origin, after: true)
      append(
        axis: .vertical, index: right, outer: right == columns, lower: topY, upper: bottomY,
        coordinate: rightX, cell: span.origin, after: false)
    }
    var result: [Segment] = []
    for (boundary, fragments) in boundaries {
      let events = fragments.flatMap { fragment in
        [
          Event(position: fragment.lower, starts: true, fragment: fragment),
          Event(position: fragment.upper, starts: false, fragment: fragment),
        ]
      }.sorted {
        if $0.position != $1.position { return $0.position < $1.position }
        return !$0.starts && $1.starts
      }
      var before: Fragment?
      var after: Fragment?
      var previous: CGFloat?
      for event in events {
        if let start = previous, event.position > start, before != nil || after != nil {
          let base = boundary.outer ? format.outerBorder : format.innerBorder
          let style = resolve(
            before: before.map { format.border(at: $0.cell) },
            after: after.map { format.border(at: $0.cell) },
            base: base, outer: boundary.outer,
            beforeOrder: before.map { format.borderOrder(at: $0.cell) } ?? 0,
            afterOrder: after.map { format.borderOrder(at: $0.cell) } ?? 0)
          let coordinate =
            (before?.coordinate ?? after!.coordinate)
            + (boundary.outer ? (boundary.index == 0 ? 1 : -1) * style.width / 2 : 0)
          let a =
            boundary.axis == .horizontal
            ? CGPoint(x: start, y: coordinate) : CGPoint(x: coordinate, y: start)
          let b =
            boundary.axis == .horizontal
            ? CGPoint(x: event.position, y: coordinate) : CGPoint(x: coordinate, y: event.position)
          result.append(
            Segment(
              start: a, end: b, style: style, axis: boundary.axis,
              boundary: boundary.index))
        }
        if event.fragment.after {
          after = event.starts ? event.fragment : nil
        } else {
          before = event.starts ? event.fragment : nil
        }
        previous = event.position
      }
    }
    return result.sorted {
      if $0.axis != $1.axis { return $0.axis == .horizontal }
      if $0.boundary != $1.boundary { return $0.boundary < $1.boundary }
      return $0.axis == .horizontal ? $0.start.x < $1.start.x : $0.start.y < $1.start.y
    }
  }

  static func drawsBefore(_ first: Style, _ second: Style) -> Bool {
    if first.outer != second.outer { return !first.outer }
    if first.width != second.width { return first.width < second.width }
    func colorKey(_ color: TableBorderColor?) -> String {
      switch color {
      case nil: ""
      case .ink: "ink"
      case .palette(let fill): fill.rawValue
      case .rgb(let value): String(format: "#%06X", value)
      }
    }
    return colorKey(first.color) < colorKey(second.color)
  }

  static func paths(segments: [Segment], size: CGSize) -> [Style: Path] {
    let radius = min(7, size.width / 2, size.height / 2)
    guard radius > 0 else { return [:] }
    var result: [Style: Path] = [:]
    for segment in segments where segment.style.width > 0 {
      var start = segment.start
      var end = segment.end
      if segment.style.outer {
        if segment.axis == .horizontal {
          start.x = max(radius, start.x)
          end.x = min(size.width - radius, end.x)
          if start.x >= end.x { continue }
        } else {
          start.y = max(radius, start.y)
          end.y = min(size.height - radius, end.y)
          if start.y >= end.y { continue }
        }
      }
      result[segment.style, default: Path()].move(to: start)
      result[segment.style, default: Path()].addLine(to: end)
    }
    func corner(horizontal: Segment?, vertical: Segment?, right: Bool, bottom: Bool) {
      func point(_ local: CGPoint) -> CGPoint {
        CGPoint(
          x: right ? size.width - local.x : local.x,
          y: bottom ? size.height - local.y : local.y)
      }
      func arc(_ segment: Segment?, horizontal: Bool) {
        guard let style = segment?.style, style.width > 0 else { return }
        let inset = style.width / 2
        let innerRadius = max(0, radius - inset)
        let diagonal = radius - innerRadius / sqrt(2)
        let tangent = radius - innerRadius * (sqrt(2) - 1)
        let midpoint = CGPoint(x: diagonal, y: diagonal)
        if horizontal {
          result[style, default: Path()].move(to: point(CGPoint(x: radius, y: inset)))
          result[style, default: Path()].addQuadCurve(
            to: point(midpoint), control: point(CGPoint(x: tangent, y: inset)))
        } else {
          result[style, default: Path()].move(to: point(midpoint))
          result[style, default: Path()].addQuadCurve(
            to: point(CGPoint(x: inset, y: radius)), control: point(CGPoint(x: inset, y: tangent)))
        }
      }
      arc(horizontal, horizontal: true)
      arc(vertical, horizontal: false)
    }
    func side(_ axis: Axis, index: Int, end: Bool) -> Segment? {
      let matching = segments.filter { $0.style.outer && $0.axis == axis && $0.boundary == index }
      return end ? matching.last : matching.first
    }
    let horizontal = segments.filter { $0.axis == .horizontal && $0.style.outer }
    let vertical = segments.filter { $0.axis == .vertical && $0.style.outer }
    let lastRow = horizontal.map(\.boundary).max() ?? 0
    let lastColumn = vertical.map(\.boundary).max() ?? 0
    corner(
      horizontal: side(.horizontal, index: 0, end: false),
      vertical: side(.vertical, index: 0, end: false), right: false, bottom: false)
    corner(
      horizontal: side(.horizontal, index: 0, end: true),
      vertical: side(.vertical, index: lastColumn, end: false), right: true, bottom: false)
    corner(
      horizontal: side(.horizontal, index: lastRow, end: false),
      vertical: side(.vertical, index: 0, end: true), right: false, bottom: true)
    corner(
      horizontal: side(.horizontal, index: lastRow, end: true),
      vertical: side(.vertical, index: lastColumn, end: true), right: true, bottom: true)
    return result
  }

  static func resolve(
    before: TableBorder?, after: TableBorder?, base: TableBorder, outer: Bool,
    beforeOrder: Int = 0, afterOrder: Int = 0
  ) -> Style {
    let first = before ?? TableBorder()
    let second = after ?? TableBorder()
    let preferFirst = (beforeOrder, first.width ?? -1) > (afterOrder, second.width ?? -1)
    let (preferred, other) = preferFirst ? (first, second) : (second, first)
    return Style(
      color: preferred.color ?? other.color ?? base.color,
      width: preferred.width ?? other.width ?? base.width ?? 1, outer: outer)
  }
}
