import Foundation

extension XLSXCodec {
  private static let chartNamespace = "http://schemas.openxmlformats.org/drawingml/2006/chart"
  private static let drawingNamespace = "http://schemas.openxmlformats.org/drawingml/2006/main"
  private static let folioChartNamespace = "https://eyedroot.app/folio/chart/1"
  private static let folioChartExtension = "{B95149A6-2BD4-478E-BC48-747A17C2A83E}"

  static func chartXML(
    _ chart: SheetChart, title: String, sheet: Worksheet, values: [CellAddress: SheetValue]
  ) throws -> Data {
    guard chart.isValid, validSheetName(sheet.name), let data = chart.data(values: values),
      validChartText(title), data.categories.allSatisfy(validChartText),
      data.series.allSatisfy({ $0.name.map(validChartText) ?? true })
    else { throw XLSXError.unsupportedEdit }
    func escape(_ text: String) -> String {
      text.replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;")
        .replacingOccurrences(of: "\"", with: "&quot;")
        .replacingOccurrences(of: "'", with: "&apos;")
    }
    let sheetName = "'" + sheet.name.replacingOccurrences(of: "'", with: "''") + "'!"
    func address(_ row: Int, _ column: Int) -> String {
      "$" + CellAddress.columnLabel(column) + "$" + String(row + 1)
    }
    func reference(_ firstRow: Int, _ lastRow: Int, _ column: Int) -> String {
      escape(sheetName + address(firstRow, column) + ":" + address(lastRow, column))
    }
    func stringCache(_ items: [String]) -> String {
      let points = items.enumerated().map { index, value in
        "<c:pt idx=\"\(index)\"><c:v>\(escape(value))</c:v></c:pt>"
      }.joined()
      return "<c:ptCount val=\"\(items.count)\"/>" + points
    }
    func numberCache(_ items: [Double?]) -> String {
      let points = items.enumerated().compactMap { index, value -> String? in
        guard let value, value.isFinite else { return nil }
        return "<c:pt idx=\"\(index)\"><c:v>\(String(value))</c:v></c:pt>"
      }.joined()
      return "<c:formatCode>General</c:formatCode><c:ptCount val=\"\(items.count)\"/>" + points
    }
    let dataRow = chart.first.row + (chart.hasHeader ? 1 : 0)
    let dataColumn = chart.first.column + (chart.hasCategories ? 1 : 0)
    let category: String
    if chart.hasCategories {
      category =
        "<c:strRef><c:f>\(reference(dataRow, chart.last.row, chart.first.column))</c:f>"
        + "<c:strCache>\(stringCache(data.categories))</c:strCache></c:strRef>"
    } else {
      category = "<c:strLit>\(stringCache(data.categories))</c:strLit>"
    }
    let series = data.series.enumerated().map { index, item in
      let column = dataColumn + index
      let header: String
      if chart.hasHeader {
        header =
          "<c:tx><c:strRef><c:f>\(reference(chart.first.row, chart.first.row, column))</c:f>"
          + "<c:strCache>\(stringCache([item.name ?? ""]))</c:strCache></c:strRef></c:tx>"
      } else {
        header = ""
      }
      return "<c:ser><c:idx val=\"\(index)\"/><c:order val=\"\(index)\"/>" + header
        + seriesStyle(chart.kind, index: index, count: item.values.count)
        + "<c:cat>\(category)</c:cat>"
        + "<c:val><c:numRef><c:f>\(reference(dataRow, chart.last.row, column))</c:f>"
        + "<c:numCache>\(numberCache(item.values))</c:numCache></c:numRef></c:val></c:ser>"
    }.joined()
    let chartBody: String
    let axes: String
    switch chart.kind {
    case .column, .bar:
      let direction = chart.kind == .column ? "col" : "bar"
      chartBody =
        "<c:barChart><c:barDir val=\"\(direction)\"/><c:grouping val=\"clustered\"/>"
        + series + "<c:axId val=\"1\"/><c:axId val=\"2\"/></c:barChart>"
      axes = chartAxes(horizontal: chart.kind == .bar)
    case .line:
      chartBody =
        "<c:lineChart><c:grouping val=\"standard\"/>" + series
        + "<c:smooth val=\"0\"/><c:axId val=\"1\"/><c:axId val=\"2\"/></c:lineChart>"
      axes = chartAxes(horizontal: false)
    case .pie:
      chartBody = "<c:pieChart><c:varyColors val=\"1\"/>" + series + "</c:pieChart>"
      axes = ""
    }
    let showLegend = chart.kind == .pie || data.series.count > 1 || chart.hasHeader
    let legend =
      showLegend
      ? "<c:legend><c:legendPos val=\"b\"/><c:overlay val=\"0\"/></c:legend>" : ""
    let first = chart.first.description
    let last = chart.last.description
    let metadata =
      "<c:extLst><c:ext uri=\"\(folioChartExtension)\">"
      + "<folio:chart kind=\"\(chart.kind.rawValue)\" first=\"\(first)\" last=\"\(last)\" "
      + "header=\"\(chart.hasHeader ? 1 : 0)\" categories=\"\(chart.hasCategories ? 1 : 0)\"/>"
      + "</c:ext></c:extLst>"
    let xml = """
      <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
      <c:chartSpace xmlns:c="\(chartNamespace)" xmlns:a="\(drawingNamespace)" xmlns:folio="\(folioChartNamespace)"><c:chart><c:title><c:tx><c:rich><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>\(escape(title))</a:t></a:r></a:p></c:rich></c:tx></c:title><c:plotArea><c:layout/>\(chartBody)\(axes)</c:plotArea>\(legend)<c:plotVisOnly val="1"/></c:chart>\(metadata)</c:chartSpace>
      """
    return Data(xml.utf8)
  }

  private static func seriesStyle(_ kind: SheetChart.Kind, index: Int, count: Int) -> String {
    // Theme-less workbooks need explicit fills and strokes for chart series in other readers.
    let palette = ["217C66", "367CE8", "DA8425", "9859CB", "DB426E", "52A046", "815C46", "5156B7"]
    func solid(_ index: Int) -> String {
      "<a:solidFill><a:srgbClr val=\"\(palette[index % palette.count])\"/></a:solidFill>"
    }
    func coloredArea(_ index: Int) -> String {
      "<c:spPr>\(solid(index))<a:ln><a:noFill/></a:ln></c:spPr>"
    }
    switch kind {
    case .column, .bar: return coloredArea(index)
    case .line:
      let marker =
        count <= 30
        ? "<c:marker><c:symbol val=\"circle\"/><c:size val=\"5\"/>\(coloredArea(index))</c:marker>"
        : "<c:marker><c:symbol val=\"none\"/></c:marker>"
      return "<c:spPr><a:ln w=\"19050\">\(solid(index))</a:ln></c:spPr>" + marker
    case .pie:
      return (0..<count).map {
        "<c:dPt><c:idx val=\"\($0)\"/>\(coloredArea($0))</c:dPt>"
      }.joined()
    }
  }

  private static func chartAxes(horizontal: Bool) -> String {
    let categoryPosition = horizontal ? "l" : "b"
    let valuePosition = horizontal ? "b" : "l"
    return "<c:catAx><c:axId val=\"1\"/><c:scaling><c:orientation val=\"minMax\"/></c:scaling>"
      + "<c:axPos val=\"\(categoryPosition)\"/><c:crossAx val=\"2\"/></c:catAx>"
      + "<c:valAx><c:axId val=\"2\"/><c:scaling><c:orientation val=\"minMax\"/></c:scaling>"
      + "<c:axPos val=\"\(valuePosition)\"/><c:crossAx val=\"1\"/></c:valAx>"
  }

  private static func validChartText(_ text: String) -> Bool {
    text.utf16.count <= 32_767
      && text.unicodeScalars.allSatisfy {
        $0.value == 9 || $0.value == 10 || $0.value == 13 || (0x20...0xD7FF).contains($0.value)
          || (0xE000...0xFFFD).contains($0.value) || (0x10000...0x10FFFF).contains($0.value)
      }
  }

  static func readChart(_ bytes: Data, sheetName: String) throws -> (
    chart: SheetChart, title: String
  ) {
    let source = try document(bytes)
    guard let root = source.rootElement(), root.localName == "chartSpace",
      root.uri == chartNamespace,
      let extList = first(root, "extLst"), let ext = first(extList, "ext"),
      attribute(ext, "uri") == folioChartExtension, let meta = first(ext, "chart"),
      meta.uri == folioChartNamespace, let kindText = attribute(meta, "kind"),
      let kind = SheetChart.Kind(rawValue: kindText),
      let firstText = attribute(meta, "first"), let start = CellAddress(firstText),
      let lastText = attribute(meta, "last"), let end = CellAddress(lastText),
      let headerText = attribute(meta, "header"), ["0", "1"].contains(headerText),
      let categoryText = attribute(meta, "categories"), ["0", "1"].contains(categoryText)
    else { throw XLSXError.unsupportedFile }
    let chart = SheetChart(
      kind: kind, first: start, last: end, hasHeader: headerText == "1",
      hasCategories: categoryText == "1")
    guard chart.isValid, validSheetName(sheetName),
      let chartNode = first(root, "chart"), let titleNode = first(chartNode, "title"),
      let tx = first(titleNode, "tx"), let rich = first(tx, "rich"),
      let paragraph = first(rich, "p"),
      let run = first(paragraph, "r"), let titleElement = first(run, "t"),
      let plot = first(chartNode, "plotArea")
    else { throw XLSXError.unsupportedFile }
    let title = titleElement.stringValue ?? ""
    let elementName =
      switch kind {
      case .column, .bar: "barChart"
      case .line: "lineChart"
      case .pie: "pieChart"
      }
    guard let body = first(plot, elementName) else { throw XLSXError.unsupportedFile }
    let series = children(body, "ser")
    let firstRow = start.row + (chart.hasHeader ? 1 : 0)
    let firstColumn = start.column + (chart.hasCategories ? 1 : 0)
    let rowCount = end.row - firstRow + 1
    let seriesCount = kind == .pie ? 1 : end.column - firstColumn + 1
    guard series.count == seriesCount else { throw XLSXError.unsupportedFile }
    var values: [CellAddress: SheetValue] = [:]
    for (index, item) in series.enumerated() {
      let column = firstColumn + index
      if chart.hasHeader {
        guard let tx = first(item, "tx"), let ref = first(tx, "strRef"),
          let cache = first(ref, "strCache")
        else { throw XLSXError.unsupportedFile }
        let points = try chartCache(cache, count: 1)
        if let label = points[0], !label.isEmpty {
          values[CellAddress(row: start.row, column: column)] = .text(label)
        }
      }
      guard let val = first(item, "val"), let numRef = first(val, "numRef"),
        let cache = first(numRef, "numCache")
      else { throw XLSXError.unsupportedFile }
      let points = try chartCache(cache, count: rowCount)
      for (offset, raw) in points {
        guard let number = Double(raw), number.isFinite else { throw XLSXError.unsupportedFile }
        values[CellAddress(row: firstRow + offset, column: column)] = .number(number)
      }
      if chart.hasCategories && index == 0 {
        guard let cat = first(item, "cat"), let ref = first(cat, "strRef"),
          let cache = first(ref, "strCache")
        else { throw XLSXError.unsupportedFile }
        let labels = try chartCache(cache, count: rowCount)
        for (offset, label) in labels {
          values[CellAddress(row: firstRow + offset, column: start.column)] = .text(label)
        }
      }
    }
    let expected = try chartXML(
      chart, title: title, sheet: Worksheet(name: sheetName), values: values)
    let generated = try document(expected)
    guard sameDrawingXML(source, generated) else { throw XLSXError.unsupportedFile }
    return (chart, title)
  }

  private static func chartCache(_ cache: XMLElement, count: Int) throws -> [Int: String] {
    guard let countNode = first(cache, "ptCount"),
      attribute(countNode, "val").flatMap(Int.init) == count
    else { throw XLSXError.unsupportedFile }
    let points = children(cache, "pt")
    guard points.count <= count else { throw XLSXError.unsupportedFile }
    var result: [Int: String] = [:]
    for point in points {
      guard let index = attribute(point, "idx").flatMap(Int.init), (0..<count).contains(index),
        let value = first(point, "v")?.stringValue, validChartText(value), result[index] == nil
      else { throw XLSXError.unsupportedFile }
      result[index] = value
    }
    return result
  }
}
