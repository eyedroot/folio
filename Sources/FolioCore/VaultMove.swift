import Darwin
import Foundation
import Synchronization

public struct VaultMove: Sendable {
  public let source: String
  public let destination: String
  public let isDirectory: Bool
  let vault: String
  fileprivate let file: MovedFiles.File

  public func relocated(_ path: String) -> String {
    if !isDirectory { return path == source ? destination : path }
    return Self.relocateFolderPath(path, from: source, to: destination)
  }

  public static func relocateFolderPath(_ path: String, from source: String, to destination: String)
    -> String
  {
    guard path == source || path.hasPrefix(source + "/") else { return path }
    return destination + path.dropFirst(source.count)
  }
}

struct VaultFileIdentity: Equatable, Sendable {
  let device: dev_t
  let inode: ino_t
  let birthSeconds: Int
  let birthNanoseconds: Int

  init(_ info: stat) {
    device = info.st_dev
    inode = info.st_ino
    birthSeconds = info.st_birthtimespec.tv_sec
    birthNanoseconds = info.st_birthtimespec.tv_nsec
  }
}

// A save replaces the inode. Only a write by this open vault can advance a live move receipt.
final class MovedFiles: Sendable {
  final class File: Sendable {
    fileprivate let identity: Mutex<VaultFileIdentity>

    fileprivate init(_ info: stat) { identity = Mutex(VaultFileIdentity(info)) }

    fileprivate func matches(_ info: stat) -> Bool {
      identity.withLock { $0 == VaultFileIdentity(info) }
    }
  }

  private let files = Mutex(NSMapTable<NSNumber, File>.strongToWeakObjects())

  fileprivate func track(_ info: stat) -> File {
    files.withLock { table in
      let key = NSNumber(value: info.st_ino)
      if let file = table.object(forKey: key), file.matches(info) { return file }
      let file = File(info)
      table.setObject(file, forKey: key)
      return file
    }
  }

  func replaced(_ original: stat, with descriptor: Int32) {
    files.withLock { table in
      let key = NSNumber(value: original.st_ino)
      guard let file = table.object(forKey: key), file.matches(original) else { return }
      var replacement = stat()
      guard fstat(descriptor, &replacement) == 0 else { return }
      let current = VaultFileIdentity(replacement)
      file.identity.withLock { $0 = current }
      table.removeObject(forKey: key)
      table.setObject(file, forKey: NSNumber(value: current.inode))
    }
  }
}

extension Vault {
  public func move(
    _ source: String, to destination: String, expecting: VaultMove? = nil,
    matching file: VaultFileSnapshot? = nil
  ) throws
    -> VaultMove
  {
    if let file { try verify(file, at: source) }
    let sourceParts = try components(source)
    let destinationParts = try components(destination)
    guard source != destination else { throw VaultError.invalidPath }
    let sourceURL = try checkedURL(source)
    let destinationURL = try checkedURL(destination, allowMissingLeaf: true)
    var initial = stat()
    guard lstat(sourceURL.path, &initial) == 0 else { throw posixError() }
    let isDirectory = initial.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR)
    if isDirectory {
      let old = sourceParts.map { $0.precomposedStringWithCanonicalMapping.lowercased() }
      let new = destinationParts.map { $0.precomposedStringWithCanonicalMapping.lowercased() }
      guard new.count <= old.count || !new.starts(with: old) else { throw VaultError.invalidPath }
    } else {
      guard
        (source as NSString).pathExtension.lowercased()
          == (destination as NSString).pathExtension.lowercased()
      else { throw VaultError.invalidPath }
    }
    if let expecting {
      guard expecting.vault == identifier, expecting.source == destination,
        expecting.destination == source, expecting.file.matches(initial),
        expecting.isDirectory == isDirectory
      else { throw VaultError.conflict }
    }

    var locks = [try lockPath(source)]
    if source.lowercased() != destination.lowercased() {
      locks.append(try lockPath(destination))
    }
    defer { withExtendedLifetime(locks) {} }
    var documents: [(String, String)] = []
    if isDirectory {
      var enumerationError: Error?
      guard
        let enumerator = FileManager.default.enumerator(
          at: sourceURL, includingPropertiesForKeys: nil, options: [],
          errorHandler: { _, error in
            enumerationError = error
            return false
          })
      else { throw VaultError.io("Cannot enumerate folder.") }
      while let item = enumerator.nextObject() as? URL {
        var info = stat()
        guard lstat(item.path, &info) == 0 else { throw posixError() }
        let type = info.st_mode & mode_t(S_IFMT)
        guard type != mode_t(S_IFLNK), type != mode_t(S_IFREG) || info.st_nlink == 1 else {
          throw VaultError.invalidPath
        }
        let suffix = String(item.path.dropFirst(sourceURL.path.count + 1))
        let oldPath = source + "/" + suffix
        if type == mode_t(S_IFREG),
          !suffix.split(separator: "/").contains(where: { $0.hasPrefix(".") }),
          oldPath.isWorkbookPath || (oldPath as NSString).pathExtension.lowercased() == "md"
        {
          documents.append((oldPath, destination + "/" + suffix))
        }
      }
      if let enumerationError { throw enumerationError }
    } else if source.isWorkbookPath || (source as NSString).pathExtension.lowercased() == "md" {
      documents.append((source, destination))
    }
    let coordinator = NSFileCoordinator(filePresenter: nil)
    var coordinationError: NSError?
    var result: Result<VaultMove, Error>?
    coordinator.coordinate(
      writingItemAt: sourceURL, options: .forMoving,
      writingItemAt: destinationURL, options: .forMoving, error: &coordinationError
    ) { _, _ in
      result = Result {
        if let file { try verify(file, at: source) }
        _ = try checkedURL(source)
        _ = try checkedURL(destination, allowMissingLeaf: true)
        var current = stat()
        guard lstat(sourceURL.path, &current) == 0,
          VaultFileIdentity(current) == VaultFileIdentity(initial)
        else { throw VaultError.conflict }
        let perform = {
          var target = stat()
          let sameItem =
            lstat(destinationURL.path, &target) == 0
            && target.st_dev == current.st_dev && target.st_ino == current.st_ino
          if sameItem {
            let temporary = sourceURL.deletingLastPathComponent().appendingPathComponent(
              ".folio-move-" + UUID().uuidString)
            guard renamex_np(sourceURL.path, temporary.path, UInt32(RENAME_EXCL)) == 0 else {
              throw posixError()
            }
            if renamex_np(temporary.path, composedPath(destinationURL), UInt32(RENAME_EXCL)) != 0 {
              let failure = errno == EEXIST ? VaultError.exists : posixError()
              guard renamex_np(temporary.path, sourceURL.path, UInt32(RENAME_EXCL)) == 0 else {
                throw VaultError.io("Could not restore the item after a failed move.")
              }
              throw failure
            }
          } else if renamex_np(sourceURL.path, composedPath(destinationURL), UInt32(RENAME_EXCL))
            != 0
          {
            if errno == EEXIST { throw VaultError.exists }
            throw posixError()
          }
        }
        if let history {
          try history.move(vault: self, paths: documents, perform: perform)
        } else {
          try perform()
        }
        return VaultMove(
          source: source, destination: destination, isDirectory: isDirectory, vault: identifier,
          file: movedFiles.track(current))
      }
    }
    if let coordinationError { throw coordinationError }
    guard let result else { throw VaultError.io("File coordination failed.") }
    return try result.get()
  }
}
