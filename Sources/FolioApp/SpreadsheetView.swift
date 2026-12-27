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
      Text(issue).lineLimit(2).font(.callout)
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
  @FocusState private var focus: Field?
  private enum Field { case address, formula }

  var body: some View {
    HStack(spacing: 8) {
      TextField(L("Cell"), text: $address)
        .textFieldStyle(.plain).multilineTextAlignment(.center)
        .font(.system(size: 12, weight: .medium)).monospacedDigit()
        .frame(width: 84, height: 26)
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
        .overlay {
          RoundedRectangle(cornerRadius: 6)
            .strokeBorder(focus == .address ? tint : .clear, lineWidth: 1.5)
        }
        .focused($focus, equals: .address)
        .onSubmit {
          if session.go(to: address) { session.gridFocus += 1 } else { NSSound.beep() }
          address = session.selectionLabel
        }
        .onExitCommand(perform: cancel)
        .help(L("Go to a cell or range")).accessibilityLabel(L("Cell address"))
        .accessibilityIdentifier("sheet-address")
      Text("fx").font(.system(size: 13, weight: .medium, design: .serif)).italic()
        .foregroundStyle(.secondary).accessibilityHidden(true)
      TextField(L("Value or =formula"), text: $session.formula)
        .textFieldStyle(.plain).font(.system(size: 13))
        .frame(maxWidth: .infinity, minHeight: 26)
        .focused($focus, equals: .formula)
        .onSubmit {
          session.commitFormula()
          session.move(rows: 1)
          session.gridFocus += 1
        }
        .onExitCommand(perform: cancel)
        .accessibilityLabel(L("Cell contents")).accessibilityIdentifier("sheet-formula")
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
    .onChange(of: focus) { old, _ in
      if old == .formula { session.commitFormula() }
      if old == .address { address = session.selectionLabel }
    }
  }

  private func cancel() {
    session.cancelFormula()
    address = session.selectionLabel
    session.gridFocus += 1
  }
}

private struct SheetTabs: View {
  let session: SpreadsheetSession
  let tint: Color

  var body: some View {
    HStack(spacing: 6) {
      ScrollViewReader { proxy in
        ScrollView(.horizontal) {
          HStack(spacing: 4) {
            ForEach(Array(session.sheetNames.enumerated()), id: \.offset) { index, name in
              let selected = index == session.activeSheet
              Button {
                session.useSheet(index)
              } label: {
                Text(name).lineLimit(1)
                  .font(.system(size: 12, weight: selected ? .semibold : .regular))
                  .foregroundStyle(selected ? tint : .secondary)
                  .padding(.horizontal, 12).frame(height: 24)
                  .background(
                    selected ? tint.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 7)
                  )
                  .contentShape(Rectangle())
              }
              .buttonStyle(.plain).id(index)
              .accessibilityLabel(L("Worksheet \(name)"))
              .accessibilityAddTraits(selected ? .isSelected : [])
            }
          }
        }
        .scrollIndicators(.never)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: session.activeSheet) { _, index in proxy.scrollTo(index) }
      }
      Button {
        session.addSheet()
      } label: {
        Image(systemName: "plus").font(.system(size: 12, weight: .medium))
          .frame(width: 26, height: 24).hitTarget(5)
      }
      .buttonStyle(.plain).foregroundStyle(.secondary)
      .disabled(!session.supportsFormatting)
      .help(
        session.supportsFormatting
          ? L("Add worksheet") : L("Worksheets cannot be added to this file.")
      )
      .accessibilityLabel(L("Add worksheet"))
    }.padding(.horizontal, 12).frame(height: 34)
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
    .font(.system(size: 12)).foregroundStyle(.secondary)
    .padding(.horizontal, 23).frame(height: 41)
  }
}

struct SheetTools: View {
  let model: Workspace
  let session: SpreadsheetSession
  let itemWidth: CGFloat

  var body: some View {
    let format = session.format(at: session.selection)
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
      toggle("wonsign", L("Currency"), on: format.number == .currency) {
        session.toggleNumber(.currency)
      }
      toggle("percent", L("Percent"), on: format.number == .percent) {
        session.toggleNumber(.percent)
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
    }
    .environment(\.toolbarGlyphWidth, itemWidth)
    .toolbarCapsule()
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
  fileprivate var title: String {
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
  fileprivate var title: String {
    switch self {
    case .automatic: L("Automatic")
    case .number: L("Number (1,234.50)")
    case .percent: L("Percent (12.5%)")
    case .currency: L("Currency (₩1,235)")
    }
  }
}
