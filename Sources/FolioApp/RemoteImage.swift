import AppKit
import Darwin
import FolioCore
import FolioStrings
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

enum RemoteImageError: Error, Equatable {
  case blocked, invalidResponse, tooLarge, invalidImage
}

func imageSaveMessage(for error: Error) -> String {
  if case RemoteImageError.tooLarge = error { return L("Images must be 12 MiB or smaller.") }
  if error is VaultError { return message(for: error) }
  return L("Could not save the image. Check the address or try again.")
}

struct RemoteImageLoader: Sendable {
  static let byteLimit = 12 * 1024 * 1024
  let protocolClasses: [AnyClass]?
  let allowsHost: @Sendable (String) -> Bool

  init(
    protocolClasses: [AnyClass]? = nil,
    allowsHost: @escaping @Sendable (String) -> Bool = RemoteImageLoader.publicHost
  ) {
    self.protocolClasses = protocolClasses
    self.allowsHost = allowsHost
  }

  @concurrent func load(_ url: URL) async throws -> CGImage {
    let data = try await fetch(url)
    return try decoded(data).image
  }

  @concurrent func download(_ url: URL) async throws -> (data: Data, filename: String) {
    let data = try await fetch(url)
    let type = try decoded(data).type
    guard let ext = type.preferredFilenameExtension?.lowercased(),
      NoteAttachment.imageTypes.contains(ext)
    else { throw RemoteImageError.invalidImage }
    let component = url.lastPathComponent.precomposedStringWithCanonicalMapping
    let stem = (component as NSString).deletingPathExtension
    let safe =
      !stem.isEmpty && !stem.hasPrefix(".") && stem.utf8.count <= 180
      && !stem.contains("/") && !stem.contains("\\") && !stem.contains(":")
      && stem.rangeOfCharacter(from: .controlCharacters) == nil
    return (data, (safe ? stem : "Image") + "." + ext)
  }

  private func decoded(_ data: Data) throws -> (image: CGImage, type: UTType) {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let identifier = CGImageSourceGetType(source) as String?,
      let imageType = UTType(identifier), imageType.conforms(to: .image),
      !imageType.conforms(to: .svg),
      let image = CGImageSourceCreateThumbnailAtIndex(
        source, 0,
        [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceCreateThumbnailWithTransform: true,
          kCGImageSourceThumbnailMaxPixelSize: 2200,
        ] as CFDictionary)
    else { throw RemoteImageError.invalidImage }
    return (image, imageType)
  }

  @concurrent private func fetch(_ url: URL) async throws -> Data {
    guard url.scheme?.lowercased() == "https", let host = url.host, url.user == nil,
      url.password == nil, allowsHost(host)
    else {
      throw RemoteImageError.blocked
    }
    try Task.checkCancellation()
    let configuration = URLSessionConfiguration.ephemeral
    if let protocolClasses { configuration.protocolClasses = protocolClasses }
    configuration.httpCookieStorage = nil
    configuration.httpShouldSetCookies = false
    configuration.urlCredentialStorage = nil
    configuration.urlCache = nil
    configuration.httpAdditionalHeaders = nil
    configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
    configuration.timeoutIntervalForRequest = 15
    configuration.timeoutIntervalForResource = 30
    let delegate = RedirectValidator(allowsHost: allowsHost)
    let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    var request = URLRequest(url: url)
    request.httpShouldHandleCookies = false
    let (bytes, response) = try await session.bytes(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
      let type = http.mimeType?.lowercased(), type.hasPrefix("image/"), type != "image/svg+xml"
    else { throw RemoteImageError.invalidResponse }
    guard response.expectedContentLength <= Self.byteLimit else { throw RemoteImageError.tooLarge }
    var data = Data()
    for try await byte in bytes {
      try Task.checkCancellation()
      guard data.count < Self.byteLimit else { throw RemoteImageError.tooLarge }
      data.append(byte)
    }
    try Task.checkCancellation()
    return data
  }

  static func publicHost(_ host: String) -> Bool {
    let name = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
    guard !name.isEmpty, name != "localhost", !name.hasSuffix(".localhost"),
      !name.hasSuffix(".local")
    else { return false }
    var hints = addrinfo(
      ai_flags: 0, ai_family: AF_UNSPEC, ai_socktype: SOCK_STREAM,
      ai_protocol: 0, ai_addrlen: 0, ai_canonname: nil, ai_addr: nil, ai_next: nil)
    var list: UnsafeMutablePointer<addrinfo>?
    guard getaddrinfo(name, nil, &hints, &list) == 0, let first = list else { return false }
    defer { freeaddrinfo(first) }
    var entry: UnsafeMutablePointer<addrinfo>? = first
    while let current = entry {
      let address = current.pointee.ai_addr!
      if address.pointee.sa_family == sa_family_t(AF_INET) {
        let ip = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
          UInt32(bigEndian: $0.pointee.sin_addr.s_addr)
        }
        let a = ip >> 24
        let b = (ip >> 16) & 255
        if a == 0 || a == 10 || a == 127 || a >= 224 || (a == 169 && b == 254)
          || (a == 172 && (16...31).contains(b)) || (a == 192 && b == 168)
          || (a == 100 && (64...127).contains(b)) || (a == 198 && (18...19).contains(b))
        {
          return false
        }
      } else if address.pointee.sa_family == sa_family_t(AF_INET6) {
        let firstByte = address.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) {
          $0.pointee.sin6_addr.__u6_addr.__u6_addr8.0
        }
        if firstByte & 0xe0 != 0x20 { return false }
      } else {
        return false
      }
      entry = current.pointee.ai_next
    }
    return true
  }
}

private final class RedirectValidator: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
  let allowsHost: @Sendable (String) -> Bool
  init(allowsHost: @escaping @Sendable (String) -> Bool) { self.allowsHost = allowsHost }

  func urlSession(
    _ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
    completionHandler:
      @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
  ) {
    completionHandler(
      challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust
        ? .performDefaultHandling : .cancelAuthenticationChallenge, nil)
  }

  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    guard let url = request.url, url.scheme?.lowercased() == "https", url.user == nil,
      url.password == nil, let host = url.host, allowsHost(host)
    else {
      completionHandler(nil)
      return
    }
    var clean = request
    clean.setValue(nil, forHTTPHeaderField: "Referer")
    clean.setValue(nil, forHTTPHeaderField: "Authorization")
    clean.setValue(nil, forHTTPHeaderField: "Cookie")
    completionHandler(clean)
  }
}

private struct RemoteImageLoaderKey: EnvironmentKey {
  static let defaultValue = RemoteImageLoader()
}

extension EnvironmentValues {
  var remoteImageLoader: RemoteImageLoader {
    get { self[RemoteImageLoaderKey.self] }
    set { self[RemoteImageLoaderKey.self] = newValue }
  }
}

struct RemoteImageView: View {
  let url: URL
  let enabled: Bool
  let width: CGFloat?
  let maxWidth: CGFloat
  var saveToVault: (@MainActor (URL, RemoteImageLoader) async -> Void)? = nil
  @Environment(\.remoteImageLoader) private var loader
  @State private var image: CGImage?
  @State private var failed = false
  @State private var attempt = 0
  @State private var saving = false

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      sourceHeader
      if let image, enabled {
        Image(decorative: image, scale: 1)
          .resizable().scaledToFit()
          .frame(maxWidth: .infinity, maxHeight: width == nil ? 320 : nil)
          .clipShape(RoundedRectangle(cornerRadius: 8))
      } else if !enabled {
        Text(L("External images are turned off"))
          .interfaceFont(.callout).foregroundStyle(.secondary).padding(14)
          .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
      } else if failed {
        HStack {
          Text(L("Image could not be loaded"))
          Button(L("Retry")) { attempt += 1 }.buttonStyle(.link)
        }.interfaceFont(.callout).foregroundStyle(.secondary).padding(14)
          .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
      } else {
        ProgressView().controlSize(.small).padding(14)
      }
    }
    .frame(maxWidth: displayWidth, alignment: .leading)
    .task(id: LoadID(url: url, enabled: enabled, attempt: attempt)) {
      image = nil
      failed = false
      guard enabled else { return }
      do {
        let loaded = try await loader.load(url)
        try Task.checkCancellation()
        image = loaded
      } catch is CancellationError {
        return
      } catch {
        if !Task.isCancelled { failed = true }
      }
    }
  }

  private var sourceHeader: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 7) {
        Image(systemName: "globe")
        Text(L("External image")).fixedSize()
        Text(url.host ?? "").lineLimit(1).truncationMode(.middle)
          .frame(minWidth: 44, idealWidth: 64, alignment: .leading).layoutPriority(-1)
        actions
      }
      .buttonStyle(.link).labelStyle(.titleOnly).padding(.trailing, 40)
      HStack(spacing: 10) {
        Image(systemName: "globe").help(url.host ?? "")
        actions
      }
      .buttonStyle(.link).labelStyle(.iconOnly).padding(.trailing, 40)
      if saving {
        ProgressView(L("Downloading image…")).labelsHidden().controlSize(.small)
      } else {
        Menu {
          Text(url.host ?? "")
          actions
        } label: {
          Image(systemName: "globe").frame(width: 22, height: 20).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .help(url.host ?? "").accessibilityLabel(L("External image"))
      }
    }.interfaceFont(.caption).foregroundStyle(.secondary)
  }

  @ViewBuilder private var actions: some View {
    Button {
      NSWorkspace.shared.open(url)
    } label: {
      Label(L("Open"), systemImage: "arrow.up.right.square").hitTarget(3)
    }
    .fixedSize().help(L("Open")).accessibilityLabel(L("Open"))
    if let saveToVault {
      if saving {
        ProgressView(L("Downloading image…")).labelsHidden().controlSize(.small)
      } else {
        Button {
          guard !saving else { return }
          saving = true
          Task {
            await saveToVault(url, loader)
            saving = false
          }
        } label: {
          Label(L("Save to Vault"), systemImage: "arrow.down.circle").hitTarget(3)
        }
        .fixedSize().help(L("Save to Vault")).accessibilityLabel(L("Save to Vault"))
        .accessibilityIdentifier("save-linked-image")
      }
    }
  }

  private var displayWidth: CGFloat {
    if let width { return width }
    guard let image, enabled, image.height > 0 else { return maxWidth }
    return min(maxWidth, 320 * CGFloat(image.width) / CGFloat(image.height))
  }

  private struct LoadID: Equatable {
    let url: URL
    let enabled: Bool
    let attempt: Int
  }
}
