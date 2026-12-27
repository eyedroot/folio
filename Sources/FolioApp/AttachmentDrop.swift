import AppKit
import FolioCore
import FolioStrings
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

struct AttachmentDrop: ViewModifier {
  let model: Workspace
  let documentID: String
  @State private var targeted = false

  func body(content: Content) -> some View {
    content
      .contentShape(Rectangle())
      .onDrop(of: [UTType.fileURL, .image], isTargeted: $targeted) { providers in
        guard !providers.isEmpty, !model.switching, model.session?.documentID == documentID else {
          return false
        }
        Task { @MainActor in await model.acceptAttachments(providers, documentID: documentID) }
        return true
      }
      .overlay {
        if targeted {
          RoundedRectangle(cornerRadius: 14)
            .fill(model.preferences.tint.opacity(0.06))
            .strokeBorder(model.preferences.tint, lineWidth: 2)
            .padding(8).allowsHitTesting(false)
        }
      }
  }
}

private enum DroppedAttachment: Sendable {
  case file(URL)
  case image(Data, String)

  @MainActor static func load(_ provider: NSItemProvider) async throws -> Self {
    let isFile = provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
    let type = isFile ? UTType.fileURL : .image
    let bytes: Data = try await withCheckedThrowingContinuation { completion in
      _ = provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, error in
        if let data {
          completion.resume(returning: data)
        } else {
          completion.resume(throwing: error ?? VaultError.invalidPath)
        }
      }
    }
    if isFile {
      guard let url = URL(dataRepresentation: bytes, relativeTo: nil), url.isFileURL else {
        throw VaultError.invalidPath
      }
      return .file(url)
    }
    guard let image = CGImageSourceCreateWithData(bytes as CFData, nil),
      let identifier = CGImageSourceGetType(image),
      let ext = UTType(identifier as String)?.preferredFilenameExtension,
      NoteAttachment.imageTypes.contains(ext), CGImageSourceGetCount(image) > 0
    else { throw VaultError.io(L("This image format cannot be read.")) }
    let suggested = (provider.suggestedName ?? L("Image")) as NSString
    let stem = (suggested.lastPathComponent as NSString).deletingPathExtension
    return .image(bytes, (stem.isEmpty || stem.hasPrefix(".") ? L("Image") : stem) + "." + ext)
  }

  func store(in vault: Vault, folder: String) throws -> String {
    switch self {
    case .file(let url):
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      return try vault.importAttachment(from: url, into: folder)
    case .image(let data, let name):
      return try vault.importAttachment(data: data, filename: name, into: folder)
    }
  }
}

extension Workspace {
  func acceptAttachments(_ providers: [NSItemProvider], documentID: String) async {
    guard let session, session.isOpen, session.documentID == documentID, !switching else { return }
    let folder = session.folder
    let vault = session.vault
    var added = 0
    for provider in providers {
      do {
        let item = try await DroppedAttachment.load(provider)
        guard self.session === session, session.documentID == documentID, !switching else { return }
        let link = try await Task.detached(priority: .userInitiated) {
          try item.store(in: vault, folder: folder)
        }.value
        guard self.session === session, session.documentID == documentID, !switching else {
          notice = L(
            "The document changed, so the attachment link was not inserted. The file is in your vault."
          )
          return
        }
        if reading { setMode(.visual) }
        if let visual {
          visual.insertBlock(link)
        } else if editor.text != nil {
          editor.commitComposition()
          editor.insert(link)
        } else {
          let nl = session.text.contains("\r\n") ? "\r\n" : "\n"
          session.edit(session.text + nl + nl + link)
        }
        added += 1
      } catch {
        notice = L("Could not attach the file.") + " " + message(for: error)
      }
    }
    if added > 0, added == providers.count {
      showSuccess(L("Attachments added"), symbol: "paperclip")
    }
  }
}
