import AppKit
import FolioStrings

public enum SlashAction: Equatable {
  case format(EditorAction)
  case insert(String)
  case block(String)
  case insertImage
  case searchNotes(embedded: Bool)
}

public struct SlashItem: Equatable, Identifiable {
  /// Opens the list of notes. `SlashCommands` understands both spellings.
  static func notePrefix(embedded: Bool) -> String {
    Language.current == "ko" ? (embedded ? "/임베드 " : "/링크 ") : embedded ? "/embed " : "/link "
  }

  public let id: String
  public let title: String
  public let detail: String
  public let symbol: String
  public let action: SlashAction

  public init(id: String, title: String, detail: String, symbol: String, action: SlashAction) {
    self.id = id
    self.title = title
    self.detail = detail
    self.symbol = symbol
    self.action = action
  }
}

@MainActor final class SlashMenu: NSObject {
  typealias Provider = @MainActor (String) -> [SlashItem]
  private let panel = SlashPanel()
  private let list = SlashList()
  private var items: [SlashItem] = []
  private var selected = 0
  private var query = ""
  private var range = NSRange(location: NSNotFound, length: 0)
  private var choose: ((SlashItem, NSRange) -> Void)?
  private var dismissedRange: NSRange?

  var isShowing: Bool { panel.isVisible }
  var titles: [String] { items.map(\.title) }

  override init() {
    super.init()
    panel.install(list)
    let center = NotificationCenter.default
    for name in [
      NSApplication.didResignActiveNotification, NSScrollView.willStartLiveScrollNotification,
    ] {
      center.addObserver(self, selector: #selector(dismiss(_:)), name: name, object: nil)
    }
    list.onHover = { [weak self] in self?.highlight($0, scroll: false) }
    list.onChoose = { [weak self] in self?.activate($0) }
  }

  static func query(in text: String, selection: NSRange) -> (String, NSRange)? {
    let source = text as NSString
    guard selection.length == 0, selection.location != NSNotFound,
      selection.location <= source.length
    else { return nil }
    let line = source.lineRange(for: NSRange(location: selection.location, length: 0))
    let before = source.substring(
      with: NSRange(location: line.location, length: selection.location - line.location))
    guard
      let slash = before.indices.last(where: { index in
        before[index] == "/"
          && (index == before.startIndex || before[before.index(before: index)].isWhitespace)
      })
    else { return nil }
    let query = String(before[before.index(after: slash)...])
    // A space right after the slash is a division or a separator, not a command.
    guard query.count <= 100, query.first?.isWhitespace != true,
      before[..<slash].filter({ $0 == "`" }).count.isMultiple(of: 2)
    else { return nil }
    let prefix = (String(before[..<slash]) as NSString).length
    return (
      query,
      NSRange(location: line.location + prefix, length: selection.location - line.location - prefix)
    )
  }

  func update(
    view: NSTextView, accent: NSColor, font: InterfaceFont, provider: Provider?,
    choose: @escaping (SlashItem, NSRange) -> Void
  ) {
    guard let provider,
      let (query, range) = Self.query(in: view.string, selection: view.selectedRange())
    else {
      close(resetDismissal: true)
      return
    }
    if let dismissedRange, dismissedRange.location == range.location {
      close()
      return
    }
    let items = provider(query)
    guard !items.isEmpty else {
      // A half-composed syllable such as "젬" on the way to "제목" matches nothing yet.
      if !view.hasMarkedText() { close() }
      return
    }
    if query != self.query || range.location != self.range.location { selected = 0 }
    self.query = query
    self.items = items
    self.range = range
    self.choose = choose
    selected = min(selected, items.count - 1)
    list.show(items, accent: accent, font: font)
    highlight(selected, scroll: true)
    guard let window = view.window else { return }
    let slash = view.firstRect(
      forCharacterRange: NSRange(location: range.location, length: 1), actualRange: nil)
    panel.show(size: list.fittingContentSize, below: slash, in: window)
  }

  @objc private func dismiss(_ notification: Notification) {
    if let scroll = notification.object as? NSScrollView, scroll.window === panel { return }
    close()
  }

  func caretMoved(in view: NSTextView) {
    guard isShowing, !view.hasMarkedText() else { return }
    let current = Self.query(in: view.string, selection: view.selectedRange())
    if current?.1.location != range.location { close(resetDismissal: true) }
  }

  static func handles(_ event: NSEvent) -> Bool {
    event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty
      && [125, 126, 36, 76, 48, 53].contains(event.keyCode)
  }

  func keyDown(_ event: NSEvent) -> Bool {
    guard isShowing, Self.handles(event) else { return false }
    switch event.keyCode {
    case 125: highlight((selected + 1) % items.count, scroll: true)
    case 126: highlight((selected + items.count - 1) % items.count, scroll: true)
    case 53:
      dismissedRange = range
      close()
    default: activate(selected)
    }
    return true
  }

  func close(resetDismissal: Bool = false) {
    panel.dismiss()
    items = []
    selected = 0
    query = ""
    if resetDismissal { dismissedRange = nil }
  }

  private func activate(_ index: Int) {
    guard items.indices.contains(index), range.location != NSNotFound else { return }
    let item = items[index]
    let currentRange = range
    let action = choose
    close(resetDismissal: true)
    action?(item, currentRange)
  }

  private func highlight(_ index: Int, scroll: Bool) {
    guard items.indices.contains(index) else { return }
    let changed = selected != index
    selected = index
    list.highlight(index, scroll: scroll)
    if changed, scroll {
      NSAccessibility.post(
        element: list, notification: .announcementRequested,
        userInfo: [
          .announcement: items[index].title,
          .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }
  }
}

extension NSTextView {
  // Return in the Korean input method commits the syllable and then breaks the line. Commit it here
  // so the menu receives the key. Other input methods use the same keys to choose a candidate.
  func commitHangulForMenu() -> Bool {
    let marked = markedRange()
    guard marked.location != NSNotFound, NSMaxRange(marked) <= (string as NSString).length,
      (string as NSString).substring(with: marked).unicodeScalars.allSatisfy({
        (0x1100...0x11FF).contains($0.value) || (0x3130...0x318F).contains($0.value)
          || (0xAC00...0xD7A3).contains($0.value)
      })
    else { return false }
    unmarkText()
    inputContext?.discardMarkedText()
    return true
  }
}

// A popover can take key status and cut off typing. This panel never becomes key.
@MainActor private final class SlashPanel: NSPanel {
  private static let radius: CGFloat = 13

  init() {
    super.init(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: true)
    isReleasedWhenClosed = false
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    animationBehavior = .none
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  func install(_ content: NSView) {
    if #available(macOS 26, *) {
      let glass = NSGlassEffectView()
      glass.cornerRadius = Self.radius
      glass.contentView = content
      contentView = glass
    } else {
      let material = NSVisualEffectView()
      material.material = .menu
      material.state = .active
      material.wantsLayer = true
      material.layer?.cornerRadius = Self.radius
      material.layer?.masksToBounds = true
      content.frame = material.bounds
      content.autoresizingMask = [.width, .height]
      material.addSubview(content)
      contentView = material
    }
  }

  func show(size: NSSize, below slash: NSRect, in window: NSWindow) {
    let screen = (window.screen ?? NSScreen.main)?.visibleFrame ?? window.frame
    var origin = NSPoint(x: slash.minX - 8, y: slash.minY - size.height - 6)
    if origin.y < screen.minY { origin.y = slash.maxY + 6 }
    origin.x = max(screen.minX, min(origin.x, screen.maxX - size.width))
    setFrame(NSRect(origin: origin, size: size), display: true)
    if parent !== window {
      parent?.removeChildWindow(self)
      window.addChildWindow(self, ordered: .above)
    }
    invalidateShadow()
  }

  func dismiss() {
    parent?.removeChildWindow(self)
    orderOut(nil)
  }
}

@MainActor private final class SlashList: NSView {
  var onHover: (Int) -> Void = { _ in }
  var onChoose: (Int) -> Void = { _ in }
  private let scroll = NSScrollView()
  private let content = SlashContent()
  private var rows: [SlashRow] = []
  private static let width: CGFloat = 340
  private static let rowHeight: CGFloat = 32
  private static let inset: CGFloat = 6

  init() {
    super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: Self.rowHeight))
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.scrollerStyle = .overlay
    scroll.documentView = content
    scroll.autoresizingMask = [.width, .height]
    scroll.frame = bounds
    addSubview(scroll)
    setAccessibilityElement(true)
    setAccessibilityRole(.list)
    setAccessibilityLabel(L("Insert commands"))
  }

  required init?(coder: NSCoder) { nil }

  var fittingContentSize: NSSize {
    let height = CGFloat(rows.count) * Self.rowHeight + Self.inset * 2
    return NSSize(width: Self.width, height: min(height, Self.rowHeight * 8.5 + Self.inset))
  }

  func show(_ items: [SlashItem], accent: NSColor, font: InterfaceFont) {
    while rows.count > items.count { rows.removeLast().removeFromSuperview() }
    while rows.count < items.count {
      let index = rows.count
      let row = SlashRow(
        frame: NSRect(
          x: Self.inset, y: Self.inset + CGFloat(index) * Self.rowHeight,
          width: Self.width - Self.inset * 2, height: Self.rowHeight))
      row.onHover = { [weak self] in self?.onHover(index) }
      row.onChoose = { [weak self] in self?.onChoose(index) }
      rows.append(row)
      content.addSubview(row)
    }
    content.frame.size = NSSize(
      width: Self.width, height: CGFloat(rows.count) * Self.rowHeight + Self.inset * 2)
    for (row, item) in zip(rows, items) { row.show(item, accent: accent, font: font) }
  }

  func highlight(_ index: Int, scroll: Bool) {
    for (i, row) in rows.enumerated() { row.highlighted = i == index }
    guard scroll, rows.indices.contains(index) else { return }
    if index == 0 {
      content.scroll(.zero)
    } else {
      content.scrollToVisible(rows[index].frame.insetBy(dx: 0, dy: -Self.inset))
    }
  }
}

private final class SlashContent: NSView {
  override var isFlipped: Bool { true }
}

@MainActor private final class SlashRow: NSView {
  var onHover: () -> Void = {}
  var onChoose: () -> Void = {}
  var highlighted = false {
    didSet { if highlighted != oldValue { needsDisplay = true } }
  }
  private let icon = NSImageView()
  private let title = NSTextField(labelWithString: "")
  private let detail = NSTextField(labelWithString: "")
  private var accent = NSColor.controlAccentColor

  override init(frame: NSRect) {
    super.init(frame: frame)
    icon.symbolConfiguration = .init(pointSize: 13, weight: .regular)
    icon.setContentHuggingPriority(.required, for: .horizontal)
    title.lineBreakMode = .byTruncatingTail
    title.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
    title.setContentHuggingPriority(.defaultHigh, for: .horizontal)
    detail.textColor = .secondaryLabelColor
    detail.alignment = .right
    detail.lineBreakMode = .byTruncatingMiddle
    detail.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    for view in [icon, title, detail] {
      view.translatesAutoresizingMaskIntoConstraints = false
      view.setAccessibilityElement(false)
      addSubview(view)
      view.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
    }
    NSLayoutConstraint.activate([
      icon.centerXAnchor.constraint(equalTo: leadingAnchor, constant: 18),
      title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 36),
      title.widthAnchor.constraint(lessThanOrEqualToConstant: 200),
      detail.leadingAnchor.constraint(greaterThanOrEqualTo: title.trailingAnchor, constant: 10),
      detail.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
    ])
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self))
  }

  required init?(coder: NSCoder) { nil }

  func show(_ item: SlashItem, accent: NSColor, font: InterfaceFont) {
    self.accent = accent
    title.font = font.font(13, weight: .medium)
    detail.font = font.font(11.5)
    icon.image = NSImage(systemSymbolName: item.symbol, accessibilityDescription: nil)
    icon.contentTintColor = accent
    title.stringValue = item.title
    detail.stringValue = item.detail
    toolTip = item.detail
    setAccessibilityLabel(item.title + (item.detail.isEmpty ? "" : ", " + item.detail))
    needsDisplay = true
  }

  override func draw(_ dirtyRect: NSRect) {
    guard highlighted else { return }
    accent.withAlphaComponent(0.17).setFill()
    NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
  }

  override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  // Rows scrolled under a resting pointer must not take the selection from the arrow keys.
  override func mouseMoved(with event: NSEvent) { onHover() }
  override func mouseDown(with event: NSEvent) { onHover() }
  override func mouseUp(with event: NSEvent) {
    if bounds.contains(convert(event.locationInWindow, from: nil)) { onChoose() }
  }
  override func accessibilityPerformPress() -> Bool {
    onChoose()
    return true
  }
}
