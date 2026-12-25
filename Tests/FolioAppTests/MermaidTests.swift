import AppKit
import Darwin
import FolioCore
import PDFKit
import XCTest

@testable import FolioApp

@MainActor final class MermaidTests: XCTestCase {
  private func document(_ data: Data) throws -> PDFDocument {
    let pdf = try XCTUnwrap(PDFDocument(data: data))
    XCTAssertEqual(pdf.pageCount, 1)
    let size = try XCTUnwrap(pdf.page(at: 0)).bounds(for: .mediaBox).size
    XCTAssertGreaterThan(size.width, 20)
    XCTAssertGreaterThan(size.height, 20)
    return pdf
  }

  func testOfflineDiagramsKeepLabelsAndDoNotActivateLinks() async throws {
    _ = NSApplication.shared
    let renderer = MermaidRenderer()
    defer { renderer.clear() }
    let charts = [
      ("flowchart LR\n A[메모 작성] --> B[저장]\n click A \"https://example.invalid/chart\"", "저장"),
      (
        "sequenceDiagram\n participant A as 사용자\n participant B as Folio\n A->>B: 열기\n B-->>A: 목록",
        "Folio"
      ),
      ("classDiagram\n Notebook --> Page", "Page"),
      ("stateDiagram-v2\n [*] --> Open\n Open --> Closed", "Open"),
      ("erDiagram\n NOTE ||--o{ LINK : has", "LINK"),
      (
        "gantt\n title Roadmap\n dateFormat YYYY-MM-DD\n section Folio\n Test :2026-12-01, 3d",
        "Roadmap"
      ),
      ("pie title Projects\n \"Alpha\" : 3\n \"Beta\" : 2", "Alpha"),
      ("mindmap\n  root((Folio))\n    Read\n    Write", "Folio"),
      ("gitGraph\n commit id: \"First\"\n branch draft\n commit id: \"Notes\"", "draft"),
      ("timeline\n title Timeline\n 2025 : Alpha\n 2026 : Beta", "Beta"),
    ]
    for (index, chart) in charts.enumerated() {
      let image = try await renderer.render(chart.0, dark: !index.isMultiple(of: 2))
      let pdf = try document(image)
      XCTAssertTrue(
        pdf.string?.contains(chart.1) == true, "Missing \(chart.1) in \(pdf.string ?? "")")
      XCTAssertTrue(pdf.page(at: 0)?.annotations.isEmpty == true)
    }
  }

  func testErrorRecoveryAndLightDarkResults() async throws {
    _ = NSApplication.shared
    let renderer = MermaidRenderer()
    defer { renderer.clear() }
    do {
      _ = try await renderer.render("flowchart LR\nA[작성 --> B", dark: false)
      XCTFail("Expected an error with a source location")
    } catch let DiagramError.syntax(line, _) {
      XCTAssertEqual(line, 2)
    }
    do {
      _ = try await renderer.render(String(repeating: "a", count: 50_001), dark: false)
      XCTFail("Expected the diagram size limit")
    } catch DiagramError.limit {}
    let source = "graph LR\n A[메모] --> B[편집]"
    let light = try await renderer.render(source, dark: false)
    let dark = try await renderer.render(source, dark: true)
    let again = try await renderer.render(source, dark: false)
    XCTAssertTrue(try document(light).string?.contains("편집") == true)
    let lightPixels = try XCTUnwrap(NSImage(data: light)?.tiffRepresentation)
    let darkPixels = try XCTUnwrap(NSImage(data: dark)?.tiffRepresentation)
    XCTAssertNotEqual(lightPixels, darkPixels)
    XCTAssertEqual(lightPixels, NSImage(data: again)?.tiffRepresentation)
    XCTAssertEqual(light, again)
  }

  func testMultipleVisibleDiagramsDoNotExchangeTheirContents() async throws {
    _ = NSApplication.shared
    let renderer = MermaidRenderer()
    defer { renderer.clear() }
    let jobs = ["One", "Two", "Three", "One"].map { label in
      Task { @MainActor in
        let image = try await renderer.render("flowchart TD\n A[\(label)] --> B[Done]", dark: false)
        let pdf = try self.document(image)
        XCTAssertTrue(pdf.string?.contains(label) == true)
      }
    }
    jobs[1].cancel()
    for (index, job) in jobs.enumerated() {
      do {
        try await job.value
        XCTAssertNotEqual(index, 1)
      } catch is CancellationError {
        XCTAssertEqual(index, 1)
      }
    }
  }

  func testWorkerExitsAfterBurstAndCachedPDFSurvives() async throws {
    let renderer = MermaidRenderer()
    defer { renderer.clear() }
    let source = "flowchart LR\n A[Persisted] --> B[Label]"
    let image = try await renderer.render(source, dark: false)
    let pid = try XCTUnwrap(renderer.workerPID)
    _ = try await renderer.render("flowchart LR\n A[Second] --> B[Diagram]", dark: false)
    XCTAssertEqual(renderer.workerPID, pid)
    for _ in 0..<50 {
      if renderer.workerPID == nil && kill(pid, 0) != 0 { break }
      try await Task.sleep(for: .milliseconds(100))
    }
    XCTAssertNil(renderer.workerPID)
    XCTAssertNotEqual(kill(pid, 0), 0)
    XCTAssertTrue(try document(image).string?.contains("Persisted") == true)
    let cached = try await renderer.render(source, dark: false)
    XCTAssertTrue(try document(cached).string?.contains("Persisted") == true)
    XCTAssertNil(renderer.workerPID)
    let reading = try await renderer.render(source + "\n", dark: false)
    XCTAssertTrue(try document(reading).string?.contains("Persisted") == true)
    XCTAssertNil(renderer.workerPID, "The closing code fence must not restart WebKit")
    _ = try await renderer.render("flowchart LR\n A[New] --> B[Worker]", dark: false)
    XCTAssertNotNil(renderer.workerPID)
  }

  func testLimitedCacheEvictsTheOldestDiagramButKeepsRecentResults() async throws {
    let renderer = MermaidRenderer()
    defer { renderer.clear() }
    func source(_ index: Int) -> String { "graph LR\nA[Note \(index)] --> B" }
    for index in 0..<25 {
      _ = try await renderer.render(source(index), dark: false)
    }
    for _ in 0..<50 {
      if renderer.workerPID == nil { break }
      try await Task.sleep(for: .milliseconds(100))
    }
    XCTAssertNil(renderer.workerPID)
    let newest = try await renderer.render(source(24), dark: false)
    XCTAssertTrue(try document(newest).string?.contains("Note 24") == true)
    XCTAssertNil(renderer.workerPID)
    let oldest = try await renderer.render(source(0), dark: false)
    XCTAssertTrue(try document(oldest).string?.contains("Note 0") == true)
    XCTAssertNotNil(renderer.workerPID)
  }

  func testClearingAVaultDropsItsDiagramCacheAndCancelsPendingWork() async throws {
    let renderer = MermaidRenderer()
    defer { renderer.clear() }
    let request = Task { @MainActor in
      try await renderer.render("graph LR\n A[Pending] --> B", dark: false)
    }
    for _ in 0..<100 {
      if renderer.workerPID != nil { break }
      await Task.yield()
    }
    let original = try XCTUnwrap(renderer.workerPID)
    renderer.clear()
    do {
      _ = try await request.value
      XCTFail("Closing the vault must cancel a pending diagram")
    } catch is CancellationError {}
    XCTAssertNil(renderer.workerPID)
    let source = "graph LR\n A[Saved] --> B"
    _ = try await renderer.render(source, dark: false)
    XCTAssertNotEqual(renderer.workerPID, original)
    renderer.clear()
    let reopened = try await renderer.render(source, dark: false)
    XCTAssertNotNil(renderer.workerPID)
    XCTAssertTrue(try document(reopened).string?.contains("Saved") == true)
  }

  func testInvalidAndIncompleteWorkerFramesAreRejected() throws {
    for bytes: [UInt8] in [[0, 0, 0, 0], [255, 255, 255, 255], [0, 0, 0, 3, 1, 2], [0]] {
      let pipe = Pipe()
      try pipe.fileHandleForWriting.write(contentsOf: Data(bytes))
      try pipe.fileHandleForWriting.close()
      XCTAssertNil(MermaidTransport.readFrame(pipe.fileHandleForReading.fileDescriptor))
    }
  }

  func testTransportPreservesKoreanAndLineBreaks() throws {
    let pipe = Pipe()
    let message = Data("flowchart LR\n A[작업] --> B[저장]\n".utf8)
    XCTAssertTrue(
      MermaidTransport.writeFrame(message, to: pipe.fileHandleForWriting.fileDescriptor))
    try pipe.fileHandleForWriting.close()
    XCTAssertEqual(MermaidTransport.readFrame(pipe.fileHandleForReading.fileDescriptor), message)
  }
}
