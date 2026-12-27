import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI

struct SearchPanel: View {
  let model: Workspace
  let mode: SearchMode
  @State private var query = ""
  @State private var selected = 0
  @State private var results = [Result]()
  @State private var pending = true
  @State private var error: String?
  @State private var excerpts = [String: NoteExcerpt]()
  /// The query the visible results belong to, which can lag behind the field.
  @State private var matched = ""
  @State private var matchedQuery = ""
  @State private var contentHeight = 480.0

  private enum Result: Identifiable {
    case note(NoteSummary)
    case tag(TagMatch)
    case type(FileTypeSearch.TypeCount)
    var id: String {
      switch self {
      case .note(let note): note.path
      case .tag(let tag): "#" + tag.name
      case .type(let type): "." + type.name
      }
    }
  }

  /// The text after `#`, which looks for a tag instead of a note.
  private var tagQuery: String? {
    let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
    return mode == .quick && text.hasPrefix("#") ? String(text.dropFirst()) : nil
  }

  private var emptyMessage: String {
    if let error { return error }
    if pending { return L("Searching…") }
    if tagQuery != nil { return L("No matching tags.") }
    if mode == .quick, let filter = FileTypeSearch.parse(query) {
      if filter.term.isEmpty, FileTypeSearch.supportedExtensions.contains(filter.prefix) {
        let suffix = "." + filter.prefix
        return L("No \(suffix) files in this vault.")
      }
      return L("No matches")
    }
    return mode == .recent ? L("Other notes you open appear here.") : L("No matching notes.")
  }

  private var prompt: String {
    switch mode {
    case .quick: L("Search notes, #tags, or .types")
    case .recent: L("Search recently opened notes")
    case .vault: L("Search the entire vault")
    case .folders: ""
    }
  }

  private var visibleRows: Int {
    if case .type = results.first { return results.count }
    return min(7, results.count)
  }

  var body: some View {
    let fileFilter = mode == .quick && FileTypeSearch.parse(query) != nil
    SearchFrame(
      query: $query, prompt: prompt, symbol: mode == .recent ? "clock" : "magnifyingglass",
      title: (fileFilter ? L("File Types") : tagQuery != nil ? L("Tags") : mode.title)
        + (model.indexing ? (" " + L("· Indexing")) : ""), pending: pending,
      width: mode == .vault ? 720 : 540, onMove: move, onSubmit: submit, onCancel: cancel
    ) {
      if results.isEmpty {
        Text(emptyMessage).frame(maxWidth: .infinity).frame(height: 72).foregroundStyle(.secondary)
      } else {
        ScrollViewReader { scroll in
          ScrollView {
            LazyVStack(spacing: 1) {
              ForEach(Array(results.enumerated()), id: \.element.id) { index, result in
                Button {
                  selected = index
                  submit()
                } label: {
                  row(result)
                    .background(
                      model.preferences.tint.opacity(selected == index ? 0.17 : 0),
                      in: RoundedRectangle(cornerRadius: 9)
                    )
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).id(result.id)
              }
            }.padding(.horizontal, 9).id(query)
              .onGeometryChange(for: Double.self) {
                $0.size.height
              } action: {
                contentHeight = $0
              }
          }.frame(
            maxHeight: mode == .vault
              ? min(480, max(60, contentHeight)) : CGFloat(visibleRows) * 43
          )
          .onChange(of: selected) { _, value in
            if results.indices.contains(value) { scroll.scrollTo(results[value].id) }
          }
        }
      }
    }
    .task(id: Request(query: query, indexing: model.indexing)) { await find() }
  }

  @ViewBuilder private func row(_ result: Result) -> some View {
    switch result {
    case .note(let note): row(note)
    case .tag(let tag):
      HStack(spacing: 10) {
        Image(systemName: "number").font(.system(size: 13, weight: .medium))
          .foregroundStyle(model.preferences.tint).frame(width: FormatBadge.width)
        Text(highlighted(tag.name)).font(.system(size: 14, weight: .medium))
        Spacer()
        Text(L("Notes: \(tag.count)")).font(.system(size: 12)).monospacedDigit()
          .foregroundStyle(.secondary)
      }.lineLimit(1).padding(.horizontal, 12).frame(height: 42)
    case .type(let type):
      let rowCount = CGFloat(max(1, results.count))
      HStack(spacing: 10) {
        Image(systemName: ("file." + type.name).documentSymbol).font(
          .system(size: 13, weight: .medium)
        )
        .foregroundStyle(model.preferences.tint).frame(width: FormatBadge.width)
        Text("." + type.name).font(.system(size: 14, weight: .medium))
        Spacer()
        Text(L("Files: \(type.count.formatted(.number.locale(Language.locale)))")).font(
          .system(size: 12)
        ).monospacedDigit()
          .foregroundStyle(.secondary)
      }.lineLimit(1).padding(.horizontal, 12)
        .containerRelativeFrame(.vertical) { height, _ in
          let available = (height - (rowCount - 1)) / rowCount
          return min(42, max(32, available.rounded(.down)))
        }
    }
  }

  @ViewBuilder private func row(_ note: NoteSummary) -> some View {
    let heading = HStack(spacing: 10) {
      FormatBadge(path: note.path, tint: model.preferences.tint)
      Text(highlighted(note.title)).font(.system(size: 14, weight: .medium))
      if note.isClaudeArtifact { ClaudeBadge() }
      Spacer()
      Text(note.folder).font(.system(size: 12)).foregroundStyle(.secondary)
        .truncationMode(.middle)
    }.lineLimit(1)
    if mode == .vault {
      VStack(alignment: .leading, spacing: 7) {
        heading
        if let excerpt = excerpts[note.path], !excerpt.lines.isEmpty {
          VStack(alignment: .leading, spacing: 5) {
            ForEach(excerpt.lines, id: \.number) { line in
              Text(highlighted(line.text, line.matches)).lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if excerpt.total > excerpt.lines.count {
              Text(L("More lines: \(excerpt.total - excerpt.lines.count)")).foregroundStyle(
                .tertiary)
            }
          }.padding(.leading, FormatBadge.width + 10)
        } else if !note.preview.isEmpty {
          Text(note.preview).lineLimit(1).padding(.leading, FormatBadge.width + 10)
        }
      }
      .font(.system(size: 13)).lineSpacing(3).foregroundStyle(.secondary)
      .multilineTextAlignment(.leading)
      .padding(.horizontal, 12).padding(.vertical, 11)
    } else {
      heading.padding(.horizontal, 12).frame(height: 42)
    }
  }

  private func highlighted(_ text: String, _ matches: [Range<Int>]? = nil) -> AttributedString {
    var result = AttributedString(text)
    for match in matches ?? NoteExcerpt.ranges(of: matched, in: text) {
      let start = result.index(result.startIndex, offsetByCharacters: match.lowerBound)
      let end = result.index(start, offsetByCharacters: match.count)
      result[start..<end].backgroundColor = Color(nsColor: model.preferences.marker).opacity(0.46)
      result[start..<end].foregroundColor = Color(nsColor: .labelColor)
    }
    return result
  }

  private struct Request: Equatable {
    let query: String
    let indexing: Bool
  }

  private func find() async {
    let requestedQuery = query
    if let tagQuery {
      matched = tagQuery
      results = TagMatch.find(tagQuery, in: model.rows.tags).map(Result.tag)
      selected = 0
      error = nil
      pending = false
      matchedQuery = requestedQuery
      return
    }
    if mode == .quick, let filter = FileTypeSearch.parse(requestedQuery) {
      pending = true
      let notes = model.snapshot.notes
      do {
        let found = try await FileTypeSearch.find(filter, in: notes)
        try Task.checkCancellation()
        guard query == requestedQuery else { return }
        switch found {
        case .types(let types): results = types.map(Result.type)
        case .notes(let notes): results = notes.map(Result.note)
        }
        matched = filter.term
        matchedQuery = requestedQuery
        selected = 0
        error = nil
        pending = false
      } catch is CancellationError { return } catch {
        self.error = message(for: error)
        results = []
        pending = false
      }
      return
    }
    pending = true
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
    // Every vault result is read again for its excerpt, so that list stays shorter.
    let limit = mode == .vault ? 60 : 100
    do {
      let matches: [NoteSummary]
      if mode == .recent {
        matches = try NoteIndex.rank(model.recents, matching: needle, limit: 50)
      } else if needle.isEmpty {
        matches = Array(model.snapshot.notes.prefix(60))
      } else {
        try await Task.sleep(for: .milliseconds(35))
        let notes =
          try await model.browser?.search(
            needle, limit: limit, duringRefresh: model.indexing, fuzzy: mode != .vault) ?? []
        let others = try NoteIndex.rank(
          model.snapshot.otherFiles, matching: needle, limit: limit, fuzzy: mode != .vault)
        if others.isEmpty {
          matches = notes
        } else {
          let ranked = try NoteIndex.rank(
            notes + others, matching: needle, limit: limit, fuzzy: mode != .vault)
          let found = Set(ranked.map(\.path))
          matches = Array((ranked + notes.filter { !found.contains($0.path) }).prefix(limit))
        }
      }
      var found = [String: NoteExcerpt]()
      if mode == .vault, !needle.isEmpty, let vault = model.vault {
        found = await Self.excerpts(for: matches, matching: needle, vault: vault)
      }
      try Task.checkCancellation()
      guard query == requestedQuery else { return }
      excerpts = found
      matched = needle
      matchedQuery = requestedQuery
      results = matches.map(Result.note)
      selected = 0
      error = nil
      pending = false
    } catch is CancellationError { return } catch {
      self.error = message(for: error)
      pending = false
      results = []
    }
  }

  @concurrent private static func excerpts(
    for notes: [NoteSummary], matching query: String, vault: Vault
  ) async -> [String: NoteExcerpt] {
    var result = [String: NoteExcerpt]()
    for note in notes where !note.downloadRequired && note.path.lowercased().hasSuffix(".md") {
      if Task.isCancelled { break }
      autoreleasepool {
        if let document = try? vault.read(note.path) {
          result[note.path] = NoteExcerpt(document.text, matching: query)
        }
      }
    }
    return result
  }

  private func move(_ delta: Int) {
    guard !results.isEmpty else { return }
    selected = (selected + delta + results.count) % results.count
  }

  private func submit() {
    guard !pending, matchedQuery == query, results.indices.contains(selected) else { return }
    let result = results[selected]
    switch result {
    case .note(let note):
      model.search = nil
      let vault = model.activeVault
      Task {
        guard model.activeVault === vault else { return }
        await model.select(note.path, revealFolder: mode == .quick)
      }
    case .tag(let tag):
      model.search = nil
      model.selectTag(tag.name)
    case .type(let type): query = "." + type.name + " "
    }
  }

  private func cancel() {
    model.search = nil
    model.editor.focus()
  }
}

struct TagMatch: Equatable {
  let name: String
  let count: Int

  /// The tag itself comes first, then tags that start with the query at any level.
  static func find(_ query: String, in tags: [(name: String, count: Int)]) -> [TagMatch] {
    let needle = query.precomposedStringWithCanonicalMapping.lowercased()
    func score(_ name: String) -> Int? {
      let folded = name.precomposedStringWithCanonicalMapping.lowercased()
      if needle.isEmpty || folded == needle { return 0 }
      if folded.hasPrefix(needle) { return 1 }
      if folded.contains("/" + needle) { return 2 }
      return folded.contains(needle) ? 3 : nil
    }
    return tags.enumerated().compactMap { index, tag in score(tag.name).map { ($0, index, tag) } }
      .sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map { TagMatch(name: $0.2.name, count: $0.2.count) }
  }
}

/// Lists the folders of the vault. Folders can share a name, so each one shows where it is.
struct FolderPanel: View {
  let model: Workspace
  @State private var query = ""
  @State private var selected = 0

  var body: some View {
    let rows = FolderMatch.find(query, in: model.snapshot.folders)
    SearchFrame(
      query: $query, prompt: L("Search folder names or paths"), symbol: "folder",
      title: SearchMode.folders.title,
      pending: false, width: 540,
      onMove: { delta in
        guard !rows.isEmpty else { return }
        selected = (selected + delta + rows.count) % rows.count
      },
      onSubmit: { if rows.indices.contains(selected) { open(rows[selected].path) } },
      onCancel: {
        model.search = nil
        model.editor.focus()
      }
    ) {
      if rows.isEmpty {
        Text(query.isEmpty ? L("No Folders") : L("No matching folders."))
          .frame(maxWidth: .infinity).frame(height: 72).foregroundStyle(.secondary)
      } else {
        ScrollViewReader { scroll in
          ScrollView {
            LazyVStack(spacing: 1) {
              ForEach(Array(rows.enumerated()), id: \.element.path) { index, row in
                Button {
                  open(row.path)
                } label: {
                  label(row).background(
                    model.preferences.tint.opacity(selected == index ? 0.17 : 0),
                    in: RoundedRectangle(cornerRadius: 7)
                  ).contentShape(Rectangle())
                }.buttonStyle(.plain).id(row.path)
                  .accessibilityLabel(row.path.replacingOccurrences(of: "/", with: ", "))
              }
            }.padding(.horizontal, 9)
          }
          .frame(maxHeight: CGFloat(min(11, rows.count)) * 33)
          .onChange(of: selected) { _, value in
            if rows.indices.contains(value) { scroll.scrollTo(rows[value].path) }
          }
        }
      }
    }
    .onChange(of: query) { selected = 0 }
    .onAppear {
      selected = rows.firstIndex { $0.path == model.filter.path } ?? 0
    }
  }

  private func label(_ row: FolderMatch) -> some View {
    HStack(spacing: 7) {
      // Without a query the list is the whole tree. Results stand alone and name their parents.
      ForEach(0..<(row.isResult ? 0 : row.depth), id: \.self) { _ in
        Rectangle().fill(.primary.opacity(0.14)).frame(width: 1).padding(.horizontal, 6)
      }
      Image(systemName: "folder").font(.system(size: 13)).foregroundStyle(model.preferences.tint)
      if row.isResult, !row.parents.isEmpty {
        Text(row.parents.joined(separator: " › ") + " ›").foregroundStyle(.secondary)
          .truncationMode(.head)
      }
      Text(row.name).fontWeight(.medium).layoutPriority(1)
      Spacer(minLength: 8)
      Text("\(model.rows.folderCounts[row.path] ?? 0)").monospacedDigit()
        .foregroundStyle(.secondary).layoutPriority(1)
    }
    .font(.system(size: 13)).lineLimit(1).padding(.horizontal, 12).frame(height: 32)
  }

  private func open(_ path: String) {
    model.search = nil
    Task { await model.selectScope(.folder(path)) }
  }
}

struct FolderMatch: Equatable {
  let path: String
  let isResult: Bool
  var name: String { (path as NSString).lastPathComponent }
  var parents: [String] { path.split(separator: "/").dropLast().map(String.init) }
  var depth: Int { parents.count }

  /// Names that match come first, then paths that contain every word of the query.
  static func find(_ query: String, in folders: [String]) -> [FolderMatch] {
    let tree = visibleFolderRows(folders, expanded: allFolders(folders)).map(\.path)
    let words = query.precomposedStringWithCanonicalMapping.lowercased()
      .split { $0.isWhitespace || $0 == "/" || $0 == "›" }
    guard !words.isEmpty else { return tree.map { FolderMatch(path: $0, isResult: false) } }
    func score(_ path: String) -> Int? {
      let folded = path.precomposedStringWithCanonicalMapping.lowercased()
      guard words.allSatisfy({ folded.contains($0) }) else { return nil }
      let name = (folded as NSString).lastPathComponent
      guard let last = words.last, name.contains(last) else { return 3 }
      return name == last ? 0 : name.hasPrefix(last) ? 1 : 2
    }
    return tree.enumerated().compactMap { index, path in score(path).map { ($0, index, path) } }
      .sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map { FolderMatch(path: $0.2, isResult: true) }
  }

  private static func allFolders(_ folders: [String]) -> Set<String> {
    var result = Set(folders)
    for folder in folders {
      var parent = (folder as NSString).deletingLastPathComponent
      while !parent.isEmpty, result.insert(parent).inserted {
        parent = (parent as NSString).deletingLastPathComponent
      }
    }
    return result
  }
}

/// The field, title and key hints shared by every panel that finds something.
private struct SearchFrame<Content: View>: View {
  @Binding var query: String
  let prompt: String
  let symbol: String
  let title: String
  let pending: Bool
  let width: CGFloat
  let onMove: (Int) -> Void
  let onSubmit: () -> Void
  let onCancel: () -> Void
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 12) {
        Image(systemName: symbol).font(.system(size: 18)).foregroundStyle(.secondary)
        SearchInput(
          query: $query, placeholder: prompt, onMove: onMove, onSubmit: onSubmit,
          onCancel: onCancel
        )
        .frame(height: 30)
        Button(action: onCancel) { Text("esc").hitTarget(10) }.buttonStyle(.plain)
          .foregroundStyle(.secondary)
      }.padding(.horizontal, 20).padding(.vertical, 16)
      Divider()
      HStack {
        Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
        Spacer()
        if pending { ProgressView().controlSize(.mini) }
      }.padding(.horizontal, 20).padding(.top, 11).padding(.bottom, 6)
      content
      Divider().padding(.top, 9)
      Text(L("↑ ↓  Select     ↵  Open     esc  Close")).font(.system(size: 12)).foregroundStyle(
        .secondary
      )
      .padding(.horizontal, 20).padding(.vertical, 12)
    }
    .frame(width: width)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
    .overlay(RoundedRectangle(cornerRadius: 18).stroke(.primary.opacity(0.09)))
    .shadow(color: .black.opacity(0.22), radius: 24, y: 14)
  }
}

private struct SearchInput: NSViewRepresentable {
  @Binding var query: String
  var placeholder: String
  var onMove: (Int) -> Void
  var onSubmit: () -> Void
  var onCancel: () -> Void
  func makeCoordinator() -> Coordinator { Coordinator(self) }
  func makeNSView(context: Context) -> NSTextField {
    let field = FocusedField()
    field.placeholderString = placeholder
    field.isBordered = false
    field.drawsBackground = false
    field.focusRingType = .none
    field.usesSingleLineMode = true
    field.font = .systemFont(ofSize: 18)
    field.delegate = context.coordinator
    return field
  }
  func updateNSView(_ field: NSTextField, context: Context) {
    context.coordinator.parent = self
    if let editor = field.currentEditor() as? NSTextView {
      if editor.string != query, !editor.hasMarkedText() {
        editor.string = query
        editor.setSelectedRange(NSRange(location: (query as NSString).length, length: 0))
      }
    } else if field.stringValue != query {
      field.stringValue = query
    }
  }

  /// Takes the focus once it is in a window. Under load that can be later than the next turn of
  /// the main queue.
  private final class FocusedField: NSTextField {
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      guard window != nil else { return }
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        window?.makeFirstResponder(self)
      }
    }
  }

  @MainActor final class Coordinator: NSObject, NSTextFieldDelegate {
    var parent: SearchInput
    init(_ parent: SearchInput) { self.parent = parent }
    func controlTextDidChange(_ obj: Notification) {
      if let field = obj.object as? NSTextField { parent.query = field.stringValue }
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector)
      -> Bool
    {
      guard !textView.hasMarkedText() else { return false }
      switch commandSelector {
      case #selector(NSResponder.moveUp(_:)): parent.onMove(-1)
      case #selector(NSResponder.moveDown(_:)): parent.onMove(1)
      case #selector(NSResponder.insertNewline(_:)): parent.onSubmit()
      case #selector(NSResponder.cancelOperation(_:)): parent.onCancel()
      default: return false
      }
      return true
    }
  }
}
