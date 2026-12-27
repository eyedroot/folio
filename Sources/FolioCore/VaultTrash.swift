import Darwin
import Foundation

private struct FileMetadata: Sendable {
  let file: VaultFileIdentity
  let modified: timespec
  let changed: timespec
  let size: off_t

  init(_ info: stat) {
    file = VaultFileIdentity(info)
    modified = info.st_mtimespec
    changed = info.st_ctimespec
    size = info.st_size
  }

  func matchesContents(_ info: stat) -> Bool {
    file == VaultFileIdentity(info)
      && modified.tv_sec == info.st_mtimespec.tv_sec
      && modified.tv_nsec == info.st_mtimespec.tv_nsec
      && size == info.st_size
  }

  func matches(_ info: stat) -> Bool {
    matchesContents(info) && changed.tv_sec == info.st_ctimespec.tv_sec
      && changed.tv_nsec == info.st_ctimespec.tv_nsec
  }
}

public struct VaultFileSnapshot: Sendable {
  public let path: String
  public let modified: Date
  public let size: Int
  fileprivate let vault: String
  fileprivate let metadata: FileMetadata
}

public struct VaultTrashReceipt: Sendable {
  public let path: String
  fileprivate let vault: String
  fileprivate let trashURL: URL
  fileprivate let metadata: FileMetadata
  fileprivate let historyPath: String?
}

extension Vault {
  private func documentInfo(_ url: URL) throws -> stat {
    var info = stat()
    guard lstat(url.path, &info) == 0 else { throw posixError() }
    guard info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG), info.st_nlink == 1,
      info.st_flags & UInt32(UF_HIDDEN) == 0
    else {
      throw VaultError.invalidPath
    }
    let values = try url.resourceValues(forKeys: [
      .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey,
    ])
    if values.isUbiquitousItem == true && values.ubiquitousItemDownloadingStatus != .current
      && values.ubiquitousItemDownloadingStatus != .downloaded
    {
      throw VaultError.downloadRequired
    }
    return info
  }

  func verify(_ file: VaultFileSnapshot, at path: String) throws {
    guard file.vault == identifier, file.path == path else { throw VaultError.invalidPath }
    guard file.metadata.matches(try documentInfo(checkedURL(path))) else {
      throw VaultError.conflict
    }
  }

  public func prepareFileChange(_ path: String) throws -> VaultFileSnapshot {
    guard path.vaultFileKind != nil else { throw VaultError.invalidPath }
    let url = try checkedURL(path)
    let info = try documentInfo(url)
    return VaultFileSnapshot(
      path: path,
      modified: Date(
        timeIntervalSince1970: Double(info.st_mtimespec.tv_sec)
          + Double(info.st_mtimespec.tv_nsec) / 1_000_000_000), size: Int(info.st_size),
      vault: identifier, metadata: FileMetadata(info))
  }

  public func trash(_ item: VaultFileSnapshot) throws -> VaultTrashReceipt {
    try trash(item) { url in
      var result: NSURL?
      try FileManager.default.trashItem(at: url, resultingItemURL: &result)
      guard let result = result as URL? else { throw VaultError.io("Trash location unavailable.") }
      return result
    }
  }

  package func trash(_ item: VaultFileSnapshot, using moveToTrash: @escaping (URL) throws -> URL)
    throws
    -> VaultTrashReceipt
  {
    guard item.vault == identifier else { throw VaultError.invalidPath }
    let url = try checkedURL(item.path)
    let lock = try lockPath(item.path)
    defer { withExtendedLifetime(lock) {} }
    let historyPath: String? =
      item.path.isWorkbookPath
        || (item.path as NSString).pathExtension.lowercased() == "md"
      ? "FolioTrash/\(UUID().uuidString).\((item.path as NSString).pathExtension)" : nil
    let coordinator = NSFileCoordinator(filePresenter: nil)
    var error: NSError?
    var result: Result<VaultTrashReceipt, Error>?
    coordinator.coordinate(writingItemAt: url, options: .forMoving, error: &error) { _ in
      result = Result {
        try verify(item, at: item.path)
        var destination: URL?
        let perform = { destination = try moveToTrash(url) }
        if let history, let historyPath {
          try history.move(vault: self, paths: [(item.path, historyPath)], perform: perform)
        } else {
          try perform()
        }
        guard let destination else { throw VaultError.io("Trash location unavailable.") }
        return VaultTrashReceipt(
          path: item.path, vault: identifier, trashURL: destination,
          metadata: item.metadata, historyPath: historyPath)
      }
    }
    if let error { throw error }
    guard let result else { throw VaultError.io("File coordination failed.") }
    return try result.get()
  }

  public func restoreFromTrash(_ receipt: VaultTrashReceipt) throws {
    guard receipt.vault == identifier else { throw VaultError.invalidPath }
    let destination = try checkedURL(receipt.path, allowMissingLeaf: true)
    let lock = try lockPath(receipt.path)
    defer { withExtendedLifetime(lock) {} }
    let coordinator = NSFileCoordinator(filePresenter: nil)
    var error: NSError?
    var result: Result<Void, Error>?
    coordinator.coordinate(
      writingItemAt: receipt.trashURL, options: .forMoving,
      writingItemAt: destination, options: .forMoving, error: &error
    ) { _, _ in
      result = Result {
        _ = try checkedURL(receipt.path, allowMissingLeaf: true)
        // macOS can update Trash metadata after trashItem returns, changing ctime alone.
        guard receipt.metadata.matchesContents(try documentInfo(receipt.trashURL)) else {
          throw VaultError.conflict
        }
        let perform = {
          guard
            renamex_np(receipt.trashURL.path, composedPath(destination), UInt32(RENAME_EXCL))
              == 0
          else {
            if errno == EEXIST { throw VaultError.exists }
            throw posixError()
          }
        }
        if let history, let historyPath = receipt.historyPath {
          try history.move(vault: self, paths: [(historyPath, receipt.path)], perform: perform)
        } else {
          try perform()
        }
      }
    }
    if let error { throw error }
    guard let result else { throw VaultError.io("File coordination failed.") }
    try result.get()
  }
}
