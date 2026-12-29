import AppKit
import FolioCore
import FolioStrings
import SwiftUI

public enum EditorAction: Equatable {
  case heading(Int)
  case paragraph, bulletList, numberedList, quote, codeBlock
  case bold, italic, strikethrough, highlight, link, checkbox, indent, outdent
  case find, findNext, findPrevious
}

@MainActor public final class EditorController {
  weak var textView: MarkdownTextView?
  public init() {}
  public var slashProvider: (@MainActor (String) -> [SlashItem])? {
    didSet { textView?.slashProvider = slashProvider }
  }
  /// The font of the command menu, read each time it is shown.
  public var interfaceFont: @MainActor () -> InterfaceFont = { InterfaceFont() }
  public var text: String? { textView?.string }
  package var onAttachment: ((AttachmentRequest) -> Void)?
  package var onMount: ((String) -> Void)?
  package var selection: NSRange? { textView?.selectedRange() }
  package func insertAttachmentBlocks(_ links: [String], replacing command: NSRange? = nil) {
    guard let textView else { return }
    textView.insertBlock(
      links.joined(separator: "\n\n"), replacing: command ?? textView.selectedRange(),
      trimIndentation: false)
  }
  public var isShowingSlashMenu: Bool { textView?.slashMenu?.isShowing == true }
  public var isComposing: Bool { textView?.hasMarkedText() ?? false }
  public func commitComposition() { textView?.unmarkText() }
  public var selectedText: String {
    guard let view = textView else { return "" }
    return (view.string as NSString).substring(with: view.selectedRange())
  }
  @discardableResult public func focus() -> Bool {
    guard let view = textView, let window = view.window, view.isEditable else { return false }
    return window.makeFirstResponder(view)
  }
  public func focusAtEnd() {
    guard let view = textView else { return }
    view.setSelectedRange(NSRange(location: (view.string as NSString).length, length: 0))
    focus()
  }
  package func restoreSelection(_ range: NSRange) {
    guard let view = textView, !view.hasMarkedText(), range.location != NSNotFound,
      NSMaxRange(range) <= view.string.utf16.count
    else { return }
    view.setSelectedRange(range)
    view.scrollRangeToVisible(range)
  }
  package func revealHeading(at offset: Int) {
    guard let view = textView, !view.hasMarkedText(), offset < view.string.utf16.count else {
      return
    }
    let range = NSRange(location: offset, length: 0)
    view.setSelectedRange(range)
    view.scrollRangeToVisible(range)
    focus()
  }
  public func reveal(_ fragment: String) {
    guard let view = textView, !fragment.isEmpty else { return }
    let range = view.fragmentRange(fragment)
    guard range.location != NSNotFound else { return }
    view.setSelectedRange(range)
    view.scrollRangeToVisible(range)
    focus()
  }
  public func insert(_ markdown: String) { textView?.replaceSelection(markdown) }
  public func perform(_ action: EditorAction) { textView?.performEditorAction(action) }
}

public struct MarkdownEditor: NSViewRepresentable {
  public let controller: EditorController
  public let documentID: String
  public let text: String
  public let isEditable: Bool
  public let columnWidth: CGFloat
  public let typography: NoteTypography
  public let accent: NSColor
  public let highlight: NSColor
  public let linkColor: NSColor
  public let onChange: (String) -> Void
  public let onLink: (String) -> Void

  public init(
    controller: EditorController, documentID: String, text: String, isEditable: Bool,
    columnWidth: CGFloat = NoteTypography.columnWidth,
    typography: NoteTypography = NoteTypography(), accent: NSColor, highlight: NSColor,
    linkColor: NSColor? = nil,
    onChange: @escaping (String) -> Void,
    onLink: @escaping (String) -> Void
  ) {
    self.controller = controller
    self.documentID = documentID
    self.text = text
    self.isEditable = isEditable
    self.columnWidth = columnWidth
    self.typography = typography
    self.accent = accent
    self.highlight = highlight
    self.linkColor = linkColor ?? accent
    self.onChange = onChange
    self.onLink = onLink
  }
  public func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSScrollView()
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.drawsBackground = false
    let view = MarkdownTextView(usingTextLayoutManager: true)
    view.delegate = context.coordinator
    view.compositionEnded = { [weak coordinator = context.coordinator, weak view] in
      guard let view else { return }
      coordinator?.reportChange(view)
    }
    view.isRichText = false
    view.importsGraphics = false
    view.usesFindBar = true
    view.allowsUndo = true
    view.isAutomaticQuoteSubstitutionEnabled = false
    view.isAutomaticDashSubstitutionEnabled = false
    view.isAutomaticTextReplacementEnabled = false
    view.drawsBackground = false
    view.textContainerInset = NSSize(width: NoteTypography.horizontalInset, height: 30)
    view.textContainer?.lineFragmentPadding = 0
    view.isVerticallyResizable = true
    view.isHorizontallyResizable = false
    view.autoresizingMask = [.width]
    view.textContainer?.widthTracksTextView = true
    scroll.documentView = view
    update(view, coordinator: context.coordinator)
    return scroll
  }
  public func updateNSView(_ scroll: NSScrollView, context: Context) {
    guard let view = scroll.documentView as? MarkdownTextView else { return }
    update(view, coordinator: context.coordinator)
  }
  public static func dismantleNSView(_ scroll: NSScrollView, coordinator: Coordinator) {
    (scroll.documentView as? NSTextView)?.releaseTextSystem()
  }
  public func makeCoordinator() -> Coordinator { Coordinator() }
  private func update(_ view: MarkdownTextView, coordinator: Coordinator) {
    coordinator.onChange = onChange
    coordinator.onLink = onLink
    controller.textView = view
    view.controller = controller
    view.columnWidth = columnWidth
    view.slashProvider = controller.slashProvider
    view.isEditable = isEditable
    let colorsChanged =
      view.accent != accent || view.highlightColor != highlight || view.linkColor != linkColor
    view.accent = accent
    view.highlightColor = highlight
    view.linkColor = linkColor
    if colorsChanged {
      view.linkTextAttributes = [
        .foregroundColor: linkColor, .underlineStyle: NSUnderlineStyle.single.rawValue,
      ]
    }
    let fontsChanged = view.typography != typography
    view.typography = typography
    if coordinator.documentID != documentID {
      coordinator.documentID = documentID
      coordinator.lastReportedText = text
      view.string = text
      view.undoManager?.removeAllActions()
      view.setSelectedRange(NSRange(location: 0, length: 0))
      view.styleAll()
    } else if colorsChanged || fontsChanged {
      // Styling waits for the end of a composition.
      if view.hasMarkedText() { coordinator.needsFullStyle = true }
      view.styleAll()
    }
  }
  @MainActor public final class Coordinator: NSObject, NSTextViewDelegate {
    // The window undo manager would mix edits from both sides of a split.
    private let undo = UndoManager()
    public func undoManager(for view: NSTextView) -> UndoManager? { undo }
    private weak var undoView: MarkdownTextView?
    var documentID: String?
    var onChange: (String) -> Void = { _ in }
    var onLink: (String) -> Void = { _ in }
    var lastReportedText = ""
    var needsFullStyle = false
    public func textView(
      _ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange,
      replacementString: String?
    ) -> Bool {
      let old = textView.string as NSString
      guard NSMaxRange(affectedCharRange) <= old.length else { return true }
      let changed = old.substring(with: affectedCharRange) + (replacementString ?? "")
      needsFullStyle =
        needsFullStyle || changed.contains("\n") || changed.contains("\r") || changed.contains("`")
        || changed.contains("~")
      return true
    }
    // TextKit can restore the text on undo without sending textDidChange to the delegate.
    @objc private func undoCompleted(_ notification: Notification) {
      guard let view = undoView, view.window != nil else { return }
      needsFullStyle = true
      reportChange(view)
    }

    func reportChange(_ view: MarkdownTextView) {
      guard !view.hasMarkedText(), !view.string.utf8.elementsEqual(lastReportedText.utf8) else {
        return
      }
      lastReportedText = view.string
      onChange(view.string)
      view.updateSlash()
      if needsFullStyle { view.styleAll() } else { view.styleCurrentLine() }
      needsFullStyle = false
    }
    public func textDidChange(_ notification: Notification) {
      guard let view = notification.object as? MarkdownTextView else { return }
      if undoView == nil, let manager = view.undoManager {
        undoView = view
        for name: Notification.Name in [.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
          NotificationCenter.default.addObserver(
            self, selector: #selector(undoCompleted), name: name, object: manager)
        }
      }
      reportChange(view)
    }
    public func textViewDidChangeSelection(_ notification: Notification) {
      (notification.object as? MarkdownTextView)?.caretMoved()
    }
    public func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool
    {
      if let target = link as? String {
        onLink(target)
        return true
      }
      return false
    }
  }
}

@MainActor final class MarkdownTextView: NSTextView {
  weak var controller: EditorController?
  var slashProvider: (@MainActor (String) -> [SlashItem])?
  private(set) var slashMenu: SlashMenu?

  func updateSlash() {
    guard isEditable, slashProvider != nil,
      SlashMenu.query(in: string, selection: selectedRange()) != nil,
      !isInFence(at: selectedRange().location)
    else {
      slashMenu?.close(resetDismissal: true)
      return
    }
    if slashMenu == nil { slashMenu = SlashMenu() }
    slashMenu?.update(
      view: self, accent: accent, font: controller?.interfaceFont() ?? InterfaceFont(),
      provider: slashProvider
    ) {
      [weak self] item, range in
      guard let self, !self.hasMarkedText() else { return }
      switch item.action {
      case .insertImage:
        self.controller?.onAttachment?(.insertImage(replacing: range))
      case .searchNotes(let embedded):
        self.replace(range, with: SlashItem.notePrefix(embedded: embedded))
      case .insert(let markdown):
        self.replace(range, with: markdown)
      case .block(let markdown):
        self.insertBlock(markdown, replacing: range)
      case .format(let action):
        self.replace(range, with: "")
        self.performEditorAction(action)
      }
    }
  }

  // Blocks need blank lines around them: "문단\n---" would turn the paragraph into a heading.
  func insertBlock(_ markdown: String, replacing range: NSRange, trimIndentation: Bool = true) {
    let source = string as NSString
    let nl = newline
    let end = NSMaxRange(range)
    let lines = markdown.components(separatedBy: "\n")
    let body = lines.joined(separator: nl)
    var start = range.location
    while trimIndentation, start > 0, [32, 9].contains(source.character(at: start - 1)) {
      start -= 1
    }
    let breaks = { (text: String) in text.filter(\.isNewline).count }
    let before = source.substring(to: start)
    let leading = breaks(String(before.reversed().prefix(while: \.isNewline)))
    let lead = before.isEmpty ? "" : String(repeating: nl, count: max(0, 2 - leading))
    let after = source.substring(from: end)
    let trailing = breaks(String(after.prefix(while: \.isNewline)))
    let tail = String(repeating: nl, count: max(0, 2 - trailing))
    let value = lead + body + tail
    var caret = start + (value as NSString).length
    if lines.first?.hasPrefix("```") == true {
      caret = start + ((lead + lines[0] + nl) as NSString).length
    } else if lines.first?.hasPrefix("|") == true {
      caret = start + ((lead + "| ") as NSString).length
    } else if trailing > 0 {
      let rest = after as NSString
      let first = rest.lineRange(for: NSRange(location: 0, length: 0))
      caret +=
        trailing > 1
        ? NSMaxRange(rest.lineRange(for: NSRange(location: first.length, length: 0))) : first.length
    }
    replace(
      NSRange(location: start, length: end - start), with: value,
      selection: NSRange(location: caret, length: 0))
  }

  override func keyDown(with event: NSEvent) {
    if slashMenu?.isShowing == true, SlashMenu.handles(event),
      !hasMarkedText() || commitHangulForMenu(), slashMenu?.keyDown(event) == true
    {
      return
    }
    super.keyDown(with: event)
  }

  override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
    super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
    if hasMarkedText() { updateSlash() }
  }

  override func viewWillMove(toWindow newWindow: NSWindow?) {
    super.viewWillMove(toWindow: newWindow)
    if newWindow !== window { slashMenu?.close(resetDismissal: true) }
  }
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    guard window != nil else { return }
    // A SwiftUI task can run before the text view has a window to accept focus.
    DispatchQueue.main.async { [weak self] in
      guard let self, window != nil, let controller, controller.textView === self,
        let id = (delegate as? MarkdownEditor.Coordinator)?.documentID
      else { return }
      controller.onMount?(id)
    }
  }
  override func resignFirstResponder() -> Bool {
    slashMenu?.close(resetDismissal: true)
    return super.resignFirstResponder()
  }

  func caretMoved() { slashMenu?.caretMoved(in: self) }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    updateInset()
  }

  var columnWidth = NoteTypography.columnWidth {
    didSet { if columnWidth != oldValue { updateInset() } }
  }
  private func updateInset() {
    let margin = max(0, (frame.width - columnWidth) / 2)
    let inset = margin + NoteTypography.horizontalInset
    if textContainerInset.width != inset {
      textContainerInset = NSSize(width: inset, height: textContainerInset.height)
    }
  }

  var compositionEnded: (() -> Void)?
  override func unmarkText() {
    let wasMarked = hasMarkedText()
    super.unmarkText()
    if wasMarked { compositionEnded?() }
  }
  var typography = NoteTypography()
  var accent = NSColor.controlAccentColor
  var linkColor = NSColor.controlAccentColor
  var highlightColor = NSColor.systemYellow
  private let maxStyledLength = 200_000
  private static let headingPattern = try! NSRegularExpression(pattern: #"^(#{1,6})[ \t]"#)
  private static let boldPattern = try! NSRegularExpression(pattern: #"\*\*[^*\n]+\*\*"#)
  private static let italicPattern = try! NSRegularExpression(pattern: #"(?<!\*)\*[^*\n]+\*(?!\*)"#)
  private static let strikePattern = try! NSRegularExpression(pattern: #"~~[^~\n]+~~"#)
  private static let highlightPattern = try! NSRegularExpression(pattern: #"==[^=\n]+=="#)
  private static let inlineCodePattern = try! NSRegularExpression(pattern: #"`[^`\n]+`"#)
  private static let quotePattern = try! NSRegularExpression(pattern: #"^[ \t]*>.*"#)
  private static let completedPattern = try! NSRegularExpression(
    pattern: #"^[ \t]*[-+*] \[[xX]\] [^\r\n]*"#)
  private static let tagPattern = try! NSRegularExpression(
    pattern: #"(?:^|(?<=[\s(]))#(?=[\d/]*[^\d/\s#])[\p{L}\p{N}\p{M}_/\-]+"#)
  private static let linkPattern = try! NSRegularExpression(
    pattern: #"!?\[([^]\n]+)\]\(([^)\n]+)\)|\[\[([^]\n]+)\]\]"#)
  private var baseFont: NSFont { typography.bodyFont }
  private var baseParagraph: NSParagraphStyle { paragraph(height: typography.lineHeight) }
  private func paragraph(height: CGFloat) -> NSParagraphStyle {
    let style = NSMutableParagraphStyle()
    style.minimumLineHeight = height
    style.maximumLineHeight = height
    style.lineSpacing = typography.lineSpacing
    return style
  }
  func fragmentRange(_ fragment: String) -> NSRange {
    let source = string as NSString
    var fence: String?
    var lineStart = 0
    var fallback = NSRange(location: NSNotFound, length: 0)
    while lineStart < source.length {
      let range = source.lineRange(for: NSRange(location: lineStart, length: 0))
      lineStart = NSMaxRange(range)
      let line = source.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
      let wasFenced = fence != nil
      updateFence(line, fence: &fence)
      guard !wasFenced, fence == nil else { continue }
      let occurrence = source.range(of: fragment, options: [.caseInsensitive], range: range)
      guard occurrence.location != NSNotFound else { continue }
      let heading = line.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
      if fragment.hasPrefix("^") && line.hasSuffix(fragment) { return occurrence }
      if line.hasPrefix("#"), heading.caseInsensitiveCompare(fragment) == .orderedSame {
        return occurrence
      }
      if fallback.location == NSNotFound { fallback = occurrence }
    }
    return fallback
  }

  private var newline: String {
    if string.contains("\r\n") { return "\r\n" }
    return string.contains("\r") && !string.contains("\n") ? "\r" : "\n"
  }

  func replaceSelection(_ raw: String) {
    let replacement =
      raw.contains(where: \.isNewline)
      ? raw.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).joined(
        separator: newline)
      : raw
    guard isEditable, !hasMarkedText() else { return }
    let range = selectedRange()
    if shouldChangeText(in: range, replacementString: replacement) {
      textStorage?.replaceCharacters(in: range, with: replacement)
      setSelectedRange(
        NSRange(location: range.location + (replacement as NSString).length, length: 0))
      didChangeText()
    }
  }
  private func replace(_ range: NSRange, with value: String, selection: NSRange? = nil) {
    guard isEditable, !hasMarkedText(), shouldChangeText(in: range, replacementString: value) else {
      return
    }
    textStorage?.replaceCharacters(in: range, with: value)
    setSelectedRange(
      selection ?? NSRange(location: range.location + (value as NSString).length, length: 0))
    didChangeText()
  }
  func performEditorAction(_ action: EditorAction) {
    switch action {
    case .find: performFindPanelAction(findSender(.showFindPanel))
    case .findNext: performFindPanelAction(findSender(.next))
    case .findPrevious: performFindPanelAction(findSender(.previous))
    case .bold: wrap("**")
    case .italic: wrap("*")
    case .strikethrough: wrap("~~")
    case .highlight: wrap("==")
    case .link: wrapLink()
    case .heading(let level):
      linePrefix(
        String(repeating: "#", count: max(1, min(6, level))) + " ", replacing: "^#{1,6}[ \t]+")
    case .paragraph: linePrefix("", replacing: "^#{1,6}[ \t]+")
    case .bulletList: linePrefix("- ", replacing: "^(?:[-+*] |\\d+\\. )")
    case .numberedList: linePrefix("1. ", replacing: "^(?:[-+*] |\\d+\\. )")
    case .quote: linePrefix("> ", replacing: "^> ?")
    case .checkbox: toggleCheckbox()
    case .indent: linePrefix("    ", replacing: "(?!)")
    case .outdent: linePrefix("", replacing: "^(?: {1,4}|\\t)")
    case .codeBlock: wrap("```" + newline, closing: newline + "```")
    }
  }
  private func findSender(_ tag: NSFindPanelAction) -> NSMenuItem {
    let item = NSMenuItem()
    item.tag = Int(tag.rawValue)
    return item
  }
  private func wrap(_ marker: String, closing: String? = nil) {
    let end = closing ?? marker
    let range = selectedRange()
    let source = string as NSString
    let left = (marker as NSString).length
    let right = (end as NSString).length
    if range.location >= left && NSMaxRange(range) + right <= source.length
      && source.substring(with: NSRange(location: range.location - left, length: left)) == marker
      && source.substring(with: NSRange(location: NSMaxRange(range), length: right)) == end
    {
      let value = source.substring(with: range)
      replace(
        NSRange(location: range.location - left, length: left + range.length + right), with: value,
        selection: NSRange(location: range.location - left, length: range.length))
    } else {
      let value = source.substring(with: range)
      replace(
        range, with: marker + value + end,
        selection: NSRange(location: range.location + left, length: range.length))
    }
  }
  private func wrapLink() {
    let range = selectedRange()
    let value = (string as NSString).substring(with: range)
    let label = value.isEmpty ? L("Link") : value
    replace(
      range, with: "[\(label)]()",
      selection: NSRange(location: range.location + (label as NSString).length + 3, length: 0))
  }
  private func linePrefix(_ prefix: String, replacing pattern: String) {
    let source = string as NSString
    let selected = selectedRange()
    let range = source.lineRange(for: selected)
    let value = source.substring(with: range)
    let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines])
    let transformed =
      regex?.stringByReplacingMatches(
        in: value, range: NSRange(location: 0, length: (value as NSString).length), withTemplate: ""
      ) ?? value
    let lines = transformed.components(separatedBy: "\n")
    let result = lines.enumerated().map { index, line in
      index == lines.count - 1 && line.isEmpty && lines.count > 1 ? line : prefix + line
    }.joined(separator: "\n")
    let length = (result as NSString).length
    if selected.length == 0 {
      let column = max(
        (prefix as NSString).length, selected.location - range.location + length - range.length)
      replace(
        range, with: result,
        selection: NSRange(location: range.location + min(column, length), length: 0))
    } else {
      replace(range, with: result, selection: NSRange(location: range.location, length: length))
    }
  }
  private func toggleCheckbox() {
    let source = string as NSString
    let range = source.lineRange(for: selectedRange())
    let line = source.substring(with: range)
    let pattern = "^([ \t]*)(?:[-+*] )?\\[[ xX]\\] "
    let regex = try? NSRegularExpression(pattern: pattern)
    if let match = regex?.firstMatch(
      in: line, range: NSRange(location: 0, length: (line as NSString).length))
    {
      let remove = NSRange(
        location: range.location + match.range(at: 0).location, length: match.range(at: 0).length)
      let indentation = (line as NSString).substring(with: match.range(at: 1))
      replace(remove, with: indentation)
    } else {
      linePrefix("- [ ] ", replacing: "^(?:[-+*] )?")
    }
  }
  private func isInFence(at location: Int) -> Bool {
    let source = string as NSString
    var fence: String?
    for line in source.substring(to: min(location, source.length)).components(
      separatedBy: .newlines)
    {
      updateFence(line, fence: &fence)
    }
    return fence != nil
  }
  private var isInList: Bool {
    let source = string as NSString
    let line = source.lineRange(for: NSRange(location: selectedRange().location, length: 0))
    return !isInFence(at: line.location)
      && source.substring(with: line).prefixMatch(of: /[ \t]*(?:[-+*]|\d+[.)])[ \t]/) != nil
  }
  override func insertTab(_ sender: Any?) {
    guard !hasMarkedText(), isEditable, isInList else { return super.insertTab(sender) }
    performEditorAction(.indent)
  }
  override func insertBacktab(_ sender: Any?) {
    guard !hasMarkedText(), isEditable, isInList else { return super.insertBacktab(sender) }
    performEditorAction(.outdent)
  }
  override func insertNewline(_ sender: Any?) {
    guard !hasMarkedText(), isEditable else {
      super.insertNewline(sender)
      return
    }
    let source = string as NSString
    let selection = selectedRange()
    guard selection.length == 0 else {
      insertLineBreak()
      return
    }
    let line = source.lineRange(for: NSRange(location: selection.location, length: 0))
    guard !isInFence(at: line.location) else {
      insertLineBreak()
      return
    }
    let before = source.substring(
      with: NSRange(location: line.location, length: selection.location - line.location))
    let pattern = "^(\\s*)([-+*] |[0-9]+\\. )(\\[[ xX]\\] )?(.*)$"
    guard let regex = try? NSRegularExpression(pattern: pattern),
      let match = regex.firstMatch(
        in: before, range: NSRange(location: 0, length: (before as NSString).length))
    else {
      insertLineBreak()
      return
    }
    let ns = before as NSString
    let body = ns.substring(with: match.range(at: 4))
    if body.trimmingCharacters(in: .whitespaces).isEmpty {
      replace(
        NSRange(location: line.location, length: selection.location - line.location), with: "")
      return
    }
    let indent = ns.substring(with: match.range(at: 1))
    let bullet = ns.substring(with: match.range(at: 2))
    let nextBullet: String
    if bullet.hasSuffix(". "), let number = Int(bullet.dropLast(2)), number < Int.max {
      nextBullet = "\(number + 1). "
    } else {
      nextBullet = bullet
    }
    let checkbox = match.range(at: 3).location == NSNotFound ? "" : "[ ] "
    replaceSelection(newline + indent + nextBullet + checkbox)
  }
  override var readablePasteboardTypes: [NSPasteboard.PasteboardType] {
    guard controller?.onAttachment != nil else { return super.readablePasteboardTypes }
    return AttachmentPasteboard.types + super.readablePasteboardTypes
  }
  override func paste(_ sender: Any?) { _ = readSelection(from: .general) }
  override func readSelection(from pasteboard: NSPasteboard) -> Bool {
    guard isEditable, !hasMarkedText() else { return false }
    if AttachmentPasteboard.accept(pasteboard, using: controller?.onAttachment) {
      return true
    }
    guard let text = AttachmentPasteboard.text(from: pasteboard) else {
      return super.readSelection(from: pasteboard)
    }
    if let markdown = RemoteImageTarget.pastedMarkdown(text), canPasteImageBlock {
      insertBlock(markdown, replacing: selectedRange(), trimIndentation: false)
    } else {
      replaceSelection(text)
    }
    return true
  }
  private var canPasteImageBlock: Bool {
    let offset = selectedRange().location
    let text = string as NSString
    let start = text.lineRange(for: NSRange(location: offset, length: 0)).location
    let before = text.substring(with: NSRange(location: start, length: offset - start))
    guard !isInFence(at: offset), !before.hasPrefix("    "), !before.hasPrefix("\t"),
      before.filter({ $0 == "`" }).count.isMultiple(of: 2)
    else { return false }
    return before.range(of: #"\]\([^)]*$|\[\[[^\]]*$|<[^>]*$"#, options: .regularExpression) == nil
  }
  override func pasteAsPlainText(_ sender: Any?) {
    if let text = NSPasteboard.general.string(forType: .string) { replaceSelection(text) }
  }
  private func insertLineBreak() {
    replaceSelection(newline)
  }
  private func fenceParts(_ line: String) -> (marker: String, suffix: String)? {
    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let first = trimmed.first, first == "`" || first == "~" else { return nil }
    let marker = String(trimmed.prefix(while: { $0 == first }))
    guard marker.count >= 3 else { return nil }
    return (marker, String(trimmed.dropFirst(marker.count)))
  }
  private func updateFence(_ line: String, fence: inout String?) {
    guard let parts = fenceParts(line) else { return }
    if let marker = fence {
      if parts.marker.first == marker.first && parts.marker.count >= marker.count
        && parts.suffix.trimmingCharacters(in: .whitespaces).isEmpty
      {
        fence = nil
      }
    } else if parts.marker.first != "`" || !parts.suffix.contains("`") {
      fence = parts.marker
    }
  }
  override func mouseDown(with event: NSEvent) {
    guard isEditable, !hasMarkedText() else {
      super.mouseDown(with: event)
      return
    }
    let point = convert(event.locationInWindow, from: nil)
    let index = characterIndexForInsertion(at: point)
    let source = string as NSString
    guard index < source.length else {
      super.mouseDown(with: event)
      return
    }
    let lineRange = source.lineRange(for: NSRange(location: index, length: 0))
    let line = source.substring(with: lineRange)
    let regex = try? NSRegularExpression(pattern: "^\\s*[-+*] \\[([ xX])\\]")
    if let match = regex?.firstMatch(
      in: line, range: NSRange(location: 0, length: (line as NSString).length))
    {
      let box = NSRange(
        location: lineRange.location + match.range.location, length: match.range.length)
      if !isInFence(at: lineRange.location) && NSLocationInRange(index, box) {
        let state = NSRange(location: lineRange.location + match.range(at: 1).location, length: 1)
        replace(state, with: source.substring(with: state) == " " ? "x" : " ")
        return
      }
    }
    super.mouseDown(with: event)
  }
  func styleAll() {
    guard !hasMarkedText(), let storage = textStorage else { return }
    let range = NSRange(location: 0, length: storage.length)
    storage.beginEditing()
    storage.setAttributes(
      [
        .font: baseFont, .foregroundColor: NoteTypography.textColor, .paragraphStyle: baseParagraph,
        .kern: -0.15,
      ], range: range)
    storage.endEditing()
    guard storage.length <= maxStyledLength else { return }
    let source = string as NSString
    var position = 0
    var fence: String?
    while position < source.length {
      let line = source.lineRange(for: NSRange(location: position, length: 0))
      style(line, fence: &fence)
      position = NSMaxRange(line)
    }
    highlightCodeFences(containing: nil)
  }
  func styleCurrentLine() {
    guard !hasMarkedText(), let storage = textStorage, storage.length <= maxStyledLength else {
      return
    }
    let source = string as NSString
    let position = min(selectedRange().location, storage.length)
    let range = source.lineRange(for: NSRange(location: position, length: 0))
    let line = source.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
    if line.hasPrefix("```") || line.hasPrefix("~~~") {
      styleAll()
      return
    }
    var fence: String?
    if range.location > 0 {
      let prefix = source.substring(to: range.location)
      for line in prefix.components(separatedBy: .newlines) {
        updateFence(line, fence: &fence)
      }
    }
    storage.beginEditing()
    storage.setAttributes(
      [
        .font: baseFont, .foregroundColor: NoteTypography.textColor, .paragraphStyle: baseParagraph,
        .kern: -0.15,
      ], range: range)
    style(range, fence: &fence)
    storage.endEditing()
    if fence != nil { highlightCodeFences(containing: range.location) }
  }

  private func highlightCodeFences(containing position: Int?) {
    guard let storage = textStorage else { return }
    let source = string as NSString
    var cursor = 0
    var opening: (marker: String, language: String, start: Int)?
    while cursor < source.length {
      let line = source.lineRange(for: NSRange(location: cursor, length: 0))
      let lineText = source.substring(with: line)
      let parts = fenceParts(lineText)
      if let block = opening {
        var fence: String? = block.marker
        updateFence(lineText, fence: &fence)
        if fence == nil {
          let codeRange = NSRange(location: block.start, length: line.location - block.start)
          if position == nil || (position! >= block.start && position! <= line.location) {
            storage.addAttribute(.foregroundColor, value: NSColor.labelColor, range: codeRange)
            SyntaxHighlighter.apply(to: storage, range: codeRange, language: block.language)
          }
          opening = nil
          if position != nil && position! <= line.location { return }
        }
      } else if let parts {
        var fence: String?
        updateFence(lineText, fence: &fence)
        if let fence {
          opening = (fence, parts.suffix.trimmingCharacters(in: .whitespaces), NSMaxRange(line))
        }
      }
      cursor = NSMaxRange(line)
    }
    if let block = opening, position == nil || position! >= block.start {
      let codeRange = NSRange(location: block.start, length: source.length - block.start)
      storage.addAttribute(.foregroundColor, value: NSColor.labelColor, range: codeRange)
      SyntaxHighlighter.apply(to: storage, range: codeRange, language: block.language)
    }
  }
  private func style(_ range: NSRange, fence: inout String?) {
    guard let storage = textStorage else { return }
    let source = string as NSString
    let line = source.substring(with: range)
    let wasFenced = fence != nil
    updateFence(line, fence: &fence)
    if wasFenced || fence != nil {
      let font = typography.codeFont
      storage.addAttributes(
        [
          .font: font,
          .paragraphStyle: paragraph(height: max(typography.lineHeight, font.naturalLineHeight)),
        ], range: range)
      return
    }
    func apply(
      _ regex: NSRegularExpression, _ attributes: [NSAttributedString.Key: Any], group: Int = 0
    ) {
      for match in regex.matches(
        in: line, range: NSRange(location: 0, length: (line as NSString).length))
      {
        let part = match.range(at: group)
        guard part.location != NSNotFound else { continue }
        storage.addAttributes(
          attributes, range: NSRange(location: range.location + part.location, length: part.length))
      }
    }
    if let match = Self.headingPattern.firstMatch(
      in: line, range: NSRange(location: 0, length: (line as NSString).length))
    {
      let font = typography.headingFont(match.range(at: 1).length)
      let height = max(font.pointSize + 6, 22, font.naturalLineHeight)
      let paragraph = NSMutableParagraphStyle()
      paragraph.minimumLineHeight = height
      paragraph.maximumLineHeight = height
      storage.addAttributes(
        [.font: font, .paragraphStyle: paragraph],
        range: range)
      let marker = match.range(at: 1)
      storage.addAttribute(
        .foregroundColor, value: NSColor.tertiaryLabelColor,
        range: NSRange(location: range.location + marker.location, length: marker.length))
    }
    apply(Self.boldPattern, baseFont.emphasized(bold: true, italic: false))
    apply(Self.italicPattern, baseFont.emphasized(bold: false, italic: true))
    if typography.family != nil { storage.strengthenSubstitutes(in: range) }
    apply(Self.tagPattern, [.foregroundColor: accent])
    apply(Self.strikePattern, [.strikethroughStyle: NSUnderlineStyle.single.rawValue])
    apply(Self.highlightPattern, [.backgroundColor: highlightColor.withAlphaComponent(0.35)])
    apply(
      Self.inlineCodePattern,
      [.font: typography.inlineCode(size: typography.body * 0.875)])
    apply(Self.quotePattern, [.foregroundColor: NSColor.secondaryLabelColor])
    apply(
      Self.completedPattern,
      [
        .strikethroughStyle: NSUnderlineStyle.single.rawValue,
        .foregroundColor: NSColor.secondaryLabelColor,
      ])
    for match in Self.linkPattern.matches(
      in: line, range: NSRange(location: 0, length: (line as NSString).length))
    {
      let before = (line as NSString).substring(to: match.range.location)
      if before.filter({ $0 == "`" }).count % 2 != 0 { continue }
      let targetRange = match.range(at: match.range(at: 2).location == NSNotFound ? 3 : 2)
      let target = (line as NSString).substring(with: targetRange)
      storage.addAttributes(
        [
          .foregroundColor: linkColor, .underlineStyle: NSUnderlineStyle.single.rawValue,
          .link: target,
        ],
        range: NSRange(location: range.location + match.range.location, length: match.range.length))
    }
  }
}
