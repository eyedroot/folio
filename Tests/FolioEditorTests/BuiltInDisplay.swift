import AppKit

extension NSWindow {
  /// Keeps test windows off an external display that someone may be using.
  func orderBackOnBuiltInDisplay() {
    let key = NSDeviceDescriptionKey("NSScreenNumber")
    let builtIn = NSScreen.screens.first {
      ($0.deviceDescription[key] as? CGDirectDisplayID).map(CGDisplayIsBuiltin) == 1
    }
    if let area = builtIn?.visibleFrame {
      setFrameOrigin(NSPoint(x: area.midX - frame.width / 2, y: area.midY - frame.height / 2))
    }
    orderBack(nil)
  }
}
