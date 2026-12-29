import AppKit
import FolioCore
import FolioSheets
import FolioStrings
import SwiftUI

struct SheetFormatInspector: View {
  let session: SpreadsheetSession
  let tint: Color
  @State private var change = SheetFormatChange()
  @State private var section: Section = .font
  @State private var initial: SheetFormat
  @State private var first: CellAddress
  @State private var last: CellAddress
  @State private var selectedAxis: SheetAxis?
  @State private var sheetID: UUID

  private enum Section: CaseIterable {
    case font, color, borders
    var title: String {
      switch self {
      case .font: L("Font")
      case .color: L("Color")
      case .borders: L("Borders")
      }
    }
  }

  init(session: SpreadsheetSession, tint: Color) {
    self.session = session
    self.tint = tint
    _initial = State(initialValue: session.format(at: session.selection))
    _first = State(initialValue: session.topLeft)
    _last = State(initialValue: session.bottomRight)
    _selectedAxis = State(initialValue: session.selectedAxis)
    _sheetID = State(initialValue: session.sheet.id)
  }

  private var base: SheetFormat { change.reset ? SheetFormat() : initial }
  private var selectionUnchanged: Bool {
    session.sheet.id == sheetID && session.topLeft == first && session.bottomRight == last
      && session.selectedAxis == selectedAxis
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text(L("Cell Format")).interfaceFont(.headline)
        Spacer()
        Text(session.selectionLabel).interfaceFont(.caption, design: .monospaced).foregroundStyle(
          .secondary)
      }
      Picker(L("Cell Format"), selection: $section) {
        ForEach(Section.allCases, id: \.self) { Text($0.title).tag($0) }
      }.pickerStyle(.segmented).labelsHidden()
      Divider()
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          switch section {
          case .font: fontControls
          case .color: colorControls
          case .borders: borderControls
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
      }
      .frame(minHeight: 215, maxHeight: 310)
      Divider()
      HStack {
        Button(L("Clear Formatting")) {
          change = SheetFormatChange()
          change.reset = true
        }
        .buttonStyle(.borderless)
        Spacer(minLength: 4)
        Button(L("Cancel")) { session.showingFormat = false }
          .keyboardShortcut(.cancelAction)
        Button(L("Apply"), action: apply).keyboardShortcut(.defaultAction)
          .disabled(change.isEmpty || !selectionUnchanged)
      }
    }
    .padding(16).frame(width: 370).tint(tint)
  }

  private var fontControls: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(L("Font")).frame(width: 84, alignment: .leading)
        Picker(
          L("Font"),
          selection: Binding(
            get: { change.fontName ?? base.fontName }, set: { change.fontName = $0 }
          )
        ) {
          ForEach(fontFamilies, id: \.self) { Text($0).tag($0) }
        }.labelsHidden().frame(maxWidth: .infinity)
      }
      HStack {
        Text(L("Font Size")).frame(width: 84, alignment: .leading)
        Stepper(
          value: Binding(
            get: { change.fontSize ?? base.fontSize }, set: { change.fontSize = $0 }
          ), in: 6...72
        ) {
          Text(
            L("\((change.fontSize ?? base.fontSize).formatted(.number.locale(Language.locale))) pt")
          )
          .monospacedDigit()
        }.accessibilityLabel(L("Font Size"))
      }
      HStack(spacing: 5) {
        styleButton("bold", L("Bold"), value: change.bold ?? base.bold) { change.bold = $0 }
        styleButton("italic", L("Italic"), value: change.italic ?? base.italic) {
          change.italic = $0
        }
        styleButton("underline", L("Underline"), value: change.underline ?? base.underline) {
          change.underline = $0
        }
        styleButton(
          "strikethrough", L("Strikethrough"), value: change.strikethrough ?? base.strikethrough
        ) {
          change.strikethrough = $0
        }
        Spacer(minLength: 0)
        Toggle(
          L("Wrap Text"),
          isOn: Binding(
            get: { change.wrap ?? base.wrap }, set: { change.wrap = $0 }
          )
        ).toggleStyle(.checkbox)
      }
      Divider()
      Picker(
        L("Cell alignment"),
        selection: Binding(
          get: { change.horizontal ?? base.alignment }, set: { change.horizontal = $0 }
        )
      ) {
        ForEach(SheetFormat.Alignment.allCases, id: \.self) { Text($0.title).tag($0) }
      }
      Picker(
        L("Vertical Alignment"),
        selection: Binding(
          get: { change.vertical ?? base.vertical }, set: { change.vertical = $0 }
        )
      ) {
        ForEach(SheetFormat.Vertical.allCases, id: \.self) { value in
          Text(verticalTitle(value)).tag(value)
        }
      }
      Picker(
        L("Number format"),
        selection: Binding(
          get: { change.number ?? base.number }, set: { change.number = $0 }
        )
      ) {
        ForEach(SheetFormat.Number.allCases, id: \.self) { Text($0.title).tag($0) }
      }
    }.interfaceFont(.subheadline)
  }

  private var fontFamilies: [String] {
    let current = change.fontName ?? base.fontName
    return Array(Set(NSFontManager.shared.availableFontFamilies + [current])).sorted {
      $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
    }
  }

  private func styleButton(
    _ symbol: String, _ title: String, value: Bool, set: @escaping (Bool) -> Void
  ) -> some View {
    Button {
      set(!value)
    } label: {
      Image(systemName: symbol).interfaceFont(14, weight: .medium)
        .frame(width: 29, height: 28)
        .foregroundStyle(value ? tint : Color.primary)
        .background(
          value ? tint.opacity(0.16) : Color.primary.opacity(0.04),
          in: RoundedRectangle(cornerRadius: 6))
    }
    .buttonStyle(.plain).help(title).accessibilityLabel(title)
    .accessibilityAddTraits(value ? .isSelected : [])
  }

  private var colorControls: some View {
    VStack(alignment: .leading, spacing: 16) {
      colorRow(
        L("Cell Color"), value: change.fill ?? base.fill, empty: L("No Fill"),
        palette: TableFill.allCases.map(\.cellRGB)
      ) {
        change.fill = .some($0)
      }
      colorRow(L("Text Color"), value: change.textColor ?? base.textColor, empty: L("Default")) {
        change.textColor = .some($0)
      }
    }
  }

  private func colorRow(
    _ title: String, value: UInt32?, empty: String, palette: [UInt32] = Self.palette,
    set: @escaping (UInt32?) -> Void
  ) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title).interfaceFont(.subheadline, weight: .medium)
      HStack(spacing: 3) {
        TableColorButton(
          title: empty, color: nil, emptySymbol: "slash.circle", tint: tint,
          selected: value == nil
        ) { set(nil) }
        ForEach(palette, id: \.self) { rgb in
          TableColorButton(
            title: TableFill.allCases.first(where: { $0.cellRGB == rgb })?.title
              ?? String(format: "#%06X", rgb),
            color: TableBorderColor.rgb(rgb).color,
            emptySymbol: "slash.circle", tint: tint, selected: value == rgb
          ) { set(rgb) }
        }
        Spacer(minLength: 0)
        ColorPicker(
          L("Custom Color"),
          selection: Binding(
            get: { value.map { TableBorderColor.rgb($0).color } ?? tint },
            set: { if case .rgb(let rgb) = TableBorderColor(custom: $0) { set(rgb) } }
          ), supportsOpacity: false
        )
        .labelsHidden().frame(width: 40)
        .help(L("Custom Color")).accessibilityLabel(L("Custom Color"))
      }.accessibilityElement(children: .contain).accessibilityLabel(title)
    }
  }

  private static let palette: [UInt32] = [
    0x222222, 0x808080, 0xE35B50, 0xEF922C, 0xF3CB43,
    0x60AE6D, 0x3F9DA7, 0x4A7DD5, 0xA66BCD, 0xFFFFFF,
  ]

  private var borderControls: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(L("Borders")).interfaceFont(.subheadline, weight: .medium)
      LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
        ForEach(SheetBorderPreset.allCases, id: \.self) { preset in
          TablePanelButton(
            title: preset.title, tint: tint,
            selected: change.borderPresets.last == preset,
            action: { change.borderPresets.append(preset) }
          ) {
            Image(systemName: preset.symbol).interfaceFont(14)
          }
        }
      }
      Picker(L("Line Style"), selection: $change.border.line) {
        ForEach(SheetBorder.Line.allCases, id: \.self) { line in
          Text(lineTitle(line)).tag(line)
        }
      }
      colorRow(L("Border Color"), value: change.border.color, empty: L("Default")) {
        change.border.color = $0
      }
    }
  }

  private func verticalTitle(_ value: SheetFormat.Vertical) -> String {
    switch value {
    case .top: L("Top")
    case .center: L("Center")
    case .bottom: L("Bottom")
    }
  }

  private func lineTitle(_ value: SheetBorder.Line) -> String {
    switch value {
    case .thin: L("Thin")
    case .medium: L("Medium")
    case .thick: L("Thick")
    case .dashed: L("Dashed")
    case .dotted: L("Dotted")
    case .double: L("Double")
    }
  }

  private func apply() {
    guard selectionUnchanged, !change.isEmpty else { return }
    let patch = change
    let applied = session.formatRange { format, address in
      patch.apply(to: &format, at: address, from: first, to: last)
    }
    if applied { session.showingFormat = false }
  }
}
