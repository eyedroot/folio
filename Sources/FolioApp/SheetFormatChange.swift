import FolioSheets

struct SheetFormatChange {
  var reset = false
  var fontName: String?
  var fontSize: Int?
  var bold: Bool?
  var italic: Bool?
  var underline: Bool?
  var strikethrough: Bool?
  var textColor: UInt32??
  var fill: UInt32??
  var horizontal: SheetFormat.Alignment?
  var vertical: SheetFormat.Vertical?
  var wrap: Bool?
  var number: SheetFormat.Number?
  var borderPresets: [SheetBorderPreset] = []
  var border = SheetBorder()

  var isEmpty: Bool {
    !reset && fontName == nil && fontSize == nil && bold == nil && italic == nil
      && underline == nil && strikethrough == nil && textColor == nil && fill == nil
      && horizontal == nil && vertical == nil && wrap == nil && number == nil
      && borderPresets.isEmpty
  }

  func apply(
    to format: inout SheetFormat, at address: CellAddress, from first: CellAddress,
    to last: CellAddress
  ) {
    if reset { format = SheetFormat() }
    if let fontName { format.fontName = fontName }
    if let fontSize { format.fontSize = fontSize }
    if let bold { format.bold = bold }
    if let italic { format.italic = italic }
    if let underline { format.underline = underline }
    if let strikethrough { format.strikethrough = strikethrough }
    if let textColor { format.textColor = textColor }
    if let fill { format.fill = fill }
    if let horizontal { format.alignment = horizontal }
    if let vertical { format.vertical = vertical }
    if let wrap { format.wrap = wrap }
    if let number { format.number = number }
    for preset in borderPresets {
      preset.apply(to: &format, at: address, from: first, to: last, border: border)
    }
  }
}
