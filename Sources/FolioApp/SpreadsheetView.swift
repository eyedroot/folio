import FolioSheets
import FolioStrings
import SwiftUI

struct SpreadsheetView: View {
  let model: Workspace
  @Bindable var session: SpreadsheetSession
  @State private var confirmReload = false

  var body: some View {
    VStack(spacing: 0) {
      if let issue = session.issue { issueBanner(issue) }
      FormulaBar(session: session, tint: model.preferences.tint)
      Divider()
      SheetGrid(session: session, accent: model.preferences.accent)
        .id(session.id)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
      Divider()
      SheetTabs(session: session, tint: model.preferences.tint)
      Divider()
      SpreadsheetStatus(model: model, session: session)
    }
    .disabled(model.switching)
    .sheet(item: $session.drawingEditor, onDismiss: { session.focusObject() }) { item in
      SheetObjectInspector(session: session, item: item).tint(model.preferences.tint)
    }
    .alert(
      L("Spreadsheet"),
      isPresented: Binding(get: { session.notice != nil }, set: { if !$0 { session.notice = nil } })
    ) {
      Button(L("OK")) { session.notice = nil }
    } message: {
      Text(session.notice ?? "")
    }
    .confirmationDialog(
      L("Discard your edits and open the original again?"), isPresented: $confirmReload
    ) {
      Button(L("Discard and Reopen"), role: .destructive) {
        Task { await model.recoverWorkbook(asCopy: false) }
      }
      Button(L("Cancel"), role: .cancel) {}
    } message: {
      Text(L("Unsaved cells cannot be brought back. The original on disk stays as it is."))
    }
  }

  private func issueBanner(_ issue: String) -> some View {
    HStack {
      Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
      Text(issue).lineLimit(2).interfaceFont(.callout)
      Spacer()
      if session.dirty {
        Button(L("Reopen Original…")) { confirmReload = true }
        Button(L("Save as Copy")) { Task { await model.recoverWorkbook(asCopy: true) } }
      } else {
        Button(L("Check Again")) { Task { await model.recoverWorkbook(asCopy: false) } }
      }
    }.padding(12).background(.orange.opacity(0.11))
  }
}

private struct FormulaBar: View {
  @Bindable var session: SpreadsheetSession
  let tint: Color
  @State private var address = ""
  @FocusState private var addressFocused: Bool

  var body: some View {
    HStack(spacing: 8) {
      TextField(L("Cell"), text: $address)
        .textFieldStyle(.plain).multilineTextAlignment(.center)
        .interfaceFont(12, weight: .medium).monospacedDigit()
        .frame(width: 84, height: 26)
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
        .overlay {
          RoundedRectangle(cornerRadius: 6)
            .strokeBorder(addressFocused ? tint : .clear, lineWidth: 1.5)
        }
        .focused($addressFocused)
        .onSubmit {
          if session.go(to: address) { session.gridFocus += 1 } else { NSSound.beep() }
          address = session.selectionLabel
        }
        .onExitCommand(perform: cancel)
        .help(L("Go to a cell or range")).accessibilityLabel(L("Cell address"))
        .accessibilityIdentifier("sheet-address")
      Text("fx").interfaceFont(13, weight: .medium, design: .serif).italic()
        .foregroundStyle(.secondary).accessibilityHidden(true)
      SheetFormulaInput(session: session, value: session.formula)
        .id(session.id)
        .frame(maxWidth: .infinity, minHeight: 26)
      if !session.supportsFormatting {
        Image(systemName: "info.circle").foregroundStyle(.secondary)
          .help(
            L("Formats made in other apps stay in the file. Only cell values can be edited here.")
          )
          .accessibilityLabel(L("Only cell values can be edited"))
      }
    }
    .padding(.horizontal, 12).frame(height: 40)
    .onChange(of: session.selectionLabel, initial: true) { _, label in address = label }
    .onChange(of: addressFocused) { _, focused in
      if !focused { address = session.selectionLabel }
    }
  }

  private func cancel() {
    session.cancelFormula()
    address = session.selectionLabel
    session.gridFocus += 1
  }
}

private struct SpreadsheetStatus: View {
  let model: Workspace
  let session: SpreadsheetSession

  var body: some View {
    HStack(spacing: 7) {
      Image(systemName: "tablecells")
      Text(session.path).lineLimit(1).truncationMode(.middle)
      Spacer()
      if session.saving {
        Text(L("Saving…"))
      } else if session.dirty || session.pendingInput {
        Text(L("Not saved")).foregroundStyle(.orange)
      } else {
        Image(systemName: "checkmark.circle").help(L("Saved on this Mac")).accessibilityLabel(
          L("Saved on this Mac"))
      }
      Button {
        Task { await model.showHistory() }
      } label: {
        Label(L("Revision History"), systemImage: "clock.arrow.circlepath").hitTarget(8)
      }
      .buttonStyle(.plain).fixedSize().shortcutTip(model.preferences.help(.history))
      .accessibilityHint(L("See earlier versions of this spreadsheet"))
    }
    .interfaceFont(12).foregroundStyle(.secondary)
    .padding(.horizontal, 23).frame(height: 41)
  }
}

struct SheetTools: View {
  let model: Workspace
  @Bindable var session: SpreadsheetSession
  let itemWidth: CGFloat

  var body: some View {
    let format = session.format(at: session.selection)
    HStack(spacing: 0) {
      if let object = session.selectedDrawing {
        ToolButton("slider.horizontal.3", L("Edit")) { session.editDrawing(object.id) }
        ToolButton("plus.square.on.square", L("Duplicate")) { session.duplicateDrawing() }
        ToolButton("square.3.layers.3d.top.filled", L("Bring to Front")) {
          session.reorderDrawing(toFront: true)
        }
        ToolButton("square.3.layers.3d.bottom.filled", L("Send to Back")) {
          session.reorderDrawing(toFront: false)
        }
        ToolButton("trash", L("Delete")) { session.removeDrawing() }
      } else {
        cellTools(format: format)
      }
      insertionMenu
    }
    .environment(\.toolbarGlyphWidth, itemWidth)
    .toolbarCapsule()
    .disabled(model.switching)
  }

  private var insertionMenu: some View {
    Menu {
      Button {
        session.autoSum()
      } label: {
        Label(L("AutoSum"), systemImage: "sum")
      }
      .disabled(session.selectedDrawingID != nil || session.selectedAxis != nil)
      Divider()
      Group {
        Button {
          Task { await model.chooseSheetImage() }
        } label: {
          Label(L("Insert Image"), systemImage: "photo")
        }
        Button {
          session.insertShape(.textBox)
        } label: {
          Label(L("Text Box"), systemImage: "textformat")
        }
        Menu {
          ForEach(SheetDrawing.Shape.allCases.filter { $0 != .textBox }, id: \.self) { shape in
            Button {
              session.insertShape(shape)
            } label: {
              Label(shape.title, systemImage: shape.symbol)
            }
          }
        } label: {
          Label(L("Shape"), systemImage: "square.on.circle")
        }
        Menu {
          ForEach(SheetChart.Kind.allCases, id: \.self) { kind in
            Button {
              session.insertChart(kind)
            } label: {
              Label(kind.title, systemImage: kind.symbol)
            }
          }
        } label: {
          Label(L("Chart"), systemImage: "chart.bar")
        }
      }.disabled(!session.supportsDrawings)
    } label: {
      ToolbarGlyph(symbol: "plus.rectangle")
    }
    .modifier(ToolMenu(name: L("Insert"), width: itemWidth))
  }

  private func cellTools(format: SheetFormat) -> some View {
    HStack(spacing: 0) {
      toggle("bold", model.preferences.help(.bold), on: format.bold) { session.toggleBold() }
      toggle("italic", model.preferences.help(.italic), on: format.italic) {
        session.toggleItalic()
      }
      Menu {
        ForEach(SheetFormat.Alignment.allCases, id: \.self) { value in
          Button {
            session.setFormat { $0.alignment = value }
          } label: {
            Label(
              value.title, systemImage: format.alignment == value ? "checkmark" : value.symbol)
          }
        }
      } label: {
        ToolbarGlyph(symbol: format.alignment.symbol)
      }.modifier(ToolMenu(name: L("Cell alignment"), width: itemWidth))
      if itemWidth >= ToolbarMetrics.button {
        toggle("wonsign", L("Currency"), on: format.number == .currency) {
          session.toggleNumber(.currency)
        }
        toggle("percent", L("Percent"), on: format.number == .percent) {
          session.toggleNumber(.percent)
        }
      }
      Menu {
        ForEach(SheetFormat.Number.allCases, id: \.self) { value in
          Button {
            session.setFormat { $0.number = value }
          } label: {
            if format.number == value {
              Label(value.title, systemImage: "checkmark")
            } else {
              Text(value.title)
            }
          }
        }
      } label: {
        ToolbarGlyph(symbol: "number")
      }.modifier(ToolMenu(name: L("Number format"), width: itemWidth))
      Menu {
        ForEach(SheetBorderPreset.allCases, id: \.self) { preset in
          Button {
            session.applyBorders(preset)
          } label: {
            Label(preset.title, systemImage: preset.symbol)
          }
        }
      } label: {
        ToolbarGlyph(symbol: "square.grid.2x2")
      }
      .modifier(ToolMenu(name: L("Borders"), width: itemWidth))
      ToolButton(
        "paintpalette",
        model.preferences.help(.cellFormat, tabNavigation: model.usesTabShortcuts)
      ) {
        model.perform(.cellFormat)
      }
      .popover(isPresented: $session.showingFormat, arrowEdge: .bottom) {
        SheetFormatInspector(session: session, tint: model.preferences.tint)
      }
    }
    .disabled(!session.supportsFormatting || model.switching)
    .opacity(session.supportsFormatting ? 1 : 0.45)
  }

  private func toggle(
    _ symbol: String, _ help: String, on: Bool, action: @escaping () -> Void
  ) -> some View {
    ToolButton(symbol, help, action: action)
      .foregroundStyle(on ? model.preferences.tint : Color(nsColor: .labelColor))
      .accessibilityAddTraits(on ? .isSelected : [])
  }
}

private struct ToolMenu: ViewModifier {
  let name: String
  let width: CGFloat
  func body(content: Content) -> some View {
    content.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
      .frame(width: width, height: ToolbarMetrics.button)
      .shortcutTip(name).accessibilityLabel(name)
  }
}

extension SheetFormat.Alignment {
  var title: String {
    switch self {
    case .automatic: L("Automatic")
    case .left: L("Left")
    case .center: L("Center")
    case .right: L("Right")
    }
  }
  fileprivate var symbol: String {
    switch self {
    case .automatic, .left: "text.alignleft"
    case .center: "text.aligncenter"
    case .right: "text.alignright"
    }
  }
}

extension SheetFormat.Number {
  var title: String {
    switch self {
    case .automatic: L("Automatic")
    case .number: L("Number (1,234.50)")
    case .percent: L("Percent (12.5%)")
    case .currency: L("Currency (₩1,235)")
    case .integer: L("Integer")
    case .date: L("Date")
    case .time: L("Time")
    case .dateTime: L("Date and Time")
    case .scientific: L("Scientific")
    }
  }
}
