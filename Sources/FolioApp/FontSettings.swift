import AppKit
import FolioStrings
import SwiftUI

struct FontRows: View {
  let use: FontChoice.Use
  @Binding var choice: FontChoice
  @State private var hovered = false

  var body: some View {
    LabeledContent(L("Font")) {
      FontFamilyPicker(monospaced: use == .code, family: $choice.family)
        .fixedSize().accessibilityIdentifier("font-" + use.rawValue)
        .overlay(alignment: .trailing) {
          // AppKit draws its arrow only under the pointer. The pickers beside this one always do.
          if !hovered {
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
              .foregroundStyle(.secondary).frame(width: 20, height: 20)
              .background(.primary.opacity(0.08), in: Circle()).padding(.trailing, 3.5)
              .allowsHitTesting(false).accessibilityHidden(true)
          }
        }
        .onHover { hovered = $0 }
    }
    Picker(L("Font Size"), selection: $choice.size) {
      ForEach(Array(use.sizes), id: \.self) { Text(verbatim: "\($0) pt").tag($0) }
    }
  }
}

/// Lists the installed families only while the menu is open. A Mac can have hundreds of them, and
/// a SwiftUI picker would keep an item for each.
struct FontFamilyPicker: NSViewRepresentable {
  let monospaced: Bool
  @Binding var family: String?

  func makeCoordinator() -> Coordinator { Coordinator(self) }

  func makeNSView(context: Context) -> NSPopUpButton {
    let button = NSPopUpButton(frame: .zero, pullsDown: false)
    button.showsBorderOnlyWhileMouseInside = true
    button.contentTintColor = .secondaryLabelColor
    button.setAccessibilityLabel(L("Font"))
    button.menu?.autoenablesItems = false
    button.menu?.delegate = context.coordinator
    button.target = context.coordinator
    button.action = #selector(Coordinator.choose(_:))
    return button
  }

  func updateNSView(_ button: NSPopUpButton, context: Context) {
    context.coordinator.parent = self
    guard !context.coordinator.isOpen, let menu = button.menu else { return }
    context.coordinator.showChoice(in: menu)
    button.select(menu.items.first)
  }

  @MainActor final class Coordinator: NSObject, NSMenuDelegate {
    var parent: FontFamilyPicker
    private(set) var isOpen = false

    init(_ parent: FontFamilyPicker) { self.parent = parent }

    private var systemTitle: String {
      parent.monospaced ? L("System Monospaced Font") : L("System Font")
    }

    func showChoice(in menu: NSMenu) {
      let installed = parent.family.flatMap { family in
        NSFontManager.shared.availableMembers(ofFontFamily: family) == nil ? nil : family
      }
      menu.removeAllItems()
      menu.addItem(item(installed))
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
      let families = Self.families(monospaced: parent.monospaced)
      menu.removeAllItems()
      menu.addItem(item(nil))
      for group in families where !group.isEmpty {
        menu.addItem(.separator())
        for family in group { menu.addItem(item(family)) }
      }
      for item in menu.items where !item.isSeparatorItem {
        item.state = item.representedObject as? String == parent.family ? .on : .off
      }
    }

    func menuWillOpen(_ menu: NSMenu) { isOpen = true }
    func menuDidClose(_ menu: NSMenu) { isOpen = false }

    @objc func choose(_ button: NSPopUpButton) {
      let family = button.selectedItem?.representedObject as? String
      parent.family = family
      guard let menu = button.menu else { return }
      // The menu sends its action before SwiftUI passes the new value.
      menu.removeAllItems()
      menu.addItem(item(family))
      button.select(menu.items.first)
    }

    private func item(_ family: String?) -> NSMenuItem {
      let title = family.map { NSFontManager.shared.localizedName(forFamily: $0, face: nil) }
      let item = NSMenuItem(title: title ?? systemTitle, action: nil, keyEquivalent: "")
      item.representedObject = family
      return item
    }

    /// Fonts for code come first where they are asked for. The rest stay available, because fonts
    /// with wide Hangul often do not declare one width.
    static func families(monospaced: Bool) -> [[String]] {
      let manager = NSFontManager.shared
      let all = manager.availableFontFamilies.filter { !$0.hasPrefix(".") }
      guard monospaced else { return [all] }
      let fixed = Set(
        (manager.availableFontNames(with: .fixedPitchFontMask) ?? []).compactMap {
          NSFont(name: $0, size: 12)?.familyName
        })
      return [all.filter(fixed.contains), all.filter { !fixed.contains($0) }]
    }
  }
}
