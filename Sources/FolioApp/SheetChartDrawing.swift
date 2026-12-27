import AppKit
import FolioSheets
import FolioStrings

@MainActor enum SheetChartDrawing {
  static func draw(
    _ chart: SheetChart, title: String, values: [CellAddress: SheetValue], in rect: NSRect,
    accent: NSColor
  ) {
    guard rect.width >= 80, rect.height >= 60,
      let data = chart.data(values: values)
    else { return }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSBezierPath(rect: rect).addClip()
    NSColor.textBackgroundColor.setFill()
    rect.fill()
    NSColor.separatorColor.setStroke()
    NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5)).stroke()
    let titleHeight: CGFloat = title.isEmpty ? 10 : 31
    if !title.isEmpty {
      text(
        title, in: NSRect(x: rect.minX + 12, y: rect.minY + 9, width: rect.width - 24, height: 19),
        font: .systemFont(ofSize: 13, weight: .semibold), color: .labelColor, alignment: .center)
    }
    let content = NSRect(
      x: rect.minX + 10, y: rect.minY + titleHeight, width: rect.width - 20,
      height: max(1, rect.height - titleHeight - 10))
    if chart.kind == .pie {
      pie(data, in: content, accent: accent)
    } else {
      cartesian(chart, data: data, in: content, accent: accent)
    }
  }

  private static func colors(_ accent: NSColor) -> [NSColor] {
    let others: [NSColor] = [
      .systemBlue, .systemOrange, .systemPurple, .systemPink, .systemGreen, .systemBrown,
      .systemIndigo, .systemTeal, .systemGray,
    ]
    guard let base = accent.usingColorSpace(.sRGB) else { return [accent] + others }
    let distinct = others.filter {
      guard let color = $0.usingColorSpace(.sRGB) else { return true }
      let gap = abs(base.hueComponent - color.hueComponent)
      return abs(base.saturationComponent - color.saturationComponent) > 0.55
        || min(gap, 1 - gap) > 0.08
    }
    return [accent] + distinct + others.filter { !distinct.contains($0) }
  }

  private static func text(
    _ value: String, in rect: NSRect, font: NSFont, color: NSColor,
    alignment: NSTextAlignment = .left
  ) {
    guard rect.width > 1, rect.height > 1 else { return }
    let style = NSMutableParagraphStyle()
    style.alignment = alignment
    style.lineBreakMode = .byTruncatingTail
    (value as NSString).draw(
      with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
      attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
  }

  private static func number(_ value: Double) -> String {
    if abs(value) >= 1_000_000 || (value != 0 && abs(value) < 0.01) {
      return String(format: "%.2g", locale: Language.locale, value)
    }
    return value.formatted(.number.precision(.fractionLength(0...2)).locale(Language.locale))
  }

  static func ticks(minimum: Double, maximum: Double) -> [Double] {
    let low = min(0, minimum)
    let high = max(0, maximum)
    if low == 0 && high == 0 { return [0, 0.25, 0.5, 0.75, 1] }
    let ideal = (high - low) / 4
    guard ideal.isFinite, ideal > 0 else { return [low, high] }
    let power = pow(10, floor(log10(ideal)))
    guard power > 0, power.isFinite,
      let step = [1.0, 2, 2.5, 5, 10].map({ $0 * power }).first(where: { $0 >= ideal }),
      step.isFinite
    else { return [low, high] }
    let first = floor(low / step)
    let last = ceil(high / step)
    guard (first * step).isFinite, (last * step).isFinite else { return [low, high] }
    return (Int(first)...Int(last)).map { Double($0) * step }
  }

  private static func cartesian(
    _ chart: SheetChart, data: SheetChartData, in rect: NSRect, accent: NSColor
  ) {
    let palette = colors(accent)
    let showLegend = data.series.count > 1 || data.series.first?.name != nil
    let legendHeight: CGFloat = showLegend && rect.height >= 125 ? 23 : 0
    let isBar = chart.kind == .bar
    let left: CGFloat = isBar ? min(74, rect.width * 0.25) : min(54, rect.width * 0.2)
    let bottom: CGFloat = 25
    let plot = NSRect(
      x: rect.minX + left, y: rect.minY + 9, width: max(1, rect.width - left - 10),
      height: max(1, rect.height - bottom - legendHeight - 9))
    guard plot.width > 15, plot.height > 15 else { return }
    if legendHeight > 0 {
      legend(
        data.series.map { $0.name ?? "" }, colors: palette,
        in: NSRect(
          x: rect.minX + 8, y: rect.maxY - legendHeight, width: rect.width - 16, height: 18),
        abbreviated: chart.kind != .pie
          && chart.last.column - chart.first.column + 1
            - (chart.hasCategories ? 1 : 0) > data.series.count
      )
    }
    let numbers = data.series.flatMap(\.values).compactMap { $0 }
    let marks = ticks(minimum: numbers.min() ?? 0, maximum: numbers.max() ?? 0)
    guard let low = marks.first, let high = marks.last else { return }
    let span = high - low
    guard span.isFinite, span > 0 else { return }
    func horizontal(_ value: Double) -> CGFloat {
      plot.minX + CGFloat((value - low) / span) * plot.width
    }
    func vertical(_ value: Double) -> CGFloat {
      plot.maxY - CGFloat((value - low) / span) * plot.height
    }
    NSColor.separatorColor.withAlphaComponent(0.6).setStroke()
    for value in marks {
      let line = NSBezierPath()
      if isBar {
        let x = horizontal(value)
        line.move(to: NSPoint(x: x, y: plot.minY))
        line.line(to: NSPoint(x: x, y: plot.maxY))
        text(
          number(value), in: NSRect(x: x - 28, y: plot.maxY + 4, width: 56, height: 14),
          font: .systemFont(ofSize: 9), color: .secondaryLabelColor, alignment: .center)
      } else {
        let y = vertical(value)
        line.move(to: NSPoint(x: plot.minX, y: y))
        line.line(to: NSPoint(x: plot.maxX, y: y))
        text(
          number(value), in: NSRect(x: rect.minX, y: y - 6, width: left - 6, height: 14),
          font: .systemFont(ofSize: 9), color: .secondaryLabelColor, alignment: .right)
      }
      line.lineWidth = 0.5
      line.stroke()
    }
    let count = data.categories.count
    guard count > 0 else { return }
    let step = (isBar ? plot.height : plot.width) / CGFloat(count)
    let labelEvery = max(
      1, Int(ceil(CGFloat(count) / max(1, (isBar ? plot.height / 19 : plot.width / 54)))))
    for index in stride(from: 0, to: count, by: labelEvery) {
      if isBar {
        text(
          data.categories[index],
          in: NSRect(
            x: rect.minX, y: plot.minY + (CGFloat(index) + 0.5) * step - 6,
            width: left - 6, height: 14),
          font: .systemFont(ofSize: 9), color: .secondaryLabelColor, alignment: .right)
      } else {
        let center = plot.minX + (CGFloat(index) + 0.5) * step
        text(
          data.categories[index],
          in: NSRect(x: center - 30, y: plot.maxY + 4, width: 60, height: 14),
          font: .systemFont(ofSize: 9), color: .secondaryLabelColor, alignment: .center)
      }
    }
    for (seriesIndex, series) in data.series.enumerated() {
      palette[seriesIndex % palette.count].setStroke()
      palette[seriesIndex % palette.count].setFill()
      let path = NSBezierPath()
      path.lineWidth = 1.8
      var connected = false
      for (index, value) in series.values.enumerated() {
        guard let value else {
          connected = false
          continue
        }
        if chart.kind == .line {
          let point = NSPoint(x: plot.minX + (CGFloat(index) + 0.5) * step, y: vertical(value))
          if connected { path.line(to: point) } else { path.move(to: point) }
          connected = true
          if count <= 30 {
            NSBezierPath(ovalIn: NSRect(x: point.x - 2, y: point.y - 2, width: 4, height: 4)).fill()
          }
        } else {
          let band = step * 0.75 / CGFloat(max(1, data.series.count))
          let offset = step * 0.125 + band * CGFloat(seriesIndex)
          let bar: NSRect
          if isBar {
            let start = horizontal(0)
            let end = horizontal(value)
            bar = NSRect(
              x: min(start, end), y: plot.minY + CGFloat(index) * step + offset,
              width: abs(end - start), height: max(0.1, band * 0.85))
          } else {
            let start = vertical(0)
            let end = vertical(value)
            bar = NSRect(
              x: plot.minX + CGFloat(index) * step + offset, y: min(start, end),
              width: max(0.1, band * 0.85), height: abs(end - start))
          }
          path.appendRect(bar)
        }
      }
      if chart.kind == .line { path.stroke() } else { path.fill() }
    }
  }

  private static func pie(_ data: SheetChartData, in rect: NSRect, accent: NSColor) {
    guard let series = data.series.first else { return }
    let hasNegatives = series.values.contains { ($0 ?? 0) < 0 }
    let chartRect = NSRect(
      x: rect.minX, y: rect.minY, width: rect.width,
      height: max(1, rect.height - (hasNegatives ? 18 : 0)))
    if hasNegatives {
      text(
        L("Negative values are not shown"),
        in: NSRect(x: rect.minX, y: rect.maxY - 16, width: rect.width, height: 16),
        font: .systemFont(ofSize: 10), color: .secondaryLabelColor, alignment: .center)
    }
    let positive = series.values.compactMap { value -> Double? in
      guard let value, value > 0 else { return nil }
      return value
    }
    guard let scale = positive.max(), scale.isFinite, scale > 0 else { return }
    var slices: [(label: String, value: Double)] = []
    for (index, value) in series.values.enumerated() {
      guard let value, value > 0 else { continue }
      slices.append((data.categories[index], value / scale))
    }
    let total = slices.reduce(0.0) { $0 + $1.value }
    guard total.isFinite, total > 0 else { return }
    let hasLegend = chartRect.width >= 220 && chartRect.height >= 70
    let legendWidth = hasLegend ? min(120, chartRect.width * 0.34) : 0
    let diameter = max(1, min(chartRect.height - 12, chartRect.width - legendWidth - 12))
    let center = NSPoint(
      x: chartRect.minX + (chartRect.width - legendWidth) / 2, y: chartRect.midY)
    let radius = diameter / 2
    let palette = colors(accent)
    let paths = palette.map { _ in NSBezierPath() }
    var angle = 90.0
    for (index, slice) in slices.enumerated() {
      let next = angle - slice.value / total * 360
      let path = paths[index % paths.count]
      if slices.count == 1 {
        path.appendOval(
          in: NSRect(x: center.x - radius, y: center.y - radius, width: diameter, height: diameter))
      } else {
        path.move(to: center)
        path.appendArc(
          withCenter: center, radius: radius, startAngle: angle, endAngle: next, clockwise: true)
        path.close()
      }
      angle = next
    }
    for (index, path) in paths.enumerated() {
      palette[index].setFill()
      path.fill()
      if slices.count <= 20 {
        NSColor.textBackgroundColor.withAlphaComponent(0.8).setStroke()
        path.lineWidth = 0.75
        path.stroke()
      }
    }
    if hasLegend {
      let height: CGFloat = 18
      let limit = max(0, min(5, Int(chartRect.height / height) - 1))
      let shown = min(slices.count, limit)
      let omitted = slices.count > shown
      let rows = shown + (omitted ? 1 : 0)
      let startY = chartRect.midY - CGFloat(rows) * height / 2
      for index in 0..<shown {
        let y = startY + CGFloat(index) * height
        palette[index % palette.count].setFill()
        NSBezierPath(
          roundedRect: NSRect(x: chartRect.maxX - legendWidth, y: y + 3, width: 9, height: 9),
          xRadius: 2, yRadius: 2
        ).fill()
        text(
          slices[index].label,
          in: NSRect(
            x: chartRect.maxX - legendWidth + 14, y: y, width: legendWidth - 15, height: 15),
          font: .systemFont(ofSize: 10), color: .secondaryLabelColor)
      }
      if omitted {
        text(
          "…",
          in: NSRect(
            x: chartRect.maxX - legendWidth + 14, y: startY + CGFloat(shown) * height,
            width: legendWidth - 15, height: 15),
          font: .systemFont(ofSize: 10), color: .secondaryLabelColor)
      }
    }
  }

  private static func legend(
    _ labels: [String], colors: [NSColor], in rect: NSRect, abbreviated: Bool
  ) {
    guard !labels.isEmpty else { return }
    let slot = min(120, rect.width / CGFloat(labels.count + (abbreviated ? 1 : 0)))
    guard slot >= 15 else { return }
    let totalWidth = slot * CGFloat(labels.count + (abbreviated ? 1 : 0))
    let start = rect.midX - totalWidth / 2
    for (index, label) in labels.enumerated() {
      let x = start + CGFloat(index) * slot
      colors[index % colors.count].setFill()
      NSBezierPath(
        roundedRect: NSRect(x: x, y: rect.minY + 4, width: 8, height: 8), xRadius: 2, yRadius: 2
      ).fill()
      text(
        label.isEmpty ? String(index + 1) : label,
        in: NSRect(x: x + 12, y: rect.minY, width: slot - 14, height: rect.height),
        font: .systemFont(ofSize: 10), color: .secondaryLabelColor)
    }
    if abbreviated {
      text(
        "…",
        in: NSRect(
          x: start + CGFloat(labels.count) * slot, y: rect.minY, width: slot, height: rect.height),
        font: .systemFont(ofSize: 10), color: .secondaryLabelColor)
    }
  }
}
