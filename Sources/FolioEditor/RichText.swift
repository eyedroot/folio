import AppKit
import FolioCore
import FolioStrings
import SwiftUI

@MainActor public final class RichTextController {
  private var views: [Int: WeakRichView] = [:]
  private var pending: (Int, Int?)?
  public private(set) var currentID: Int?
  public init() {}
  public var slashProvider: (@MainActor (String) -> [SlashItem])?
  /// The font of the command menu, read each time it is shown.
  public var interfaceFont: @MainActor () -> InterfaceFont = { InterfaceFont() }
  public var slashAction: (@MainActor (SlashItem) -> Void)?
  package var onAttachment: ((AttachmentRequest) -> Void)?
  package var onPasteImageLink: ((String) -> Bool)?
  package func fragments(replacing command: NSRange?) -> (String, String)? {
    guard let active, !active.hasMarkedText(), active.isEditable else { return nil }
    return active.fragments(replacing: command ?? active.selectedRange())
  }
  public static func displayLength(_ markdown: String) -> Int {
    (RichRendered(source: markdown, plain: false).text as NSString).length
  }
  public var isShowingSlashMenu: Bool { active?.slashMenu?.isShowing == true }
  public var isComposing: Bool { active?.hasMarkedText() ?? false }
  public var displayText: String? { active?.string }
  public var selection: NSRange? { active?.selectedRange() }
  public var selectedText: String {
    guard let view = active else { return "" }
    return (view.string as NSString).substring(with: view.selectedRange())
  }
  private var active: RichNativeView? { currentID.flatMap { views[$0]?.value } }
  public func reset() {
    views.removeAll()
    currentID = nil
    pending = nil
  }
  public func clearFocus() {
    currentID = nil
    pending = nil
  }
  public func focusOnMount(id: Int, offset: Int? = nil) {
    pending = (id, offset)
  }
  public func focus(id: Int, offset: Int? = nil) {
    guard let view = views[id]?.value, view.window != nil else {
      pending = (id, offset)
      return
    }
    currentID = id
    view.setSelectedRange(
      NSRange(
        location: min(
          max(0, offset ?? (view.string as NSString).length), (view.string as NSString).length),
        length: 0))
    view.window?.makeFirstResponder(view)
    pending = nil
  }
  public func select(id: Int, range: NSRange) {
    guard let view = views[id]?.value else { return }
    let length = (view.string as NSString).length
    guard range.location != NSNotFound, range.location <= length,
      range.length <= length - range.location
    else { return }
    focus(id: id, offset: range.location)
    view.setSelectedRange(range)
  }
  public func commitComposition() { active?.unmarkText() }
  public func insert(_ markdown: String) { active?.insertMarkdown(markdown) }
  public func perform(_ action: EditorAction) { active?.performAction(action) }
  fileprivate func register(_ view: RichNativeView, id: Int) {
    views[id] = WeakRichView(view)
    if let pending, pending.0 == id, view.window != nil { focus(id: id, offset: pending.1) }
  }
  fileprivate func activate(_ id: Int) { currentID = id }
}

@MainActor private final class WeakRichView {
  weak var value: RichNativeView?
  init(_ value: RichNativeView) { self.value = value }
}

public struct RichTextBlock: NSViewRepresentable {
  public let id: Int
  public let markdown: String
  public let controller: RichTextController?
  public let font: NSFont
  public let typography: NoteTypography
  public let accent: NSColor
  public let highlight: NSColor
  public let linkColor: NSColor
  public let color: NSColor
  public let isStruck: Bool
  public let isEditable: Bool
  public let minimumWidth: CGFloat
  public let numbersLines: Bool
  public let codeLanguage: String?
  public let alignment: NSTextAlignment
  public let slashEnabled: Bool
  public let onChange: (String) -> Void
  public let onSplit: ((String, String) -> Void)?
  public let onJoinPrevious: ((String) -> Void)?
  public let onFocus: (Int) -> Void
  public let onLink: (String) -> Void
  public let onBoundary: ((Bool) -> Void)?
  public let onTab: ((Bool) -> Void)?
  public let contextMenu: (@MainActor () -> NSMenu?)?
  public let onCellPointer: ((NSEvent) -> Bool)?
  /// Called for Return on an empty last line, which leaves the block.
  public let onExit: (() -> Void)?
  public let onPasteBlock: ((String) -> Bool)?
  public init(
    id: Int, markdown: String, controller: RichTextController?, font: NSFont,
    typography: NoteTypography = NoteTypography(), accent: NSColor,
    highlight: NSColor, linkColor: NSColor? = nil, color: NSColor = NoteTypography.textColor,
    isStruck: Bool = false,
    isEditable: Bool = true, codeLanguage: String? = nil, minimumWidth: CGFloat = 0,
    numbersLines: Bool = false,
    alignment: NSTextAlignment = .left, slashEnabled: Bool = false,
    onChange: @escaping (String) -> Void,
    onSplit: ((String, String) -> Void)? = nil, onJoinPrevious: ((String) -> Void)? = nil,
    onFocus: @escaping (Int) -> Void = { _ in }, onLink: @escaping (String) -> Void = { _ in },
    onBoundary: ((Bool) -> Void)? = nil, onTab: ((Bool) -> Void)? = nil,
    onExit: (() -> Void)? = nil, onPasteBlock: ((String) -> Bool)? = nil,
    contextMenu: (@MainActor () -> NSMenu?)? = nil,
    onCellPointer: ((NSEvent) -> Bool)? = nil
  ) {
    self.id = id
    self.markdown = markdown
    self.controller = controller
    self.font = font
    self.typography = typography
    self.accent = accent
    self.highlight = highlight
    self.linkColor = linkColor ?? accent
    self.color = color
    self.isStruck = isStruck
    self.isEditable = isEditable
    self.minimumWidth = minimumWidth
    self.numbersLines = numbersLines
    self.codeLanguage = codeLanguage
    self.alignment = alignment
    self.slashEnabled = slashEnabled
    self.onChange = onChange
    self.onSplit = onSplit
    self.onJoinPrevious = onJoinPrevious
    self.onFocus = onFocus
    self.onLink = onLink
    self.onBoundary = onBoundary
    self.onTab = onTab
    self.onExit = onExit
    self.onPasteBlock = onPasteBlock
    self.contextMenu = contextMenu
    self.onCellPointer = onCellPointer
  }
  /// Code of the same size as the body still has the spacing of code.
  fileprivate var usesBodyLines: Bool {
    codeLanguage == nil && font.pointSize == typography.body
  }
  public func makeNSView(context: Context) -> RichNativeView {
    let view = RichNativeView()
    view.delegate = view
    view.drawsBackground = false
    view.allowsUndo = false
    view.isRichText = true
    view.importsGraphics = false
    // SwiftUI owns the row height. AppKit's second resize can offset the backing layer by a line.
    view.isVerticallyResizable = false
    view.isHorizontallyResizable = false
    view.textContainerInset = .zero
    view.textContainer?.replaceLayoutManager(NoteLayoutManager())
    view.textContainer?.lineFragmentPadding = 0
    view.textContainer?.widthTracksTextView = true
    view.isAutomaticQuoteSubstitutionEnabled = false
    view.isAutomaticDashSubstitutionEnabled = false
    view.isAutomaticTextReplacementEnabled = false
    updateNSView(view, context: context)
    return view
  }
  public func updateNSView(_ view: RichNativeView, context: Context) {
    view.configure(self)
  }
  public static func dismantleNSView(_ view: RichNativeView, coordinator: ()) {
    view.releaseTextSystem()
  }
  public func sizeThatFits(_ proposal: ProposedViewSize, nsView: RichNativeView, context: Context)
    -> CGSize?
  {
    nsView.size(fitting: proposal.width)
  }
}

extension NSAttributedString.Key {
  static let noteHighlight = NSAttributedString.Key("FolioHighlight")
  static let noteCode = NSAttributedString.Key("FolioCode")
}

/// Draws highlights and inline code around the letters only. A background color would also fill the line spacing
/// and the rest of a line that ends in a space.
private final class NoteLayoutManager: NSLayoutManager {
  override func drawBackground(forGlyphRange glyphs: NSRange, at origin: NSPoint) {
    super.drawBackground(forGlyphRange: glyphs, at: origin)
    fill(.noteHighlight, in: glyphs, at: origin, padding: 0)
    fill(.noteCode, in: glyphs, at: origin, padding: 2.5)
  }

  private func fill(
    _ key: NSAttributedString.Key, in glyphs: NSRange, at origin: NSPoint, padding: CGFloat
  ) {
    guard let textStorage, let container = textContainers.first else { return }
    let text = textStorage.string as NSString
    let shown = characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
    textStorage.enumerateAttribute(key, in: shown) { value, range, _ in
      guard let color = value as? NSColor else { return }
      enumerateLineFragments(
        forGlyphRange: glyphRange(forCharacterRange: range, actualCharacterRange: nil)
      ) { line, _, _, lineGlyphs, _ in
        var part = NSIntersectionRange(
          range, self.characterRange(forGlyphRange: lineGlyphs, actualGlyphRange: nil))
        while part.length > 0,
          let last = Unicode.Scalar(text.character(at: NSMaxRange(part) - 1)),
          CharacterSet.whitespacesAndNewlines.contains(last)
        { part.length -= 1 }
        guard part.length > 0,
          let paragraph = textStorage.attribute(
            .paragraphStyle, at: part.location, effectiveRange: nil) as? NSParagraphStyle,
          let font = textStorage.attribute(.font, at: part.location, effectiveRange: nil) as? NSFont
        else { return }
        let glyphs = self.glyphRange(forCharacterRange: part, actualCharacterRange: nil)
        var box = self.boundingRect(forGlyphRange: glyphs, in: container)
        // With some fonts the bounds also take in the space before the code.
        let start = line.minX + self.location(forGlyphAt: glyphs.location).x
        if start > box.minX, start < box.maxX {
          box.size.width = box.maxX - start
          box.origin.x = start
        }
        box.origin.y = line.minY
        box.size.height =
          paragraph.maximumLineHeight > 0
          ? paragraph.maximumLineHeight : ceil(font.ascender - font.descender + font.leading)
        if padding > 0 {
          // TextKit can include the following fallback font's glyphs in the code bounds.
          let next = NSMaxRange(glyphs)
          if next < NSMaxRange(lineGlyphs) {
            let boundary = line.minX + self.location(forGlyphAt: next).x
            if boundary > start { box.size.width = min(box.maxX, boundary) - box.minX }
          }
          box.size.width = max(0, box.width - 3)
        }
        color.setFill()
        NSBezierPath(
          roundedRect: box.insetBy(dx: -padding, dy: 0).offsetBy(dx: origin.x, dy: origin.y),
          xRadius: padding * 1.6, yRadius: padding * 1.6
        ).fill()
      }
    }
  }
}

@MainActor public final class RichNativeView: NSTextView, NSTextViewDelegate {
  fileprivate var block: RichTextBlock?
  private var cellDragAnchor: Int?
  private var source = ""
  private var rendered = RichRendered(source: "", plain: false)
  private var applying = false
  private var beforeComposition: String?
  private var settingMarkedText = false
  private var pendingMarker: String?
  /// The caret after a closing marker looks the same as before it. This keeps typing outside.
  private var caret: (display: Int, source: Int)?
  private(set) var slashMenu: SlashMenu?
  private var measured: [CGFloat: CGSize] = [:]
  /// Room for line numbers. They are drawn, not part of the text, so they are never selected.
  private var gutter: CGFloat = 0
  /// Where each numbered line of code starts. Empty for other text.
  private var lineStarts: [Int] = []
  private var numberFont: NSFont {
    let code = block?.font.pointSize ?? NoteTypography.standardCode
    return .monospacedDigitSystemFont(
      ofSize: code * 11 / NoteTypography.standardCode, weight: .regular)
  }
  private static let hangul = try! NSRegularExpression(pattern: "\\p{Hangul}+")

  public override var textContainerOrigin: NSPoint { NSPoint(x: gutter, y: 0) }

  /// The numbers come first, because `super` clips everything after it to the text container.
  public override func draw(_ dirtyRect: NSRect) {
    drawLineNumbers(in: dirtyRect)
    super.draw(dirtyRect)
  }

  private func drawLineNumbers(in dirtyRect: NSRect) {
    guard !lineStarts.isEmpty, let layout = layoutManager, let container = textContainer else {
      return
    }
    let font = numberFont
    let attributes: [NSAttributedString.Key: Any] = [
      .font: font, .foregroundColor: NSColor.tertiaryLabelColor,
    ]
    let rise = ((block?.font.ascender ?? 0) - font.ascender).rounded()
    func draw(_ line: Int, _ y: CGFloat) {
      let number = String(line + 1) as NSString
      let width = number.size(withAttributes: attributes).width
      number.draw(at: NSPoint(x: gutter - 16 - width, y: y + rise), withAttributes: attributes)
    }
    let glyphs = layout.glyphRange(
      forBoundingRect: NSRect(x: 0, y: dirtyRect.minY, width: 1_000_000, height: dirtyRect.height),
      in: container)
    layout.enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, range, _ in
      let start = layout.characterIndexForGlyph(at: range.location)
      var low = 0
      var high = self.lineStarts.count
      while low < high {
        let middle = (low + high) / 2
        if self.lineStarts[middle] < start { low = middle + 1 } else { high = middle }
      }
      if low < self.lineStarts.count, self.lineStarts[low] == start { draw(low, rect.minY) }
    }
    if !layout.extraLineFragmentRect.isEmpty {
      draw(lineStarts.count - 1, layout.extraLineFragmentRect.minY)
    }
  }

  private func updateLineNumbers(shown: Bool) {
    var starts = [Int]()
    if shown {
      let text = string as NSString
      starts.append(0)
      for index in 0..<text.length where text.character(at: index) == 10 {
        starts.append(index + 1)
      }
    }
    lineStarts = starts
    let digits = max(2, String(starts.count).count)
    let width =
      shown
      ? ceil(
        (String(repeating: "0", count: digits) as NSString).size(
          withAttributes: [.font: numberFont]
        ).width) + 16 : 0
    if width != gutter {
      gutter = width
      // The inset narrows the container on both sides; the origin moves all of it to the left.
      textContainerInset = NSSize(width: width / 2, height: 0)
    }
    if shown { needsDisplay = true }
  }

  /// Leaves the container at the width of the view, because SwiftUI also asks about widths it
  /// does not use in the end.
  func size(fitting proposed: CGFloat?) -> CGSize? {
    guard let block, let container = textContainer, let layout = layoutManager else { return nil }
    let unwrappedCode = block.codeLanguage != nil && block.minimumWidth > 0
    let limit = unwrappedCode ? nil : proposed.flatMap { $0.isFinite ? max(1, $0) : nil }
    if let size = measured[limit ?? 0] { return size }
    // The text view would otherwise set the container back to its own width.
    container.widthTracksTextView = false
    defer { container.widthTracksTextView = true }
    // A control glyph such as a newline can occupy the full proposed width in TextKit.
    let codeWidth = unwrappedCode ? ceil(attributedString().size().width) + 2 : nil
    container.containerSize = NSSize(
      width: codeWidth ?? limit.map { max(1, $0 - gutter) } ?? 1_000_000,
      height: .greatestFiniteMagnitude)
    layout.ensureLayout(for: container)
    let used = layout.usedRect(for: container)
    let line =
      block.usesBodyLines ? block.typography.lineHeight : block.font.naturalLineHeight
    let size = CGSize(
      width: limit
        ?? max(block.minimumWidth, (codeWidth ?? (ceil(used.width) + 2)) + gutter),
      height: max(line, ceil(used.height)))
    if bounds.width > 0 {
      container.containerSize = NSSize(
        width: max(1, bounds.width - gutter), height: .greatestFiniteMagnitude)
    }
    if measured.count > 12 { measured.removeAll(keepingCapacity: true) }
    measured[limit ?? 0] = size
    return size
  }
  public override func didChangeText() {
    super.didChangeText()
    measured.removeAll(keepingCapacity: true)
    invalidateIntrinsicContentSize()
  }
  public func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
    guard let target = link as? String else { return false }
    block?.onLink(target)
    return true
  }
  public override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if let block, window != nil { block.controller?.register(self, id: block.id) }
  }
  public override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
    block?.isEditable == true || super.acceptsFirstMouse(for: event)
  }
  public override func mouseDown(with event: NSEvent) {
    cellDragAnchor = nil
    if event.modifierFlags.contains(.shift), block?.onCellPointer?(event) == true { return }
    if let block, block.contextMenu != nil, window?.firstResponder === self,
      !event.modifierFlags.contains(.control), !hasMarkedText()
    {
      block.onFocus(block.id)
    }
    // NSTextView normally consumes the entire drag inside mouseDown, including other cells.
    if let block, block.onCellPointer != nil, event.clickCount == 1, isEditable,
      event.modifierFlags.intersection([.shift, .control, .option]).isEmpty,
      !hasMarkedText(), block.controller?.isComposing != true
    {
      let index = characterIndexForInsertion(at: convert(event.locationInWindow, from: nil))
      if let storage = textStorage, index <= storage.length,
        index == storage.length || storage.attribute(.link, at: index, effectiveRange: nil) == nil,
        window?.makeFirstResponder(self) == true
      {
        cellDragAnchor = index
        setSelectedRange(NSRange(location: index, length: 0))
        return
      }
    }
    super.mouseDown(with: event)
  }
  public override func mouseDragged(with event: NSEvent) {
    guard let anchor = cellDragAnchor else { return super.mouseDragged(with: event) }
    guard !hasMarkedText(), anchor <= (string as NSString).length else { return }
    if block?.onCellPointer?(event) == true {
      if selectedRange().length > 0 { setSelectedRange(NSRange(location: anchor, length: 0)) }
    } else {
      let index = characterIndexForInsertion(at: convert(event.locationInWindow, from: nil))
      guard index <= (string as NSString).length else { return }
      setSelectedRange(NSRange(location: min(anchor, index), length: abs(index - anchor)))
    }
  }
  public override func mouseUp(with event: NSEvent) {
    guard cellDragAnchor != nil else { return super.mouseUp(with: event) }
    cellDragAnchor = nil
    _ = block?.onCellPointer?(event)
  }
  public override func menu(for event: NSEvent) -> NSMenu? {
    guard let build = block?.contextMenu else { return super.menu(for: event) }
    guard !hasMarkedText(), block?.controller?.isComposing != true, let menu = build() else {
      return nil
    }
    guard window?.firstResponder === self else { return menu }
    let selection = selectedRange()
    if let editing = super.menu(for: event), !editing.items.isEmpty {
      menu.addItem(.separator())
      menu.addItem(withTitle: L("Edit Text"), action: nil, keyEquivalent: "").submenu = editing
    }
    if selectedRange() != selection { setSelectedRange(selection) }
    return menu
  }
  public override func becomeFirstResponder() -> Bool {
    let result = super.becomeFirstResponder()
    if result, let block {
      block.controller?.activate(block.id)
      block.onFocus(block.id)
    }
    return result
  }
  func configure(_ block: RichTextBlock) {
    let old = self.block
    self.block = block
    if old?.accent != block.accent {
      // Colors and underlines come from the text itself, because tags are links without a line.
      linkTextAttributes = [.cursor: NSCursor.pointingHand]
    }
    if isEditable != block.isEditable { isEditable = block.isEditable }
    if old?.minimumWidth != block.minimumWidth { measured[0] = nil }
    guard !hasMarkedText() else { return }
    if !source.utf8.elementsEqual(block.markdown.utf8) || old?.id != block.id
      || old?.font != block.font || old?.typography != block.typography
      || old?.accent != block.accent || old?.linkColor != block.linkColor
      || old?.highlight != block.highlight
      || old?.codeLanguage != block.codeLanguage || old?.alignment != block.alignment
      || old?.color != block.color || old?.isStruck != block.isStruck
      || old?.numbersLines != block.numbersLines
    {
      source = block.markdown
      refresh(selection: selectedRange())
    }
    // SwiftUI may update the outgoing field once more before its replacement joins the window.
    if window != nil, old?.id != block.id || old?.controller !== block.controller {
      block.controller?.register(self, id: block.id)
    }
  }
  private func refresh(selection: NSRange) {
    guard let block, !hasMarkedText() else { return }
    measured.removeAll(keepingCapacity: true)
    rendered = RichRendered(source: source, plain: block.codeLanguage != nil)
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = block.alignment
    paragraph.lineBreakStrategy = .standard
    if block.codeLanguage != nil {
      // Fixed tab stops end after a few columns and can force line breaks even in a wide container.
      paragraph.tabStops = []
      paragraph.defaultTabInterval = block.font.maximumAdvancement.width * 4
    }
    paragraph.lineSpacing = block.codeLanguage == nil ? 2 : 4
    if block.usesBodyLines {
      paragraph.lineSpacing = block.typography.lineSpacing
      paragraph.minimumLineHeight = block.typography.lineHeight
      paragraph.maximumLineHeight = block.typography.lineHeight
    }
    var base: [NSAttributedString.Key: Any] = [
      .font: block.font, .foregroundColor: block.color, .paragraphStyle: paragraph,
    ]
    if block.isStruck { base[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
    if block.codeLanguage == nil, block.font.pointSize == block.typography.heading(1) {
      base[.kern] = NoteTypography.titleTracking
    }
    let text = NSMutableAttributedString(string: rendered.text, attributes: base)
    if let language = block.codeLanguage {
      SyntaxHighlighter.apply(
        to: text, range: NSRange(location: 0, length: text.length), language: language)
    } else {
      for span in rendered.spans where span.range.length > 0 {
        var attributes: [NSAttributedString.Key: Any] = [:]
        let italic = span.styles.contains("italic")
        attributes = block.font.emphasized(bold: span.styles.contains("bold"), italic: italic)
        if italic {
          // The system font has no italic Hangul, so those letters are slanted instead.
          let shown = rendered.text as NSString
          for match in Self.hangul.matches(in: rendered.text, range: span.range)
          where NSMaxRange(match.range) <= shown.length {
            text.addAttribute(.obliqueness, value: 0.2, range: match.range)
          }
        }
        if span.styles.contains("code") {
          attributes[.font] = block.typography.inlineCode(size: block.font.pointSize * 0.9)
          attributes[.noteCode] = NSColor.labelColor.withAlphaComponent(0.075)
          // Room for the box, which reaches a little past the letters.
          text.addAttribute(
            .kern, value: 3, range: NSRange(location: NSMaxRange(span.range) - 1, length: 1))
          if span.range.location > 0 {
            text.addAttribute(
              .kern, value: 3, range: NSRange(location: span.range.location - 1, length: 1))
          }
        }
        if span.styles.contains("strike") {
          attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
        }
        if span.styles.contains("highlight") {
          attributes[.noteHighlight] = block.highlight.withAlphaComponent(0.46)
        }
        if span.styles.contains("link") || span.styles.contains("tag") {
          attributes[.foregroundColor] =
            span.styles.contains("link") ? block.linkColor : block.accent
          if span.styles.contains("link") {
            attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
          }
          if let target = span.styles.first(where: { $0.hasPrefix("target:") }) {
            attributes[.link] = String(target.dropFirst(7))
          }
        }
        text.addAttributes(attributes, range: span.range)
      }
    }
    if block.typography.family != nil {
      text.strengthenSubstitutes(in: NSRange(location: 0, length: text.length))
    }
    applying = true
    textStorage?.setAttributedString(text)
    updateLineNumbers(shown: block.numbersLines)
    let length = text.length
    let location = min(selection.location == NSNotFound ? 0 : selection.location, length)
    setSelectedRange(NSRange(location: location, length: min(selection.length, length - location)))
    typingAttributes = base
    applying = false
    invalidateIntrinsicContentSize()
  }
  public override func shouldChangeText(in affectedCharRange: NSRange, replacementString: String?)
    -> Bool
  {
    if applying || settingMarkedText || hasMarkedText() || replacementString == nil {
      return super.shouldChangeText(in: affectedCharRange, replacementString: replacementString)
    }
    replaceDisplay(affectedCharRange, with: replacementString ?? "")
    return false
  }
  private func replaceDisplay(_ range: NSRange, with value: String, pasting: Bool = true) {
    guard let block, range.location != NSNotFound,
      NSMaxRange(range) <= (rendered.text as NSString).length
    else { return }
    if pasting, source.isEmpty, block.codeLanguage == nil, value.contains(where: \.isNewline),
      block.onPasteBlock?(value) == true
    {
      return
    }
    var sourceRange = rendered.sourceRange(for: range)
    if range.length == 0, let caret, caret.display == range.location {
      sourceRange.location = caret.source
    }
    var replacement = value
    let continuesInside = pendingMarker != nil
    if let marker = pendingMarker, !replacement.isEmpty {
      replacement = marker + replacement + marker
      pendingMarker = nil
    }
    if range.length > 0 && rendered.crossesWrapper(range) {
      let fragments = rendered.fragments(for: range)
      source = fragments.0 + replacement + fragments.1
      sourceRange.location = (fragments.0 as NSString).length
    } else {
      source = (source as NSString).replacingCharacters(in: sourceRange, with: replacement)
    }
    let end = sourceRange.location + (replacement as NSString).length
    rendered = RichRendered(source: source, plain: block.codeLanguage != nil)
    let location =
      continuesInside
      ? range.location + (value as NSString).length : rendered.displayLocation(ofSource: end)
    refresh(selection: NSRange(location: location, length: 0))
    caret = continuesInside ? nil : (location, end)
    block.onChange(source)
    updateSlash()
  }
  private func updateSlash() {
    guard let block, block.codeLanguage == nil, block.slashEnabled,
      let controller = block.controller, controller.slashProvider != nil,
      let slash = SlashMenu.query(in: string, selection: selectedRange())?.1,
      !rendered.spans.contains(where: {
        $0.styles.contains("code") && NSLocationInRange(slash.location, $0.range)
      })
    else {
      slashMenu?.close(resetDismissal: true)
      return
    }
    if slashMenu == nil { slashMenu = SlashMenu() }
    slashMenu?.update(
      view: self, accent: block.accent, font: controller.interfaceFont(),
      provider: controller.slashProvider
    ) {
      [weak self] item, range in
      guard let self, let block = self.block, !self.hasMarkedText() else { return }
      switch item.action {
      case .insertImage:
        block.controller?.onAttachment?(.insertImage(replacing: range))
      case .searchNotes(let embedded):
        self.replaceDisplay(range, with: SlashItem.notePrefix(embedded: embedded))
      case .insert(let markdown):
        self.replaceDisplay(range, with: markdown, pasting: false)
      case .format, .block:
        self.replaceDisplay(range, with: "")
        block.controller?.slashAction?(item)
      }
    }
  }
  public override func keyDown(with event: NSEvent) {
    if slashMenu?.isShowing == true, SlashMenu.handles(event),
      !hasMarkedText() || commitHangulForMenu(), slashMenu?.keyDown(event) == true
    {
      return
    }
    super.keyDown(with: event)
  }
  public func textViewDidChangeSelection(_ notification: Notification) {
    guard !applying else { return }
    if beforeComposition == nil, !settingMarkedText { caret = nil }
    slashMenu?.caretMoved(in: self)
  }
  public override func viewWillMove(toWindow newWindow: NSWindow?) {
    super.viewWillMove(toWindow: newWindow)
    if newWindow !== window { slashMenu?.close(resetDismissal: true) }
  }
  public override func resignFirstResponder() -> Bool {
    slashMenu?.close(resetDismissal: true)
    let result = super.resignFirstResponder()
    if result, !isEditable { setSelectedRange(NSRange(location: 0, length: 0)) }
    return result
  }
  func insertMarkdown(_ value: String) {
    guard !hasMarkedText() else { return }
    replaceDisplay(selectedRange(), with: value, pasting: false)
  }
  func performAction(_ action: EditorAction) {
    guard !hasMarkedText(), let block, block.codeLanguage == nil else { return }
    let marker: String
    switch action {
    case .bold: marker = "**"
    case .italic: marker = "*"
    case .strikethrough: marker = "~~"
    case .highlight: marker = "=="
    case .link:
      let selected = selectedRange()
      let value = (rendered.text as NSString).substring(with: selected)
      insertMarkdown("[\(value.isEmpty ? L("Link") : RichRendered.escape(value))]()")
      return
    default: return
    }
    let selected = selectedRange()
    if selected.length == 0 {
      pendingMarker = pendingMarker == marker ? nil : marker
      return
    }
    let range = rendered.sourceRange(for: selected)
    let ns = source as NSString
    let size = (marker as NSString).length
    if range.location >= size, NSMaxRange(range) + size <= ns.length,
      ns.substring(with: NSRange(location: range.location - size, length: size)) == marker,
      ns.substring(with: NSRange(location: NSMaxRange(range), length: size)) == marker
    {
      let full = NSRange(location: range.location - size, length: range.length + 2 * size)
      source = ns.replacingCharacters(in: full, with: ns.substring(with: range))
    } else {
      source = ns.replacingCharacters(in: range, with: marker + ns.substring(with: range) + marker)
    }
    refresh(selection: selected)
    block.onChange(source)
  }
  public override func insertNewline(_ sender: Any?) {
    if !hasMarkedText(), let exit = block?.onExit, source.isEmpty || source.hasSuffix("\n"),
      selectedRange() == NSRange(location: (string as NSString).length, length: 0)
    {
      if !source.isEmpty {
        source.removeLast()
        refresh(selection: selectedRange())
        block?.onChange(source)
      }
      exit()
      return
    }
    guard !hasMarkedText(), let block, block.codeLanguage == nil, let split = block.onSplit else {
      super.insertNewline(sender)
      return
    }
    let fragments = rendered.fragments(for: selectedRange())
    split(fragments.0, fragments.1)
  }
  public override func moveRight(_ sender: Any?) {
    if !hasMarkedText(),
      selectedRange() == NSRange(location: (string as NSString).length, length: 0),
      let move = block?.onBoundary
    {
      move(true)
    } else {
      super.moveRight(sender)
    }
  }
  public override func moveLeft(_ sender: Any?) {
    if !hasMarkedText(), selectedRange() == NSRange(location: 0, length: 0),
      let move = block?.onBoundary
    {
      move(false)
    } else {
      super.moveLeft(sender)
    }
  }
  public override func moveDown(_ sender: Any?) {
    let before = selectedRange()
    super.moveDown(sender)
    if !hasMarkedText(), before.length == 0, before == selectedRange() { block?.onBoundary?(true) }
  }
  public override func moveUp(_ sender: Any?) {
    let before = selectedRange()
    super.moveUp(sender)
    if !hasMarkedText(), before.length == 0, before == selectedRange() { block?.onBoundary?(false) }
  }
  public override func insertTab(_ sender: Any?) {
    if let tab = block?.onTab, !hasMarkedText() { tab(true) } else { super.insertTab(sender) }
  }
  public override func insertBacktab(_ sender: Any?) {
    if let tab = block?.onTab, !hasMarkedText() { tab(false) } else { super.insertBacktab(sender) }
  }

  public override func deleteBackward(_ sender: Any?) {
    guard !hasMarkedText(), selectedRange() == NSRange(location: 0, length: 0),
      let join = block?.onJoinPrevious
    else {
      super.deleteBackward(sender)
      return
    }
    join(source)
  }
  fileprivate func fragments(replacing range: NSRange) -> (String, String)? {
    guard NSMaxRange(range) <= (rendered.text as NSString).length else { return nil }
    return rendered.fragments(for: range)
  }
  public override var readablePasteboardTypes: [NSPasteboard.PasteboardType] {
    guard block?.controller?.onAttachment != nil else { return super.readablePasteboardTypes }
    return AttachmentPasteboard.types + super.readablePasteboardTypes
  }
  public override func paste(_ sender: Any?) { _ = readSelection(from: .general) }
  public override func readSelection(from pasteboard: NSPasteboard) -> Bool {
    guard isEditable, !hasMarkedText() else { return false }
    if AttachmentPasteboard.accept(pasteboard, using: block?.controller?.onAttachment) {
      return true
    }
    guard let value = AttachmentPasteboard.text(from: pasteboard) else {
      return super.readSelection(from: pasteboard)
    }
    if block?.codeLanguage == nil, let paste = block?.controller?.onPasteImageLink,
      let markdown = RemoteImageTarget.pastedMarkdown(value),
      !rendered.spans.contains(where: {
        ($0.styles.contains("code") || $0.styles.contains("link"))
          && NSLocationInRange(selectedRange().location, $0.range)
      }), paste(markdown)
    {
      return true
    }
    replaceDisplay(selectedRange(), with: value)
    return true
  }
  public override func setMarkedText(
    _ string: Any, selectedRange: NSRange, replacementRange: NSRange
  ) {
    if !hasMarkedText() { beforeComposition = self.string }
    let wasSettingMarkedText = settingMarkedText
    settingMarkedText = true
    super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
    settingMarkedText = wasSettingMarkedText
    if hasMarkedText() { updateSlash() }
  }
  // Input methods can commit with either insertText or unmarkText. Notify the document only once.
  public override func insertText(_ value: Any, replacementRange: NSRange) {
    guard let before = beforeComposition, !settingMarkedText else {
      super.insertText(value, replacementRange: replacementRange)
      return
    }
    beforeComposition = nil
    settingMarkedText = true
    super.insertText(value, replacementRange: replacementRange)
    settingMarkedText = false
    finishComposition(before)
  }
  public override func unmarkText() {
    guard let before = beforeComposition, !settingMarkedText else {
      super.unmarkText()
      return
    }
    beforeComposition = nil
    settingMarkedText = true
    super.unmarkText()
    settingMarkedText = false
    finishComposition(before)
  }
  private func finishComposition(_ before: String) {
    guard !before.utf8.elementsEqual(string.utf8) else { return }
    let after = string as NSString
    let old = before as NSString
    var prefix = 0
    while prefix < old.length && prefix < after.length
      && old.character(at: prefix) == after.character(at: prefix)
    { prefix += 1 }
    var suffix = 0
    while suffix < old.length - prefix && suffix < after.length - prefix
      && old.character(at: old.length - suffix - 1)
        == after.character(at: after.length - suffix - 1)
    { suffix += 1 }
    let replacement = after.substring(
      with: NSRange(location: prefix, length: after.length - prefix - suffix))
    replaceDisplay(
      NSRange(location: prefix, length: old.length - prefix - suffix), with: replacement)
  }
}
