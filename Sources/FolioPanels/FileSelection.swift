import AppKit
import FolioStrings
import UniformTypeIdentifiers

public enum FileSelection: String, Codable, Sendable {
  case vault, note, parentFolder, attachment

  @MainActor public func panel(directory: URL? = nil) -> NSOpenPanel {
    let panel = NSOpenPanel()
    panel.directoryURL = directory
    switch self {
    case .vault:
      panel.canChooseDirectories = true
      panel.canChooseFiles = false
      panel.canCreateDirectories = true
      panel.prompt = L("Open Vault")
      panel.message = L(
        "Choose a folder of Markdown notes. Obsidian vaults in iCloud Drive open as they are.")
    case .note:
      panel.allowedContentTypes = [
        UTType(filenameExtension: "md") ?? .plainText,
        UTType(filenameExtension: "xlsx") ?? .spreadsheet, .html,
      ]
    case .parentFolder:
      panel.canChooseDirectories = true
      panel.canChooseFiles = false
    case .attachment:
      panel.title = L("Choose Attachments")
      panel.prompt = L("Copy and Insert Link")
      panel.message = L(
        "Files from outside are copied next to the note. Files in the vault are linked where they are."
      )
    }
    return panel
  }
}

public struct FilePickerRequest: Codable, Sendable {
  public let purpose: FileSelection
  public let directory: URL?

  public init(purpose: FileSelection, directory: URL?) {
    self.purpose = purpose
    self.directory = directory
  }
}
