import FolioCore
import FolioSheets
import Foundation

public struct AgentFailure: LocalizedError {
  public let code: String
  public let message: String
  public var errorDescription: String? { message }
  public init(_ code: String, _ message: String) {
    self.code = code
    self.message = message
  }
  /// The code that agents and scripts can rely on.
  public static func code(of error: Error) -> String {
    switch error {
    case let failure as AgentFailure: failure.code
    case let failure as VaultError: failure.code
    case XLSXError.unsupportedEdit: "unsupported_edit"
    case is XLSXError: "unsupported_file"
    default: "operation_failed"
    }
  }
}

public final class AgentService {
  let vault: Vault
  private let allowWrite: Bool
  private let indexDirectory: URL?
  /// The name the connected agent gave in the MCP handshake.
  var client: String?
  private let history: NoteHistory?
  private var openIndex: NoteIndex?

  public convenience init(vault: Vault, allowWrite: Bool = false, history: NoteHistory? = nil) {
    self.init(
      vault: vault, allowWrite: allowWrite, indexDirectory: NoteIndex.directory(for: vault),
      history: history)
  }
  public init(
    vault: Vault, allowWrite: Bool = false, indexDirectory: URL?, history: NoteHistory? = nil
  ) {
    self.vault = vault
    self.allowWrite = allowWrite
    self.indexDirectory = indexDirectory
    self.history = history
  }

  public func call(_ name: String, arguments: [String: Any]) throws -> [String: Any] {
    guard let tool = AgentTool.byName[name] else {
      throw AgentFailure("unknown_tool", "Unknown tool")
    }
    guard allowWrite || !tool.writes else {
      throw AgentFailure("write_disabled", "Writing is disabled")
    }
    try tool.validate(arguments)
    let input = Input(values: arguments)
    switch name {
    case "get_overview": return try overview()
    case "list_notes": return try listNotes(input)
    case "search_notes": return try search(input)
    case "read_note": return try read(input)
    case "read_notes": return try readSeveral(input["paths"] ?? [])
    case "get_outline": return try outline(input.path)
    case "get_links":
      let result = try index().links(input.path)
      return [
        "outgoing": result.outgoing, "backlinks": result.backlinks, "unresolved": result.unresolved,
      ]
    case "check_links": return try checkLinks()
    case "list_tags": return ["tags": try tags(in: input["folder"])]
    case "list_tasks": return try listTasks(input)
    case "list_revisions":
      return [
        "revisions": try revisions(input.path).map { entry in
          ["id": Self.name(entry), "saved": Self.date(entry.date), "size": entry.size]
            as [String: Any]
        }
      ]
    case "read_revision":
      let text = try revision(input)
      if input["format"] == "text" { return ["path": input.path, "text": text] }
      let current = try vault.read(input.path)
      return [
        "path": input.path, "version": current.version,
        "diff": TextDiff(old: text, new: current.text).unified(),
      ]
    case "read_workbook": return try readWorkbook(input)
    case "create_note": return try create(input)
    case "create_folder":
      try vault.createFolder(input.path)
      return ["path": input.path]
    case "append_to_note": return try append(input)
    case "patch_note": return try patch(input)
    case "replace_section":
      return try edit(input) { text in
        let lines = NoteLines(text)
        let section = try Self.section(input["section"] ?? "", in: text)
        var body = lines.adapt(input.text.trimmingCharacters(in: .newlines))
        if !body.isEmpty { body = lines.newline + body + lines.newline }
        if section.endLine < lines.count { body += lines.newline }
        var head = lines.text(1, section.bodyLine - 1)
        if !body.isEmpty, head.last?.isNewline != true { head += lines.newline }
        return head + body + lines.text(section.endLine + 1, lines.count)
      }
    case "set_properties": return try setProperties(input)
    case "set_dates": return try setDates(input)
    case "set_task":
      return try edit(input, preview: false) { text in
        guard
          let changed = NoteOutline.settingTask(
            text, line: input["line"] ?? 0, done: input["done"] ?? false)
        else { throw AgentFailure("not_a_task", "This line is not a checklist item") }
        return changed
      }
    case "restore_revision":
      let text = try revision(input)
      return try edit(input) { _ in text }
    case "save_artifact": return try saveArtifact(input)
    case "create_workbook": return try createWorkbook(input)
    case "update_cells": return try updateCells(input)
    default: throw AgentFailure("unknown_tool", "Unknown tool")
    }
  }

  private struct Input {
    let values: [String: Any]
    subscript<Value>(_ key: String) -> Value? { values[key] as? Value }
    var path: String { (self["path"] ?? "").precomposedStringWithCanonicalMapping }
    var text: String { self["text"] ?? "" }
    var isPreview: Bool { self["dryRun"] ?? true }
  }

  /// The index stays open between calls of one server and is brought up to date before each use.
  func index() throws -> NoteIndex {
    let index = try openIndex ?? NoteIndex(vault: vault, directory: indexDirectory)
    openIndex = index
    try index.refresh(collectAttachments: true)
    return index
  }

  // MARK: Reading

  private static func date(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }

  private static func summary(_ note: NoteSummary) -> [String: Any] {
    [
      "path": note.path, "title": note.title, "preview": note.preview,
      "modified": date(note.modified), "downloadRequired": note.downloadRequired,
    ]
  }

  private static func document(_ doc: VaultDocument) -> [String: Any] {
    [
      "path": doc.path, "text": doc.text, "version": doc.version, "created": date(doc.created),
      "modified": date(doc.modified), "size": doc.size,
    ]
  }

  private func filter(folder: String?) throws -> (String) -> Bool {
    guard let folder = folder?.precomposedStringWithCanonicalMapping, !folder.isEmpty else {
      return { _ in true }
    }
    guard !folder.hasPrefix("/"),
      !folder.split(separator: "/", omittingEmptySubsequences: false).contains(where: {
        $0.isEmpty || $0 == "." || $0 == ".." || $0.hasPrefix(".")
      })
    else { throw AgentFailure("invalid_path", "Invalid folder") }
    return { $0.hasPrefix(folder + "/") }
  }

  private func tags(in folder: String?) throws -> [[String: Any]] {
    let isIncluded = try filter(folder: folder)
    return NoteSummary.tagCounts(try index().notes().filter { isIncluded($0.path) })
      .sorted { $0.count > $1.count }.map { ["tag": $0.name, "notes": $0.count] }
  }

  private func paths(tagged tag: String?) throws -> Set<String>? {
    guard let tag = tag?.trimmingCharacters(in: CharacterSet(charactersIn: "# ")), !tag.isEmpty
    else { return nil }
    return Set(try index().notes().filter { $0.hasTag(tag) }.map(\.path))
  }

  private func overview() throws -> [String: Any] {
    let tags = Array(try tags(in: nil).prefix(20))
    let index = try index()
    let notes = try index.notes()
    return [
      "vault": vault.root.lastPathComponent, "writable": allowWrite, "noteCount": notes.count,
      "folders": Array(index.folders.prefix(200)), "folderCount": index.folders.count,
      "workbooks": Array(index.otherFiles.map(\.path).filter(\.isWorkbookPath).prefix(50)),
      "tags": tags, "recent": notes.prefix(10).map(Self.summary),
    ]
  }

  private func listNotes(_ input: Input) throws -> [String: Any] {
    let isIncluded = try filter(folder: input["folder"])
    let tagged = try paths(tagged: input["tag"])
    var after = Date.distantPast
    if let raw: String = input["modifiedAfter"] {
      guard
        let date = (try? Date(raw, strategy: .iso8601))
          ?? (try? Date(raw, strategy: .iso8601.year().month().day()))
      else { throw AgentFailure("invalid_arguments", "modifiedAfter must be an ISO 8601 date") }
      after = date
    }
    let listing = try vault.scan(collectAttachments: true)
    let titles = try Dictionary(
      index().notes().map { ($0.path, $0.title) }, uniquingKeysWith: { first, _ in first })
    var matches = listing.files.filter {
      isIncluded($0.path) && $0.modified >= after && tagged?.contains($0.path) != false
    }
    if input["sort"] == "modified" {
      matches.sort { ($1.modified, $0.path) < ($0.modified, $1.path) }
    }
    let offset: Int = input["offset"] ?? 0
    let start = min(offset, matches.count)
    let end = min(start + 100, matches.count)
    return [
      "files": matches[start..<end].map { file in
        [
          "path": file.path, "title": titles[file.path] ?? file.path.noteStem,
          "modified": Self.date(file.modified), "size": file.size,
          "downloadRequired": file.downloadRequired,
        ] as [String: Any]
      },
      "folders": listing.folders.filter(isIncluded),
      "workbooks": listing.otherFiles.map(\.path).filter { $0.isWorkbookPath && isIncluded($0) },
      "pages": listing.otherFiles.map(\.path).filter { $0.isWebPagePath && isIncluded($0) },
      "total": matches.count, "nextPage": end < matches.count ? end as Any : NSNull(),
    ]
  }

  private func search(_ input: Input) throws -> [String: Any] {
    let query = (input["query"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let limit = min(max(1, input["limit"] ?? 100), 100)
    let isIncluded = try filter(folder: input["folder"])
    let tagged = try paths(tagged: input["tag"])
    let index = try index()
    let all = try index.notes()
    func find(_ text: String, fuzzy: Bool) throws -> [NoteSummary] {
      try index.search(text, limit: max(1, all.count), fuzzy: fuzzy).filter {
        isIncluded($0.path) && tagged?.contains($0.path) != false
      }
    }
    var needles = [query]
    var hits = try find(query, fuzzy: true)
    let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
    if hits.isEmpty, words.count > 1 {
      needles = words
      hits = try find(words[0], fuzzy: false)
      for word in words.dropFirst() {
        let paths = Set(try find(word, fuzzy: false).map(\.path))
        hits.removeAll { !paths.contains($0.path) }
      }
    }
    let notes = hits.prefix(limit).map { note in
      var hit = Self.summary(note)
      guard !query.isEmpty, !note.downloadRequired, let text = try? vault.read(note.path).text
      else { return hit }
      let lines = NoteLines(text)
      var matches = [[String: Any]]()
      for number in 1...lines.count {
        let line = lines[number]
        guard
          let match = needles.lazy.compactMap({ line.range(of: $0, options: .caseInsensitive) })
            .first
        else { continue }
        let start =
          line.index(match.lowerBound, offsetBy: -60, limitedBy: line.startIndex) ?? line.startIndex
        let excerpt = line[start...].prefix(200).trimmingCharacters(in: .newlines)
        matches.append(["line": number, "excerpt": excerpt])
        if matches.count == 5 { break }
      }
      if let first = matches.first {
        hit.merge(first) { $1 }
        hit["matches"] = matches
      }
      return hit
    }
    return [
      "notes": notes, "total": hits.count,
      "skippedCount": index.skipped.count + all.count(where: \.downloadRequired),
    ]
  }

  private static func section(_ name: String, in text: String) throws -> NoteOutline.Heading {
    let outline = NoteOutline(text)
    let matches = outline.headings(matching: name)
    if matches.count == 1 { return matches[0] }
    let known = (matches.isEmpty ? outline.headings : matches).prefix(40).map {
      "\($0.title) (line \($0.line))"
    }.joined(separator: ", ")
    throw AgentFailure(
      "section_count",
      matches.isEmpty
        ? "No heading with this title. Headings: \(known)"
        : "Several headings match. Use Parent > Child: \(known)")
  }

  private func read(_ input: Input) throws -> [String: Any] {
    let doc = try vault.read(input.path)
    var result = Self.document(doc)
    let lines = NoteLines(doc.text)
    var first: Int? = input["startLine"]
    var last = lines.count
    if let name: String = input["section"] {
      guard first == nil else {
        throw AgentFailure("invalid_arguments", "Pass section or startLine, not both")
      }
      let section = try Self.section(name, in: doc.text)
      first = section.line
      last = section.endLine
    }
    if let count: Int = input["lineCount"] {
      last = min(last, (first ?? 1) + min(count, lines.count) - 1)
      first = first ?? 1
    }
    guard let first else { return result }
    guard (1...lines.count).contains(first) else {
      throw AgentFailure("invalid_arguments", "The note has \(lines.count) lines")
    }
    result["text"] = lines.text(first, last)
    result["startLine"] = first
    result["endLine"] = max(first, last)
    result["totalLines"] = lines.count
    return result
  }

  private func readSeveral(_ paths: [String]) throws -> [String: Any] {
    guard (1...20).contains(paths.count) else {
      throw AgentFailure("invalid_arguments", "Pass 1 to 20 paths")
    }
    return [
      "notes": paths.map { path in
        do { return Self.document(try vault.read(path)) } catch {
          return [
            "path": path, "error": AgentFailure.code(of: error),
            "message": error.localizedDescription,
          ]
        }
      }
    ]
  }

  private func outline(_ path: String) throws -> [String: Any] {
    let doc = try vault.read(path)
    let outline = NoteOutline(doc.text)
    let properties = FrontMatter(doc.text)?.properties ?? []
    return [
      "path": doc.path, "version": doc.version, "totalLines": outline.lineCount,
      "headings": outline.headings.map {
        ["level": $0.level, "title": $0.title, "line": $0.line, "endLine": $0.endLine]
          as [String: Any]
      },
      "properties": Dictionary(
        properties.map { ($0.key, $0.isList ? $0.values as Any : $0.values.first ?? "") },
        uniquingKeysWith: { first, _ in first }),
      "tags": NoteOutline.tags(doc.text),
      "tasks": outline.tasks.map(Self.task),
    ]
  }

  private static func task(_ task: NoteOutline.Task) -> [String: Any] {
    [
      "line": task.line, "text": task.text, "done": task.done,
      "heading": task.heading as Any? ?? NSNull(),
    ]
  }

  private func listTasks(_ input: Input) throws -> [String: Any] {
    let isIncluded = try filter(folder: input["folder"])
    let status = input["status"] ?? "open"
    var paths = Set<String>()
    let index = try index()
    for marker in ["[ ]", "[x]"]
    where status == "all" || (marker == "[ ]") == (status == "open") {
      try index.bodies(containing: marker) { path, _ in
        if isIncluded(path) { paths.insert(path) }
      }
    }
    var tasks = [[String: Any]]()
    let offset: Int = input["offset"] ?? 0
    // One more than a page tells whether another page follows.
    for path in paths.sorted() where tasks.count <= offset + 200 {
      autoreleasepool {
        guard let doc = try? vault.read(path) else { return }
        for task in NoteOutline(doc.text).tasks
        where status == "all" || task.done == (status == "done") {
          tasks.append(
            Self.task(task).merging(["path": path, "version": doc.version]) { first, _ in first })
        }
      }
      try Task.checkCancellation()
    }
    let page = tasks.dropFirst(offset).prefix(200)
    let next = offset + page.count
    return ["tasks": Array(page), "nextPage": next < tasks.count ? next as Any : NSNull()]
  }

  private func checkLinks() throws -> [String: Any] {
    let problems = try index().linkProblems()
    return [
      "unresolved": problems.unresolved.prefix(500).map { ["path": $0.path, "target": $0.target] },
      "unresolvedCount": problems.unresolved.count,
      "notesWithoutLinks": Array(problems.alone.prefix(500)),
      "notesWithoutLinksCount": problems.alone.count,
    ]
  }

  // MARK: Revisions

  private static func name(_ entry: NoteHistory.Entry) -> String {
    entry.id.split(separator: "/").last.map(String.init) ?? entry.id
  }

  private func revisions(_ path: String) throws -> [NoteHistory.Entry] {
    _ = try vault.read(path)
    return try history?.entries(vault: vault, path: path) ?? []
  }

  private func revision(_ input: Input) throws -> String {
    guard let history,
      let entry = try revisions(input.path).first(where: { Self.name($0) == input["revision"] })
    else { throw AgentFailure("not_found", "No such revision. See list_revisions") }
    return try history.text(for: entry)
  }

  // MARK: Writing notes

  private func create(_ input: Input) throws -> [String: Any] {
    let created = try fileDate("createdAt", input)
    let modified = try fileDate("modifiedAt", input)
    var dates: (created: Date, modified: Date)?
    if let first = created ?? modified {
      dates = try Self.ordered(created: first, modified: modified ?? Date())
    }
    return Self.document(try vault.create(input.path, text: input.text, dates: dates))
  }

  private func setDates(_ input: Input) throws -> [String: Any] {
    let created = try fileDate("createdAt", input)
    let modified = try fileDate("modifiedAt", input)
    guard created != nil || modified != nil else {
      throw AgentFailure("invalid_arguments", "Pass createdAt, modifiedAt or both")
    }
    let lock = try vault.acquireEditLock(input.path)
    return try withExtendedLifetime(lock) {
      let current = try vault.read(input.path)
      guard current.version == input["version"] else {
        throw AgentFailure("version_conflict", "The note changed. Read it again")
      }
      let newModified = modified ?? current.modified
      let dates = try Self.ordered(
        created: created ?? min(current.created, newModified), modified: newModified)
      let updated = try vault.setDates(
        input.path, created: dates.created, modified: dates.modified,
        expectedVersion: current.version)
      return [
        "path": updated.path, "version": updated.version, "created": Self.date(updated.created),
        "modified": Self.date(updated.modified),
        "previous": [
          "created": Self.date(current.created), "modified": Self.date(current.modified),
        ],
      ]
    }
  }

  private func fileDate(_ name: String, _ input: Input) throws -> Date? {
    guard let raw: String = input[name] else { return nil }
    guard let date = try? Date(raw, strategy: .iso8601) else {
      throw AgentFailure(
        "invalid_arguments",
        "\(name) must be an ISO 8601 date with time and time zone, such as 2026-05-04T09:30:00+09:00"
      )
    }
    // A note dated in the future would stay above every note edited since.
    guard date.timeIntervalSince1970 >= 0, date <= Date() else {
      throw AgentFailure("invalid_arguments", "\(name) must be between 1970 and now")
    }
    return date
  }

  private static func ordered(created: Date, modified: Date) throws -> (
    created: Date, modified: Date
  ) {
    guard created <= modified else {
      throw AgentFailure(
        "invalid_arguments", "The creation date must not be later than the modification date")
    }
    return (created, modified)
  }

  /// Reads, changes and saves a note under one lock. A preview returns the difference only.
  private func edit(
    _ input: Input, preview: Bool? = nil, checksVersion: Bool = true,
    _ change: (String) throws -> String
  ) throws -> [String: Any] {
    let path = input.path
    let lock = try vault.acquireEditLock(path)
    return try withExtendedLifetime(lock) {
      let current = try vault.read(path)
      guard !checksVersion || current.version == input["version"] else {
        throw AgentFailure("version_conflict", "The note changed. Read it again")
      }
      let updated = try change(current.text)
      let diff = TextDiff(old: current.text, new: updated).unified()
      if preview ?? input.isPreview {
        return ["path": path, "version": current.version, "diff": diff, "dryRun": true]
      }
      var result = Self.document(
        try vault.save(path, text: updated, expectedVersion: current.version))
      result["diff"] = diff
      return result
    }
  }

  private func patch(_ input: Input) throws -> [String: Any] {
    var edits: [[String: String]] = input["edits"] ?? []
    if let old: String = input["old"], let new: String = input["new"], edits.isEmpty {
      edits = [["old": old, "new": new]]
    } else if edits.isEmpty || input.values["old"] != nil || input.values["new"] != nil {
      throw AgentFailure("invalid_arguments", "Pass either old and new, or edits")
    }
    var result = try edit(input) { text in
      var bytes = Data(text.utf8)
      for (number, edit) in edits.enumerated() {
        let old = Data((edit["old"] ?? "").utf8)
        guard !old.isEmpty else {
          throw AgentFailure("invalid_arguments", "The original text must not be empty")
        }
        // Compares bytes, because equal characters can be stored in different ways.
        guard let match = bytes.range(of: old),
          bytes.range(of: old, in: (match.lowerBound + 1)..<bytes.endIndex) == nil
        else {
          throw AgentFailure(
            "match_count", "The original text of edit \(number + 1) must match exactly once")
        }
        bytes.replaceSubrange(match, with: Data((edit["new"] ?? "").utf8))
      }
      guard let updated = String(data: bytes, encoding: .utf8) else {
        throw AgentFailure("invalid_arguments", "Replacement is not valid UTF-8")
      }
      return updated
    }
    if edits.count == 1, input.isPreview {
      result["before"] = edits[0]["old"]
      result["after"] = edits[0]["new"]
    }
    return result
  }

  private func append(_ input: Input) throws -> [String: Any] {
    try edit(input, preview: false, checksVersion: false) { text in
      let lines = NoteLines(text)
      let addition = lines.adapt(input.text.trimmingCharacters(in: .newlines))
      guard !addition.isEmpty else {
        throw AgentFailure("invalid_arguments", "The text must not be empty")
      }
      var last = lines.count
      if let name: String = input["section"] {
        last = try Self.section(name, in: text).endLine
      }
      let end = last
      while last > 1, lines[last].allSatisfy(\.isWhitespace) { last -= 1 }
      var head = lines.text(1, last)
      if head.allSatisfy(\.isWhitespace) { return addition + lines.newline }
      if head.last?.isNewline != true { head += lines.newline }
      // A list or table goes on without a blank line.
      func start(_ line: Substring) -> String? {
        line.prefixMatch(of: /[ \t]*(?:([-+*])[ \t]|\d+([.)])[ \t]|(\|))/).map {
          String($0.1 ?? $0.2 ?? $0.3 ?? "")
        }
      }
      let firstLine = addition.prefix { !$0.isNewline }
      let continues = start(lines[last]).map { $0 == start(firstLine) } ?? false
      let tail = lines.text(end + 1, lines.count)
      return head + (continues ? "" : lines.newline) + addition + lines.newline
        + (tail.isEmpty ? "" : lines.newline + tail)
    }
  }

  private func setProperties(_ input: Input) throws -> [String: Any] {
    let properties: [String: Any] = input["properties"] ?? [:]
    let changes = try properties.sorted { $0.key < $1.key }.map { key, value in
      guard !key.isEmpty, !key.contains(where: { $0.isNewline || $0 == ":" || $0 == "\"" }) else {
        throw AgentFailure("invalid_arguments", "Invalid property name")
      }
      let new: FrontMatter.Value? =
        switch value {
        case let text as String: .scalar(text)
        case let items as [String]: .list(items)
        case let number as NSNumber:
          .literal(
            CFGetTypeID(number) == CFBooleanGetTypeID()
              ? (number.boolValue ? "true" : "false") : number.stringValue)
        default: nil
        }
      return (key: key, value: new)
    }
    return try edit(input) { text in
      guard let updated = FrontMatter.updating(text, changes) else {
        throw AgentFailure("unsupported_edit", "A property occurs twice in this note")
      }
      return updated
    }
  }

  // MARK: Workbooks

  private static func cellText(_ value: Any) -> String? {
    switch value {
    case let text as String: text.isEmpty ? nil : text
    case let number as NSNumber:
      CFGetTypeID(number) == CFBooleanGetTypeID()
        ? (number.boolValue ? "TRUE" : "FALSE") : number.stringValue
    default: nil
    }
  }

  private static func json(_ value: SheetValue?) -> Any {
    switch value {
    case .number(let number): number.isFinite ? number as Any : NSNull()
    case .text(let text): text
    case .boolean(let flag): flag
    case .error(let message): message
    case .blank, nil: NSNull()
    }
  }

  private func sheetIndex(_ name: String?, in book: Workbook) throws -> Int {
    guard let name else { return 0 }
    guard let index = book.sheets.firstIndex(where: { $0.name.lowercased() == name.lowercased() })
    else {
      let names = book.sheets.map(\.name).joined(separator: ", ")
      throw AgentFailure("not_found", "No such sheet. Sheets: \(names)")
    }
    return index
  }

  private func readWorkbook(_ input: Input) throws -> [String: Any] {
    let file = try vault.readWorkbook(input.path)
    let book = try XLSXCodec.decode(file.bytes)
    let sheet = book.sheets[try sheetIndex(input["sheet"], in: book)]
    let used = sheet.cells.filter { !$0.value.isEmpty }.keys
    var first = CellAddress(row: 0, column: 0)
    var last = CellAddress(
      row: used.map(\.row).max() ?? 0, column: used.map(\.column).max() ?? 0)
    if let range: String = input["range"] {
      let ends = range.split(separator: ":").compactMap { CellAddress(String($0)) }
      guard ends.count == 1 + range.count(where: { $0 == ":" }), let start = ends.first,
        let end = ends.last, ends.count <= 2, start.row <= end.row, start.column <= end.column
      else { throw AgentFailure("invalid_arguments", "Use a range such as A1:D20") }
      first = start
      last = end
    }
    let width = last.column - first.column + 1
    let height = last.row - first.row + 1
    guard width <= 2000 else { throw AgentFailure("too_large", "Read fewer columns at once") }
    let shown = min(height, max(1, 2000 / width))
    let values = SheetCalculator.calculate(sheet.cells)
    var formulas = [String: String]()
    let rows = (first.row..<first.row + shown).map { row in
      (first.column...last.column).map { column in
        let address = CellAddress(row: row, column: column)
        if let raw = sheet.cells[address], raw.hasPrefix("=") {
          formulas[address.description] = raw
        }
        return Self.json(values[address])
      }
    }
    return [
      "path": file.path, "version": file.version, "sheet": sheet.name,
      "sheets": book.sheets.map(\.name),
      "range": "\(first):\(CellAddress(row: first.row + shown - 1, column: last.column))",
      "rows": rows, "formulas": formulas,
      "nextRow": shown < height ? first.row + shown + 1 as Any : NSNull(),
    ]
  }

  private func saveArtifact(_ input: Input) throws -> [String: Any] {
    let html: String = input["html"] ?? ""
    guard html.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("<") else {
      throw AgentFailure("invalid_arguments", "html must be an HTML page")
    }
    guard html.utf8.count < 16 * 1024 * 1024 else {
      throw AgentFailure("too_large", "The page is larger than 16 MiB")
    }
    try vault.createWebPage(input.path, html: ClaudeArtifact.page(html, savedBy: client))
    return ["path": input.path, "link": "[[\(input.path)]]", "embed": "![[\(input.path)]]"]
  }

  private func createWorkbook(_ input: Input) throws -> [String: Any] {
    let rows: [[Any]] = input["rows"] ?? []
    var sheet = Worksheet(name: input["sheet"] ?? "Sheet1")
    guard rows.count <= CellAddress.rowCount, rows.allSatisfy({ $0.count <= 1000 }) else {
      throw AgentFailure("too_large", "Too many cells")
    }
    for (row, values) in rows.enumerated() {
      for (column, value) in values.enumerated() {
        sheet.cells[CellAddress(row: row, column: column)] = Self.cellText(value)
      }
    }
    let file = try vault.createWorkbook(
      input.path, bytes: XLSXCodec.encode(Workbook(sheets: [sheet])))
    return ["path": file.path, "version": file.version, "sheet": sheet.name]
  }

  private func updateCells(_ input: Input) throws -> [String: Any] {
    let cells: [String: Any] = input["cells"] ?? [:]
    let lock = try vault.acquireEditLock(input.path)
    return try withExtendedLifetime(lock) {
      let file = try vault.readWorkbook(input.path)
      guard file.version == input["version"] else {
        throw AgentFailure("version_conflict", "The workbook changed. Read it again")
      }
      var book = try XLSXCodec.decode(file.bytes)
      let index = try sheetIndex(input["sheet"], in: book)
      var changes = [[String: Any]]()
      for (key, value) in cells.sorted(by: { $0.key < $1.key }) {
        guard let address = CellAddress(key), address.isValid else {
          throw AgentFailure("invalid_arguments", "Invalid cell address \(key)")
        }
        let old = book.sheets[index].cells[address]
        let new = Self.cellText(value)
        book.sheets[index].cells[address] = new
        changes.append([
          "cell": address.description, "before": old as Any? ?? NSNull(),
          "after": new as Any? ?? NSNull(),
        ])
      }
      // Encoding refuses parts that cannot be edited safely, so a preview reports that too.
      let bytes = try XLSXCodec.encode(book)
      var result: [String: Any] = [
        "path": file.path, "version": file.version, "sheet": book.sheets[index].name,
        "changes": changes,
      ]
      if input.isPreview {
        result["dryRun"] = true
      } else {
        result["version"] =
          try vault.saveWorkbook(input.path, bytes: bytes, expectedVersion: file.version).version
      }
      return result
    }
  }
}
