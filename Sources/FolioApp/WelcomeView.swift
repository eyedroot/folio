import AppKit
import FolioCore
import FolioStrings
import SwiftUI
import UniformTypeIdentifiers

struct WelcomeView: View {
  let model: Workspace
  @State private var drop: WelcomeDrop?

  var body: some View {
    ZStack(alignment: .topTrailing) {
      Color(nsColor: .windowBackgroundColor)
      VStack(spacing: 0) {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 128, height: 128)
        Text("Folio").font(.system(size: 34, weight: .bold, design: .rounded)).padding(.top, 10)
        if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
          as? String, !version.isEmpty
        {
          Text(L("Version \(version)"))
            .interfaceFont(12).foregroundStyle(.secondary).padding(.top, 4)
        }
        VStack(spacing: 12) {
          Button {
            model.chooseNewVault()
          } label: {
            Label(L("New Vault…"), systemImage: "plus").frame(width: 220, height: 30)
          }.buttonStyle(.borderedProminent)
          Button {
            model.chooseVault()
          } label: {
            Label(L("Open Vault…"), systemImage: "folder").frame(width: 220, height: 30)
          }.buttonStyle(.bordered)
          Button(L("Open Example")) { Task { await model.openExample() } }
            .buttonStyle(.link).foregroundStyle(model.preferences.tint).padding(.top, 10)
        }.controlSize(.large).padding(.top, 28).disabled(model.switching)
      }
      .padding(.bottom, 36)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      ToolButton("gearshape", model.preferences.help(.preferences)) { model.openSettings() }
        .toolbarGlass().padding(18)
      if let drop {
        RoundedRectangle(cornerRadius: 14)
          .strokeBorder(model.preferences.tint, lineWidth: 2)
          .padding(8).allowsHitTesting(false)
        VStack(spacing: 12) {
          Image(systemName: drop.symbol).font(.system(size: 38, weight: .light))
          Text(drop.label(preferences: model.preferences)).interfaceFont(.headline)
        }
        .foregroundStyle(model.preferences.tint)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .padding(10).allowsHitTesting(false)
      }
    }
    .contentShape(Rectangle())
    .onDrop(
      of: [UTType.fileURL],
      delegate: WelcomeDropDelegate(model: model, drop: $drop))
  }
}

enum WelcomeDrop: Equatable {
  case vault(URL)
  case note(URL)

  var symbol: String {
    switch self {
    case .vault: "folder"
    case .note(let url): url.lastPathComponent.documentSymbol
    }
  }

  @MainActor func label(preferences: Preferences) -> String {
    switch self {
    case .vault: L("Drop to Open Vault")
    case .note(let url):
      if preferences.opensExternally(url.lastPathComponent) {
        L("Open in Default App")
      } else if url.pathExtension.lowercased() == "md" {
        L("Drop to Open Note")
      } else {
        L("Open in Folio")
      }
    }
  }

  static func classify(_ url: URL) -> Self? {
    guard url.isFileURL, !url.lastPathComponent.hasPrefix(".") else { return nil }
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    guard
      let values = try? url.resourceValues(forKeys: [
        .isDirectoryKey, .isRegularFileKey, .isPackageKey,
      ]),
      values.isPackage != true
    else { return nil }
    if values.isDirectory == true { return .vault(url) }
    if values.isRegularFile == true, url.lastPathComponent.vaultFileKind != nil {
      return .note(url)
    }
    return nil
  }

  @MainActor static func preview(_ pasteboard: NSPasteboard) -> Self? {
    guard
      let urls = pasteboard.readObjects(
        forClasses: [NSURL.self],
        options: [.urlReadingFileURLsOnly: true]) as? [URL], urls.count == 1
    else { return nil }
    return classify(urls[0])
  }

  @MainActor static func load(_ provider: NSItemProvider) async -> Self? {
    guard provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) else { return nil }
    let bytes: Data? = await withCheckedContinuation { continuation in
      _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
        continuation.resume(returning: data)
      }
    }
    guard let bytes, let url = URL(dataRepresentation: bytes, relativeTo: nil) else { return nil }
    return classify(url)
  }

  @MainActor func open(in model: Workspace) async {
    guard model.session == nil, !model.switching else { return }
    switch self {
    case .vault(let url): await model.connect(url)
    case .note(let url): await model.chooseContainingVault(for: url)
    }
  }
}

private struct WelcomeDropDelegate: DropDelegate {
  let model: Workspace
  @Binding var drop: WelcomeDrop?
  func validateDrop(info: DropInfo) -> Bool {
    !model.switching && model.session == nil && info.hasItemsConforming(to: [UTType.fileURL])
      && WelcomeDrop.preview(NSPasteboard(name: .drag)) != nil
  }

  func dropEntered(info: DropInfo) {
    // SwiftUI may withhold item providers until performDrop. Finder already supplies the drag URL.
    drop = WelcomeDrop.preview(NSPasteboard(name: .drag))
  }

  func dropExited(info: DropInfo) { drop = nil }

  func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .copy) }

  func performDrop(info: DropInfo) -> Bool {
    drop = nil
    let providers = info.itemProviders(for: [UTType.fileURL])
    guard providers.count == 1, let provider = providers.first else { return false }
    Task { @MainActor in
      if let candidate = await WelcomeDrop.load(provider) { await candidate.open(in: model) }
    }
    return true
  }
}
