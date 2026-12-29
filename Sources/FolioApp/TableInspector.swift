import FolioCore
import FolioStrings
import SwiftUI

struct TableInspector: View {
  let selection: TableSelection
  let shownWidth: CGFloat
  let maximumWidth: CGFloat
  let textWidth: CGFloat
  let placement: MediaAlignment?
  let alignment: MediaAlignment?
  let tint: Color
  let update: (TableFormat) -> Void
  let place: @MainActor (MediaAlignment?) -> Void
  let align: @MainActor (MediaAlignment?) -> Void
  let perform: (TableCommand) -> Void
  let editBorders: (TableBorderScope) -> Void

  private enum Section {
    case table, cells, structure, layout

    var title: String {
      switch self {
      case .table: L("Entire Table")
      case .cells: L("Selected Cells")
      case .structure: L("Rows and Columns")
      case .layout: L("Size and Alignment")
      }
    }
  }

  @State private var chosenSection: Section?
  private var format: TableFormat { selection.format }
  private var selected: TableSpan { selection.area }
  private var columnCount: Int { selection.columnCount }
  private var section: Section {
    chosenSection ?? (selected.rows > 1 || selected.columns > 1 ? .cells : .table)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(L("Edit table")).interfaceFont(.headline)
        Spacer()
        Button(L("Reset Table Style")) { update(resetFormat) }
          .buttonStyle(.borderless).disabled(format == resetFormat)
      }
      Grid(horizontalSpacing: 6, verticalSpacing: 6) {
        GridRow {
          sectionButton(.table)
          sectionButton(.cells)
        }
        GridRow {
          sectionButton(.structure)
          sectionButton(.layout)
        }
      }
      Divider()
      VStack(alignment: .leading, spacing: 10) {
        switch section {
        case .table: tableControls
        case .cells: cellControls
        case .structure: structureControls
        case .layout: layoutControls
        }
      }
      .frame(maxWidth: .infinity, minHeight: 196, alignment: .topLeading)
      .interfaceFont(.subheadline)
      Divider()
      HStack(spacing: 6) {
        borderButton(.table, title: L("Table Borders…"))
        borderButton(.cells, title: L("Cell Borders…"))
          .disabled(!format.canSetBorder(in: selected))
      }
    }
    .padding(16).frame(width: 370).tint(tint)
    .onAppear { chosenSection = section }
  }

  private func sectionButton(_ choice: Section) -> some View {
    let active = section == choice
    let color: Color = active ? tint : .primary
    return TablePanelButton(
      title: choice.title, tint: tint, selected: active, action: { chosenSection = choice },
      icon: {
        switch choice {
        case .table, .cells:
          TableBorderSymbol(scope: choice == .table ? .table : .cells, color: color)
        case .structure, .layout:
          Image(
            systemName: choice == .structure ? "tablecells.badge.ellipsis" : "slider.horizontal.3"
          )
          .interfaceFont(20).foregroundStyle(color)
        }
      })
  }

  @ViewBuilder private var tableControls: some View {
    Text(L("Table Headers")).fontWeight(.medium)
    Grid(horizontalSpacing: 6, verticalSpacing: 6) {
      GridRow {
        headerButton(.horizontal)
        headerButton(.vertical)
      }
      GridRow {
        headerButton(.both)
        headerButton(.none)
      }
    }
    Divider()
    Toggle(isOn: Binding(get: { format.banded }, set: { value in change { $0.banded = value } })) {
      Text(L("Alternating Rows")).frame(maxWidth: .infinity, alignment: .leading)
    }
    .toggleStyle(.switch).controlSize(.small).frame(minHeight: 26)
    positionRow
  }

  private func headerButton(_ header: TableHeader) -> some View {
    let active = format.header == header
    return TablePanelButton(
      title: header.title, tint: tint, selected: active, action: { change { $0.header = header } },
      icon: { TableHeaderSymbol(header: header, color: active ? tint : .primary) })
  }

  @ViewBuilder private var cellControls: some View {
    let (fill, uniform) = selection.fillState
    HStack {
      Text(L("Cell Color")).fontWeight(.medium)
      Spacer()
      Text(uniform ? (fill?.title ?? L("No Fill")) : L("Mixed"))
        .interfaceFont(.caption).foregroundStyle(.secondary)
    }
    HStack(spacing: 0) {
      ForEach([nil] + TableFill.allCases.map(Optional.some), id: \.self) { option in
        if option != nil { Spacer(minLength: 0) }
        TableColorButton(
          title: option?.title ?? L("No Fill"), color: option?.color, emptySymbol: "slash.circle",
          tint: tint, selected: uniform && option == fill
        ) { perform(.fill(option)) }.hitTarget(2)
      }
    }
    .accessibilityElement(children: .contain).accessibilityLabel(L("Cell Color"))
    cellAlignmentRow
    Grid(horizontalSpacing: 6, verticalSpacing: 6) {
      GridRow {
        action(.merge)
        action(.unmerge)
      }
      GridRow {
        action(.mergeRight)
        action(.mergeDown)
      }
    }
    Text(L("Drag or Shift-click to select cells")).interfaceFont(.caption).foregroundStyle(
      .secondary
    )
    .fixedSize(horizontal: false, vertical: true)
  }

  @ViewBuilder private var structureControls: some View {
    Text(L("Insert")).fontWeight(.medium)
    Grid(horizontalSpacing: 6, verticalSpacing: 6) {
      GridRow {
        action(.addRowAbove)
        action(.addRowBelow)
      }
      GridRow {
        action(.addColumnLeft)
        action(.addColumnRight)
      }
    }
    columnAlignmentRow
    HStack(spacing: 6) {
      action(.deleteRows, role: .destructive)
      action(.deleteColumns, role: .destructive)
    }
  }

  @ViewBuilder private var layoutControls: some View {
    HStack(spacing: 16) {
      Stepper(
        value: Binding(
          get: { min(upperBound, max(minimumWidth, Double(shownWidth))) },
          set: { value in change { $0.width = value } }
        ), in: minimumWidth...upperBound, step: 20
      ) { dimension(L("Width"), points: Int(shownWidth)) }
      .accessibilityLabel(L("Width")).help(L("Width"))
      Stepper(
        value: Binding(
          get: { format.rowHeight ?? 37 },
          set: { value in change { $0.rowHeight = value == 37 ? nil : value } }
        ), in: 37...200, step: 5
      ) { dimension(L("Row Height"), points: Int(format.rowHeight ?? 37)) }
      .accessibilityLabel(L("Row Height")).help(L("Row Height"))
    }
    HStack(spacing: 6) {
      TablePanelButton(
        title: L("Text width"), tint: tint,
        action: {
          change {
            $0.width = columnCount > 5 || placement != nil ? max(minimumWidth, textWidth) : nil
          }
        }
      ) { Image(systemName: "arrow.left.and.right").interfaceFont(15) }
      .disabled(abs(shownWidth - textWidth) < 0.5 && format.width == nil)
      TablePanelButton(
        title: L("Equal Column Widths"), tint: tint, action: { change { $0.columnWeights = [] } }
      ) { Image(systemName: "rectangle.split.3x1").interfaceFont(15) }
      .disabled(format.columnWeights.isEmpty)
    }
    Divider()
    positionRow
    columnAlignmentRow
    cellAlignmentRow
  }

  private func dimension(_ title: String, points: Int) -> some View {
    HStack(spacing: 4) {
      Text(title).fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
      Text(L("\(points.formatted(.number.locale(Language.locale))) pt"))
        .monospacedDigit().foregroundStyle(.secondary).fixedSize()
    }
  }

  private var positionRow: some View {
    alignmentRow(
      L("Table Position"), position: true, isSelected: { placement == $0 }, select: place)
  }

  private var columnAlignmentRow: some View {
    alignmentRow(
      L("Alignment of column \(selected.origin.column + 1)"), isSelected: { alignment == $0 },
      select: align)
  }

  private var cellAlignmentRow: some View {
    alignmentRow(
      L("Cell alignment"), isSelected: selection.isAligned,
      enabled: { selection.canPerform(.align($0)) },
      select: { perform(.align($0)) })
  }

  private func alignmentRow(
    _ title: String, position: Bool = false, isSelected: @escaping (MediaAlignment?) -> Bool,
    enabled: @escaping (MediaAlignment?) -> Bool = { _ in true },
    select: @escaping @MainActor (MediaAlignment?) -> Void
  ) -> some View {
    HStack(spacing: 8) {
      Text(title).fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
      Button(L("Default")) { select(nil) }
        .buttonStyle(.borderless).disabled(isSelected(nil) || !enabled(nil))
      TableAlignmentStrip(
        tint: tint, position: position, isSelected: isSelected, enabled: enabled, select: select
      )
      .padding(2).background(.quaternary, in: RoundedRectangle(cornerRadius: 7))
    }
    .accessibilityElement(children: .contain).accessibilityLabel(title)
  }

  private func action(_ command: TableCommand, role: ButtonRole? = nil) -> some View {
    TablePanelButton(
      title: selection.title(command), tint: tint, role: role, action: { perform(command) },
      icon: {
        Image(systemName: command.symbol).interfaceFont(15)
          .foregroundStyle(role == .destructive ? Color.red : Color.primary)
      }
    )
    .disabled(!selection.canPerform(command))
  }

  private func borderButton(_ scope: TableBorderScope, title: String) -> some View {
    TablePanelButton(
      title: title, tint: tint, action: { editBorders(scope) },
      icon: { TableBorderSymbol(scope: scope, color: tint).scaleEffect(0.8) })
  }

  private var resetFormat: TableFormat {
    var result = TableFormat()
    for span in format.merges { result.merge(span) }
    return result
  }

  private var upperBound: Double { max(minimumWidth, min(6000, Double(maximumWidth))) }
  private var minimumWidth: Double { min(6000, max(60, Double(columnCount) * 60)) }

  private func change(_ edit: (inout TableFormat) -> Void) {
    var next = format
    edit(&next)
    update(next)
  }
}

private struct TableHeaderSymbol: View {
  let header: TableHeader
  let color: Color

  var body: some View {
    Canvas { context, _ in
      let outline = Path(roundedRect: CGRect(x: 1, y: 1, width: 24, height: 18), cornerRadius: 2)
      context.clip(to: outline)
      var band = Path()
      if header == .horizontal || header == .both {
        band.addRect(CGRect(x: 1, y: 1, width: 24, height: 6))
      }
      if header == .vertical || header == .both {
        band.addRect(CGRect(x: 1, y: 1, width: 8, height: 18))
      }
      context.fill(band, with: .color(color.opacity(0.65)))
      var grid = Path()
      for i in 1...2 {
        let x = CGFloat(i * 8 + 1)
        let y = CGFloat(i * 6 + 1)
        grid.move(to: CGPoint(x: x, y: 1))
        grid.addLine(to: CGPoint(x: x, y: 19))
        grid.move(to: CGPoint(x: 1, y: y))
        grid.addLine(to: CGPoint(x: 25, y: y))
      }
      context.stroke(grid, with: .color(color.opacity(0.35)), lineWidth: 1)
      context.stroke(outline, with: .color(color.opacity(0.55)), lineWidth: 2)
    }
    .frame(width: 26, height: 20)
  }
}

struct TableAlignmentButtons: View {
  let selection: TableSelection
  let tint: Color
  let perform: (TableCommand) -> Void

  var body: some View {
    TableAlignmentStrip(
      tint: tint, isSelected: selection.isAligned, enabled: { selection.canPerform(.align($0)) },
      select: { perform(.align($0)) }
    )
    .accessibilityElement(children: .contain)
    .accessibilityLabel(L("Cell alignment"))
  }
}

private struct TableAlignmentStrip: View {
  let tint: Color
  var position = false
  let isSelected: (MediaAlignment?) -> Bool
  let enabled: (MediaAlignment?) -> Bool
  let select: @MainActor (MediaAlignment?) -> Void

  var body: some View {
    HStack(spacing: 1) {
      ForEach(MediaAlignment.allCases, id: \.self) { alignment in
        let selected = isSelected(alignment)
        Button {
          select(selected ? nil : alignment)
        } label: {
          Image(systemName: position ? "align.horizontal." + alignment.rawValue : alignment.symbol)
            .interfaceFont(12, weight: .medium)
            .foregroundStyle(selected ? tint : Color.primary)
            .frame(width: 24, height: 22)
            .background(
              selected ? tint.opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!enabled(alignment))
        .help(alignment.name).accessibilityLabel(alignment.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
      }
    }
  }
}
