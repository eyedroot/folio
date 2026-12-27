import AppKit
import FolioStrings
import Observation
import SwiftUI

@MainActor @Observable
final class SuccessToast {
  private(set) var message: String?
  private(set) var undo: (() -> Void)?
  private(set) var symbol = "checkmark.circle.fill"
  @ObservationIgnored private var expiry: Task<Void, Never>?

  func clear() {
    expiry?.cancel()
    message = nil
    undo = nil
  }

  func show(
    _ message: String, symbol: String = "checkmark.circle.fill", enabled: Bool,
    duration: Duration = .seconds(2), undo: (() -> Void)? = nil
  ) {
    expiry?.cancel()
    guard enabled else {
      clear()
      return
    }
    self.undo = undo
    self.symbol = symbol
    self.message = message
    if let application = NSApp {
      NSAccessibility.post(
        element: application, notification: .announcementRequested,
        userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }
    expiry = Task { [weak self] in
      do { try await Task.sleep(for: duration) } catch { return }
      self?.clear()
    }
  }
}

extension Workspace {
  func showSuccess(_ message: String, symbol: String = "checkmark.circle.fill") {
    successToast.show(message, symbol: symbol, enabled: preferences.showSuccessMessages)
  }
}

struct SuccessToastView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let toast: SuccessToast
  let enabled: Bool

  var body: some View {
    ZStack {
      if enabled, let message = toast.message {
        HStack(spacing: 14) {
          Label(message, systemImage: toast.symbol)
            .foregroundStyle(Color(nsColor: .labelColor))
            .lineLimit(1).truncationMode(.middle)
          if let undo = toast.undo {
            Button(L("Undo")) {
              toast.clear()
              undo()
            }.buttonStyle(.borderless).fontWeight(.semibold).hitTarget(7)
          }
        }
        .font(.system(size: 13, weight: .medium))
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
        .toolbarGlass(interactive: false)
        .allowsHitTesting(toast.undo != nil)
        .transition(.opacity.combined(with: reduceMotion ? .identity : .move(edge: .bottom)))
      }
    }
    .animation(.easeInOut(duration: 0.18), value: toast.message)
    .onChange(of: enabled) { _, enabled in if !enabled { toast.clear() } }
  }
}
