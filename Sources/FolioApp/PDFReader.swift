import AppKit
import FolioCore
import FolioStrings
import Observation
import PDFKit
import SwiftUI

@MainActor @Observable
final class PDFReader: NSObject, @MainActor PDFViewDelegate, @MainActor PDFDocumentDelegate {
  let document: PDFDocument
  private(set) var locked: Bool
  private(set) var pageNumber: Int
  private(set) var scale: CGFloat = 1
  private(set) var findRequest = 0
  private(set) var searching = false
  private(set) var matchIndex = 0
  private(set) var matchCount = 0
  var query = ""
  var showsFind = false
  private var thumbnailVisibility: Bool?
  enum Width {
    case small, compact, regular
    init(_ width: CGFloat) {
      self = width < 260 ? .small : width < 500 ? .compact : .regular
    }
  }
  var width = Width.regular
  var narrow: Bool { width != .regular }
  var showsThumbnails: Bool {
    get { thumbnailsVisible(narrow: narrow) }
    set { thumbnailVisibility = newValue }
  }

  func thumbnailsVisible(narrow: Bool) -> Bool { thumbnailVisibility ?? !narrow }
  var pendingLink: URL?
  @ObservationIgnored private weak var view: PDFView?
  @ObservationIgnored private weak var thumbnails: PDFThumbnailView?
  @ObservationIgnored private var matches: [PDFSelection] = []
  @ObservationIgnored private var activeQuery = ""
  @ObservationIgnored private var backwards = false
  var pageCount: Int { locked ? 0 : document.pageCount }
  var canZoom: Bool { !locked && view != nil }

  @concurrent static func read(_ path: String, from vault: Vault) async throws
    -> sending PDFDocument
  {
    let data = try vault.readPDF(path)
    try Task.checkCancellation()
    guard let document = PDFDocument(data: data), document.isLocked || document.pageCount > 0
    else { throw CocoaError(.fileReadCorruptFile) }
    return document
  }

  init(document: PDFDocument, fragment: String?) {
    self.document = document
    locked = document.isLocked
    pageNumber = Self.page(in: fragment) ?? 1
    super.init()
    if !locked { pageNumber = min(pageCount, pageNumber) }
  }

  static func page(in fragment: String?) -> Int? {
    for part in fragment?.split(separator: "&") ?? [] {
      let pair = part.split(separator: "=", maxSplits: 1)
      if pair.count == 2, pair[0].lowercased() == "page", let number = Int(pair[1]), number > 0 {
        return number
      }
    }
    return nil
  }

  func unlock(_ password: String) -> Bool {
    guard document.unlock(withPassword: password), !document.isLocked, document.pageCount > 0 else {
      return false
    }
    locked = false
    pageNumber = min(pageCount, pageNumber)
    return true
  }

  func attach(_ view: PDFView) {
    self.view = view
    view.delegate = self
    view.acceptsDraggedFiles = false
    view.displayMode = .singlePageContinuous
    view.displayDirection = .vertical
    view.displaysPageBreaks = true
    view.backgroundColor = .windowBackgroundColor
    view.document = document
    thumbnails?.pdfView = view
    view.autoScales = true
    document.delegate = self
    Task { [weak self, weak view] in
      await Task.yield()
      guard let self, let view, view === self.view else { return }
      // Initial layout reports page one before the destination from the link can be applied.
      view.layoutSubtreeIfNeeded()
      self.go(to: self.pageNumber)
      for name in [Notification.Name.PDFViewPageChanged, .PDFViewScaleChanged] {
        NotificationCenter.default.addObserver(
          self, selector: #selector(viewChanged), name: name, object: view)
      }
      self.viewChanged()
    }
  }

  func detach(_ view: PDFView) {
    NotificationCenter.default.removeObserver(self, name: nil, object: view)
    view.delegate = nil
    guard self.view === view else { return }
    thumbnails?.pdfView = nil
    document.delegate = nil
    clearFind()
    self.view = nil
  }

  func attachThumbnails(_ thumbnails: PDFThumbnailView) {
    self.thumbnails = thumbnails
    thumbnails.pdfView = view
  }

  func detachThumbnails(_ thumbnails: PDFThumbnailView) {
    thumbnails.pdfView = nil
    if self.thumbnails === thumbnails { self.thumbnails = nil }
  }

  @objc private func viewChanged() {
    guard let view, let page = view.currentPage else { return }
    let index = document.index(for: page)
    guard index < pageCount else { return }
    if pageNumber != index + 1 { pageNumber = index + 1 }
    if scale != view.scaleFactor { scale = view.scaleFactor }
  }

  func go(to number: Int) {
    if locked {
      pageNumber = max(1, number)
      return
    }
    guard pageCount > 0 else { return }
    let number = min(pageCount, max(1, number))
    guard let page = document.page(at: number - 1) else { return }
    pageNumber = number
    view?.go(to: page)
  }

  func zoom(inward: Bool) {
    guard !locked, let view else { return }
    view.autoScales = false
    if inward { view.zoomIn(nil) } else { view.zoomOut(nil) }
    viewChanged()
  }

  func fit() {
    view?.autoScales = true
    viewChanged()
  }

  func showFind() {
    guard !locked else { return }
    showsFind = true
    findRequest += 1
  }

  func clearFind() {
    activeQuery = ""
    searching = false
    if document.isFinding { document.cancelFindString() }
    matches.removeAll()
    matchIndex = 0
    matchCount = 0
    view?.highlightedSelections = nil
    view?.clearSelection()
  }

  func closeFind() {
    clearFind()
    query = ""
    showsFind = false
    if let view { view.window?.makeFirstResponder(view) }
  }

  func find(previous: Bool = false, advance: Bool = true) {
    guard !locked else { return }
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !term.isEmpty else {
      clearFind()
      showFind()
      return
    }
    if activeQuery == term {
      guard advance, !matches.isEmpty else { return }
      let step = previous ? -1 : 1
      selectMatch((matchIndex - 1 + step + matches.count) % matches.count)
      return
    }
    clearFind()
    activeQuery = term
    backwards = previous
    searching = true
    document.beginFindString(term, withOptions: .caseInsensitive)
  }

  func didMatchString(_ instance: PDFSelection) {
    guard searching, instance.pages.first?.document === document else { return }
    matches.append(instance)
    matchCount = matches.count
    if matches.count == 1, !backwards { selectMatch(0) }
  }

  func documentDidEndDocumentFind(_ notification: Notification) {
    guard searching else { return }
    searching = false
    if backwards, !matches.isEmpty { selectMatch(matches.count - 1) }
  }

  private func selectMatch(_ index: Int) {
    guard let view, matches.indices.contains(index) else { return }
    matchIndex = index + 1
    let match = matches[index]
    match.color = NSColor.systemYellow.withAlphaComponent(0.6)
    view.highlightedSelections = [match]
    view.setCurrentSelection(match, animate: false)
    view.scrollSelectionToVisible(nil)
  }

  func pdfViewWillClick(onLink sender: PDFView, with url: URL) {
    guard let scheme = url.scheme?.lowercased(), ["https", "http", "mailto"].contains(scheme)
    else { return }
    pendingLink = url
  }
}

private struct PDFSurface: NSViewRepresentable {
  let reader: PDFReader
  func makeCoordinator() -> PDFReader { reader }
  func makeNSView(context: Context) -> PDFView {
    let view = PDFView()
    reader.attach(view)
    return view
  }
  func updateNSView(_ view: PDFView, context: Context) {}
  static func dismantleNSView(_ view: PDFView, coordinator: PDFReader) { coordinator.detach(view) }
}

private struct PDFThumbnails: NSViewRepresentable {
  let reader: PDFReader

  func makeCoordinator() -> PDFReader { reader }

  func makeNSView(context: Context) -> PDFThumbnailView {
    let thumbnails = PDFThumbnailView()
    thumbnails.identifier = NSUserInterfaceItemIdentifier("PDFPageThumbnails")
    thumbnails.maximumNumberOfColumns = 1
    thumbnails.allowsMultipleSelection = false
    thumbnails.allowsDragging = false
    thumbnails.thumbnailSize = NSSize(width: 104, height: 135)
    reader.attachThumbnails(thumbnails)
    return thumbnails
  }

  func updateNSView(_ thumbnails: PDFThumbnailView, context: Context) {}

  static func dismantleNSView(_ thumbnails: PDFThumbnailView, coordinator: PDFReader) {
    coordinator.detachThumbnails(thumbnails)
  }
}

struct PDFReaderView: View {
  @Bindable var reader: PDFReader
  let preferences: Preferences
  @State private var password = ""
  @State private var rejected = false
  @FocusState private var searchFocused: Bool

  var body: some View {
    Group {
      if reader.locked {
        VStack(spacing: 14) {
          Image(systemName: "lock").font(.system(size: 30, weight: .light)).foregroundStyle(
            .secondary)
          Text(L("This PDF is locked.")).interfaceFont(.headline)
          HStack {
            SecureField(L("Password"), text: $password).frame(minWidth: 30, maxWidth: 180)
              .onSubmit(unlock)
            Button(L("Unlock"), action: unlock).keyboardShortcut(.defaultAction)
          }.padding(.horizontal, 12)
          if rejected {
            Text(L("Incorrect password.")).foregroundStyle(.red).interfaceFont(.callout)
          }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
          .background {
            GeometryReader { geometry in
              Color.clear.onChange(of: PDFReader.Width(geometry.size.width), initial: true) {
                _, width in
                reader.width = width
              }
            }
          }
      } else {
        VStack(spacing: 0) {
          if reader.showsFind {
            searchBar
            Divider()
          }
          GeometryReader { geometry in
            let width = PDFReader.Width(geometry.size.width)
            let narrow = width != .regular
            let visible = reader.thumbnailsVisible(narrow: narrow)
            PDFSurface(reader: reader)
              .padding(.leading, visible && !narrow ? 151 : 0)
              .overlay(alignment: .leading) {
                // PDFKit updates the selection on page changes, not when a thumbnail view is added.
                thumbnailSidebar
                  .opacity(visible ? 1 : 0)
                  .allowsHitTesting(visible)
                  .accessibilityHidden(!visible)
              }
              .onChange(of: width, initial: true) { _, value in reader.width = value }
          }
        }
      }
    }
    .confirmationDialog(
      L("Open this address in your browser?"),
      isPresented: Binding(
        get: { reader.pendingLink != nil }, set: { if !$0 { reader.pendingLink = nil } }),
      presenting: reader.pendingLink
    ) { url in
      Button(L("Open")) { NSWorkspace.shared.open(url) }
      Button(L("Cancel"), role: .cancel) {}
    } message: { url in
      Text(url.absoluteString)
    }
  }

  private var thumbnailSidebar: some View {
    HStack(spacing: 0) {
      PDFThumbnails(reader: reader).frame(width: 150)
      Divider()
    }
    .background(Color(nsColor: .controlBackgroundColor))
  }

  private func unlock() {
    rejected = !reader.unlock(password)
    password = ""
  }

  private var searchBar: some View {
    HStack(spacing: 7) {
      if !reader.narrow {
        Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
      }
      TextField(L("Find in Document"), text: $reader.query)
        .textFieldStyle(.plain).frame(minWidth: reader.narrow ? 20 : 100, maxWidth: .infinity)
        .focused($searchFocused)
        .onSubmit { reader.find() }
        .onExitCommand { reader.closeFind() }
        .task(id: reader.findRequest) {
          await Task.yield()
          if !Task.isCancelled && reader.showsFind { searchFocused = true }
        }
        .task(id: reader.query) {
          reader.clearFind()
          guard !reader.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
          }
          do { try await Task.sleep(for: .milliseconds(220)) } catch { return }
          reader.find(advance: false)
        }
      if reader.narrow {
        EmptyView()
      } else if reader.searching {
        ProgressView().controlSize(.small)
      } else if reader.matchCount > 0 {
        Text("\(reader.matchIndex) / \(reader.matchCount)").monospacedDigit()
      } else if !reader.query.isEmpty {
        Text(L("No matches")).lineLimit(1).foregroundStyle(.secondary)
      }
      PDFButton("chevron.up", preferences.help(.previous)) { reader.find(previous: true) }
      PDFButton("chevron.down", preferences.help(.next)) { reader.find() }
      PDFButton("xmark", L("Close (Esc)")) { reader.closeFind() }
    }.interfaceFont(13).padding(.leading, reader.narrow ? 8 : 18).padding(.trailing, 8)
      .frame(height: ToolbarMetrics.button).background(Color(nsColor: .controlBackgroundColor))
  }
}

struct PDFControls: View {
  let reader: PDFReader
  let preferences: Preferences
  @State private var number = ""
  @FocusState private var focused: Bool

  var body: some View {
    HStack(spacing: 4) {
      if reader.width != .small {
        PDFButton("chevron.left", L("Previous Page")) { reader.go(to: reader.pageNumber - 1) }
          .disabled(reader.pageNumber <= 1)
      }
      TextField(L("Page number"), text: $number)
        .labelsHidden().accessibilityLabel(L("Page number")).help(L("Page number"))
        .multilineTextAlignment(.trailing).textFieldStyle(.roundedBorder).controlSize(.small)
        .frame(width: max(32, CGFloat(String(reader.pageCount).count * 8 + 15)))
        .focused($focused)
        .onSubmit {
          if let page = Int(number) { reader.go(to: page) }
          number = String(reader.pageNumber)
          focused = false
        }
        .onExitCommand { focused = false }
        .onChange(of: reader.pageNumber, initial: true) { _, page in
          if !focused { number = String(page) }
        }
        .onChange(of: focused) { _, value in if !value { number = String(reader.pageNumber) } }
      if reader.width != .small {
        Text("/ \(reader.pageCount)").fixedSize()
        PDFButton("chevron.right", L("Next Page")) { reader.go(to: reader.pageNumber + 1) }
          .disabled(reader.pageNumber >= reader.pageCount)
      }
      if !reader.narrow {
        Divider().frame(height: 14).padding(.horizontal, 5)
        PDFButton("minus.magnifyingglass", preferences.help(.pdfZoomOut)) {
          reader.zoom(inward: false)
        }
        Button {
          reader.fit()
        } label: {
          Text(reader.scale, format: .percent.precision(.fractionLength(0)).locale(Language.locale))
            .frame(minWidth: 40).hitTarget(4)
        }.buttonStyle(.plain).shortcutTip(L("Fit to Width")).accessibilityLabel(L("Fit to Width"))
        PDFButton("plus.magnifyingglass", preferences.help(.pdfZoomIn)) {
          reader.zoom(inward: true)
        }
        PDFButton("arrow.left.and.right", L("Fit to Width")) { reader.fit() }
        PDFButton("magnifyingglass", preferences.help(.find)) { reader.showFind() }
      }
    }.monospacedDigit().fixedSize()
  }
}

struct PDFButton: View {
  let symbol: String
  let label: String
  let action: () -> Void
  init(_ symbol: String, _ label: String, action: @escaping () -> Void) {
    self.symbol = symbol
    self.label = label
    self.action = action
  }

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol).interfaceFont(13, weight: .medium)
        .frame(width: 24, height: 26).contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(label).shortcutTip(label)
  }
}
