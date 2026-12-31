import Darwin
import Foundation

private let sharedSettingsLimit = 8 * 1024 * 1024

extension Vault {
  public func readSharedSettings() throws -> [UUID: Data] {
    let directory = root.appendingPathComponent(".folio", isDirectory: true)
    guard try sharedDirectoryExists(directory) else { return [:] }
    return try coordinateShared(directory, writing: false) {
      let descriptor = try openSharedDirectory(directory)
      defer { close(descriptor) }
      let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
      var result: [UUID: Data] = [:]
      var totalBytes = 0
      for name in names {
        if name.hasPrefix(".settings-"), name.hasSuffix(".json.icloud") {
          let original = String(name.dropFirst().dropLast(".icloud".count))
          guard sharedDevice(original) != nil else { continue }
          try requestSharedDownload(directory.appendingPathComponent(original))
        }
        guard let device = sharedDevice(name) else { continue }
        let url = directory.appendingPathComponent(name)
        guard result.count < 256 else { throw VaultError.invalidPath }
        let bytes = try readSharedFile(name, directory: descriptor, url: url)
        totalBytes += bytes.count
        guard totalBytes <= 32 * 1024 * 1024 else { throw VaultError.invalidPath }
        result[device] = bytes
      }
      return result
    }
  }

  public func writeSharedSettings(_ data: Data, device: UUID, replacing expected: Data?) throws {
    guard data.count <= sharedSettingsLimit else { throw VaultError.invalidPath }
    let directory = root.appendingPathComponent(".folio", isDirectory: true)
    try coordinateShared(directory, writing: true) {
      if try !sharedDirectoryExists(directory) {
        if mkdir(directory.path, S_IRWXU) != 0 && errno != EEXIST { throw posixError() }
      }
      let descriptor = try openSharedDirectory(directory)
      defer { close(descriptor) }
      let name = "settings-\(device.uuidString).json"
      let url = directory.appendingPathComponent(name)
      let placeholder = ".\(name).icloud"
      var placeholderInfo = stat()
      if fstatat(descriptor, placeholder, &placeholderInfo, AT_SYMLINK_NOFOLLOW) == 0 {
        try requestSharedDownload(url)
      } else if errno != ENOENT {
        throw posixError()
      }
      var info = stat()
      let exists = fstatat(descriptor, name, &info, AT_SYMLINK_NOFOLLOW) == 0
      if !exists && errno != ENOENT { throw posixError() }
      if exists {
        let current = try readSharedFile(name, directory: descriptor, url: url)
        guard let expected, current == expected else { throw VaultError.conflict }
      } else if expected != nil {
        throw VaultError.conflict
      }
      let temporary = ".settings-\(UUID().uuidString).tmp"
      let fd = openat(
        descriptor, temporary, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC,
        S_IRUSR | S_IWUSR)
      guard fd >= 0 else { throw posixError() }
      defer {
        close(fd)
        unlinkat(descriptor, temporary, 0)
      }
      try data.withUnsafeBytes { buffer in
        var offset = 0
        while offset < buffer.count {
          let count = Darwin.write(
            fd, buffer.baseAddress!.advanced(by: offset), buffer.count - offset)
          if count < 0 {
            if errno == EINTR { continue }
            throw posixError()
          }
          guard count > 0 else { throw VaultError.io("Writing settings failed.") }
          offset += count
        }
      }
      guard fsync(fd) == 0 else { throw posixError() }
      if exists {
        var current = stat()
        guard fstatat(descriptor, name, &current, AT_SYMLINK_NOFOLLOW) == 0,
          current.st_ino == info.st_ino, current.st_dev == info.st_dev
        else { throw VaultError.conflict }
        guard renameat(descriptor, temporary, descriptor, name) == 0 else { throw posixError() }
      } else {
        guard renameatx_np(descriptor, temporary, descriptor, name, UInt32(RENAME_EXCL)) == 0
        else {
          if errno == EEXIST { throw VaultError.conflict }
          throw posixError()
        }
      }
      _ = fsync(descriptor)
    }
  }

  private func sharedDirectoryExists(_ url: URL) throws -> Bool {
    var info = stat()
    guard lstat(url.path, &info) == 0 else {
      if errno == ENOENT { return false }
      throw posixError()
    }
    guard info.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR) else { throw VaultError.invalidPath }
    return true
  }

  private func openSharedDirectory(_ url: URL) throws -> Int32 {
    let descriptor = open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
    guard descriptor >= 0 else { throw posixError() }
    return descriptor
  }

  private func sharedDevice(_ name: String) -> UUID? {
    guard name.hasPrefix("settings-"), name.hasSuffix(".json") else { return nil }
    let value = String(name.dropFirst("settings-".count).dropLast(".json".count))
    guard let id = UUID(uuidString: value), id.uuidString == value else { return nil }
    return id
  }

  private func readSharedFile(_ name: String, directory: Int32, url: URL) throws -> Data {
    var info = stat()
    guard fstatat(directory, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else { throw posixError() }
    guard info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG), info.st_nlink == 1,
      info.st_size >= 0, info.st_size <= Int64(sharedSettingsLimit)
    else { throw VaultError.invalidPath }
    guard (NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? []).isEmpty else {
      throw VaultError.conflict
    }
    let values = try url.resourceValues(forKeys: [
      .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey,
    ])
    if values.isUbiquitousItem == true && values.ubiquitousItemDownloadingStatus != .current
      && values.ubiquitousItemDownloadingStatus != .downloaded
    {
      try requestSharedDownload(url)
    }
    let fd = openat(directory, name, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
    guard fd >= 0 else { throw posixError() }
    defer { close(fd) }
    var opened = stat()
    guard fstat(fd, &opened) == 0 else { throw posixError() }
    guard opened.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG), opened.st_nlink == 1,
      opened.st_ino == info.st_ino, opened.st_dev == info.st_dev
    else { throw VaultError.invalidPath }
    var bytes = Data()
    var buffer = [UInt8](repeating: 0, count: 16 * 1024)
    while true {
      let count = Darwin.read(fd, &buffer, buffer.count)
      if count < 0 {
        if errno == EINTR { continue }
        throw posixError()
      }
      if count == 0 { break }
      guard bytes.count + count <= sharedSettingsLimit else { throw VaultError.invalidPath }
      bytes.append(contentsOf: buffer.prefix(count))
    }
    return bytes
  }

  private func requestSharedDownload(_ url: URL) throws -> Never {
    try FileManager.default.startDownloadingUbiquitousItem(at: url)
    throw VaultError.downloadRequired
  }

  private func coordinateShared<T>(_ url: URL, writing: Bool, _ body: () throws -> T) throws -> T {
    let coordinator = NSFileCoordinator(filePresenter: nil)
    var error: NSError?
    var result: Result<T, Error>?
    if writing {
      coordinator.coordinate(writingItemAt: url, options: [], error: &error) { _ in
        result = Result { try body() }
      }
    } else {
      coordinator.coordinate(readingItemAt: url, options: [], error: &error) { _ in
        result = Result { try body() }
      }
    }
    if let error { throw error }
    guard let result else { throw VaultError.io("Settings coordination failed.") }
    return try result.get()
  }
}
