import AppKit
import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI

@MainActor @Observable
final class JSONReader {
  let original: JSONSource
  let formatted: JSONSource?
  var showsFormatted: Bool
  var wraps = true
  @ObservationIgnored weak var view: JSONTextView?

  init(original: JSONSource, formatted: JSONSource?) {
    self.original = original
    self.formatted = formatted
    let trailingLine = original.text.last?.isNewline == true ? 1 : 0
    showsFormatted = formatted != nil && original.lineStarts.count - trailingLine == 1
  }

  var source: JSONSource { showsFormatted ? formatted ?? original : original }

  func perform(_ action: EditorAction) {
    guard let view else { return }
    let tag: NSFindPanelAction
    switch action {
    case .find: tag = .showFindPanel
    case .findNext: tag = .next
    case .findPrevious: tag = .previous
    default: return
    }
    view.window?.makeFirstResponder(view)
    let sender = NSMenuItem()
    sender.tag = Int(tag.rawValue)
    view.performFindPanelAction(sender)
  }
}

struct JSONControls: View {
  @Bindable var reader: JSONReader
  let preferences: Preferences

  var body: some View {
    ViewThatFits(in: .horizontal) {
      controls(compact: false)
      controls(compact: true)
    }
  }

  private func controls(compact: Bool) -> some View {
    HStack(spacing: 12) {
      if reader.original.isValid == false {
        Group {
          if compact {
            Image(systemName: "exclamationmark.triangle")
          } else {
            Label(L("Invalid JSON"), systemImage: "exclamationmark.triangle")
          }
        }.foregroundStyle(.orange).help(L("Invalid JSON")).accessibilityLabel(L("Invalid JSON"))
      }
      Text(L("Lines: \(reader.source.lineStarts.count.formatted(.number.locale(Language.locale)))"))
        .monospacedDigit()
      if reader.formatted != nil {
        Picker(L("Format"), selection: $reader.showsFormatted) {
          if compact {
            Image(systemName: "doc.plaintext").help(L("Source"))
              .accessibilityLabel(L("Source")).tag(false)
            Image(systemName: "curlybraces").help(L("Formatted"))
              .accessibilityLabel(L("Formatted")).tag(true)
          } else {
            Text(L("Source")).tag(false)
            Text(L("Formatted")).tag(true)
          }
        }.labelsHidden().pickerStyle(.segmented).controlSize(.small)
          .accessibilityLabel(L("Format")).fixedSize()
      }
      let wrapLabel = reader.wraps ? L("Keep long lines on one line") : L("Wrap long lines")
      Button {
        reader.wraps.toggle()
      } label: {
        Image(systemName: "text.line.first.and.arrowtriangle.forward")
          .foregroundStyle(reader.wraps ? preferences.tint : .secondary).hitTarget(6)
      }.buttonStyle(.plain).shortcutTip(wrapLabel).accessibilityLabel(wrapLabel)
      Button {
        reader.perform(.find)
      } label: {
        Image(systemName: "magnifyingglass").hitTarget(6)
      }.buttonStyle(.plain).shortcutTip(preferences.help(.find)).accessibilityLabel(
        L("Find in Document"))
    }.fixedSize()
  }
}

struct JSONReaderView: NSViewRepresentable {
  let reader: JSONReader
  func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSScrollView()
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.drawsBackground = true
    scroll.backgroundColor = .textBackgroundColor
    let text = JSONTextView(usingTextLayoutManager: false)
    text.isEditable = false
    text.isSelectable = true
    text.isRichText = false
    text.allowsUndo = false
    text.usesFindBar = true
    text.isIncrementalSearchingEnabled = true
    text.textContainerInset = NSSize(width: 15, height: 15)
    text.textContainer?.lineFragmentPadding = 0
    text.isVerticallyResizable = true
    text.minSize = .zero
    text.maxSize = NSSize(
      width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
    text.layoutManager?.allowsNonContiguousLayout = true
    scroll.documentView = text
    let ruler = JSONLineNumbers(scrollView: scroll, orientation: .verticalRuler)
    ruler.clipsToBounds = true
    ruler.clientView = text
    ruler.ruleThickness = 48
    scroll.verticalRulerView = ruler
    scroll.hasVerticalRuler = true
    scroll.hasHorizontalRuler = false
    scroll.rulersVisible = true
    reader.view = text
    return scroll
  }

  func updateNSView(_ scroll: NSScrollView, context: Context) {
    guard let text = scroll.documentView as? JSONTextView else { return }
    text.show(
      reader.source, formatted: reader.showsFormatted, wraps: reader.wraps,
      codeFont: context.environment.noteTypography.codeFont, in: scroll)
  }

  static func dismantleNSView(_ scroll: NSScrollView, coordinator: ()) {
    scroll.verticalRulerView?.clientView = nil
    scroll.verticalRulerView = nil
    (scroll.documentView as? JSONTextView)?.releaseTextSystem()
  }
}

final class JSONTextView: NSTextView {
  private(set) var source: JSONSource?
  private var formatted: Bool?
  private var wraps: Bool?
  private var painted = [NSRange]()
  private var paintedBounds = NSRect.null
  private var layoutWidth: CGFloat = 0
  private(set) var codeFont = NoteTypography().codeFont

  func show(
    _ source: JSONSource, formatted: Bool, wraps: Bool, codeFont: NSFont, in scroll: NSScrollView
  ) {
    let changed = self.formatted != formatted
    let fontChanged = self.codeFont != codeFont
    guard changed || fontChanged || self.wraps != wraps else { return }
    paintedBounds = .null
    if changed || fontChanged {
      self.codeFont = codeFont
      self.source = source
      self.formatted = formatted
      painted.removeAll()
      let digits = String(source.lineStarts.count).count
      scroll.verticalRulerView?.ruleThickness = max(48, CGFloat(digits) * 8 + 24)
      let style = NSMutableParagraphStyle()
      style.lineSpacing = 5
      style.lineBreakMode = .byCharWrapping
      style.tabStops = []
      style.defaultTabInterval = codeFont.maximumAdvancement.width * 2
      let attributes: [NSAttributedString.Key: Any] = [
        .font: codeFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: style,
      ]
      textStorage?.setAttributedString(
        NSAttributedString(string: source.text, attributes: attributes))
      if changed { setSelectedRange(NSRange(location: 0, length: 0)) }
    }
    self.wraps = wraps
    scroll.hasHorizontalScroller = !wraps
    isHorizontallyResizable = !wraps
    autoresizingMask = wraps ? [.width] : []
    let width = max(1, scroll.contentSize.width)
    textContainer?.widthTracksTextView = wraps
    textContainer?.containerSize = NSSize(
      width: wraps ? max(1, width - textContainerInset.width * 2) : CGFloat.greatestFiniteMagnitude,
      height: CGFloat.greatestFiniteMagnitude)
    setFrameSize(NSSize(width: width, height: max(scroll.contentSize.height, 1)))
    sizeToFit()
    if changed { scrollToBeginningOfDocument(nil) }
    needsDisplay = true
    scroll.verticalRulerView?.needsDisplay = true
  }

  static var stripeColor: NSColor { NSColor.labelColor.withAlphaComponent(0.04) }

  func visibleEvenLineFragments(_ visit: @escaping (NSRect) -> Void) {
    guard let source, let layout = layoutManager, let container = textContainer else { return }
    let origin = textContainerOrigin
    let visible = visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
    let glyphs = layout.glyphRange(forBoundingRect: visible, in: container)
    let starts = source.lineStarts
    layout.enumerateLineFragments(forGlyphRange: glyphs) { box, _, _, range, _ in
      let position = layout.characterIndexForGlyph(at: range.location)
      var low = 0
      var high = starts.count
      while low < high {
        let mid = (low + high) / 2
        if starts[mid] <= position { low = mid + 1 } else { high = mid }
      }
      if low > 0 && low.isMultiple(of: 2) {
        visit(box.offsetBy(dx: origin.x, dy: origin.y))
      }
    }
    if starts.count.isMultiple(of: 2), starts.last == textStorage?.length {
      visit(layout.extraLineFragmentRect.offsetBy(dx: origin.x, dy: origin.y))
    }
  }

  override func drawBackground(in rect: NSRect) {
    super.drawBackground(in: rect)
    Self.stripeColor.setFill()
    visibleEvenLineFragments { fragment in
      NSRect(x: rect.minX, y: fragment.minY, width: rect.width, height: fragment.height)
        .intersection(rect).fill()
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    if let source, let layout = layoutManager, let container = textContainer {
      let origin = textContainerOrigin
      let viewport = visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
      if !paintedBounds.contains(viewport) || layoutWidth != container.size.width {
        layoutWidth = container.size.width
        paintedBounds = viewport.insetBy(dx: -300, dy: -160)
        let ranges = colorRanges(in: paintedBounds, layout: layout, container: container)
        for previous in painted {
          layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: previous)
        }
        painted = ranges
        for visible in ranges {
          for token in source.tokens(in: visible) {
            let range = NSIntersectionRange(visible, token.range)
            guard range.length > 0 else { continue }
            layout.addTemporaryAttribute(
              .foregroundColor, value: Self.color(token.kind), forCharacterRange: range)
          }
        }
      }
    }
    super.draw(dirtyRect)
  }

  private func colorRanges(
    in bounds: NSRect, layout: NSLayoutManager, container: NSTextContainer
  ) -> [NSRange] {
    let glyphs = layout.glyphRange(forBoundingRect: bounds, in: container)
    guard glyphs.length > 0 else { return [] }
    if wraps != false {
      return [layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)]
    }
    // TextKit returns entire line fragments even when only a few columns are visible.
    var ranges: [NSRange] = []
    layout.enumerateLineFragments(forGlyphRange: glyphs) { _, used, _, line, _ in
      guard used.intersects(bounds) else { return }
      func glyph(at x: CGFloat) -> Int {
        let index = layout.glyphIndex(for: NSPoint(x: x, y: used.midY), in: container)
        return min(NSMaxRange(line) - 1, max(line.location, index))
      }
      let left = used.minX < bounds.minX ? glyph(at: bounds.minX) : line.location
      let right = used.maxX > bounds.maxX ? glyph(at: bounds.maxX) : NSMaxRange(line) - 1
      let span = NSRange(location: min(left, right), length: abs(right - left) + 1)
      let chars = layout.characterRange(forGlyphRange: span, actualGlyphRange: nil)
      if let last = ranges.last, NSMaxRange(last) == chars.location {
        ranges[ranges.count - 1].length += chars.length
      } else {
        ranges.append(chars)
      }
    }
    return ranges
  }

  private static let key = color(0x205ca8, 0x8fc1ff)
  private static let value = color(0x196942, 0x87d9ad)
  private static let numeric = color(0xa14312, 0xffb576)
  private static let boolean = color(0x83359b, 0xd9a3f3)
  private static let null = color(0xaa325e, 0xff94b6)

  private static func color(_ kind: JSONSource.Kind) -> NSColor {
    switch kind {
    case .key: key
    case .string: value
    case .number: numeric
    case .boolean: boolean
    case .null: null
    case .punctuation: .secondaryLabelColor
    }
  }

  private static func color(_ light: Int, _ dark: Int) -> NSColor {
    NSColor(name: nil) { appearance in
      let rgb = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
      return NSColor(
        srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
        blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
  }
}

final class JSONLineNumbers: NSRulerView {
  override var isFlipped: Bool { true }
  override func drawHashMarksAndLabels(in rect: NSRect) {
    guard let view = clientView as? JSONTextView, let source = view.source,
      let layout = view.layoutManager, let container = view.textContainer
    else { return }
    NSColor.windowBackgroundColor.setFill()
    rect.intersection(bounds).fill()
    JSONTextView.stripeColor.setFill()
    view.visibleEvenLineFragments { [self] fragment in
      let top = convert(NSPoint(x: 0, y: fragment.minY), from: view).y
      NSRect(x: bounds.minX, y: top, width: bounds.width, height: fragment.height)
        .intersection(rect).fill()
    }
    NSColor.separatorColor.setFill()
    NSRect(x: bounds.maxX - 0.5, y: 0, width: 0.5, height: bounds.height).fill()
    let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    let attributes: [NSAttributedString.Key: Any] = [
      .font: font, .foregroundColor: NSColor.secondaryLabelColor,
    ]
    let start = view.textContainerOrigin
    let visible = view.visibleRect.offsetBy(dx: -start.x, dy: -start.y)
    let glyphs = layout.glyphRange(forBoundingRect: visible, in: container)
    let starts = source.lineStarts
    func draw(_ line: Int, _ y: CGFloat) {
      let label = String(line + 1) as NSString
      let width = label.size(withAttributes: attributes).width
      let top = convert(NSPoint(x: 0, y: y + start.y), from: view).y
      label.draw(
        at: NSPoint(
          x: bounds.width - 12 - width,
          y: top + (view.codeFont.ascender - font.ascender).rounded()),
        withAttributes: attributes)
    }
    layout.enumerateLineFragments(forGlyphRange: glyphs) { box, _, _, range, _ in
      let position = layout.characterIndexForGlyph(at: range.location)
      var low = 0
      var high = starts.count
      while low < high {
        let mid = (low + high) / 2
        if starts[mid] < position { low = mid + 1 } else { high = mid }
      }
      if low < starts.count && starts[low] == position { draw(low, box.minY) }
    }
    if let last = starts.last, last == view.textStorage?.length {
      draw(starts.count - 1, layout.extraLineFragmentRect.minY)
    }
  }
}
