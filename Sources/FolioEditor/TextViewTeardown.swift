import AppKit

extension NSTextView {
  /// Call when the view is discarded for good. AppKit otherwise keeps its text container and, on
  /// macOS 27, its selection manager alive, so every closed note adds to memory (checked on 27.4).
  package func releaseTextSystem() {
    if #available(macOS 27, *) { textSelectionManager = nil }
    textContainer?.textView = nil
  }
}
