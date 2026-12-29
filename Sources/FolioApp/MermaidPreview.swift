import AppKit
import FolioStrings
import SwiftUI

struct MermaidPreview: View {
  @Environment(\.noteTypography) private var typography
  let source: String
  let editing: Bool

  @Environment(\.colorScheme) private var colorScheme
  @State private var result: RenderResult?
  @State private var width: CGFloat = 0
  @State private var showingDetail = false
  @State private var visible = false
  @State private var hovering = false

  private struct Request: Equatable {
    let source: String
    let dark: Bool
  }

  private struct RenderResult {
    let request: Request
    let image: DiagramPage?
    let error: String?
  }

  private var request: Request {
    Request(source: source, dark: colorScheme == .dark)
  }

  var body: some View {
    Group {
      if source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        Text(L("Type the text of the diagram."))
          .interfaceFont(.callout).foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, alignment: .leading)
      } else if let result, result.request == request {
        if let image = result.image {
          let size = fittedSize(image.size, width: width, height: 360)
          Group {
            if visible || showingDetail {
              diagram(image, size: size)
            } else {
              Color.clear.frame(height: size.height)
            }
          }
          .onScrollVisibilityChange(threshold: 0.01) { visible = $0 }
        } else {
          failure(result.error ?? L("The diagram cannot be shown."))
        }
      } else {
        let oldSize = result?.image?.size ?? .zero
        let previousHeight = fittedSize(oldSize, width: width, height: 360).height
        ProgressView().controlSize(.small)
          .frame(maxWidth: .infinity, minHeight: editing ? max(48, previousHeight) : 48)
          .accessibilityLabel(L("Loading diagram"))
      }
    }
    .frame(maxWidth: .infinity)
    .onGeometryChange(for: CGFloat.self) {
      $0.size.width
    } action: {
      width = $0
    }
    .task(id: request) {
      let current = request
      guard !current.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        result = nil
        return
      }
      do {
        if editing { try await Task.sleep(for: .milliseconds(300)) }
        try Task.checkCancellation()
        let pdf = try await MermaidRenderer.shared.render(current.source, dark: current.dark)
        try Task.checkCancellation()
        result = RenderResult(request: current, image: try DiagramPage(pdf), error: nil)
      } catch {
        guard !Task.isCancelled else { return }
        result = RenderResult(request: current, image: nil, error: error.localizedDescription)
      }
    }
    .onChange(of: request) { _, _ in showingDetail = false }
    .sheet(isPresented: $showingDetail) {
      if let result, result.request == request, let image = result.image {
        MermaidDetail(image: image)
      }
    }
  }

  private func diagram(_ image: DiagramPage, size: CGSize) -> some View {
    image
      .frame(width: size.width, height: size.height)
      .frame(maxWidth: .infinity)
      .overlay {
        Button {
          showingDetail = true
        } label: {
          Color.clear.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L("Enlarge diagram"))
        .accessibilityLabel(L("Enlarge diagram"))
      }
      .onHover { hovering = $0 }
      .overlay(alignment: .topTrailing) {
        if hovering {
          Image(systemName: "arrow.up.left.and.arrow.down.right")
            .interfaceFont(12, weight: .medium).foregroundStyle(.secondary)
            .padding(6).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
            .allowsHitTesting(false)
        }
      }
  }

  private func failure(_ message: String) -> some View {
    VStack(alignment: .leading, spacing: 9) {
      Label(message, systemImage: "exclamationmark.triangle")
        .interfaceFont(.callout).foregroundStyle(.secondary)
      if !editing {
        ScrollView(.horizontal) {
          Text(source).font(Font(typography.codeFont))
            .textSelection(.enabled).fixedSize(horizontal: true, vertical: false)
        }
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}

private struct DiagramPage: NSViewRepresentable {
  let page: CGPDFPage
  let size: CGSize

  init(_ data: Data) throws {
    guard let provider = CGDataProvider(data: data as CFData),
      let pdf = CGPDFDocument(provider), let page = pdf.page(at: 1)
    else {
      throw DiagramError.unavailable
    }
    self.page = page
    size = page.getBoxRect(.mediaBox).size
  }

  final class Surface: NSView {
    var page: CGPDFPage?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
      guard let page, let context = NSGraphicsContext.current?.cgContext else { return }
      let box = page.getBoxRect(.mediaBox)
      guard !box.isEmpty, !bounds.isEmpty else { return }
      let scale = min(bounds.width / box.width, bounds.height / box.height)
      context.saveGState()
      context.translateBy(x: bounds.midX, y: bounds.midY)
      context.scaleBy(x: scale, y: scale)
      context.translateBy(x: -box.midX, y: -box.midY)
      context.drawPDFPage(page)
      context.restoreGState()
    }
  }

  func makeNSView(context: Context) -> Surface {
    let view = Surface()
    view.layerContentsRedrawPolicy = .duringViewResize
    return view
  }

  func updateNSView(_ view: Surface, context: Context) {
    if view.page !== page {
      view.page = page
      view.needsDisplay = true
    }
  }
}

private func fittedSize(_ size: NSSize, width: CGFloat, height: CGFloat) -> CGSize {
  guard size.width > 0, size.height > 0, width > 0, height > 0 else {
    return CGSize(width: 1, height: 1)
  }
  let scale = min(1, width / size.width, height / size.height)
  return CGSize(width: size.width * scale, height: size.height * scale)
}

private struct MermaidDetail: View {
  let image: DiagramPage
  @Environment(\.dismiss) private var dismiss
  @State private var zoom: Double = 1

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Text(L("Diagram")).interfaceFont(.headline)
        Spacer()
        Button(L("Fit")) { zoom = 1 }.help(L("Fit the diagram to the window"))
        Button {
          zoom = max(1, zoom / 1.25)
        } label: {
          Image(systemName: "minus.magnifyingglass")
        }.disabled(zoom <= 1).help(L("Zoom Out"))
        Slider(value: $zoom, in: 1...8).frame(width: 110).accessibilityLabel(L("Zoom level"))
        Button {
          zoom = min(8, zoom * 1.25)
        } label: {
          Image(systemName: "plus.magnifyingglass")
        }.disabled(zoom >= 8).help(L("Zoom In"))
        Button(L("Close")) { dismiss() }.keyboardShortcut(.cancelAction)
      }.padding(16)
      Divider()
      GeometryReader { geometry in
        let availableWidth = max(1, geometry.size.width - 32)
        let availableHeight = max(1, geometry.size.height - 32)
        let fitted = fittedSize(image.size, width: availableWidth, height: availableHeight)
        ScrollView([.horizontal, .vertical]) {
          image
            .frame(width: fitted.width * zoom, height: fitted.height * zoom)
            .padding(16)
            .frame(minWidth: geometry.size.width, minHeight: geometry.size.height)
            .accessibilityLabel(L("Diagram"))
        }
      }
    }.frame(minWidth: 600, idealWidth: 840, minHeight: 450, idealHeight: 580)
  }
}
