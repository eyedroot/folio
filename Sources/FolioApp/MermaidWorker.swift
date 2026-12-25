import AppKit
import Darwin
import Foundation

@MainActor enum MermaidWorker {
  static func run() -> Never {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    DispatchQueue.global(qos: .userInitiated).async {
      let stop: @Sendable () -> Void = {
        Task { @MainActor in NSApplication.shared.terminate(nil) }
      }
      while let frame = MermaidTransport.readFrame(STDIN_FILENO, maxSize: 1024 * 1024),
        let request = try? JSONDecoder().decode(MermaidRequest.self, from: frame)
      {
        let completed = DispatchSemaphore(value: 0)
        Task { @MainActor in
          let response: MermaidResponse
          do {
            let pdf = try await MermaidPageRenderer.shared.render(
              request.source, dark: request.dark)
            response = .rendered(pdf)
          } catch {
            response = .failed(error as? DiagramError ?? .unavailable)
          }
          guard let bytes = try? JSONEncoder().encode(response) else {
            stop()
            completed.signal()
            return
          }
          DispatchQueue.global(qos: .userInitiated).async {
            if !MermaidTransport.writeFrame(bytes, to: STDOUT_FILENO) { stop() }
            completed.signal()
          }
        }
        while completed.wait(timeout: .now() + .milliseconds(100)) == .timedOut {
          var byte: UInt8 = 0
          let count = recv(STDIN_FILENO, &byte, 1, MSG_PEEK | MSG_DONTWAIT)
          if count == 0 || (count < 0 && errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR)
          {
            stop()
            return
          }
        }
      }
      stop()
    }
    app.run()
    exit(0)
  }
}
