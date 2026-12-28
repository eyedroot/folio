import CryptoKit
import Darwin
import FolioStrings
import Foundation

public struct VaultEntry: Sendable {
  public let path: String
  public let modified: Date
  public let created: Date
  public let size: Int
  public let downloadRequired: Bool
}

public struct VaultListing: Sendable {
  public let files: [VaultEntry]
  /// Non-Markdown documents appear in the list without entering the note text index.
  public let otherFiles: [NoteSummary]
  public let attachments: AttachmentLookup
  public let folders: [String]
  public let warnings: [String]
}

public struct VaultDocument: Sendable {
  public let path: String
  public let text: String
  public let version: String
  public let modified: Date
  public let created: Date
  public let size: Int
}

public enum VaultError: Error, LocalizedError, Sendable {
  case invalidPath, notFound, exists, conflict, downloadRequired, unsupportedEncoding, locked,
    permissionDenied
  case io(String)

  public var code: String {
    switch self {
    case .invalidPath: "invalid_path"
    case .notFound: "not_found"
    case .exists: "exists"
    case .conflict: "conflict"
    case .downloadRequired: "download_required"
    case .unsupportedEncoding: "unsupported_encoding"
    case .locked: "locked"
    case .permissionDenied: "permission_denied"
    case .io: "io_error"
    }
  }
  public var errorDescription: String? {
    switch self {
    case .invalidPath: "Invalid vault path."
    case .notFound: "The file or folder does not exist."
    case .exists: "The file or folder already exists."
    case .conflict: "The document changed on disk."
    case .downloadRequired: "The file must be downloaded first."
    case .unsupportedEncoding: "The document is not valid UTF-8."
    case .locked: "The document is being edited."
    case .permissionDenied: "Access to the file or folder was denied."
    case .io(let message): message
    }
  }
}

public final class VaultEditLock: @unchecked Sendable {
  private let descriptors: [Int32]
  fileprivate init(_ descriptors: [Int32]) { self.descriptors = descriptors }
  deinit {
    for fd in descriptors { close(fd) }
  }
}

public struct Vault: Sendable {
  public let root: URL
  let history: NoteHistory?
  let movedFiles = MovedFiles()
  private static let bom = Data([0xef, 0xbb, 0xbf])

  public init(root: URL, history: NoteHistory? = nil) throws {
    guard let resolved = realpath(root.path, nil) else { throw VaultError.notFound }
    defer { free(resolved) }
    let url = URL(fileURLWithPath: String(cString: resolved), isDirectory: true)
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
      isDirectory.boolValue
    else { throw VaultError.notFound }
    self.root = url
    self.history = history
  }

  func components(_ path: String) throws -> [String] {
    guard !path.isEmpty, !path.hasPrefix("/"), !path.contains("\0") else {
      throw VaultError.invalidPath
    }
    let parts = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
    guard parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && !$0.hasPrefix(".") }) else {
      throw VaultError.invalidPath
    }
    return parts
  }

  func checkedURL(_ path: String, note: Bool = false, allowMissingLeaf: Bool = false) throws
    -> URL
  {
    let parts = try components(path)
    if note && (parts.last! as NSString).pathExtension.lowercased() != "md" {
      throw VaultError.invalidPath
    }
    var url = root
    for (index, part) in parts.enumerated() {
      url.appendPathComponent(part)
      var info = stat()
      if lstat(url.path, &info) != 0 {
        if errno == ENOENT && allowMissingLeaf && index == parts.count - 1 { continue }
        if errno == ENOENT { throw VaultError.notFound }
        throw posixError()
      }
      let type = info.st_mode & mode_t(S_IFMT)
      guard type != mode_t(S_IFLNK), !(type == mode_t(S_IFREG) && info.st_nlink > 1) else {
        throw VaultError.invalidPath
      }
      if index < parts.count - 1 && type != mode_t(S_IFDIR) { throw VaultError.invalidPath }
      if index == parts.count - 1 && type != mode_t(S_IFREG) && type != mode_t(S_IFDIR) {
        throw VaultError.invalidPath
      }
    }
    return url
  }

  func posixError() -> VaultError {
    if errno == EACCES || errno == EPERM { return .permissionDenied }
    return .io(String(cString: strerror(errno)))
  }
  private func digest(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
  }
  private func needsDownload(_ url: URL) throws -> Bool {
    let values = try url.resourceValues(forKeys: [
      .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey,
    ])
    return values.isUbiquitousItem == true && values.ubiquitousItemDownloadingStatus != .current
      && values.ubiquitousItemDownloadingStatus != .downloaded
  }
  private func metadata(_ url: URL) throws -> (Date, Date, Int) {
    let values = try url.resourceValues(forKeys: [
      .creationDateKey, .contentModificationDateKey, .fileSizeKey, .isRegularFileKey,
    ])
    guard values.isRegularFile == true else { throw VaultError.invalidPath }
    let modified = values.contentModificationDate ?? .distantPast
    return (modified, values.creationDate ?? modified, values.fileSize ?? 0)
  }
  private func coordinated<T>(_ url: URL, writing: Bool, _ body: (URL) throws -> T) throws -> T {
    let coordinator = NSFileCoordinator(filePresenter: nil)
    var coordinationError: NSError?
    var result: Result<T, Error>?
    if writing {
      coordinator.coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError)
      { coordinatedURL in result = Result { try body(coordinatedURL) } }
    } else {
      coordinator.coordinate(readingItemAt: url, options: [], error: &coordinationError) {
        coordinatedURL in result = Result { try body(coordinatedURL) }
      }
    }
    if let coordinationError { throw coordinationError }
    guard let result else { throw VaultError.io("File coordination failed.") }
    return try result.get()
  }
  private func document(_ path: String, at url: URL) throws -> (VaultDocument, Data) {
    guard try !needsDownload(url) else { throw VaultError.downloadRequired }
    let bytes = try Data(contentsOf: url)
    let content = bytes.starts(with: Self.bom) ? bytes.dropFirst(3) : bytes[...]
    guard let text = String(data: Data(content), encoding: .utf8) else {
      throw VaultError.unsupportedEncoding
    }
    let (modified, created, size) = try metadata(url)
    return (
      VaultDocument(
        path: path.precomposedStringWithCanonicalMapping, text: text, version: digest(bytes),
        modified: modified, created: created, size: size),
      bytes
    )
  }
  public func scan(collectAttachments: Bool = false) throws -> VaultListing {
    let keys: [URLResourceKey] = [
      .isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .creationDateKey,
      .contentModificationDateKey,
      .fileSizeKey, .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey,
    ]
    var warnings: [String] = []
    guard
      let enumerator = FileManager.default.enumerator(
        at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles],
        errorHandler: { url, _ in
          warnings.append(String(url.path.dropFirst(min(url.path.count, root.path.count + 1))))
          return true
        })
    else { throw VaultError.io("Cannot enumerate vault.") }
    var files: [VaultEntry] = []
    let attachmentFolder = attachmentFolderSetting()
    var otherFiles = [NoteSummary]()
    var attachments = AttachmentLookup()
    var folders: [String] = []
    let resourceKeys = Set(keys)
    let pathOffset = root.path.count + 1
    // Drain the enumerator's temporary URLs and metadata in batches, even on background actors.
    var exhausted = false
    while !exhausted {
      try Task.checkCancellation()
      autoreleasepool {
        for _ in 0..<128 {
          guard let url = enumerator.nextObject() as? URL else {
            exhausted = true
            break
          }
          let path = String(url.path.dropFirst(pathOffset))
            .precomposedStringWithCanonicalMapping
          guard !url.lastPathComponent.hasPrefix(".") else { continue }
          let values: URLResourceValues
          do { values = try url.resourceValues(forKeys: resourceKeys) } catch {
            warnings.append(path)
            continue
          }
          // DirectoryEnumerator never enters symlinks. Skipping descendants here can skip a sibling.
          if values.isSymbolicLink == true { continue }
          if values.isDirectory == true {
            folders.append(path)
          } else if values.isRegularFile == true && url.pathExtension.lowercased() == "md" {
            files.append(
              VaultEntry(
                path: path, modified: values.contentModificationDate ?? .distantPast,
                created: values.creationDate ?? values.contentModificationDate ?? .distantPast,
                size: values.fileSize ?? 0,
                downloadRequired: values.isUbiquitousItem == true
                  && values.ubiquitousItemDownloadingStatus != .current
                  && values.ubiquitousItemDownloadingStatus != .downloaded))
          } else if collectAttachments, values.isRegularFile == true,
            !url.lastPathComponent.hasPrefix("~$")
          {
            attachments.insert(path)
            if path.isWorkbookPath
              || path.isOtherDocumentPath && !path.isInAttachmentFolder(folder: attachmentFolder)
            {
              let modified = values.contentModificationDate ?? .distantPast
              let isRemote =
                values.isUbiquitousItem == true
                && values.ubiquitousItemDownloadingStatus != .current
                && values.ubiquitousItemDownloadingStatus != .downloaded
              let preview: String
              switch path.vaultFileKind {
              case .workbook, .xls: preview = L("Excel workbook")
              case .webPage: preview = L("Web page")
              case .pdf: preview = L("PDF document")
              case .json: preview = L("JSON document")
              case .csv: preview = L("CSV table")
              default: preview = ""
              }
              otherFiles.append(
                NoteSummary(
                  path: path, title: path.noteStem,
                  preview: preview,
                  modified: modified, created: values.creationDate ?? modified,
                  downloadRequired: isRemote,
                  isClaudeArtifact: path.isWebPagePath && !isRemote
                    && ClaudeArtifact.isMarked(url), fileSize: values.fileSize))
            }
          }
        }
      }
    }
    return VaultListing(
      files: files.sorted { $0.path < $1.path },
      otherFiles: otherFiles.sorted { $0.path < $1.path },
      attachments: attachments, folders: folders.sorted(),
      warnings: warnings.sorted())
  }
  // Reads Obsidian's setting so both apps treat the same folder as attachments.
  func attachmentFolderSetting() -> String? {
    struct Settings: Decodable { let attachmentFolderPath: String? }
    let file = root.appending(path: ".obsidian/app.json")
    guard let data = try? Data(contentsOf: file) else { return nil }
    return try? JSONDecoder().decode(Settings.self, from: data).attachmentFolderPath
  }

  public func read(_ path: String) throws -> VaultDocument {
    let url = try checkedURL(path, note: true)
    return try coordinated(url, writing: false) { coordinatedURL in
      _ = try checkedURL(path, note: true)
      return try document(path, at: coordinatedURL).0
    }
  }
  public func readOnlyPreview(_ path: String) throws -> String {
    let url = try checkedURL(path, note: true)
    return try coordinated(url, writing: false) { current in
      _ = try checkedURL(path, note: true)
      guard try !needsDownload(current) else { throw VaultError.downloadRequired }
      let data = try Data(contentsOf: current)
      if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]),
        let decoded = String(data: data, encoding: .utf16)
      {
        return decoded
      }
      return String(decoding: data, as: UTF8.self)
    }
  }

  public func create(
    _ path: String, text: String, dates: (created: Date, modified: Date)? = nil
  ) throws -> VaultDocument {
    let url = try checkedURL(path, note: true, allowMissingLeaf: true)
    return try coordinated(url, writing: true) { _ in
      _ = try checkedURL(path, note: true, allowMissingLeaf: true)
      try write(Data(text.utf8), to: url, exclusive: true, dates: dates)
      return try document(path, at: url).0
    }
  }
  /// `continuing` says that the file still holds what the same editor saved last, so the revision
  /// history may leave this save out.
  public func save(
    _ path: String, text: String, expectedVersion: String, continuing: Bool = false
  ) throws -> VaultDocument {
    let url = try checkedURL(path, note: true)
    return try coordinated(url, writing: true) { _ in
      _ = try checkedURL(path, note: true)
      let (old, bytes) = try document(path, at: url)
      if !(NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? []).isEmpty {
        throw VaultError.conflict
      }
      guard old.version == expectedVersion else { throw VaultError.conflict }
      var updated = bytes.starts(with: Self.bom) ? Self.bom : Data()
      updated.append(contentsOf: text.utf8)
      if updated == bytes { return old }
      if let history {
        try history.recordBeforeSave(
          vault: self, path: path, bytes: bytes, updated: updated, continuing: continuing
        ) {
          try write(updated, to: url, exclusive: false)
        }
      } else {
        try write(updated, to: url, exclusive: false)
      }
      // The URL still caches the previous file's metadata after the atomic rename.
      var replaced = url
      replaced.removeAllCachedResourceValues()
      return try document(path, at: replaced).0
    }
  }
  /// Leaves the content alone, so the revision history records nothing.
  public func setDates(
    _ path: String, created: Date, modified: Date, expectedVersion: String
  ) throws -> VaultDocument {
    let url = try checkedURL(path, note: true)
    return try coordinated(url, writing: true) { _ in
      _ = try checkedURL(path, note: true)
      guard try document(path, at: url).0.version == expectedVersion,
        (NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? []).isEmpty
      else { throw VaultError.conflict }
      let fd = open(url.path, O_WRONLY | O_NOFOLLOW | O_CLOEXEC)
      guard fd >= 0 else { throw posixError() }
      defer { close(fd) }
      try setDates(fd, created: created, modified: modified)
      var updated = url
      updated.removeAllCachedResourceValues()
      return try document(path, at: updated).0
    }
  }
  private func setDates(_ fd: Int32, created: Date, modified: Date) throws {
    func time(_ date: Date) -> timespec {
      let seconds = date.timeIntervalSince1970.rounded(.down)
      return timespec(
        tv_sec: Int(seconds), tv_nsec: Int((date.timeIntervalSince1970 - seconds) * 1e9))
    }
    // Values follow the order of the attribute bits. Setting both at once also keeps the system
    // from moving the creation date when the modification date is earlier.
    var times = [time(created), time(modified)]
    var attributes = attrlist()
    attributes.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
    attributes.commonattr = attrgroup_t(ATTR_CMN_CRTIME) | attrgroup_t(ATTR_CMN_MODTIME)
    guard fsetattrlist(fd, &attributes, &times, MemoryLayout<timespec>.stride * 2, 0) == 0 else {
      throw posixError()
    }
  }
  private static let workbookSizeLimit = 32 * 1024 * 1024

  private func workbook(_ path: String, at url: URL) throws -> WorkbookFile {
    guard try !needsDownload(url) else { throw VaultError.downloadRequired }
    let (modified, created, size) = try metadata(url)
    guard size <= Self.workbookSizeLimit else {
      throw VaultError.io(L("The workbook is larger than 32 MiB."))
    }
    let data = try Data(contentsOf: url)
    return WorkbookFile(
      path: path.precomposedStringWithCanonicalMapping, bytes: data, version: digest(data),
      modified: modified, created: created)
  }

  public func readWorkbook(_ path: String) throws -> WorkbookFile {
    guard path.isWorkbookPath else { throw VaultError.invalidPath }
    let url = try checkedURL(path)
    return try coordinated(url, writing: false) { current in
      _ = try checkedURL(path)
      return try workbook(path, at: current)
    }
  }

  public func readPDF(_ path: String) throws -> Data {
    guard path.isPDFPath else { throw VaultError.invalidPath }
    let url = try checkedURL(path)
    return try coordinated(url, writing: false) { current in
      _ = try checkedURL(path)
      guard try !needsDownload(current) else { throw VaultError.downloadRequired }
      _ = try metadata(current)
      return try Data(contentsOf: current, options: .mappedIfSafe)
    }
  }

  public func documentURL(_ path: String) throws -> URL {
    guard path.vaultFileKind != nil else { throw VaultError.invalidPath }
    let url = try checkedURL(path)
    guard try !needsDownload(url) else { throw VaultError.downloadRequired }
    _ = try metadata(url)
    return url
  }

  public func readTextDocument(_ path: String) throws -> String {
    guard path.vaultFileKind == .json || path.vaultFileKind == .csv else {
      throw VaultError.invalidPath
    }
    let url = try checkedURL(path)
    return try coordinated(url, writing: false) { current in
      _ = try checkedURL(path)
      guard try !needsDownload(current) else { throw VaultError.downloadRequired }
      let (_, _, size) = try metadata(current)
      guard size <= 16 * 1024 * 1024 else {
        throw VaultError.io(L("The text file is larger than 16 MiB."))
      }
      let bytes = try Data(contentsOf: current)
      guard bytes.count <= 16 * 1024 * 1024 else {
        throw VaultError.io(L("The text file is larger than 16 MiB."))
      }
      if bytes.starts(with: [0xff, 0xfe]) || bytes.starts(with: [0xfe, 0xff]) {
        guard let text = String(data: bytes, encoding: .utf16) else {
          throw VaultError.unsupportedEncoding
        }
        return text
      }
      let content = bytes.starts(with: Self.bom) ? bytes.dropFirst(3) : bytes[...]
      guard let text = String(data: Data(content), encoding: .utf8) else {
        throw VaultError.unsupportedEncoding
      }
      return text
    }
  }

  public func createWorkbook(_ path: String, bytes: Data) throws -> WorkbookFile {
    guard path.isWorkbookPath, bytes.count <= Self.workbookSizeLimit else {
      throw VaultError.invalidPath
    }
    let url = try checkedURL(path, allowMissingLeaf: true)
    return try coordinated(url, writing: true) { _ in
      _ = try checkedURL(path, allowMissingLeaf: true)
      try write(bytes, to: url, exclusive: true)
      return try workbook(path, at: url)
    }
  }

  public func saveWorkbook(
    _ path: String, bytes: Data, expectedVersion: String, continuing: Bool = false
  ) throws -> WorkbookFile {
    guard path.isWorkbookPath, bytes.count <= Self.workbookSizeLimit else {
      throw VaultError.invalidPath
    }
    let url = try checkedURL(path)
    return try coordinated(url, writing: true) { _ in
      _ = try checkedURL(path)
      let old = try workbook(path, at: url)
      guard old.version == expectedVersion,
        (NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? []).isEmpty
      else { throw VaultError.conflict }
      if old.bytes == bytes { return old }
      if let history {
        try history.recordBeforeSave(
          vault: self, path: path, bytes: old.bytes, updated: bytes, continuing: continuing
        ) {
          try write(bytes, to: url, exclusive: false)
        }
      } else {
        try write(bytes, to: url, exclusive: false)
      }
      var replaced = url
      replaced.removeAllCachedResourceValues()
      return try workbook(path, at: replaced)
    }
  }

  // File URLs decompose Hangul. New names stay composed for Git and other systems.
  func composedPath(_ url: URL) -> String {
    url.deletingLastPathComponent().path + "/"
      + url.lastPathComponent.precomposedStringWithCanonicalMapping
  }

  private func write(
    _ bytes: Data, to url: URL, exclusive: Bool, dates: (created: Date, modified: Date)? = nil
  ) throws {
    let temp = url.deletingLastPathComponent().appendingPathComponent(
      ".folio-\(UUID().uuidString).tmp")
    let fd = open(temp.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, S_IRUSR | S_IWUSR)
    guard fd >= 0 else { throw posixError() }
    defer {
      close(fd)
      unlink(temp.path)
    }
    var existing = stat()
    if !exclusive {
      guard lstat(url.path, &existing) == 0 else {
        if errno == ENOENT { throw VaultError.notFound }
        throw posixError()
      }
      guard (existing.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG), existing.st_nlink == 1 else {
        throw VaultError.invalidPath
      }
      guard existing.st_mode & 0o222 != 0 else { throw VaultError.permissionDenied }
      guard copyfile(url.path, temp.path, nil, copyfile_flags_t(COPYFILE_METADATA)) == 0 else {
        throw posixError()
      }
      // COPYFILE_METADATA can leave the temporary file's creation time in place.
      var attributes = attrlist()
      attributes.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
      attributes.commonattr = attrgroup_t(ATTR_CMN_CRTIME)
      if fsetattrlist(fd, &attributes, &existing.st_birthtimespec, MemoryLayout<timespec>.size, 0)
        != 0,
        errno != ENOTSUP
      {
        throw posixError()
      }
    }
    try bytes.withUnsafeBytes { buffer in
      var offset = 0
      while offset < buffer.count {
        let count = Darwin.write(
          fd, buffer.baseAddress!.advanced(by: offset), buffer.count - offset)
        if count < 0 {
          if errno == EINTR { continue }
          throw posixError()
        }
        guard count > 0 else { throw VaultError.io("Writing failed.") }
        offset += count
      }
    }
    if let dates { try setDates(fd, created: dates.created, modified: dates.modified) }
    guard fsync(fd) == 0 else { throw posixError() }
    if exclusive {
      if renamex_np(temp.path, composedPath(url), UInt32(RENAME_EXCL)) != 0 {
        if errno == EEXIST { throw VaultError.exists }
        throw posixError()
      }
    } else {
      guard rename(temp.path, url.path) == 0 else { throw posixError() }
      movedFiles.replaced(existing, with: fd)
    }
    let directory = open(url.deletingLastPathComponent().path, O_RDONLY)
    if directory >= 0 {
      _ = fsync(directory)
      close(directory)
    }
  }
  public func requestDownload(_ path: String) throws {
    let url = try checkedURL(path)
    try FileManager.default.startDownloadingUbiquitousItem(at: url)
  }
  public func createFolder(_ path: String) throws {
    let url = try checkedURL(path, allowMissingLeaf: true)
    try coordinated(url, writing: true) { _ in
      _ = try checkedURL(path, allowMissingLeaf: true)
      if mkdir(composedPath(url), S_IRWXU) != 0 {
        if errno == EEXIST { throw VaultError.exists }
        throw posixError()
      }
    }
  }
  /// Never replaces a file, because the revision history does not cover web pages.
  public func createWebPage(_ path: String, html: String) throws {
    guard path.isWebPagePath, html.utf8.count <= 16 * 1024 * 1024 else {
      throw VaultError.invalidPath
    }
    let url = try checkedURL(path, allowMissingLeaf: true)
    try coordinated(url, writing: true) { _ in
      _ = try checkedURL(path, allowMissingLeaf: true)
      try write(Data(html.utf8), to: url, exclusive: true)
    }
  }
  public func webPage(_ path: String) throws -> (url: URL, modified: Date) {
    guard path.isWebPagePath else { throw VaultError.invalidPath }
    let url = try checkedURL(path)
    guard try !needsDownload(url) else { throw VaultError.downloadRequired }
    return (url, try metadata(url).0)
  }
  public func validateAttachmentPath(_ path: String) throws -> URL {
    try checkedURL(path, allowMissingLeaf: true)
  }
  public func addAttachment(_ path: String, data: Data) throws -> URL {
    let url = try validateAttachmentPath(path)
    return try coordinated(url, writing: true) { _ in
      _ = try validateAttachmentPath(path)
      try write(data, to: url, exclusive: true)
      return url
    }
  }
  public func acquireEditLock(_ path: String) throws -> VaultEditLock {
    _ = try checkedURL(path, note: !path.isWorkbookPath)
    return try lockPath(path)
  }

  func lockPath(_ path: String) throws -> VaultEditLock {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
      "folio-edit-locks-\(getuid())", isDirectory: true)
    if mkdir(directory.path, S_IRWXU) != 0 && errno != EEXIST { throw posixError() }
    var info = stat()
    guard lstat(directory.path, &info) == 0, (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
      info.st_uid == getuid(), info.st_mode & 0o077 == 0
    else { throw VaultError.invalidPath }
    // Editors share ancestor locks. Moving a directory needs only its exclusive lock,
    // regardless of how many files it contains or which subfolder an agent opened.
    var locked: [Int32] = []
    var absolute = (root.path + "/" + path).precomposedStringWithCanonicalMapping.lowercased()
    do {
      while absolute != "/" && !absolute.isEmpty {
        let name = digest(Data(absolute.utf8))
        let fd = open(
          directory.appendingPathComponent(name).path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC,
          S_IRUSR | S_IWUSR)
        guard fd >= 0 else { throw posixError() }
        let mode = locked.isEmpty ? LOCK_EX : LOCK_SH
        locked.append(fd)
        guard flock(fd, mode | LOCK_NB) == 0 else { throw VaultError.locked }
        absolute = (absolute as NSString).deletingLastPathComponent
      }
      return VaultEditLock(locked)
    } catch {
      for fd in locked { close(fd) }
      throw error
    }
  }
}
