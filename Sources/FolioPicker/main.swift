import AppKit
import Darwin
import FolioPanels

private func isPipe(_ descriptor: Int32) -> Bool {
  var info = stat()
  return fstat(descriptor, &info) == 0 && (info.st_mode & S_IFMT) == S_IFIFO
}

@MainActor
func run() -> Never {
  guard isPipe(STDIN_FILENO), isPipe(STDOUT_FILENO), getppid() > 1 else { exit(1) }
  let parent = getppid()
  let parentExit = DispatchSource.makeProcessSource(
    identifier: parent, eventMask: .exit, queue: .main)
  parentExit.setEventHandler { exit(0) }
  parentExit.resume()
  guard getppid() == parent,
    let input = try? FileHandle.standardInput.readToEnd(),
    let request = try? JSONDecoder().decode(FilePickerRequest.self, from: input)
  else { exit(1) }
  let app = NSApplication.shared
  app.setActivationPolicy(.accessory)
  app.appearance = request.appearance
  app.finishLaunching()
  let panel = request.purpose.chooser(directory: request.directory)
  app.activate(ignoringOtherApps: true)
  let response = withExtendedLifetime(parentExit) { panel.runModal() }
  guard response == .OK, let chosen = panel.url else { exit(0) }
  do {
    let url = try request.purpose.accept(chosen)
    // The parent creates a persistent bookmark only when it opens a vault.
    let bookmark = try url.bookmarkData(
      options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    try FileHandle.standardOutput.write(contentsOf: bookmark)
    exit(0)
  } catch CocoaError.fileWriteFileExists {
    exit(FilePickerRequest.folderExists)
  } catch { exit(1) }
}

run()
