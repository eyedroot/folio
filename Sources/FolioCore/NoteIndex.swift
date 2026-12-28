import CryptoKit
import Foundation

extension Vault {
  public var identifier: String {
    SHA256.hash(data: Data(root.path.precomposedStringWithCanonicalMapping.utf8))
      .map { String(format: "%02x", $0) }.joined()
  }
}

public final class NoteIndex {
  private let vault: Vault
  private let db: IndexDatabase
  private let trigrams: Bool
  public private(set) var folders = [String]()
  public private(set) var skipped = [String]()
  public private(set) var otherFiles = [NoteSummary]()
  public private(set) var attachments = AttachmentLookup()
  private var cached: [NoteSummary]?
  private var version: Int?
  private static let columns =
    "path, title, preview, modified, cloud, aliases, created, attachments, tags, size"

  public static func directory(for vault: Vault) -> URL {
    URL.applicationSupportDirectory.appending(path: "Folio/Index", directoryHint: .isDirectory)
      .appending(path: vault.identifier, directoryHint: .isDirectory)
  }

  public convenience init(vault: Vault) throws {
    try self.init(vault: vault, directory: Self.directory(for: vault))
  }

  public init(vault: Vault, directory: URL?) throws {
    self.vault = vault
    if let directory {
      try FileManager.default.createDirectory(
        at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
    let database = try IndexDatabase(file: directory?.appending(path: "notes-v3.sqlite"))
    db = database
    try database.run("PRAGMA journal_mode=WAL")
    try database.run("PRAGMA synchronous=NORMAL")
    try database.run("PRAGMA cache_size=-4096")
    try database.run(
      """
      CREATE TABLE IF NOT EXISTS notes (
        id INTEGER PRIMARY KEY, path TEXT UNIQUE, title TEXT, preview TEXT,
        modified REAL, size INTEGER, cloud INTEGER, aliases TEXT, targets TEXT, failed INTEGER,
        created REAL, attachments TEXT, tags TEXT
      )
      """)
    // Version 1 takes the preview from several paragraphs, version 2 keeps the tags. Old rows stay visible until reread.
    var version = 0
    try database.run("PRAGMA user_version") { version = $0.int(0) }
    if version < 2 {
      var hasTags = false
      try database.run("PRAGMA table_info(notes)") { if $0.string(1) == "tags" { hasTags = true } }
      if !hasTags { try database.run("ALTER TABLE notes ADD COLUMN tags TEXT") }
      try database.run("UPDATE notes SET size=-1")
      try database.run("PRAGMA user_version=2")
    }
    var existing = ""
    try database.run("SELECT sql FROM sqlite_master WHERE name='bodies'") {
      existing = $0.string(0)
    }
    if existing.isEmpty {
      do {
        try database.run(
          "CREATE VIRTUAL TABLE IF NOT EXISTS bodies USING fts5(body, tokenize='trigram', detail=full)"
        )
        trigrams = true
      } catch {
        try database.run("CREATE TABLE IF NOT EXISTS bodies (rowid INTEGER PRIMARY KEY, body TEXT)")
        trigrams = false
      }
    } else {
      trigrams = existing.contains("fts5")
    }
  }

  private func summary(_ row: IndexDatabase.Row) -> NoteSummary {
    NoteSummary(
      path: row.string(0), title: row.string(1), preview: row.string(2),
      modified: Date(timeIntervalSince1970: row.double(3)),
      created: Date(timeIntervalSince1970: row.double(6)), downloadRequired: row.int(4) == 1,
      aliases: row.string(5).split(separator: "\n").map(String.init),
      attachments: row.string(7).split(separator: "\n").map(String.init),
      tags: row.string(8).split(separator: "\n").map(String.init),
      fileSize: row.int(9) >= 0 ? row.int(9) : nil)
  }

  public func notes() throws -> [NoteSummary] {
    var current = 0
    try db.run("PRAGMA data_version") { current = $0.int(0) }
    if let cached, current == version { return cached }
    var rows = [NoteSummary]()
    try db.run("SELECT COUNT(*) FROM notes") { rows.reserveCapacity($0.int(0)) }
    try db.run("SELECT \(Self.columns) FROM notes ORDER BY modified DESC, path") {
      rows.append(self.summary($0))
    }
    cached = rows
    version = current
    return rows
  }

  public func releaseUnusedPages() {
    db.releaseUnusedPages()
  }

  private struct Stamp: Equatable {
    let modified: Double
    let created: Double
    let size: Int
    let cloud: Bool
    let failed: Bool
  }

  public func refresh(
    collectAttachments: Bool = false, progress: ((Int, Int) -> Void)? = nil
  ) throws {
    let listing = try vault.scan(collectAttachments: collectAttachments)
    otherFiles = listing.otherFiles
    attachments = listing.attachments
    folders = listing.folders.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    skipped = listing.warnings
    var previous = [String: Stamp]()
    try db.run("SELECT path, modified, size, cloud, failed, created FROM notes") { row in
      previous[row.string(0)] = Stamp(
        modified: row.double(1), created: row.double(5), size: row.int(2), cloud: row.int(3) == 1,
        failed: row.int(4) == 1)
    }
    var changed = [VaultEntry]()
    for file in listing.files {
      let stamp = Stamp(
        modified: file.modified.timeIntervalSince1970, created: file.created.timeIntervalSince1970,
        size: file.size,
        cloud: file.downloadRequired, failed: false)
      if previous.removeValue(forKey: file.path) != stamp { changed.append(file) }
    }
    if !previous.isEmpty {
      try db.transaction {
        for path in previous.keys { try remove(path) }
      }
    }
    if changed.isEmpty { return }
    changed.sort { $0.modified > $1.modified }
    var batch = [(VaultEntry, VaultDocument?, NoteMetadata?)]()
    var batchBytes = 0
    for (offset, file) in changed.enumerated() {
      try Task.checkCancellation()
      let doc = file.downloadRequired ? nil : try? autoreleasepool { try vault.read(file.path) }
      if doc == nil && !file.downloadRequired { skipped.append(file.path) }
      let metadata = doc.map { document in
        autoreleasepool { NoteMetadata(text: document.text, path: document.path) }
      }
      batch.append((file, doc, metadata))
      batchBytes += max(0, doc?.text.utf8.count ?? file.size)
      if offset == 15 || batch.count == 96 || batchBytes >= 2_000_000
        || offset + 1 == changed.count
      {
        try db.transaction {
          for (file, doc, metadata) in batch {
            try replace(file: file, document: doc, metadata: metadata)
          }
        }
        batch.removeAll(keepingCapacity: true)
        batchBytes = 0
        progress?(offset + 1, changed.count)
      }
    }
  }

  public func update(_ document: VaultDocument) throws {
    let file = VaultEntry(
      path: document.path, modified: document.modified, created: document.created,
      size: document.size, downloadRequired: false
    )
    let metadata = NoteMetadata(text: document.text, path: document.path)
    try db.transaction { try replace(file: file, document: document, metadata: metadata) }
  }

  private func remove(_ path: String) throws {
    try db.run(
      "DELETE FROM bodies WHERE rowid=(SELECT id FROM notes WHERE path=?)",
      [.string(path.precomposedStringWithCanonicalMapping)])
    try db.run(
      "DELETE FROM notes WHERE path=?", [.string(path.precomposedStringWithCanonicalMapping)])
    cached = nil
  }

  private func replace(file: VaultEntry, document: VaultDocument?, metadata: NoteMetadata?) throws {
    try remove(file.path)
    let aliases = (metadata?.aliases ?? []).joined(separator: "\n")
    let links = (metadata?.links ?? []).joined(separator: "\n")
    try db.run(
      """
      INSERT INTO notes(path,title,preview,modified,size,cloud,aliases,targets,failed,created,attachments,tags)
      VALUES(?,?,?,?,?,?,?,?,?,?,?,?)
      """,
      [
        .string(file.path.precomposedStringWithCanonicalMapping),
        .string(metadata?.title ?? file.path.noteStem), .string(metadata?.preview ?? ""),
        .number((document?.modified ?? file.modified).timeIntervalSince1970),
        .int(document?.size ?? file.size),
        .int(file.downloadRequired ? 1 : 0), .string(aliases), .string(links),
        .int(document == nil && !file.downloadRequired ? 1 : 0),
        .number((document?.created ?? file.created).timeIntervalSince1970),
        .string((metadata?.attachments ?? []).joined(separator: "\n")),
        .string((metadata?.tags ?? []).joined(separator: "\n")),
      ])
    if let document {
      try db.run(
        "INSERT INTO bodies(rowid, body) VALUES((SELECT id FROM notes WHERE path=?), ?)",
        [
          .string(file.path.precomposedStringWithCanonicalMapping),
          .string(document.text.searchForm),
        ])
    }
  }

  /// `fuzzy` also accepts titles that contain the letters of the query with gaps between them.
  public func search(_ query: String, limit: Int = 60, fuzzy: Bool = true) throws -> [NoteSummary] {
    guard limit > 0 else { return [] }
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).searchForm
    let all = try notes()
    guard !needle.isEmpty else { return Array(all.prefix(limit)) }
    let matches = try Self.rank(all, matching: needle, limit: limit, fuzzy: fuzzy)
    if matches.count == limit { return matches }
    var result = matches
    let found = Set(matches.map(\.path))
    let indexed = trigrams && needle.unicodeScalars.count >= 3 && !needle.contains("\0")
    let filter = indexed ? "bodies MATCH ?" : "instr(bodies.body, ?) > 0"
    let argument =
      indexed ? "\"" + needle.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : needle
    try db.run(
      """
      SELECT \(Self.columns) FROM notes JOIN bodies ON notes.id=bodies.rowid
      WHERE \(filter) ORDER BY modified DESC, path LIMIT ?
      """, [.string(argument), .int(limit + matches.count)]
    ) { row in
      if result.count < limit && !found.contains(row.string(0)) { result.append(self.summary(row)) }
    }
    return result
  }

  public static func rank(
    _ notes: [NoteSummary], matching query: String, limit: Int, fuzzy: Bool = true
  ) throws -> [NoteSummary] {
    let needle = query.searchForm
    guard !needle.isEmpty else { return Array(notes.prefix(max(0, limit))) }
    var candidates = [(score: Int, offset: Int)]()
    for (i, item) in notes.enumerated() {
      if i.isMultiple(of: 128) { try Task.checkCancellation() }
      let title = item.title.searchForm
      let score: Int
      if title == needle {
        score = 0
      } else if title.hasPrefix(needle) {
        score = 1
      } else if title.contains(needle) {
        score = 2
      } else if item.aliases.contains(where: { $0.searchForm.contains(needle) }) {
        score = 3
      } else if fuzzy, let gaps = gapCount(needle, in: title) {
        score = min(99, 4 + gaps)
      } else if item.path.searchForm.contains(needle) {
        score = 100
      } else {
        continue
      }
      candidates.append((score, i))
    }
    candidates.sort { ($0.score, $0.offset) < ($1.score, $1.offset) }
    return candidates.prefix(max(0, limit)).map { notes[$0.offset] }
  }

  private static func gapCount(_ query: String, in title: String) -> Int? {
    var rest = title[...]
    var gaps = 0
    for letter in query where !letter.isWhitespace {
      guard let i = rest.firstIndex(of: letter) else { return nil }
      gaps += rest.distance(from: rest.startIndex, to: i)
      rest = rest[rest.index(after: i)...]
    }
    return gaps
  }

  /// Visits the lowercase, NFC text of every note that contains `text`.
  public func bodies(containing text: String, _ visit: @escaping (String, String) throws -> Void)
    throws
  {
    try db.run(
      """
      SELECT path, bodies.body FROM notes JOIN bodies ON notes.id=bodies.rowid
      WHERE instr(bodies.body, ?) > 0 ORDER BY path
      """, [.string(text.searchForm)]
    ) { row in try autoreleasepool { try visit(row.string(0), row.string(1)) } }
  }

  /// Links that lead to no note or to several, and notes without links in either direction.
  public func linkProblems() throws -> (
    unresolved: [(path: String, target: String)], alone: [String]
  ) {
    let all = try notes()
    let resolver = NoteResolver(all)
    var linked = Set<String>()
    var unresolved = [(path: String, target: String)]()
    try db.run("SELECT path, targets FROM notes WHERE targets != '' ORDER BY path") { row in
      let origin = row.string(0)
      for link in row.string(1).split(separator: "\n") {
        let options = resolver.resolve(String(link), from: origin)
        if options.count == 1 {
          if options[0] != origin { linked.formUnion([origin, options[0]]) }
        } else {
          unresolved.append((origin, String(link)))
        }
      }
    }
    return (unresolved, all.map(\.path).filter { !linked.contains($0) }.sorted())
  }

  /// Whether a link in any note names this file, so that another file name could break it.
  public func isLinkTarget(_ path: String) throws -> Bool {
    let resolver = NoteResolver(try notes())
    var found = false
    try db.run("SELECT path, targets FROM notes WHERE targets != ''") { row in
      guard !found else { return }
      let origin = row.string(0)
      found = row.string(1).split(separator: "\n").contains { link in
        !NoteResolver.split(String(link)).path.isEmpty
          && resolver.resolve(String(link), from: origin).contains(path)
      }
    }
    return found
  }

  public func links(_ path: String) throws -> NoteLinks {
    let all = try notes()
    guard all.contains(where: { $0.path == path }) else { throw VaultError.notFound }
    let resolver = NoteResolver(all)
    var outgoing = Set<String>()
    var backlinks = Set<String>()
    var unresolved = Set<String>()
    try db.run("SELECT path, targets FROM notes WHERE targets != ''") { row in
      let origin = row.string(0)
      for link in row.string(1).split(separator: "\n") {
        let options = resolver.resolve(String(link), from: origin)
        if origin == path {
          if options.count == 1 {
            outgoing.insert(options[0])
          } else {
            unresolved.insert(String(link))
          }
        } else if options == [path] {
          backlinks.insert(origin)
        }
      }
    }
    return NoteLinks(
      outgoing: outgoing.sorted(), backlinks: backlinks.sorted(), unresolved: unresolved.sorted())
  }
}
