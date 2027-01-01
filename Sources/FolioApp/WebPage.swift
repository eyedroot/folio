import FolioCore
import FolioStrings
import SwiftUI
import WebKit

struct PageAccess: Codable, Hashable, Sendable {
  var scripts = false
  var network = false
}

@MainActor @Observable final class WebPage {
  struct Source: Sendable {
    let path: String
    let url: URL
    let root: URL
    let modified: Date

    init(vault: Vault, path: String) throws {
      let file = try vault.webPage(path)
      self.path = path
      url = file.url
      root = vault.root
      modified = file.modified
    }
  }

  let path: String
  let url: URL
  let root: URL
  var access: PageAccess
  var issue: String?
  private(set) var modified: Date
  private(set) var revision = 0

  init(_ source: Source, access: PageAccess) {
    path = source.path
    url = source.url
    root = source.root
    modified = source.modified
    self.access = access
  }

  func update(modified: Date) {
    guard modified != self.modified else { return }
    self.modified = modified
    reload()
  }

  func reload() {
    issue = nil
    revision += 1
  }
}

/// Decides what a page may load and where its links go.
@MainActor final class WebPageController: NSObject, WKNavigationDelegate, WKUIDelegate {
  let page: WebPage
  let access: PageAccess
  let view: WKWebView
  var revision: Int
  private let openFile: (String, String?) -> Void
  private let openExternal: (URL) -> Void
  private var prepared = false
  private var preparation: Task<Void, Never>?

  init(
    page: WebPage, openFile: @escaping (String, String?) -> Void,
    openExternal: @escaping (URL) -> Void
  ) {
    self.page = page
    access = page.access
    revision = page.revision
    self.openFile = openFile
    self.openExternal = openExternal
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    configuration.defaultWebpagePreferences.allowsContentJavaScript = access.scripts
    configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
    configuration.mediaTypesRequiringUserActionForPlayback = .all
    view = WKWebView(frame: .zero, configuration: configuration)
    super.init()
    view.navigationDelegate = self
    view.uiDelegate = self
    view.allowsMagnification = true
    preparation = Task { [weak self] in await self?.prepare() }
  }

  private func prepare() async {
    if !access.network {
      let content = view.configuration.userContentController
      // Content rules do not cover WebRTC, which could still reach the network from a script.
      content.addUserScript(
        WKUserScript(
          source: "delete window.RTCPeerConnection; delete window.webkitRTCPeerConnection;",
          injectionTime: .atDocumentStart, forMainFrameOnly: false))
      do {
        guard
          let rules = try await WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "FolioOfflinePage", encodedContentRuleList: Self.offlineRules)
        else { throw CocoaError(.featureUnsupported) }
        guard !Task.isCancelled else { return }
        content.add(rules)
      } catch {
        page.issue = L("External connections could not be blocked, so the page was not opened.")
        return
      }
    }
    prepared = true
    await loadPage()
  }

  private static let offlineRules = """
    [
      {"trigger": {"url-filter": "^https?:"}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "^wss?:"}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "^ftp:"}, "action": {"type": "block"}}
    ]
    """

  func load() {
    preparation?.cancel()
    preparation = Task { [weak self] in
      guard let self else { return }
      if prepared { await loadPage() } else { await prepare() }
    }
  }

  private func loadPage() async {
    let url = page.url
    let unicode = await Task.detached { Self.isUTF8(url) }.value
    guard !Task.isCancelled else { return }
    // Without a declared charset WebKit falls back to the system language's legacy encoding, which
    // is EUC-KR on a Korean Mac. WKPreferences has no public setting, and loading the bytes with an
    // explicit encoding would cut the page off from its style sheets and images.
    let preferences = view.configuration.preferences
    if unicode, preferences.responds(to: Selector(("_setDefaultTextEncodingName:"))) {
      preferences.setValue("utf-8", forKey: "defaultTextEncodingName")
    }
    view.loadFileURL(url, allowingReadAccessTo: page.root)
  }

  nonisolated private static func isUTF8(_ url: URL) -> Bool {
    guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return false }
    return String(validating: data, as: UTF8.self) != nil
  }

  func close() {
    preparation?.cancel()
    view.stopLoading()
    view.navigationDelegate = nil
    view.uiDelegate = nil
    view.configuration.userContentController.removeAllUserScripts()
    view.configuration.userContentController.removeAllContentRuleLists()
  }

  func webView(
    _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
    decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
  ) {
    decisionHandler(allows(action) ? .allow : .cancel)
  }

  private func allows(_ action: WKNavigationAction) -> Bool {
    guard let url = action.request.url, let scheme = url.scheme?.lowercased() else { return false }
    if let frame = action.targetFrame, !frame.isMainFrame, action.navigationType != .linkActivated {
      return ["file", "about", "data", "blob"].contains(scheme)
        || access.network && scheme == "https"
    }
    if url.isFileURL, samePage(url), !action.shouldPerformDownload { return true }
    guard action.navigationType == .linkActivated else { return false }
    if url.isFileURL {
      let root = page.root.resolvingSymlinksInPath().path + "/"
      let file = url.resolvingSymlinksInPath().path
      if file.hasPrefix(root) {
        openFile(
          String(file.dropFirst(root.count)).precomposedStringWithCanonicalMapping,
          url.fragment(percentEncoded: false))
      }
    } else if ["http", "https", "mailto"].contains(scheme) {
      openExternal(url)
    }
    return false
  }

  private func samePage(_ url: URL) -> Bool {
    url.resolvingSymlinksInPath().path == page.url.resolvingSymlinksInPath().path
  }

  func webView(
    _ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
    decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void
  ) {
    decisionHandler(response.canShowMIMEType ? .allow : .cancel)
  }

  func webView(
    _ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
    initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
    decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void
  ) {
    decisionHandler(.deny)
  }

  func webView(
    _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
    withError error: any Error
  ) {
    let code = (error as NSError).code
    // Following a link cancels the page's own navigation.
    guard code != NSURLErrorCancelled, code != 102 else { return }
    page.issue = L("Could not open the page.") + " " + error.localizedDescription
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    page.issue = L("The page stopped responding.")
  }
}
