import FolioCore
import FolioStrings
import SwiftUI
import WebKit

struct WebPageView: View {
  let model: Workspace
  let page: WebPage
  var embedded = false
  @State private var pendingLink: URL?
  @State private var pendingFile: String?

  var body: some View {
    VStack(spacing: 0) {
      if let issue = page.issue {
        HStack {
          Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
          Text(issue).lineLimit(2).interfaceFont(.callout)
          Spacer()
          Button(L("Reload")) { page.reload() }
        }.padding(12).background(.orange.opacity(0.11))
      }
      WebPageContent(
        page: page, access: page.access, revision: page.revision, openFile: open,
        openExternal: { url in
          // A script can imitate a click, so its links wait for the user.
          if page.access.scripts { pendingLink = url } else { NSWorkspace.shared.open(url) }
        }
      ).id(page.access)
      if !embedded {
        Divider()
        status
      }
    }
    .confirmationDialog(
      L("Open this address in your browser?"),
      isPresented: Binding(get: { pendingLink != nil }, set: { if !$0 { pendingLink = nil } }),
      presenting: pendingLink
    ) { url in
      Button(L("Open")) { NSWorkspace.shared.open(url) }
      Button(L("Cancel"), role: .cancel) {}
    } message: { url in
      Text(url.absoluteString)
    }
    .confirmationDialog(
      L("Open in Default App"),
      isPresented: Binding(get: { pendingFile != nil }, set: { if !$0 { pendingFile = nil } }),
      presenting: pendingFile
    ) { path in
      Button(L("Open")) { Task { await model.select(path, opening: .defaultApp) } }
      Button(L("Cancel"), role: .cancel) {}
    } message: { path in
      Text(path)
    }
  }

  private func open(_ path: String, fragment: String?) {
    if path.vaultFileKind != nil {
      if page.access.scripts && model.preferences.opensExternally(path) {
        pendingFile = path
      } else {
        model.openAttachment(path, fragment: fragment, from: page.path)
      }
    } else if let url = try? model.vault?.validateAttachmentPath(path) {
      NSWorkspace.shared.activateFileViewerSelecting([url])
    }
  }

  private var status: some View {
    HStack(spacing: 12) {
      Image(systemName: "globe")
      Text(page.path).lineLimit(1).truncationMode(.middle)
      Spacer()
      let notes = model.relatedNotes(for: page.path)
      if !notes.isEmpty {
        Menu {
          ForEach(notes, id: \.path) { note in
            Button {
              model.openAttachment(note.path, fragment: nil, from: page.path)
            } label: {
              Text(verbatim: note.title)
              Text(verbatim: note.path)
            }
          }
        } label: {
          Label(L("Linked notes"), systemImage: "link").hitTarget(8)
        }.menuStyle(.button).buttonStyle(.plain).fixedSize()
          .help(L("Linked notes")).accessibilityLabel(L("Linked notes"))
      }
      Menu {
        Toggle(L("Run scripts"), isOn: access(\.scripts))
        Toggle(L("Allow external connections"), isOn: access(\.network))
        Divider()
        Text(L("Turn these on only for a file you trust. They apply to this file only."))
      } label: {
        Label(
          accessTitle, systemImage: page.access == PageAccess() ? "lock.shield" : "lock.open"
        ).hitTarget(8)
      }
      .menuStyle(.button).buttonStyle(.plain).fixedSize()
      .help(L("Scripts and external connections"))
      Button {
        page.reload()
      } label: {
        Image(systemName: "arrow.clockwise").hitTarget(8)
      }.buttonStyle(.plain).help(L("Reload")).accessibilityLabel(L("Reload"))
      ViewThatFits(in: .horizontal) {
        defaultAppButton
        defaultAppButton.labelStyle(.iconOnly)
      }
    }
    .interfaceFont(12).foregroundStyle(.secondary)
    .padding(.horizontal, 23).frame(height: 41)
  }

  private var defaultAppButton: some View {
    Button {
      NSWorkspace.shared.open(page.url)
    } label: {
      Label(L("Open in Default App"), systemImage: "arrow.up.right.square").hitTarget(8)
    }.buttonStyle(.plain).help(L("Open in Default App")).accessibilityLabel(
      L("Open in Default App"))
  }

  private var accessTitle: String {
    switch (page.access.scripts, page.access.network) {
    case (false, false): L("Restricted")
    case (true, false): L("Scripts allowed")
    case (false, true): L("Connections allowed")
    case (true, true): L("Scripts and connections allowed")
    }
  }

  private func access(_ key: WritableKeyPath<PageAccess, Bool>) -> Binding<Bool> {
    Binding(
      get: { page.access[keyPath: key] },
      set: {
        var access = page.access
        access[keyPath: key] = $0
        model.setPageAccess(access)
      })
  }
}

private struct WebPageContent: NSViewRepresentable {
  let page: WebPage
  let access: PageAccess
  let revision: Int
  let openFile: (String, String?) -> Void
  let openExternal: (URL) -> Void

  func makeCoordinator() -> WebPageController {
    WebPageController(page: page, openFile: openFile, openExternal: openExternal)
  }
  func makeNSView(context: Context) -> WKWebView { context.coordinator.view }
  func updateNSView(_ view: WKWebView, context: Context) {
    guard context.coordinator.revision != revision else { return }
    context.coordinator.revision = revision
    context.coordinator.load()
  }
  static func dismantleNSView(_ view: WKWebView, coordinator: WebPageController) {
    coordinator.close()
  }
}

struct PagePreviewSize: Codable, Equatable {
  var width: Int?
  var height = 360
}

struct EmbeddedPage: View {
  let model: Workspace
  let vault: Vault
  let path: String
  let title: String
  let open: () -> Void
  @State private var visible = false
  @State private var page: WebPage?
  @State private var issue: String?

  var body: some View {
    let size = model.state.pagePreviews[path]
    VStack(spacing: 6) {
      HStack(spacing: 8) {
        DocumentLinkCard(title: title, path: path, tint: model.preferences.tint, open: open)
        Menu {
          Toggle(
            L("Preview"),
            isOn: Binding(
              get: { size != nil },
              set: {
                model.setPagePreview($0 ? PagePreviewSize() : nil, for: path)
              }))
          if let size {
            Picker(L("Width"), selection: binding(\.width, size)) {
              Text(L("Fit to Width")).tag(nil as Int?)
              ForEach([320, 480, 640, 800], id: \.self) { width in
                Text(verbatim: String(width)).tag(Optional(width))
              }
            }
            Picker(L("Height"), selection: binding(\.height, size)) {
              ForEach([240, 360, 480, 640, 800], id: \.self) { height in
                Text(verbatim: String(height)).tag(height)
              }
            }
          }
        } label: {
          Image(systemName: "rectangle.expand.vertical").hitTarget(8)
        }.menuStyle(.button).buttonStyle(.plain).help(L("Preview")).accessibilityLabel(L("Preview"))
      }
      if let size {
        ZStack {
          if visible, let page {
            WebPageView(model: model, page: page, embedded: true).id(ObjectIdentifier(page))
          } else if let issue {
            Text(issue).interfaceFont(.callout)
          } else {
            Color.clear
          }
        }
        .frame(maxWidth: size.width.map { CGFloat(max(1, $0)) } ?? .infinity)
        .frame(height: CGFloat(min(800, max(240, size.height))))
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(.separator))
        .onScrollVisibilityChange(threshold: 0.01) { visible = $0 }
        .task(id: model.rows.all[path]?.modified) {
          issue = nil
          page = nil
          do {
            let source = try await Task.detached { [vault, path] in
              try WebPage.Source(vault: vault, path: path)
            }.value
            guard !Task.isCancelled else { return }
            page = WebPage(source, access: PageAccess())
          } catch {
            if !Task.isCancelled { issue = error.localizedDescription }
          }
        }
      }
    }
  }

  private func binding<Value>(
    _ key: WritableKeyPath<PagePreviewSize, Value>, _ size: PagePreviewSize
  ) -> Binding<Value> {
    Binding(
      get: { size[keyPath: key] },
      set: {
        var updated = size
        updated[keyPath: key] = $0
        model.setPagePreview(updated, for: path)
      })
  }
}

struct DocumentLinkCard: View {
  let title: String
  let path: String
  let tint: Color
  let open: () -> Void

  var body: some View {
    Button(action: open) {
      HStack(spacing: 10) {
        FormatBadge(path: path, tint: tint)
        VStack(alignment: .leading, spacing: 2) {
          Text(title).interfaceFont(13, weight: .semibold).lineLimit(1)
          Text(path).interfaceFont(11).foregroundStyle(.secondary).lineLimit(1)
            .truncationMode(.middle)
        }
        Spacer(minLength: 8)
        Label(L("Open"), systemImage: "arrow.up.right").interfaceFont(12)
          .foregroundStyle(.secondary)
      }
      .padding(.horizontal, 13).padding(.vertical, 10).contentShape(Rectangle())
      .background(.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 9))
      .overlay(RoundedRectangle(cornerRadius: 9).stroke(.primary.opacity(0.1)))
    }.buttonStyle(.plain).help(L("Open as full page")).accessibilityLabel(
      path.isPDFPath
        ? L("Open PDF \(title)")
        : path.vaultFileKind == .json ? L("Open JSON \(title)") : L("Open web page \(title)"))
  }
}
