import FolioCore
import FolioStrings
import SwiftUI
import WebKit

struct WebPageView: View {
  let model: Workspace
  let page: WebPage
  @State private var pendingLink: URL?
  @State private var pendingFile: String?

  var body: some View {
    VStack(spacing: 0) {
      if let issue = page.issue {
        HStack {
          Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
          Text(issue).lineLimit(2).font(.callout)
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
      Divider()
      status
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
      Button {
        NSWorkspace.shared.open(page.url)
      } label: {
        Label(L("Open in Default App"), systemImage: "arrow.up.right.square").hitTarget(8)
      }.buttonStyle(.plain).fixedSize()
    }
    .font(.system(size: 12)).foregroundStyle(.secondary)
    .padding(.horizontal, 23).frame(height: 41)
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

/// WebKit would otherwise start for every note that embeds a page.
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
          Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
          Text(path).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            .truncationMode(.middle)
        }
        Spacer(minLength: 8)
        Label(L("Open"), systemImage: "arrow.up.right").font(.system(size: 12))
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
