import AppKit
import FolioCore
import FolioStrings
import UniformTypeIdentifiers

public enum FileSelection: String, Codable, Sendable {
  case vault, newVault, note, parentFolder, attachment, image

  @MainActor public func chooser(directory: URL? = nil) -> NSSavePanel {
    guard self == .newVault else { return panel(directory: directory) }
    let panel = NSSavePanel()
    panel.directoryURL = directory ?? .documentsDirectory
    panel.canCreateDirectories = true
    panel.showsTagField = false
    panel.nameFieldStringValue = L("My Notes")
    panel.prompt = L("Create Vault")
    panel.message = L("Choose a name and a location for the new vault.")
    return panel
  }

  /// Makes the folder of a new vault. The panel offers to replace an existing one, which this
  /// refuses with `CocoaError.fileWriteFileExists`.
  public func accept(_ url: URL) throws -> URL {
    guard self == .newVault else { return url }
    // FileManager would write the name in decomposed form.
    let path =
      url.deletingLastPathComponent().path + "/"
      + url.lastPathComponent.precomposedStringWithCanonicalMapping
    guard mkdir(path, S_IRWXU) == 0 else {
      throw errno == EEXIST
        ? CocoaError(.fileWriteFileExists) : POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
    return URL(filePath: path, directoryHint: .isDirectory)
  }

  @MainActor public func panel(directory: URL? = nil) -> NSOpenPanel {
    func contentTypes(for extensions: [String]) -> [UTType] {
      var seen = Set<UTType>()
      return extensions.compactMap {
        guard let type = UTType(filenameExtension: $0), seen.insert(type).inserted else {
          return nil
        }
        return type
      }
    }
    let panel = NSOpenPanel()
    panel.directoryURL = directory
    switch self {
    case .vault:
      panel.canChooseDirectories = true
      panel.canChooseFiles = false
      panel.canCreateDirectories = true
      panel.prompt = L("Open Vault")
    case .newVault: break
    case .note:
      panel.allowedContentTypes = contentTypes(for: VaultFileKind.allCases.flatMap(\.extensions))
    case .parentFolder:
      panel.canChooseDirectories = true
      panel.canChooseFiles = false
    case .attachment, .image:
      if self == .image {
        panel.allowedContentTypes = contentTypes(for: NoteAttachment.imageTypes.sorted())
      }
      panel.title = self == .image ? L("Insert Image") : L("Choose Attachments")
      panel.prompt = self == .image ? L("Insert") : L("Copy and Insert Link")
      panel.message = L(
        "External files are copied into the vault. Files in the vault are linked where they are."
      )
    }
    return panel
  }
}

public struct FilePickerRequest: Codable, Sendable {
  /// Exit code of the helper when the folder of a new vault already exists.
  public static let folderExists: Int32 = 17
  public let purpose: FileSelection
  public let directory: URL?
  private let appearanceName: String?

  public init(purpose: FileSelection, directory: URL?, appearance: NSAppearance? = nil) {
    self.purpose = purpose
    self.directory = directory
    appearanceName = appearance?.name.rawValue
  }

  public var appearance: NSAppearance? {
    appearanceName.flatMap { NSAppearance(named: NSAppearance.Name($0)) }
  }
}
