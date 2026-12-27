import AppKit
import FolioPanels
import FolioStrings

@MainActor final class FilePicker {
  private var worker: Process?
  private var panel: NSSavePanel?
  private var requestID: UUID?

  func choose(_ purpose: FileSelection, directory: URL? = nil) async throws -> URL? {
    if requestID != nil {
      if let worker {
        NSRunningApplication(processIdentifier: worker.processIdentifier)?.activate(
          options: [.activateAllWindows])
      } else {
        panel?.makeKeyAndOrderFront(nil)
      }
      return nil
    }
    try Task.checkCancellation()
    let id = UUID()
    requestID = id
    defer {
      if requestID == id {
        requestID = nil
        worker = nil
        panel = nil
        NSApp.activate(ignoringOtherApps: true)
      }
    }
    let helpers = Bundle.main.bundleURL.appending(path: "Contents/Helpers")
    let binary = helpers.appending(path: "FolioPicker.app/Contents/MacOS/FolioPicker")
    if !FileManager.default.isExecutableFile(atPath: binary.path) {
      return try await chooseInProcess(purpose, directory: directory, id: id)
    }
    let process = Process()
    let input = Pipe()
    let output = Pipe()
    process.executableURL = binary
    process.standardInput = input
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    process.arguments = ["-AppleLanguages", "(\"\(Language.current)\")"]
    process.environment = ProcessInfo.processInfo.environment.merging(
      ["FOLIO_LANGUAGE": Language.current]) { _, chosen in chosen }
    try process.run()
    worker = process
    do {
      let request = FilePickerRequest(
        purpose: purpose, directory: directory, appearance: NSApp.appearance)
      try input.fileHandleForWriting.write(contentsOf: JSONEncoder().encode(request))
      try input.fileHandleForWriting.close()
    } catch {
      if process.isRunning { process.terminate() }
      throw error
    }
    let result = await Task.detached(priority: .userInitiated) {
      Result {
        let data = try output.fileHandleForReading.readToEnd()
        process.waitUntilExit()
        if process.terminationStatus == FilePickerRequest.folderExists {
          throw CocoaError(.fileWriteFileExists)
        }
        guard process.terminationStatus == 0 else { throw CocoaError(.fileReadUnknown) }
        return data
      }
    }.value
    guard requestID == id, !Task.isCancelled else { return nil }
    guard let data = try result.get(), !data.isEmpty else { return nil }
    return try Self.resolveSelection(data)
  }

  private func chooseInProcess(_ purpose: FileSelection, directory: URL?, id: UUID) async throws
    -> URL?
  {
    let panel = purpose.chooser(directory: directory)
    self.panel = panel
    let response = await withCheckedContinuation { continuation in
      panel.begin { continuation.resume(returning: $0) }
    }
    guard requestID == id, !Task.isCancelled, response == .OK else { return nil }
    return try panel.url.map(purpose.accept)
  }

  static func resolveSelection(_ data: Data) throws -> URL {
    var stale = false
    return try URL(
      resolvingBookmarkData: data, options: [.withoutUI],
      relativeTo: nil, bookmarkDataIsStale: &stale)
  }

  func cancel() {
    requestID = nil
    panel?.cancel(nil)
    panel = nil
    if let worker, worker.isRunning { worker.terminate() }
    worker = nil
  }
}
