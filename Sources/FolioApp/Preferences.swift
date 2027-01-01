import AppKit
import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI

enum FolioAction: String, CaseIterable, Codable {
  case preferences, openVault, newVault, newTab, newNote, newWorkbook, openNote, save, history, pin,
    trash,
    quick,
    recent,
    vaultSearch,
    folderSearch, folders, focus,
    preview, source, pdfZoomIn, pdfZoomOut, absoluteReference, cellFormat
  case back, forward, find, next, previous, bold, italic, strike, link, highlight, checkbox, indent,
    outdent
  case paragraph, h1, h2, h3, h4, h5, h6
  case tab1, tab2, tab3, tab4, tab5, tab6, tab7, tab8, tab9

  static let numberedTabs: [FolioAction] = [
    .tab1, .tab2, .tab3, .tab4, .tab5, .tab6, .tab7, .tab8, .tab9,
  ]

  var tabIndex: Int? { Self.numberedTabs.firstIndex(of: self) }

  var title: String {
    switch self {
    case .preferences: L("Settings…")
    case .openVault: L("Open Vault…")
    case .newVault: L("New Vault…")
    case .newTab: L("New Tab")
    case .newNote: L("New Note")
    case .newWorkbook: L("New Spreadsheet…")
    case .openNote: L("Open File…")
    case .save: L("Save")
    case .history: L("Revision History…")
    case .pin: L("Pin Note")
    case .trash: L("Move to Trash")
    case .quick: L("Find Note")
    case .recent: L("Switch Recent Notes")
    case .vaultSearch: L("Search Vault")
    case .folderSearch: L("Find Folder")
    case .folders: L("Toggle Sidebar")
    case .focus: L("Focus Mode")
    case .preview: L("Switch Reading and Visual Editing")
    case .source: L("Toggle Markdown Source")
    case .absoluteReference: L("Toggle Absolute Reference")
    case .cellFormat: L("Cell Format")
    case .pdfZoomIn: L("Zoom In")
    case .pdfZoomOut: L("Zoom Out")
    case .back: L("Go Back")
    case .forward: L("Go Forward")
    case .find: L("Find in Document")
    case .next: L("Find Next")
    case .previous: L("Find Previous")
    case .bold: L("Bold")
    case .italic: L("Italic")
    case .strike: L("Strikethrough")
    case .link: L("Link")
    case .highlight: L("Highlight")
    case .checkbox: L("Checklist")
    case .indent: L("Indent")
    case .outdent: L("Outdent")
    case .paragraph: L("Body")
    case .h1, .h2, .h3, .h4, .h5, .h6: L("Heading \(String(rawValue.suffix(1)))")
    case .tab1, .tab2, .tab3, .tab4, .tab5, .tab6, .tab7, .tab8, .tab9:
      L("Go to Tab \(String(rawValue.suffix(1)))")
    }
  }

  var editorAction: EditorAction? {
    switch self {
    case .find: .find
    case .next: .findNext
    case .previous: .findPrevious
    case .bold: .bold
    case .italic: .italic
    case .strike: .strikethrough
    case .link: .link
    case .highlight: .highlight
    case .checkbox: .checkbox
    case .indent: .indent
    case .outdent: .outdent
    case .paragraph: .paragraph
    case .h1, .h2, .h3, .h4, .h5, .h6: .heading(Int(rawValue.suffix(1)) ?? 1)
    default: nil
    }
  }

  var standard: Shortcut {
    switch self {
    case .preferences: Shortcut(",")
    case .newTab: Shortcut("t")
    case .newNote: Shortcut("n")
    case .newWorkbook: Shortcut("n", [.command, .shift])
    case .openNote: Shortcut("o")
    case .openVault: Shortcut("o", [.command, .shift])
    case .newVault: Shortcut("n", [.command, .option])
    case .save: Shortcut("s")
    case .history: Shortcut("h", [.command, .shift])
    case .pin: Shortcut("p", [.command, .shift])
    case .trash: Shortcut("\u{8}")
    case .quick: Shortcut("p")
    case .recent: Shortcut("e", [.command, .shift])
    case .vaultSearch: Shortcut("f", [.command, .shift])
    case .folderSearch: Shortcut("l")
    case .folders: Shortcut("b")
    case .focus: Shortcut("r", [.command, .shift])
    case .preview: Shortcut("e")
    case .source: Shortcut("m", [.command, .shift])
    case .absoluteReference: Shortcut("t")
    case .cellFormat: Shortcut("1")
    case .pdfZoomIn: Shortcut("+")
    case .pdfZoomOut: Shortcut("-")
    case .back: Shortcut("[")
    case .forward: Shortcut("]")
    case .find: Shortcut("f")
    case .next: Shortcut("g")
    case .previous: Shortcut("g", [.command, .shift])
    case .bold: Shortcut("b")
    case .italic: Shortcut("i")
    case .strike: Shortcut("x", [.command, .shift])
    case .link: Shortcut("k")
    case .highlight: Shortcut("h", [.command, .control])
    case .checkbox: Shortcut("l", [.command, .shift])
    case .indent: Shortcut("]", [.command, .option])
    case .outdent: Shortcut("[", [.command, .option])
    case .paragraph: Shortcut("0")
    case .h1, .h2, .h3, .h4, .h5, .h6: Shortcut(String(rawValue.suffix(1)))
    case .tab1, .tab2, .tab3, .tab4, .tab5, .tab6, .tab7, .tab8, .tab9:
      Shortcut(String(rawValue.suffix(1)))
    }
  }
}

enum AppAppearance: String, CaseIterable {
  case system, light, dark

  var title: String {
    switch self {
    case .system: L("System")
    case .light: L("Light")
    case .dark: L("Dark")
    }
  }

  var native: NSAppearance? {
    switch self {
    case .system: nil
    case .light: NSAppearance(named: .aqua)
    case .dark: NSAppearance(named: .darkAqua)
    }
  }
}

enum ContentWidth: String, CaseIterable {
  case narrow, normal, wide
  var title: String {
    switch self {
    case .narrow: L("Narrow")
    case .normal: L("Normal")
    case .wide: L("Wide")
    }
  }
  /// Includes the margins on both sides.
  var points: CGFloat {
    switch self {
    case .narrow: NoteTypography.columnWidth
    case .normal: 960
    case .wide: 1200
    }
  }
}

/// A nil family is the system font.
struct FontChoice: Equatable, Sendable {
  var family: String?
  var size: Int

  enum Use: String, CaseIterable {
    case interface, content, code

    var sizes: ClosedRange<Int> {
      switch self {
      case .interface: 11...17
      case .content: 12...28
      case .code: 10...24
      }
    }

    var standard: FontChoice {
      switch self {
      case .interface: FontChoice(size: Int(InterfaceFont.standardSize))
      case .content: FontChoice(size: Int(NoteTypography.standardBody))
      case .code: FontChoice(size: Int(NoteTypography.standardCode))
      }
    }
  }

  fileprivate init(family: String? = nil, size: Int) {
    self.family = family
    self.size = size
  }

  fileprivate init(_ use: Use, from defaults: UserDefaults) {
    family = defaults.string(forKey: use.rawValue + "FontFamily")
    let saved = defaults.object(forKey: use.rawValue + "FontSize") as? Int ?? use.standard.size
    size = min(max(saved, use.sizes.lowerBound), use.sizes.upperBound)
  }

  fileprivate func save(_ use: Use, in defaults: UserDefaults) {
    defaults.set(family, forKey: use.rawValue + "FontFamily")
    defaults.set(size, forKey: use.rawValue + "FontSize")
  }
}

struct VaultStyle: Codable, Equatable, Sendable {
  static let defaultAccent = "비취"
  var names: [String: String] = [:]
  var sizes: [String: Int] = [:]

  init() {}

  init(defaults: UserDefaults) {
    accent = defaults.string(forKey: "accent") ?? Self.defaultAccent
    for use in FontChoice.Use.allCases { self[use] = FontChoice(use, from: defaults) }
  }

  var accent: String {
    get { names["accent"] ?? Self.defaultAccent }
    set { names["accent"] = newValue == Self.defaultAccent ? nil : newValue }
  }

  subscript(use: FontChoice.Use) -> FontChoice {
    get {
      var choice = use.standard
      choice.family = names[use.rawValue]
      if let size = sizes[use.rawValue] {
        choice.size = min(max(size, use.sizes.lowerBound), use.sizes.upperBound)
      }
      return choice
    }
    set {
      names[use.rawValue] = newValue.family
      sizes[use.rawValue] = newValue.size == use.standard.size ? nil : newValue.size
    }
  }
}

struct Shortcut: Codable, Equatable {
  let key: String
  let rawModifiers: UInt
  var modifiers: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: rawModifiers) }

  init(_ key: String, _ modifiers: NSEvent.ModifierFlags = .command) {
    self.key = key
    rawModifiers = modifiers.intersection([.command, .control, .shift, .option]).rawValue
  }

  // IMEs may report a composing character even when Command is held.
  private static let latinKeys: [UInt16: String] = [
    0: "a", 1: "s", 2: "d", 3: "f", 4: "h", 5: "g", 6: "z", 7: "x", 8: "c", 9: "v",
    11: "b", 12: "q", 13: "w", 14: "e", 15: "r", 16: "y", 17: "t", 18: "1", 19: "2",
    20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8",
    29: "0", 30: "]", 31: "o", 32: "u", 33: "[", 34: "i", 35: "p", 37: "l", 38: "j",
    39: "'", 40: "k", 41: ";", 42: "\\", 43: ",", 44: "/", 45: "n", 46: "m", 47: ".", 50: "`",
  ]

  init?(event: NSEvent) {
    guard !event.modifierFlags.intersection([.control, .command, .option]).isEmpty else {
      return nil
    }
    if event.keyCode == 51 {
      self.init("\u{8}", event.modifierFlags)
      return
    }
    if event.keyCode == 69 || event.keyCode == 78 {
      self.init(event.keyCode == 69 ? "+" : "-", event.modifierFlags)
      return
    }
    let input = event.characters(byApplyingModifiers: [])?.lowercased() ?? ""
    if input.utf8.count == 1, let byte = input.utf8.first, (33...126).contains(byte) {
      self.init(input, event.modifierFlags)
    } else if let fallback = Self.latinKeys[event.keyCode] {
      self.init(fallback, event.modifierFlags)
    } else {
      return nil
    }
  }

  var display: String {
    var result = ""
    if modifiers.contains(.control) { result += "⌃" }
    if modifiers.contains(.option) { result += "⌥" }
    if modifiers.contains(.shift) { result += "⇧" }
    if modifiers.contains(.command) { result += "⌘" }
    return result + (key == "\u{8}" ? "⌫" : key.uppercased())
  }
}

struct Swatch: Identifiable {
  /// Written to the settings, so it stays the same in every language.
  let id: String
  let name: InterfaceText
  let color: NSColor

  init(_ id: String, name: InterfaceText, _ hex: Int? = nil, dark: Int? = nil) {
    self.id = id
    self.name = name
    guard let hex else {
      color = .controlAccentColor
      return
    }
    let light = Self.srgb(hex)
    guard let dark else {
      color = light
      return
    }
    let darkColor = Self.srgb(dark)
    color = NSColor(name: nil) { appearance in
      appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? darkColor : light
    }
  }

  private static func srgb(_ hex: Int) -> NSColor {
    NSColor(
      srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
      blue: CGFloat(hex & 255) / 255, alpha: 1)
  }
}

enum OutlinePosition: String, CaseIterable {
  case left, right, off

  var title: String {
    switch self {
    case .left: L("Left")
    case .right: L("Right")
    case .off: L("Off")
    }
  }
}

@MainActor @Observable
final class Preferences {
  static let accents = [
    Swatch("시스템", name: "System"), Swatch("비취", name: "Jade", 0x147C65, dark: 0x55D6B1),
    Swatch("파랑", name: "Blue", 0x1677ED, dark: 0x74B6FF),
    Swatch("남색", name: "Indigo", 0x5656D6, dark: 0xA8A3FF),
    Swatch("보라", name: "Purple", 0x9651BF, dark: 0xDC9CFF),
    Swatch("분홍", name: "Pink", 0xD84083, dark: 0xF995C5),
    Swatch("빨강", name: "Red", 0xDC503D, dark: 0xFF9184),
    Swatch("주황", name: "Orange", 0xDC8113, dark: 0xFFBB65),
    Swatch("회색", name: "Gray", 0x656B74, dark: 0xB9C2D2),
  ]
  static let markers = [
    Swatch("노랑", name: "Yellow", 0xFFCA23), Swatch("민트", name: "Mint", 0x44CFA1),
    Swatch("파랑", name: "Blue", 0x55ACFF),
    Swatch("보라", name: "Purple", 0xBC8AFF), Swatch("분홍", name: "Pink", 0xFF84BA),
  ]

  @ObservationIgnored let defaults: UserDefaults
  @ObservationIgnored var shortcutsChanged: () -> Void = {}
  @ObservationIgnored var languageChanged: () -> Void = {}
  @ObservationIgnored private var appearanceChanged: (NSAppearance?) -> Void = { _ in }
  private static let reservedShortcuts: Set<String> = [
    "⌘A", "⌘C", "⌘X", "⌘V", "⌘Z", "⇧⌘Z", "⌘Q", "⌘H", "⌥⌘H", "⌘M", "⌘W", "⌥⇧⌘V", "⌃⌘F",
  ]
  private var overrides: [String: Shortcut]
  private var externalExtensions: Set<String>
  var appearance: AppAppearance {
    didSet {
      guard appearance != oldValue else { return }
      defaults.set(appearance.rawValue, forKey: "appearance")
      appearanceChanged(appearance.native)
    }
  }
  @ObservationIgnored private weak var styleVault: OpenVault?
  @ObservationIgnored private var applyingStyle = false

  func useStyle(of item: OpenVault?) {
    styleVault = item
    let style = item?.settings.style ?? VaultStyle(defaults: defaults)
    applyingStyle = true
    defer { applyingStyle = false }
    accentID =
      Self.accents.contains { $0.id == style.accent } ? style.accent : VaultStyle.defaultAccent
    interfaceText = style[.interface]
    contentText = style[.content]
    codeText = style[.code]
  }

  private func saveFont(_ choice: FontChoice, for use: FontChoice.Use) {
    guard !applyingStyle else { return }
    if let styleVault {
      styleVault.settings.style?[use] = choice
      styleVault.persist(in: defaults)
    } else {
      choice.save(use, in: defaults)
    }
  }

  var accentID: String {
    didSet {
      guard !applyingStyle, accentID != oldValue else { return }
      if let styleVault {
        styleVault.settings.style?.accent = accentID
        styleVault.persist(in: defaults)
      } else {
        defaults.set(accentID, forKey: "accent")
      }
    }
  }
  var linkColorID: String? { didSet { defaults.set(linkColorID, forKey: "linkColor") } }
  var markerID: String { didSet { defaults.set(markerID, forKey: "marker") } }
  var recording: FolioAction?
  var shortcutError: String?
  var showSuccessMessages: Bool {
    didSet { defaults.set(showSuccessMessages, forKey: "showSuccessMessages") }
  }
  var loadRemoteImages: Bool {
    didSet { defaults.set(loadRemoteImages, forKey: "loadRemoteImages") }
  }
  var saveImageURLsToVault: Bool {
    didSet { defaults.set(saveImageURLsToVault, forKey: "saveImageURLsToVault") }
  }
  var showFolders: Bool { didSet { defaults.set(showFolders, forKey: "showFolders") } }
  var sidebarOnRight: Bool { didSet { defaults.set(sidebarOnRight, forKey: "sidebarOnRight") } }
  var outlinePosition: OutlinePosition {
    didSet {
      defaults.set(outlinePosition.rawValue, forKey: "outlinePosition")
      if oldValue != outlinePosition { outlineFolded = false }
    }
  }
  var outlineFolded: Bool { didSet { defaults.set(outlineFolded, forKey: "outlineFolded") } }
  var folderWidth: Double { didSet { defaults.set(folderWidth, forKey: "folderWidth") } }
  var outlineWidth: Double? {
    didSet { defaults.set(outlineWidth, forKey: "outlineWidth") }
  }
  var listWidth: Double { didSet { defaults.set(listWidth, forKey: "listWidth") } }

  /// The mode a note opens in.
  var defaultMode: DocumentMode {
    didSet { defaults.set(defaultMode.rawValue, forKey: "defaultMode") }
  }
  var contentWidth: ContentWidth {
    didSet { defaults.set(contentWidth.rawValue, forKey: "contentWidth") }
  }
  static let previewLineRange = 1...3
  var previewLines: Int { didSet { defaults.set(previewLines, forKey: "previewLines") } }
  var showFolderPaths: Bool { didSet { defaults.set(showFolderPaths, forKey: "showFolderPaths") } }
  var wrapsCode: Bool { didSet { defaults.set(wrapsCode, forKey: "wrapsCode") } }
  var numbersCode: Bool { didSet { defaults.set(numbersCode, forKey: "numbersCode") } }

  var interfaceText: FontChoice {
    didSet {
      guard interfaceText != oldValue else { return }
      saveFont(interfaceText, for: .interface)
      interfaceFont = Self.interfaceFont(interfaceText)
    }
  }
  var contentText: FontChoice {
    didSet {
      guard contentText != oldValue else { return }
      saveFont(contentText, for: .content)
      typography = Self.typography(contentText, code: codeText)
    }
  }
  var codeText: FontChoice {
    didSet {
      guard codeText != oldValue else { return }
      saveFont(codeText, for: .code)
      typography = Self.typography(contentText, code: codeText)
    }
  }
  private(set) var interfaceFont: InterfaceFont
  private(set) var typography: NoteTypography

  private static func interfaceFont(_ choice: FontChoice) -> InterfaceFont {
    InterfaceFont(family: choice.family, size: CGFloat(choice.size))
  }

  private static func typography(_ content: FontChoice, code: FontChoice) -> NoteTypography {
    NoteTypography(
      family: content.family, body: CGFloat(content.size), codeFamily: code.family,
      code: CGFloat(code.size))
  }

  var usesStandardFonts: Bool {
    interfaceText == FontChoice.Use.interface.standard
      && contentText == FontChoice.Use.content.standard
      && codeText == FontChoice.Use.code.standard
  }

  func resetFonts() {
    interfaceText = FontChoice.Use.interface.standard
    contentText = FontChoice.Use.content.standard
    codeText = FontChoice.Use.code.standard
  }

  /// Nil follows the language of the Mac.
  var language: String? {
    didSet {
      guard language != oldValue else { return }
      defaults.set(language, forKey: "language")
      // AppKit reads this at launch for its own panels and menu items.
      if defaults === UserDefaults.standard {
        defaults.set(language.map { [$0] }, forKey: "AppleLanguages")
      }
      Language.use(language)
      languageChanged()
    }
  }

  func observeAppearance(_ apply: @escaping (NSAppearance?) -> Void) {
    appearanceChanged = apply
    apply(appearance.native)
  }

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    let language = defaults.string(forKey: "language")
    self.language = language
    Language.use(language)
    appearance = defaults.string(forKey: "appearance").flatMap(AppAppearance.init) ?? .system
    accentID = defaults.string(forKey: "accent") ?? VaultStyle.defaultAccent
    linkColorID = defaults.string(forKey: "linkColor").flatMap { id in
      Self.accents.contains { $0.id == id } ? id : nil
    }
    markerID = defaults.string(forKey: "marker") ?? "노랑"
    showSuccessMessages = defaults.object(forKey: "showSuccessMessages") as? Bool ?? true
    loadRemoteImages = defaults.object(forKey: "loadRemoteImages") as? Bool ?? true
    saveImageURLsToVault = defaults.bool(forKey: "saveImageURLsToVault")
    showFolders = defaults.bool(forKey: "showFolders")
    sidebarOnRight = defaults.bool(forKey: "sidebarOnRight")
    outlinePosition =
      defaults.string(forKey: "outlinePosition").flatMap(OutlinePosition.init) ?? .right
    outlineFolded = defaults.bool(forKey: "outlineFolded")
    folderWidth = defaults.object(forKey: "folderWidth") as? Double ?? 223
    outlineWidth = defaults.object(forKey: "outlineWidth") as? Double
    listWidth = defaults.object(forKey: "listWidth") as? Double ?? 290
    defaultMode = defaults.string(forKey: "defaultMode").flatMap(DocumentMode.init) ?? .reading
    contentWidth = defaults.string(forKey: "contentWidth").flatMap(ContentWidth.init) ?? .normal
    let lines = defaults.object(forKey: "previewLines") as? Int ?? 2
    previewLines = min(
      max(lines, Self.previewLineRange.lowerBound), Self.previewLineRange.upperBound)
    showFolderPaths = defaults.object(forKey: "showFolderPaths") as? Bool ?? true
    wrapsCode = defaults.bool(forKey: "wrapsCode")
    numbersCode = defaults.object(forKey: "numbersCode") as? Bool ?? true
    let interfaceText = FontChoice(.interface, from: defaults)
    let contentText = FontChoice(.content, from: defaults)
    let codeText = FontChoice(.code, from: defaults)
    self.interfaceText = interfaceText
    self.contentText = contentText
    self.codeText = codeText
    interfaceFont = Self.interfaceFont(interfaceText)
    typography = Self.typography(contentText, code: codeText)
    externalExtensions = Set(
      (defaults.stringArray(forKey: "externalFileExtensions") ?? [])
        .compactMap { VaultFileKind(fileExtension: $0)?.primaryExtension }
    ).intersection(Self.supportedExtensions)
    overrides =
      (defaults.data(forKey: "shortcuts").flatMap {
        try? JSONDecoder().decode([String: Shortcut].self, from: $0)
      })?.filter { !Self.reservedShortcuts.contains($0.value.display) } ?? [:]
  }

  var accent: NSColor { Self.accents.first { $0.id == accentID }?.color ?? .controlAccentColor }
  var linkColor: NSColor { Self.accents.first { $0.id == linkColorID }?.color ?? accent }
  var tint: Color { Color(nsColor: accent) }
  var marker: NSColor { Self.markers.first { $0.id == markerID }?.color ?? .systemYellow }
  static let configurableKinds = VaultFileKind.allCases.filter { $0 != .markdown }
  private static let supportedExtensions = Set(configurableKinds.map(\.primaryExtension))

  func opensExternally(_ path: String) -> Bool {
    guard let ext = path.vaultFileKind?.primaryExtension else { return false }
    return externalExtensions.contains(ext)
  }

  func setOpensExternally(_ external: Bool, forExtension ext: String) {
    let suffix = ext.trimmingCharacters(in: CharacterSet(charactersIn: "."))
    guard let normalized = VaultFileKind(fileExtension: suffix)?.primaryExtension,
      Self.supportedExtensions.contains(normalized)
    else { return }
    if external {
      externalExtensions.insert(normalized)
    } else {
      externalExtensions.remove(normalized)
    }
    defaults.set(externalExtensions.sorted(), forKey: "externalFileExtensions")
  }

  func resetFileOpening() {
    externalExtensions.removeAll()
    defaults.set([], forKey: "externalFileExtensions")
  }
  func shortcut(_ action: FolioAction) -> Shortcut { overrides[action.rawValue] ?? action.standard }

  func activeShortcut(_ action: FolioAction, tabNavigation: Bool) -> Shortcut? {
    if !tabNavigation && action.tabIndex != nil { return nil }
    if let assigned = overrides[action.rawValue] { return assigned }
    let key = action.standard
    guard tabNavigation, key.modifiers == .command, let number = Int(key.key),
      FolioAction.numberedTabs.indices.contains(number - 1)
    else { return key }
    let tab = FolioAction.numberedTabs[number - 1]
    let binding =
      action != tab && shortcut(tab) == key ? Shortcut(key.key, [.command, .option]) : key
    return overrides.values.contains(binding) ? nil : binding
  }

  /// An explicit assignment takes precedence over defaults shared by different editor contexts.
  func action(
    for key: Shortcut, formatting: Bool = false, spreadsheet: Bool = false,
    tabNavigation: Bool = false
  )
    -> FolioAction?
  {
    if let chosen = FolioAction.allCases.first(where: {
      overrides[$0.rawValue] == key && (tabNavigation || $0.tabIndex == nil)
    }) {
      return chosen
    }
    let matches = FolioAction.allCases.filter {
      activeShortcut($0, tabNavigation: tabNavigation) == key
    }
    if matches.count > 1, matches.contains(.bold) {
      return formatting ? .bold : matches.first { $0 != .bold }
    }
    if matches.contains(.newTab), matches.contains(.absoluteReference) {
      return spreadsheet ? .absoluteReference : .newTab
    }
    if matches.contains(.cellFormat), matches.contains(.h1) {
      return spreadsheet ? .cellFormat : .h1
    }
    if let action = matches.first { return action }
    if shortcut(.pdfZoomIn) == FolioAction.pdfZoomIn.standard,
      [Shortcut("=", [.command, .shift]), Shortcut("=")].contains(key)
    {
      return .pdfZoomIn
    }
    return key == Shortcut("s", [.control, .command]) ? .folders : nil
  }

  func help(_ action: FolioAction, tabNavigation: Bool = false) -> String {
    guard let key = activeShortcut(action, tabNavigation: tabNavigation) else {
      return action.title
    }
    return "\(action.title)  \(key.display)"
  }

  func assign(_ key: Shortcut, to action: FolioAction) {
    if let conflict = FolioAction.allCases.first(where: {
      $0 != action && shortcut($0) == key
        && !(key == action.standard && key == $0.standard)
    }) {
      shortcutError = L("Already used by “\(conflict.title)”.")
      return
    }
    guard !Self.reservedShortcuts.contains(key.display) else {
      shortcutError = L("A standard system command uses these keys.")
      return
    }
    overrides[action.rawValue] = key == action.standard ? nil : key
    persistKeys()
  }

  func resetAll() {
    overrides.removeAll()
    persistKeys()
  }

  private func persistKeys() {
    recording = nil
    shortcutError = nil
    defaults.set(try? JSONEncoder().encode(overrides), forKey: "shortcuts")
    shortcutsChanged()
  }
}
