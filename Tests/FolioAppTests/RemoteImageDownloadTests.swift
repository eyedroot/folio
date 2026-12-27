import AppKit
import ImageIO
import XCTest

@testable import FolioApp

private final class DownloadFixture: URLProtocol, @unchecked Sendable {
  static let png: Data = {
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 2300, pixelsHigh: 2, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    return bitmap.representation(using: .png, properties: [:])!
  }()

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func startLoading() {
    guard let url = request.url else { return }
    let headers =
      url.path == "/large"
      ? ["Content-Type": "image/png", "Content-Length": String(RemoteImageLoader.byteLimit + 1)]
      : ["Content-Type": url.path == "/html" ? "text/html" : "image/png"]
    let response = HTTPURLResponse(
      url: url, statusCode: 200, httpVersion: nil, headerFields: headers)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: url.path == "/spoof" ? Data("bad".utf8) : Self.png)
    client?.urlProtocolDidFinishLoading(self)
  }
  override func stopLoading() {}
}

final class RemoteImageDownloadTests: XCTestCase {
  func testDownloadPreservesBytesAndUsesActualImageType() async throws {
    let loader = RemoteImageLoader(
      protocolClasses: [DownloadFixture.self], allowsHost: { _ in true })
    for (path, filename) in [
      ("photo.png?token=secret", "photo.png"),
      ("photo.jpg", "photo.png"),
      ("endpoint?token=secret", "endpoint.png"),
      (".hidden.png", "Image.png"),
      ("a%3Ab.jpg", "Image.png"),
      (String(repeating: "a", count: 181) + ".png", "Image.png"),
    ] {
      let result = try await loader.download(
        try XCTUnwrap(URL(string: "https://example.com/" + path)))
      XCTAssertEqual(result.data, DownloadFixture.png)
      XCTAssertEqual(result.filename, filename)
      let source = try XCTUnwrap(CGImageSourceCreateWithData(result.data as CFData, nil))
      let properties = try XCTUnwrap(
        CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
      XCTAssertEqual(properties[kCGImagePropertyPixelWidth] as? Int, 2300)
    }
  }

  func testDownloadRejectsUnsafeResponsesAndURLs() async throws {
    let loader = RemoteImageLoader(
      protocolClasses: [DownloadFixture.self], allowsHost: { _ in true })
    for (path, expected) in [
      ("html", RemoteImageError.invalidResponse), ("large", .tooLarge), ("spoof", .invalidImage),
    ] {
      do {
        _ = try await loader.download(try XCTUnwrap(URL(string: "https://example.com/" + path)))
        XCTFail("Expected rejection for \(path)")
      } catch let error as RemoteImageError {
        XCTAssertEqual(error, expected)
      }
    }
    for address in ["http://example.com/photo.png", "https://user:pass@example.com/photo.png"] {
      do {
        _ = try await loader.download(try XCTUnwrap(URL(string: address)))
        XCTFail("Expected rejection for \(address)")
      } catch RemoteImageError.blocked {} catch { XCTFail("Unexpected error \(error)") }
    }
  }
}
