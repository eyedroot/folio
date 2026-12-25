import AppKit
import CryptoKit
import Darwin
import FolioStrings

enum DiagramError: LocalizedError, Equatable, Codable {
  case syntax(line: Int, column: Int)
  case limit, timeout, unavailable

  var errorDescription: String? {
    switch self {
    case .syntax(let line, let column):
      let location =
        line > 0 ? L("Line \(line)") + (column > 0 ? (" " + L("column \(column)")) : "") + " " : ""
      return location + L("Check the Mermaid syntax.")
    case .limit: return L("The diagram is too large. Try splitting it into several blocks.")
    case .timeout: return L("The diagram takes too long to draw.")
    case .unavailable: return L("Could not load the diagram.")
    }
  }
}

@MainActor final class MermaidRenderer {
  static let shared = MermaidRenderer()

  private struct Key: Hashable {
    let digest: SHA256.Digest
    let dark: Bool
  }

  private struct Request {
    let id: UUID
    let source: String
    let dark: Bool
    let key: Key
    let continuation: CheckedContinuation<Data, Error>
  }

  private final class Session: Sendable {
    let process: Process
    let socket: FileHandle
    let fd: Int32
    let queue = DispatchQueue(label: "Folio.Mermaid.transport")

    init() throws {
      var sockets: [Int32] = [0, 0]
      guard socketpair(AF_UNIX, SOCK_STREAM, 0, &sockets) == 0 else {
        throw DiagramError.unavailable
      }
      let parent = FileHandle(fileDescriptor: sockets[0], closeOnDealloc: true)
      let child = FileHandle(fileDescriptor: sockets[1], closeOnDealloc: true)
      var noSigPipe: Int32 = 1
      for socket in sockets {
        guard fcntl(socket, F_SETFD, FD_CLOEXEC) == 0,
          setsockopt(
            socket, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size)) == 0
        else { throw DiagramError.unavailable }
      }
      let process = Process()
      let host = Bundle(for: MermaidRenderer.self).bundleURL
      if host.pathExtension == "xctest" {
        process.executableURL = host.deletingLastPathComponent().appendingPathComponent("Folio")
      } else {
        process.executableURL = Bundle.main.executableURL
      }
      process.arguments = ["--mermaid-worker"]
      process.standardInput = child
      process.standardOutput = child
      process.standardError = FileHandle.nullDevice
      do { try process.run() } catch {
        try? parent.close()
        try? child.close()
        throw DiagramError.unavailable
      }
      try? child.close()
      self.process = process
      self.socket = parent
      self.fd = sockets[0]
    }

    func stop(force: Bool) {
      // Shutdown wakes a blocked read before the descriptor is closed.
      _ = shutdown(fd, SHUT_RDWR)
      if force && process.isRunning { process.terminate() }
    }
  }

  private let cacheLimit = 3 * 1024 * 1024
  private var cache: [Key: Data] = [:]
  private var cacheOrder: [Key] = []
  private var cacheSize = 0
  private var requests: [Request] = []
  private var session: Session?
  private var timer: Task<Void, Never>?

  var workerPID: Int32? { session?.process.processIdentifier }

  func render(_ source: String, dark: Bool) async throws -> Data {
    try Task.checkCancellation()
    guard source.utf16.count <= 50_000 else { throw DiagramError.limit }
    // Reading includes the newline before the closing fence. The visual editor keeps it separately.
    var body = source[...]
    while body.last?.isNewline == true { body.removeLast() }
    let key = Key(digest: SHA256.hash(data: Data(body.utf8)), dark: dark)
    let id = UUID()
    let pdf = try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation {
        (continuation: CheckedContinuation<Data, Error>) in
        if let cached = cache[key] {
          continuation.resume(returning: cached)
          return
        }
        requests.append(
          Request(id: id, source: source, dark: dark, key: key, continuation: continuation))
        if requests.count == 1 { start() }
      }
    } onCancel: {
      Task { @MainActor [weak self] in self?.cancel(id) }
    }
    try Task.checkCancellation()
    return pdf
  }

  func clear() {
    timer?.cancel()
    stop(force: true)
    for request in requests { request.continuation.resume(throwing: CancellationError()) }
    requests.removeAll()
    cache.removeAll()
    cacheOrder.removeAll()
    cacheSize = 0
  }

  private func cancel(_ id: UUID) {
    guard let index = requests.firstIndex(where: { $0.id == id }) else { return }
    if index == 0 {
      finish(id, .failure(CancellationError()), reset: true)
    } else {
      requests.remove(at: index).continuation.resume(throwing: CancellationError())
    }
  }

  private func start() {
    guard let request = requests.first else { return }
    timer?.cancel()
    do {
      if session == nil { session = try Session() }
      guard let session else { throw DiagramError.unavailable }
      let bytes = try JSONEncoder().encode(
        MermaidRequest(source: request.source, dark: request.dark))
      let id = request.id
      timer = Task { [weak self] in
        do { try await Task.sleep(for: .seconds(8)) } catch { return }
        self?.finish(id, .failure(DiagramError.timeout), reset: true)
      }
      session.queue.async { [weak self, session] in
        let fd = session.fd
        let response: MermaidResponse? =
          MermaidTransport.writeFrame(bytes, to: fd)
          ? MermaidTransport.readFrame(fd).flatMap {
            try? JSONDecoder().decode(MermaidResponse.self, from: $0)
          }
          : nil
        Task { @MainActor [weak self] in
          guard let self, self.session === session else { return }
          guard let response else {
            self.finish(id, .failure(DiagramError.unavailable), reset: true)
            return
          }
          switch response {
          case .rendered(let pdf): self.finish(id, .success(pdf))
          case .failed(let error): self.finish(id, .failure(error))
          }
        }
      }
    } catch {
      finish(request.id, .failure(DiagramError.unavailable), reset: true)
    }
  }

  private func finish(_ id: UUID, _ result: Result<Data, Error>, reset: Bool = false) {
    guard requests.first?.id == id else { return }
    timer?.cancel()
    if reset { stop(force: true) }
    let item = requests.removeFirst()
    if case .success(let pdf) = result, pdf.count <= cacheLimit {
      while cacheSize + pdf.count > cacheLimit || cacheOrder.count >= 24,
        let oldest = cacheOrder.first
      {
        cacheOrder.removeFirst()
        cacheSize -= cache.removeValue(forKey: oldest)?.count ?? 0
      }
      cache[item.key] = pdf
      cacheOrder.append(item.key)
      cacheSize += pdf.count
    }
    item.continuation.resume(with: result)
    while let next = requests.first, let cached = cache[next.key] {
      requests.removeFirst().continuation.resume(returning: cached)
    }
    if requests.isEmpty {
      timer = Task { [weak self] in
        do { try await Task.sleep(for: .seconds(2)) } catch { return }
        self?.stop(force: false)
      }
    } else {
      start()
    }
  }

  private func stop(force: Bool) {
    session?.stop(force: force)
    session = nil
  }
}
