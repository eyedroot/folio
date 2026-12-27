import AppKit
import FolioCore
import FolioStrings
import UniformTypeIdentifiers

package enum AttachmentRequest {
  case paste([NSItemProvider])
  case insertImage(replacing: NSRange)
}

@MainActor enum AttachmentPasteboard {
  private static let imageTypes: [NSPasteboard.PasteboardType] = {
    let identifiers = Set(
      NoteAttachment.imageTypes.compactMap {
        UTType(filenameExtension: $0)?.identifier
      })
    return [.png]
      + identifiers.sorted().compactMap {
        $0 == UTType.png.identifier || $0 == UTType.tiff.identifier ? nil : .init($0)
      } + [.tiff]
  }()

  static let types: [NSPasteboard.PasteboardType] = [.fileURL, .URL] + imageTypes

  static func text(from pasteboard: NSPasteboard) -> String? {
    pasteboard.string(forType: .string) ?? pasteboard.string(forType: .URL)
  }

  static func accept(
    _ pasteboard: NSPasteboard, using handler: ((AttachmentRequest) -> Void)?
  ) -> Bool {
    guard let handler, let items = pasteboard.pasteboardItems else { return false }
    let providers = items.compactMap { item -> NSItemProvider? in
      if let value = item.string(forType: .fileURL) ?? item.string(forType: .URL),
        let url = URL(string: value), url.isFileURL,
        (url.host ?? "").isEmpty || url.host == "localhost"
      {
        return NSItemProvider(object: url as NSURL)
      }
      if let type = item.availableType(from: imageTypes), let data = item.data(forType: type) {
        let provider = NSItemProvider(item: data as NSData, typeIdentifier: type.rawValue)
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyyMMddHHmmss"
        provider.suggestedName = L("Image") + " " + stamp.string(from: Date())
        return provider
      }
      // Raycast can supply only a temporary path. Other text that names a file stays text.
      guard let path = item.string(forType: .string), path.hasPrefix("/"),
        !path.contains(where: \.isNewline)
      else { return nil }
      let url = URL(filePath: path, directoryHint: .notDirectory)
      guard
        url.deletingLastPathComponent().path.hasSuffix(
          "/Library/Application Support/com.raycast.macos/clipboard"),
        url.lastPathComponent.hasPrefix("file-")
      else { return nil }
      return NSItemProvider(object: url as NSURL)
    }
    guard !providers.isEmpty else { return false }
    handler(.paste(providers))
    return true
  }
}
