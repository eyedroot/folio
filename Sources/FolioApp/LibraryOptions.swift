import Foundation

enum LibraryLayout: String, Codable, CaseIterable { case list, gallery, attachments }
enum LibrarySort: String, Codable, CaseIterable { case automatic, modified, created, title }
enum LibraryGrouping: String, Codable, CaseIterable { case automatic, on, off }

struct LibraryOptions: Codable, Equatable {
  var layout: LibraryLayout = .list
  var sort: LibrarySort = .automatic
  var ascending = false
  var grouping: LibraryGrouping = .automatic
}

struct FolderTreeRow: Identifiable, Equatable {
  let path: String
  let depth: Int
  let hasChildren: Bool
  var vaultID: String = ""
  var continuingGuides: [Int] = []
  var id: String { vaultID + "/" + path }
}

func visibleFolderRows(
  _ folders: [String], expanded: Set<String>, vaultID: String = "", depth: Int = 0,
  folderOrder: [String: [String]] = [:]
) -> [FolderTreeRow] {
  var children: [String: [String]] = [:]
  var paths = Set(folders)
  for folder in folders {
    var parent = (folder as NSString).deletingLastPathComponent
    while !parent.isEmpty {
      paths.insert(parent)
      parent = (parent as NSString).deletingLastPathComponent
    }
  }
  for path in paths {
    let parent = (path as NSString).deletingLastPathComponent
    children[parent, default: []].append(path)
  }
  for key in children.keys {
    guard let order = folderOrder[key] else {
      children[key]?.sort { $0.localizedStandardCompare($1) == .orderedAscending }
      continue
    }
    var remaining = Set(children[key] ?? [])
    let ordered = order.compactMap { remaining.remove($0) }
    children[key] =
      ordered + remaining.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
  }
  var result: [FolderTreeRow] = []
  func append(_ parent: String, depth: Int, guides: [Int]) {
    guard let siblings = children[parent] else { return }
    for (index, path) in siblings.enumerated() {
      let hasChildren = !(children[path] ?? []).isEmpty
      let continuing = depth > 0 && index + 1 < siblings.count ? guides + [depth - 1] : guides
      result.append(
        FolderTreeRow(
          path: path, depth: depth, hasChildren: hasChildren, vaultID: vaultID,
          continuingGuides: continuing))
      if expanded.contains(path) { append(path, depth: depth + 1, guides: continuing) }
    }
  }
  append("", depth: depth, guides: [])
  return result
}

struct StickyFolderRow: Equatable, Identifiable {
  let row: FolderTreeRow
  let y: Double
  var id: String { row.id }
}

struct FolderTreeLayout {
  let rows: [FolderTreeRow]
  let hasRootDisclosure: Bool
  private let parents: [Int?]
  private let ends: [Int]
  static let rowHeight = 32.0
  static let disclosureWidth = 24.0
  static let indent = 14.0

  init(rows: [FolderTreeRow]) {
    self.rows = rows
    hasRootDisclosure = rows.contains { $0.depth == 0 && $0.hasChildren }
    var parents = [Int?](repeating: nil, count: rows.count)
    var ends = [Int](repeating: rows.count, count: rows.count)
    var stack: [Int] = []
    for index in rows.indices {
      while let last = stack.last, rows[last].depth >= rows[index].depth {
        ends[last] = index
        stack.removeLast()
      }
      parents[index] = stack.last
      stack.append(index)
    }
    self.parents = parents
    self.ends = ends
  }

  func rowsNearViewport(offset: Double, viewportHeight: Double) -> Range<Int> {
    guard !rows.isEmpty, viewportHeight > 0 else { return 0..<0 }
    let height = Double(rows.count) * Self.rowHeight
    let top = min(max(0, offset), max(0, height - viewportHeight))
    let bottom = min(height, top + viewportHeight)
    let buffer = 3
    let first = max(0, Int(top / Self.rowHeight) - buffer)
    let end = min(rows.count, Int(ceil(bottom / Self.rowHeight)) + buffer)
    return first..<end
  }

  func stickyRows(offset: Double, viewportHeight: Double) -> [StickyFolderRow] {
    guard !rows.isEmpty, viewportHeight >= Self.rowHeight * 2 else { return [] }
    let offset = max(0, offset)
    var result: [StickyFolderRow] = []
    // Each pinned ancestor consumes one row of the viewport. Probe below it for the next level.
    while Double(result.count + 1) * Self.rowHeight < viewportHeight {
      let depth = result.count
      let ideal = Double(depth) * Self.rowHeight
      let index = Int((offset + ideal) / Self.rowHeight)
      guard index < rows.count else { break }
      var current = index
      while rows[current].depth > depth, let parent = parents[current] { current = parent }
      guard rows[current].depth == depth, ends[current] > current + 1 else { break }
      let natural = Double(current) * Self.rowHeight - offset
      let boundary = Double(ends[current]) * Self.rowHeight - offset - Self.rowHeight
      let y = min(ideal, boundary)
      guard natural < y && y > (result.last?.y ?? -Self.rowHeight) else { break }
      result.append(StickyFolderRow(row: rows[current], y: y))
    }
    return result
  }
}
