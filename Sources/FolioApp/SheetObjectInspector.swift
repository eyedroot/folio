import FolioCore
import FolioSheets
import FolioStrings
import SwiftUI

struct SheetObjectInspector: View {
  let session: SpreadsheetSession
  @State var item: SheetDrawing
  @State private var chartRange = ""
  @FocusState private var focusText: Bool
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(item.title).interfaceFont(.headline)
      switch item.content {
      case .image: EmptyView()
      case .shape(let shape): shapeControls(shape)
      case .chart(let chart): chartControls(chart)
      }
      Divider()
      Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
        GridRow {
          dimension("X", value: $item.frame.origin.x)
          dimension("Y", value: $item.frame.origin.y)
        }
        GridRow {
          dimension(L("Width"), value: $item.frame.size.width)
          dimension(L("Height"), value: $item.frame.size.height)
        }
      }
      HStack {
        Spacer()
        Button(L("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
        Button(L("Apply")) {
          session.updateDrawing(item)
          dismiss()
        }.keyboardShortcut(.defaultAction).disabled(!item.isValid || emptyTextBox || !validRange)
      }
    }
    .padding(20).frame(width: 400)
    .onAppear {
      if case .chart(let chart) = item.content {
        chartRange = "\(chart.first):\(chart.last)"
      }
      focusText = true
    }
  }

  private var validRange: Bool {
    guard case .chart = item.content else { return true }
    return CellAddress.endpoints(chartRange) != nil
  }

  private var emptyTextBox: Bool {
    if case .shape(.textBox) = item.content { return item.text.isEmpty }
    return false
  }

  private func dimension(_ label: String, value: Binding<CGFloat>) -> some View {
    HStack(spacing: 6) {
      Text(label).frame(minWidth: 48, alignment: .leading)
      TextField(
        label,
        value: Binding<Double>(
          get: { Double(value.wrappedValue) },
          set: { value.wrappedValue = CGFloat($0) }),
        format: .number.precision(.fractionLength(0...1)).locale(Language.locale)
      )
      .labelsHidden().monospacedDigit().accessibilityLabel(label)
      .multilineTextAlignment(.trailing).frame(minWidth: 68)
    }
  }

  private func shapeControls(_ shape: SheetDrawing.Shape) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      if !shape.isLine {
        TextField(L("Edit Text"), text: $item.text, axis: .vertical)
          .lineLimit(2...5).focused($focusText)
        HStack {
          ColorPicker(
            L("Text Color"),
            selection: Binding(
              get: { TableBorderColor.rgb(item.textColor).color },
              set: { if case .rgb(let rgb) = TableBorderColor(custom: $0) { item.textColor = rgb } }
            ), supportsOpacity: false)
          Spacer()
          Stepper(
            L("\(Int(item.fontSize).formatted(.number.locale(Language.locale))) pt"),
            value: $item.fontSize, in: 6...96
          ).accessibilityLabel(L("Font Size"))
        }
        colorControl(L("Fill Color"), color: $item.fill)
      }
      colorControl(L("Border Color"), color: $item.stroke)
      HStack {
        Text(L("Border Width"))
        Spacer()
        Stepper(
          L("\(item.lineWidth.formatted(.number.locale(Language.locale))) pt"),
          value: $item.lineWidth, in: 0.5...12, step: 0.5)
      }.disabled(item.stroke == nil)
    }
  }

  private func colorControl(_ name: String, color: Binding<UInt32?>) -> some View {
    HStack {
      Toggle(
        name,
        isOn: Binding(
          get: { color.wrappedValue != nil },
          set: { color.wrappedValue = $0 ? 0x187B68 : nil }
        )
      ).toggleStyle(.checkbox)
      Spacer()
      ColorPicker(
        name,
        selection: Binding(
          get: { TableBorderColor.rgb(color.wrappedValue ?? 0x187B68).color },
          set: { if case .rgb(let rgb) = TableBorderColor(custom: $0) { color.wrappedValue = rgb } }
        ), supportsOpacity: false
      ).labelsHidden().accessibilityLabel(name)
    }
  }

  private func chartControls(_ chart: SheetChart) -> some View {
    func binding<T>(_ path: WritableKeyPath<SheetChart, T>) -> Binding<T> {
      Binding(
        get: { chart[keyPath: path] },
        set: { value in
          guard case .chart(var current) = item.content else { return }
          current[keyPath: path] = value
          item.content = .chart(current)
        })
    }
    return VStack(alignment: .leading, spacing: 12) {
      TextField(L("Chart Title"), text: $item.text).focused($focusText)
      Picker(L("Chart"), selection: binding(\.kind)) {
        ForEach(SheetChart.Kind.allCases, id: \.self) { kind in
          Label(kind.title, systemImage: kind.symbol).tag(kind)
        }
      }
      HStack {
        Text(L("Data Range"))
        TextField(L("Data Range"), text: $chartRange)
          .interfaceFont(13, design: .monospaced).labelsHidden()
          .onChange(of: chartRange) { _, label in
            guard let (first, last) = CellAddress.endpoints(label),
              case .chart(var current) = item.content
            else { return }
            current.first = CellAddress(
              row: min(first.row, last.row), column: min(first.column, last.column))
            current.last = CellAddress(
              row: max(first.row, last.row), column: max(first.column, last.column))
            if first.row == last.row { current.hasHeader = false }
            if first.column == last.column { current.hasCategories = false }
            item.content = .chart(current)
          }
      }
      HStack {
        Toggle(L("First Row"), isOn: binding(\.hasHeader)).disabled(
          chart.first.row == chart.last.row)
        Toggle(L("First Column"), isOn: binding(\.hasCategories))
          .disabled(chart.first.column == chart.last.column)
      }.toggleStyle(.checkbox)
    }
  }
}
