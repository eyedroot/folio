import FolioCore
import ImageIO
import SwiftUI

actor NoteThumbnailLoader {
  static let shared = NoteThumbnailLoader()
  private let cache = NSCache<NSString, CGImage>()

  init() {
    cache.countLimit = 128
    cache.totalCostLimit = 8 * 1024 * 1024
  }

  func image(name: String, source: String, vault: Vault, attachments: AttachmentLookup) -> CGImage?
  {
    guard !Task.isCancelled else { return nil }
    let folder = (source as NSString).deletingLastPathComponent
    let candidates =
      (folder.isEmpty ? [""] : [folder, ""]).compactMap {
        NoteResolver.relativePath(name, in: $0)
      } + [attachments.uniquePath(named: name)].compactMap { $0 }
    for path in candidates {
      guard !Task.isCancelled, let url = try? vault.validateAttachmentPath(path),
        let properties = try? url.resourceValues(forKeys: [
          .isRegularFileKey, .contentModificationDateKey, .fileSizeKey,
        ]),
        properties.isRegularFile == true
      else { continue }
      let key =
        "\(url.path)|\(properties.contentModificationDate?.timeIntervalSinceReferenceDate ?? 0)|\(properties.fileSize ?? 0)"
        as NSString
      if let found = cache.object(forKey: key) { return found }
      guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { continue }
      let options: [CFString: Any] = [
        kCGImageSourceThumbnailMaxPixelSize: 160,
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceShouldCacheImmediately: true,
      ]
      guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
        !Task.isCancelled
      else { return nil }
      cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
      return image
    }
    return nil
  }
}

struct NoteThumbnail: View {
  let vault: Vault
  let attachments: AttachmentLookup
  let name: String
  let source: String
  let modified: Date
  @State private var result: (id: ID, image: CGImage?)?

  private struct Request: Equatable {
    let id: ID
    let scan: UUID
  }

  private struct ID: Equatable {
    let vault: URL
    let name: String
    let source: String
    let modified: Date
  }

  var body: some View {
    let id = ID(vault: vault.root, name: name, source: source, modified: modified)
    ZStack {
      if result?.id == id, let image = result?.image {
        Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fill)
          .accessibilityLabel((name as NSString).lastPathComponent)
          .frame(width: 46, height: 46)
          .clipShape(RoundedRectangle(cornerRadius: 6))
          .overlay {
            RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.22), lineWidth: 1)
          }
      } else if result?.id != id {
        Color.clear.frame(width: 46, height: 46)
      }
    }
    .task(id: Request(id: id, scan: attachments.scanID)) {
      let image = await NoteThumbnailLoader.shared.image(
        name: name, source: source, vault: vault, attachments: attachments)
      if !Task.isCancelled { result = (id, image) }
    }
  }
}
