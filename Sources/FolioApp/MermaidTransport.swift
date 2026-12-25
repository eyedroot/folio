import Darwin
import Foundation

struct MermaidRequest: Codable, Sendable {
  let source: String
  let dark: Bool
}

enum MermaidResponse: Codable, Sendable {
  case rendered(Data)
  case failed(DiagramError)
}

enum MermaidTransport {
  static let maxFrame = 20 * 1024 * 1024

  static func readFrame(_ fd: Int32, maxSize: Int = maxFrame) -> Data? {
    func readBytes(_ count: Int) -> Data? {
      var bytes = Data(count: count)
      var offset = 0
      while offset < count {
        let result = bytes.withUnsafeMutableBytes { buffer in
          Darwin.read(fd, buffer.baseAddress!.advanced(by: offset), count - offset)
        }
        if result < 0 && errno == EINTR { continue }
        guard result > 0 else { return nil }
        offset += result
      }
      return bytes
    }
    guard let header = readBytes(4) else { return nil }
    let size = header.reduce(0) { ($0 << 8) | Int($1) }
    guard size > 0, size <= maxSize else { return nil }
    return readBytes(size)
  }

  static func writeFrame(_ data: Data, to fd: Int32) -> Bool {
    guard !data.isEmpty, data.count <= maxFrame else { return false }
    let count = UInt32(data.count)
    let header = Data([
      UInt8(count >> 24), UInt8((count >> 16) & 255), UInt8((count >> 8) & 255), UInt8(count & 255),
    ])
    for part in [header, data] {
      var offset = 0
      while offset < part.count {
        let result = part.withUnsafeBytes { buffer in
          Darwin.write(fd, buffer.baseAddress!.advanced(by: offset), part.count - offset)
        }
        if result < 0 && errno == EINTR { continue }
        guard result > 0 else { return false }
        offset += result
      }
    }
    return true
  }
}
