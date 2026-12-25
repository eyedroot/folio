import AppKit
import WebKit

@MainActor final class MermaidPageRenderer: NSObject, WKNavigationDelegate {
  static let shared = MermaidPageRenderer()

  private var page: WKWebView?
  private var continuation: CheckedContinuation<Data, Error>?
  private var source = ""
  private var dark = false

  func render(_ source: String, dark: Bool) async throws -> Data {
    guard source.utf16.count <= 50_000 else { throw DiagramError.limit }
    guard continuation == nil else { throw DiagramError.unavailable }
    return try await withCheckedThrowingContinuation { continuation in
      self.continuation = continuation
      self.source = source
      self.dark = dark
      if let page {
        draw(in: page)
        return
      }
      do {
        let scripts = try ["mermaid.min", "render"].map { name in
          guard
            let url = Bundle.module.url(
              forResource: name, withExtension: "js", subdirectory: "Mermaid")
          else { throw DiagramError.unavailable }
          return try String(contentsOf: url, encoding: .utf8)
        }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        let script = WKUserScript(
          source: scripts.joined(separator: "\n"), injectionTime: .atDocumentEnd,
          forMainFrameOnly: true, in: .defaultClient)
        config.userContentController.addUserScript(script)
        let view = WKWebView(
          frame: NSRect(x: 0, y: 0, width: 800, height: 600), configuration: config)
        view.navigationDelegate = self
        page = view
        view.loadHTMLString(
          """
          <!doctype html>
          <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
          <style>html,body{margin:0;background:transparent;overflow:hidden}</style>
          <body></body>
          """, baseURL: nil)
      } catch {
        finish(.failure(DiagramError.unavailable), reset: true)
      }
    }
  }

  private func draw(in view: WKWebView) {
    view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    view.callAsyncJavaScript(
      "return await drawDiagram(source, dark)",
      arguments: ["source": source, "dark": dark], in: nil, in: .defaultClient
    ) { [weak self, weak view] result in
      guard let self, let view, self.continuation != nil, view === self.page else { return }
      guard case .success(let value) = result, let fields = value as? [String: Any] else {
        self.finish(.failure(DiagramError.unavailable), reset: true)
        return
      }
      if let code = fields["error"] as? String {
        let issue: DiagramError =
          switch code {
          case "limit": .limit
          case "syntax":
            .syntax(line: fields["line"] as? Int ?? 0, column: fields["column"] as? Int ?? 0)
          default: .unavailable
          }
        self.finish(.failure(issue))
        return
      }
      guard let width = fields["width"] as? Int, let height = fields["height"] as? Int,
        (1...9000).contains(width), (1...9000).contains(height)
      else {
        self.finish(.failure(DiagramError.limit))
        return
      }
      let config = WKPDFConfiguration()
      let bounds = CGRect(x: 0, y: 0, width: width, height: height)
      config.rect = bounds
      config.allowTransparentBackground = true
      view.setFrameSize(bounds.size)
      view.createPDF(configuration: config) { [weak self, weak view] result in
        guard let self, let view, view === self.page else { return }
        self.finish(result.mapError { _ in DiagramError.unavailable as Error })
      }
    }
  }

  private func finish(_ result: Result<Data, Error>, reset: Bool = false) {
    guard let continuation else { return }
    self.continuation = nil
    source = ""
    if reset {
      page?.navigationDelegate = nil
      page?.stopLoading()
      page = nil
    }
    continuation.resume(with: result)
  }

  func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async
    -> WKNavigationActionPolicy
  {
    navigationAction.request.url?.absoluteString == "about:blank" ? .allow : .cancel
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    if webView === page, continuation != nil { draw(in: webView) }
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    guard webView === page else { return }
    if continuation != nil {
      finish(.failure(DiagramError.unavailable), reset: true)
    } else {
      page?.navigationDelegate = nil
      page = nil
    }
  }
}
