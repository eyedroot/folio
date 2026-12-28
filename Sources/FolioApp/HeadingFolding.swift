import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI

struct HeadingFold {
  let isFolded: Bool
  let toggle: () -> Void
}

extension Workspace {
  func foldedHeadings(in path: String?) -> Set<String> {
    path.flatMap { activeVault?.settings.foldedHeadings[$0] } ?? []
  }

  func setFoldedHeadings(_ keys: Set<String>, in path: String?) {
    guard let path, let item = activeVault, keys != foldedHeadings(in: path) else { return }
    item.settings.foldedHeadings[path] = keys.isEmpty ? nil : keys
    item.persist(in: preferences.defaults)
  }

  /// Nil for a heading without anything below it.
  func fold(_ index: Int, of folds: HeadingFolds, in path: String?, reduceMotion: Bool)
    -> HeadingFold?
  {
    guard let path, folds.bodies[index] != nil, let key = folds.keys[index] else { return nil }
    return HeadingFold(isFolded: foldedHeadings(in: path).contains(key)) { [weak self] in
      guard let self else { return }
      withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
        self.setFoldedHeadings(
          self.foldedHeadings(in: path).symmetricDifference([key]), in: path)
      }
    }
  }
}

/// Sits in the margin beside the first line of a heading.
struct FoldButton: View {
  static let width: CGFloat = 26
  let fold: HeadingFold
  let level: Int
  let isShown: Bool

  var body: some View {
    let title = fold.isFolded ? L("Expand section") : L("Collapse section")
    Button(action: fold.toggle) {
      Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.secondary).rotationEffect(.degrees(fold.isFolded ? 0 : 90))
        .opacity(isShown || fold.isFolded ? 1 : 0)
        .frame(width: Self.width, height: (NoteTypography.heading(level) * 1.22).rounded())
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help(title).accessibilityLabel(title).accessibilityIdentifier("fold-heading")
  }
}
