import FolioCore
import FolioStrings
import SwiftUI

struct TableBorderControls: View {
  let edit: TableBorderEdit
  let tint: Color
  let cancel: () -> Void
  let apply: () -> Bool
  @State private var rejected = false

  private static let widths: [Double] = [0.5, 1, 1.5, 2, 3, 4, 6]

  var body: some View {
    let summary = edit.summary
    let current = summary.first
    let colorName = summary.mixedColor ? L("Mixed") : current.color?.title ?? L("Default")
    let widthName = summary.mixedWidth ? L("Mixed") : Self.title(current.width)
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(L("Borders")).interfaceFont(.headline)
        Spacer()
        Button(L("Reset Borders")) { edit.reset() }.buttonStyle(.borderless)
          .disabled(!summary.mixedWidth && !summary.mixedColor && current == TableBorder())
      }
      Grid(horizontalSpacing: 6, verticalSpacing: 6) {
        GridRow {
          scopeButton(.cells)
          scopeButton(.table)
        }
        GridRow {
          scopeButton(.outside)
          scopeButton(.inside)
        }
      }
      Divider()
      heading(L("Border Color"), value: colorName)
      HStack(spacing: 5) {
        colorButton(nil, summary)
        colorButton(.ink, summary)
        ForEach(TableFill.allCases, id: \.self) { fill in colorButton(.palette(fill), summary) }
        ColorPicker(
          L("Custom Color"),
          selection: Binding(
            get: { current.color?.color ?? tint },
            set: { if let color = TableBorderColor(custom: $0) { edit.setColor(color) } }),
          supportsOpacity: false
        )
        .labelsHidden().frame(width: 48)
        .help(L("Custom Color")).accessibilityLabel(L("Custom Color"))
      }
      .accessibilityElement(children: .contain).accessibilityLabel(L("Border Color"))
      heading(L("Border Width"), value: widthName)
      HStack(spacing: 4) {
        widthButton(nil, summary)
        widthButton(0, summary)
        ForEach(Self.widths, id: \.self) { width in widthButton(width, summary) }
      }
      .accessibilityElement(children: .contain).accessibilityLabel(L("Border Width"))
      if rejected {
        Text(L("Could not apply borders. Reopen the table or select fewer cells."))
          .interfaceFont(.callout).foregroundStyle(.red).fixedSize(
            horizontal: false, vertical: true)
      }
      Divider()
      HStack {
        Spacer()
        Button(L("Cancel"), action: cancel).keyboardShortcut(.cancelAction)
        Button(L("Apply")) { if !apply() { rejected = true } }.keyboardShortcut(.defaultAction)
          .disabled(edit.target.format == edit.format)
      }
    }
    .padding(16).frame(width: 370).tint(tint)
    .onChange(of: edit.format) { rejected = false }
  }

  private func heading(_ title: String, value: String) -> some View {
    HStack {
      Text(title).interfaceFont(.subheadline, weight: .medium)
      Spacer()
      Text(value).interfaceFont(.caption).foregroundStyle(.secondary).monospacedDigit()
    }
  }

  private func scopeButton(_ scope: TableBorderScope) -> some View {
    let selected = edit.scope == scope
    return TablePanelButton(
      title: scope.title, tint: tint, selected: selected, action: { edit.scope = scope }
    ) {
      TableBorderSymbol(scope: scope, color: selected ? tint : .primary)
    }
    .disabled(scope == .cells && !edit.format.canSetBorder(in: edit.target.area))
  }

  private func colorButton(_ color: TableBorderColor?, _ summary: TableBorderSummary) -> some View {
    TableColorButton(
      title: color?.title ?? L("Default"), color: color?.color, emptySymbol: "arrow.uturn.backward",
      tint: tint, selected: !summary.mixedColor && color == summary.first.color
    ) { edit.setColor(color) }
  }

  private func widthButton(_ width: Double?, _ summary: TableBorderSummary) -> some View {
    let selected = !summary.mixedWidth && width == summary.first.width
    let title = Self.title(width)
    return Button {
      edit.setWidth(width)
    } label: {
      Group {
        if let width, width > 0 {
          VStack(spacing: 2) {
            Rectangle().frame(width: 22, height: width).frame(height: 11)
            Text(width, format: .number.locale(Language.locale))
              .interfaceFont(10, weight: .medium).monospacedDigit()
          }
        } else {
          Image(systemName: width == nil ? "arrow.uturn.backward" : "slash.circle")
            .interfaceFont(13)
        }
      }
      .foregroundStyle(selected ? tint : Color.primary)
      .frame(maxWidth: .infinity, minHeight: 34)
      .background(
        selected ? tint.opacity(0.14) : Color.primary.opacity(0.04),
        in: RoundedRectangle(cornerRadius: 6)
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain).help(title).accessibilityLabel(title)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  static func title(_ width: Double?) -> String {
    guard let width else { return L("Default") }
    return width == 0 ? L("No Border") : L("\(width.formatted(.number.locale(Language.locale))) pt")
  }
}

struct TableBorderSymbol: View {
  let scope: TableBorderScope
  let color: Color

  var body: some View {
    Canvas { context, _ in
      let rect = CGRect(x: 1, y: 1, width: 28, height: 20)
      var grid = Path()
      grid.move(to: CGPoint(x: 15, y: 1))
      grid.addLine(to: CGPoint(x: 15, y: 21))
      grid.move(to: CGPoint(x: 1, y: 11))
      grid.addLine(to: CGPoint(x: 29, y: 11))
      let outer = Path(roundedRect: rect, cornerRadius: 2)
      context.stroke(outer, with: .color(.secondary.opacity(0.35)), lineWidth: 1)
      context.stroke(grid, with: .color(.secondary.opacity(0.35)), lineWidth: 1)
      if scope == .table || scope == .outside {
        context.stroke(outer, with: .color(color), lineWidth: 1.5)
      }
      if scope == .table || scope == .inside {
        context.stroke(grid, with: .color(color), lineWidth: 1.5)
      }
      if scope == .cells {
        let cell = Path(roundedRect: CGRect(x: 1, y: 1, width: 14, height: 10), cornerRadius: 1)
        context.fill(cell, with: .color(color.opacity(0.14)))
        context.stroke(cell, with: .color(color), lineWidth: 1.5)
      }
    }
    .frame(width: 30, height: 22).accessibilityHidden(true)
  }
}
