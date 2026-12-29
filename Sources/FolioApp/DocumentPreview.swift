import FolioCore
import FolioStrings
import QuickLookUI
import SwiftUI

enum FileOpening {
  case preference, folio, defaultApp
}

struct DocumentPreview: Identifiable {
  enum Content {
    case pdf(PDFReader)
    case json(JSONReader)
    case csv(String, DelimitedText?)
    case xls(URL)
    case external
  }
  let id = UUID()
  let path: String
  let content: Content
  let source: String?
  let sourceOffset: CGFloat?
  let modified: Date?

  var pdf: PDFReader? {
    if case .pdf(let reader) = content { return reader }
    return nil
  }

  var json: JSONReader? {
    if case .json(let reader) = content { return reader }
    return nil
  }

  @MainActor static func load(path: String, vault: Vault, fragment: String?) async throws -> Content
  {
    switch path.vaultFileKind {
    case .pdf:
      let document = try await PDFReader.read(path, from: vault)
      return .pdf(PDFReader(document: document, fragment: fragment))
    case .json:
      let (original, formatted) = try await Task.detached(priority: .userInitiated) {
        let source = JSONSource(try vault.readTextDocument(path))
        try Task.checkCancellation()
        return (source, source.formatted())
      }.value
      return .json(JSONReader(original: original, formatted: formatted))
    case .csv:
      let (text, table) = try await Task.detached(priority: .userInitiated) {
        let text = try vault.readTextDocument(path)
        return (text, try? DelimitedText(text, separator: ","))
      }.value
      return .csv(text, table)
    case .xls:
      let url = try await Task.detached(priority: .userInitiated) { try vault.documentURL(path) }
        .value
      return .xls(url)
    default: throw VaultError.invalidPath
    }
  }
}

struct DocumentPreviewView: View {
  let model: Workspace
  let preview: DocumentPreview

  var body: some View {
    VStack(spacing: 0) {
      Group {
        switch preview.content {
        case .pdf(let reader):
          PDFReaderView(reader: reader, preferences: model.preferences)
        case .json(let reader):
          JSONReaderView(reader: reader)
        case .csv(let text, let table):
          CSVDocumentView(text: text, table: table)
        case .xls(let url):
          SystemPreview(url: url)
        case .external:
          VStack(spacing: 14) {
            Image(systemName: "doc").font(.system(size: 32, weight: .light)).foregroundStyle(
              .secondary)
            Text((preview.path as NSString).lastPathComponent)
              .interfaceFont(.headline).lineLimit(2).truncationMode(.middle)
            Button(L("Open in Default App")) { open(.defaultApp) }
            Button(L("Open in Folio")) { open(.folio) }.buttonStyle(.link)
          }.padding(22)
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
      Divider()
      HStack(spacing: 8) {
        if let source = preview.source {
          let title = L("Back to \(source.noteStem)")
          Button {
            Task { await model.returnFromPreview(preview) }
          } label: {
            Image(systemName: "chevron.backward").hitTarget(8)
          }.buttonStyle(.plain).help(title).accessibilityLabel(title)
        }
        if let reader = preview.pdf, !reader.locked {
          PDFButton(
            "sidebar.left",
            reader.showsThumbnails ? L("Hide Page Thumbnails") : L("Show Page Thumbnails")
          ) { reader.showsThumbnails.toggle() }
          .accessibilityIdentifier("PDFPageThumbnailsToggle")
        }
        if preview.pdf?.narrow != true {
          FormatBadge(path: preview.path, tint: model.preferences.tint)
          Text(preview.path).lineLimit(1).truncationMode(.middle).help(preview.path)
            .frame(minWidth: preview.json == nil ? 0 : 96, alignment: .leading)
        }
        Spacer(minLength: 0)
        if let reader = preview.pdf, !reader.locked {
          PDFControls(reader: reader, preferences: model.preferences)
        } else if let reader = preview.json {
          JSONControls(reader: reader, preferences: model.preferences)
        } else if case .external = preview.content {
          EmptyView()
        } else {
          Label(L("Read only"), systemImage: "lock").fixedSize()
        }
        Menu {
          if let reader = preview.pdf, !reader.locked, reader.narrow {
            if reader.width == .small {
              Button(L("Previous Page")) { reader.go(to: reader.pageNumber - 1) }.disabled(
                reader.pageNumber <= 1)
              Button(L("Next Page")) { reader.go(to: reader.pageNumber + 1) }.disabled(
                reader.pageNumber >= reader.pageCount)
              Divider()
            }
            Button(model.preferences.help(.pdfZoomOut)) { reader.zoom(inward: false) }
            Button(model.preferences.help(.pdfZoomIn)) { reader.zoom(inward: true) }
            Button(L("Fit to Width")) { reader.fit() }
            Button(model.preferences.help(.find)) { reader.showFind() }
            Divider()
          }
          Button(L("Open in Default App")) { open(.defaultApp) }
          Button(L("Reload")) { open(.folio) }
          Divider()
          Button(L("Show in Finder")) {
            if let url = try? model.vault?.documentURL(preview.path) {
              NSWorkspace.shared.activateFileViewerSelecting([url])
            }
          }
        } label: {
          Image(systemName: "ellipsis.circle").interfaceFont(15).hitTarget(7)
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .accessibilityLabel(L("File")).help(L("File"))
      }.interfaceFont(12).foregroundStyle(.secondary)
        .padding(.horizontal, preview.pdf?.narrow == true ? 8 : 18)
        .frame(height: ToolbarMetrics.footer)
    }
  }

  private func open(_ opening: FileOpening) {
    Task {
      guard model.preview?.id == preview.id else { return }
      await model.select(preview.path, opening: opening, source: preview.source)
    }
  }
}

struct SystemPreview: NSViewRepresentable {
  let url: URL

  func makeNSView(context: Context) -> NSView {
    guard let view = QLPreviewView(frame: .zero, style: .normal) else {
      return NSTextField(labelWithString: url.lastPathComponent)
    }
    // Closing twice can crash Quick Look. Dismantling also runs when the window closes.
    view.shouldCloseWithWindow = false
    view.autostarts = false
    view.previewItem = url as NSURL
    return view
  }
  func updateNSView(_ view: NSView, context: Context) {}
  static func dismantleNSView(_ view: NSView, coordinator: ()) {
    guard let preview = view as? QLPreviewView else { return }
    preview.close()
  }
}
