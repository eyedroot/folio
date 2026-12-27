import AppKit
import FolioCore
import FolioEditor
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

private enum IncomingAttachment: Sendable {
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
    let suggested = (provider.suggestedName ?? L("Image")) as NSString
    let stem = (suggested.lastPathComponent as NSString).deletingPathExtension
    return .image(bytes, stem.isEmpty || stem.hasPrefix(".") ? L("Image") : stem)
  }

  func store(in vault: Vault, folder: String) throws -> String {
    switch self {
    case .file(let url):
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      return try vault.importAttachment(from: url, into: folder)
    case .image(let data, let stem):
      guard let image = CGImageSourceCreateWithData(data as CFData, nil),
        let identifier = CGImageSourceGetType(image),
        let ext = UTType(identifier as String)?.preferredFilenameExtension,
        NoteAttachment.imageTypes.contains(ext), CGImageSourceGetCount(image) > 0
      else { throw VaultError.io(L("This image format cannot be read.")) }
      return try vault.importAttachment(data: data, filename: stem + "." + ext, into: folder)
    }
  }
}

@MainActor struct AttachmentInsertion: Identifiable {
  private enum Destination {
    case text(field: Int?, selection: NSRange, command: NSRange?)
    case linkedImage(id: Int, original: String)
  }

  let id = UUID()
  let documentID: String
  private let revision: Int
  private let visual: VisualEditing?
  private let destination: Destination

  init?(_ model: Workspace, replacing command: NSRange? = nil) {
    guard let selection = model.visual?.controller.selection ?? model.editor.selection
    else { return nil }
    self.init(
      model,
      destination: .text(
        field: model.visual?.controller.currentID, selection: selection, command: command))
  }

  init?(_ model: Workspace, linkedImage block: VisualBlock) {
    guard block.canStoreRemoteImage, model.visual != nil else { return nil }
    self.init(model, destination: .linkedImage(id: block.id, original: block.original))
  }

  private init?(_ model: Workspace, destination: Destination) {
    guard let session = model.session, session.isOpen, !model.reading, !model.switching,
      model.current == session.path
    else { return nil }
    documentID = session.documentID
    revision = session.revision
    visual = model.visual
    self.destination = destination
  }

  func isCurrent(in model: Workspace) -> Bool {
    guard let session = model.session, session.documentID == documentID,
      !model.switching, !model.reading, visual === model.visual, model.current == session.path
    else { return false }
    switch destination {
    case .linkedImage(let id, let original):
      guard let visual, !visual.controller.isComposing else { return false }
      return visual.document.blocks.first(where: { $0.id == id })?.original == original
    case .text(let field, let selection, _):
      guard session.revision == revision else { return false }
      if let visual {
        return visual.controller.currentID == field && visual.controller.selection == selection
          && !visual.controller.isComposing
      }
      return model.editor.selection == selection && !model.editor.isComposing
    }
  }

  func insert(_ links: [String], in model: Workspace) -> Bool {
    guard !links.isEmpty, isCurrent(in: model) else { return false }
    switch destination {
    case .linkedImage(let id, _):
      guard links.count == 1, let visual else { return false }
      var replaced = false
      visual.edit(id, title: L("Save to Vault")) {
        replaced = $0.replaceRemoteImage(with: links[0])
      }
      return replaced
    case .text(_, _, let command):
      if links.count == 1 && !links[0].hasPrefix("![") {
        if let visual { visual.controller.insert(links[0]) } else { model.editor.insert(links[0]) }
      } else if let visual {
        return visual.pasteAttachmentBlocks(links, replacing: command)
      } else {
        model.editor.insertAttachmentBlocks(links, replacing: command)
      }
      return true
    }
  }

  func saveImage(_ url: URL, using loader: RemoteImageLoader, in model: Workspace) async throws {
    guard let session = model.session, isCurrent(in: model) else { throw CancellationError() }
    let image = try await loader.download(url)
    try Task.checkCancellation()
    guard isCurrent(in: model) else { throw CancellationError() }
    let link = try await Self.store(image, in: session.vault, folder: session.folder)
    guard !Task.isCancelled, insert([link], in: model) else {
      model.notice = L(
        "The document changed, so the attachment link was not inserted. The file is in your vault."
      )
      throw CancellationError()
    }
    model.showSuccess(L("Attachments added"), symbol: "paperclip")
  }

  @concurrent private static func store(
    _ image: (data: Data, filename: String), in vault: Vault, folder: String
  ) async throws -> String {
    try Task.checkCancellation()
    return try vault.importAttachment(data: image.data, filename: image.filename, into: folder)
  }
}

extension Workspace {
  func insertAttachments(_ request: AttachmentRequest) {
    switch request {
    case .paste(let providers):
      guard let insertion = AttachmentInsertion(self) else { return }
      Task { await importAttachments(providers, at: insertion) }
    case .insertImage(let range):
      imageInsertion = AttachmentInsertion(self, replacing: range)
    }
  }

  func chooseImageFile(at insertion: AttachmentInsertion) {
    guard imageInsertion?.id == insertion.id else { return }
    imageInsertion = nil
    Task {
      do {
        guard let url = try await chooseImage(), insertion.isCurrent(in: self) else { return }
        guard NoteAttachment.imageTypes.contains(url.pathExtension.lowercased()) else {
          notice = L("This image format cannot be read.")
          return
        }
        await importAttachments([NSItemProvider(object: url as NSURL)], at: insertion)
      } catch { notice = message(for: error) }
    }
  }

  private func importAttachments(_ providers: [NSItemProvider], at insertion: AttachmentInsertion)
    async
  {
    await acceptAttachments(providers, documentID: insertion.documentID) { [self] links in
      insertion.insert(links, in: self)
    }
  }

  func acceptAttachments(
    _ providers: [NSItemProvider], documentID: String, paste: (([String]) -> Bool)? = nil
  ) async {
    guard let session, session.isOpen, session.documentID == documentID, !switching else { return }
    let folder = session.folder
    let vault = session.vault
    var isCurrent: Bool {
      self.session === session && session.documentID == documentID && !switching
    }
    var links = [String]()
    for provider in providers {
      do {
        let item = try await IncomingAttachment.load(provider)
        guard isCurrent else { break }
        let link = try await Task.detached(priority: .userInitiated) {
          try item.store(in: vault, folder: folder)
        }.value
        links.append(link)
      } catch {
        notice = L("Could not attach the file.") + " " + message(for: error)
      }
      guard isCurrent else { break }
    }
    guard !links.isEmpty else { return }
    guard isCurrent, paste?(links) != false else {
      notice = L(
        "The document changed, so the attachment link was not inserted. The file is in your vault."
      )
      return
    }
    if paste == nil {
      if reading { setMode(.visual) }
      for link in links {
        if let visual {
          visual.insertBlock(link)
        } else if editor.text != nil {
          editor.commitComposition()
          editor.insert(link)
        } else {
          let nl = session.text.contains("\r\n") ? "\r\n" : "\n"
          session.edit(session.text + nl + nl + link)
        }
      }
    }
    if links.count == providers.count {
      showSuccess(L("Attachments added"), symbol: "paperclip")
    }
  }
}
