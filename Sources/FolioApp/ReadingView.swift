import FolioCore
import FolioEditor
import FolioStrings
import ImageIO
import SwiftUI

struct AttachmentImage: View {
  let url: URL
  let maxPixels: Int
  /// Covers the whole frame and leaves out the edges that do not fit.
  var fills = false
  @State private var thumbnail: CGImage?
  @State private var failed = false
  var body: some View {
    Group {
      if let thumbnail {
        Image(decorative: thumbnail, scale: 1).resizable()
          .aspectRatio(contentMode: fills ? .fill : .fit)
          .accessibilityLabel(url.lastPathComponent)
      } else if failed {
        Label(url.lastPathComponent, systemImage: "photo.badge.exclamationmark")
      } else {
        ProgressView()
      }
    }.task(id: url) {
      let result = await Task.detached { [url, maxPixels] () -> CGImage? in
        guard let image = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
          kCGImageSourceThumbnailMaxPixelSize: maxPixels,
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceCreateThumbnailWithTransform: true,
          kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(image, 0, options as CFDictionary)
      }.value
      guard !Task.isCancelled else { return }
      thumbnail = result
      failed = result == nil
    }
  }
}

/// Reports where the title ends, so that the toolbar can show it once it has scrolled away.
private struct HeaderEdge: ViewModifier {
  let model: Workspace
  let session: NoteSession
  let title: String

  func body(content: Content) -> some View {
    content.onGeometryChange(for: CGFloat.self) { geometry in
      geometry.frame(in: .named("readingContent")).maxY
    } action: { [id = session.documentID] edge in
      if edge > 0 && id == session.documentID {
        model.readingHeader = ReadingHeader(documentID: id, title: title, edge: edge - 10)
      }
    }
  }
}

struct ReadingView: View {
  let model: Workspace
  let session: NoteSession
  @Binding var toolbarTitle: String?
  private var document: ReadingDocument? {
    guard let snapshot = model.readingSnapshot, snapshot.documentID == session.documentID else {
      return nil
    }
    return snapshot.document
  }
  private var threshold: CGFloat {
    guard let header = model.readingHeader, header.documentID == session.documentID else {
      return 65
    }
    return header.edge
  }
  @State private var passedTitle = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    ScrollViewReader { proxy in
      NotePage(model: model, session: session) {
        if let document {
          let folds = HeadingFolds(document)
          let hidden = folds.hidden(model.foldedHeadings(in: session.path))
          if let title = session.path?.noteStem,
            !document.records.contains(where: {
              if case .heading(1, _) = $0.block { true } else { false }
            })
          {
            ReadingPiece(model: model, session: session, record: .fileTitle(title))
              .accessibilityElement(children: .ignore).accessibilityLabel(title)
              .accessibilityAddTraits(.isHeader).accessibilityIdentifier("file-title")
              .modifier(HeaderEdge(model: model, session: session, title: title))
              .id("title-\(session.documentID)")
          }
          ForEach(document.records.indices.filter { !hidden.contains($0) }, id: \.self) { index in
            let record = document.records[index]
            if index == 0, case .heading(1, let title) = record.block {
              ReadingPiece(model: model, session: session, record: record)
                .id(index)
                .modifier(HeaderEdge(model: model, session: session, title: title))
                .id("heading-\(session.documentID)")
            } else {
              ReadingPiece(
                model: model, session: session, record: record,
                fold: model.fold(
                  index, of: folds, in: session.path, reduceMotion: reduceMotion)
              ).id(index)
            }
          }
          Color.clear.frame(height: NotePage<EmptyView>.bottomMargin)
        } else {
          ProgressView().frame(maxWidth: .infinity)
        }
      }
      .onScrollGeometryChange(for: Bool.self) { geometry in
        geometry.contentOffset.y + geometry.contentInsets.top >= threshold
      } action: { _, passed in
        passedTitle = passed
        updateTitle()
      }
      .modifier(
        DocumentOutline(model: model, entries: outline) { index in
          guard let document, document.records.indices.contains(index) else { return }
          reveal(index, in: document, using: proxy)
        }
      )
      .onChange(of: session.documentID) { _, _ in
        passedTitle = false
        toolbarTitle = nil
        if model.fragment == nil { proxy.scrollTo("note-start", anchor: .top) }
      }
      .onChange(of: model.fragment) { _, _ in navigate(proxy) }
      .task(id: session.revision) {
        let text = session.text
        let id = session.documentID
        if document == nil || model.readingSnapshot?.text.utf8.elementsEqual(text.utf8) != true {
          let parsed = await Task.detached(priority: .userInitiated) { ReadingDocument(text) }.value
          guard !Task.isCancelled, id == session.documentID, model.reading else { return }
          model.readingSnapshot = ReadingSnapshot(documentID: id, text: text, document: parsed)
        }
        updateTitle()
        await Task.yield()
        navigate(proxy)
      }
    }
  }

  private func updateTitle() {
    guard model.reading else { return }
    guard passedTitle else {
      toolbarTitle = nil
      return
    }
    if let heading = model.readingHeader, heading.documentID == session.documentID,
      !heading.title.isEmpty
    {
      toolbarTitle = heading.title.replacingOccurrences(of: "`", with: "")
    } else if let record = document?.records.first(where: {
      if case .heading(1, _) = $0.block { return true }
      return false
    }),
      case .heading(_, let title) = record.block, !title.isEmpty
    {
      toolbarTitle = title.replacingOccurrences(of: "`", with: "")
    } else {
      toolbarTitle = session.path?.noteStem ?? L("New Note")
    }
  }

  private func navigate(_ proxy: ScrollViewProxy) {
    guard let fragment = model.fragment, let document else { return }
    let last = fragment.split(separator: "#").last.map(String.init) ?? fragment
    if let i = document.records.firstIndex(where: { record in
      switch record.block {
      case .heading(_, let title): return title.caseInsensitiveCompare(last) == .orderedSame
      case .paragraph(let text), .list(_, _, _, _, let text):
        return last.hasPrefix("^") && text.contains(last)
      default: return false
      }
    }) {
      reveal(i, in: document, using: proxy)
    }
    model.fragment = nil
  }

  private var outline: [OutlineEntry] {
    guard !model.isNoteWindow, model.preferences.outlinePosition != .off, let document else {
      return []
    }
    return document.records.enumerated().compactMap { index, record in
      guard case .heading(let level, let title) = record.block, !title.isEmpty else { return nil }
      return OutlineEntry(target: index, level: level, title: title)
    }
  }

  private func reveal(_ i: Int, in document: ReadingDocument, using proxy: ScrollViewProxy) {
    let folded = model.foldedHeadings(in: session.path)
    let above = HeadingFolds(document).headings(above: i)
    if folded.isDisjoint(with: above) {
      proxy.scrollTo(i, anchor: .top)
    } else {
      model.setFoldedHeadings(folded.subtracting(above), in: session.path)
      Task {
        await Task.yield()
        proxy.scrollTo(i, anchor: .top)
      }
    }
  }
}

struct ReadingPiece: View {
  let model: Workspace
  let session: NoteSession
  let record: ReadingRecord
  var depth = 0
  var embeddedPath: String? = nil
  var fold: HeadingFold? = nil

  private var preferences: Preferences { model.preferences }

  private func follow(_ target: String) {
    guard let embeddedPath else { return model.follow(target) }
    model.follow(
      EmbeddedNoteLoader.link(target, from: embeddedPath, notes: model.snapshot.notes))
  }

  private func text(_ markdown: String) -> NoteText {
    NoteText(
      markdown: markdown, preferences: preferences, font: record.block.font(preferences.typography),
      color: record.block.textColor, isStruck: record.block.isDone, onLink: follow)
  }

  @ViewBuilder var body: some View {
    switch record.block {
    case .heading(_, let title):
      TextBlockRow(
        block: record.block, typography: preferences.typography, tint: preferences.tint, fold: fold
      ) {
        text(record.heading ?? title)
      }
    case .paragraph(let source), .quote(let source):
      TextBlockRow(
        block: record.block, typography: preferences.typography, tint: preferences.tint
      ) { text(source) }
    case .list(_, _, let line, _, let source):
      TextBlockRow(
        block: record.block, typography: preferences.typography, tint: preferences.tint,
        toggle: depth == 0 ? { model.toggleTask(atLine: line) } : nil
      ) { text(source) }
    case .callout(let callout):
      CalloutBox(callout: callout) {
        NoteText(
          markdown: callout.displayTitle, preferences: preferences,
          font: preferences.typography.calloutTitle,
          color: callout.kind.color, onLink: follow)
      } content: {
        if !callout.body.isEmpty {
          CalloutBody(
            model: model, session: session, text: callout.body, depth: depth,
            embeddedPath: embeddedPath, onLink: follow)
        }
      }
      .allowsHitTesting(embeddedPath == nil)
      .id("callout-\(session.documentID)-\(record.lines.lowerBound)")
    case .code(let code):
      let code = code.hasSuffix("\n") ? String(code.dropLast()) : code
      CodePanel(language: record.language, code: code, model: model) {
        CodeText(wraps: preferences.wrapsCode) { width in
          RichTextBlock(
            id: 0, markdown: code, controller: nil, font: preferences.typography.codeFont,
            typography: preferences.typography,
            accent: preferences.accent, highlight: preferences.marker, isEditable: false,
            codeLanguage: record.language ?? "", minimumWidth: width,
            numbersLines: preferences.numbersCode, onChange: { _ in })
        }
      }
    case .separator: Divider().padding(.vertical, 15)
    case .image(let target):
      NoteImage(
        target: target, model: model, session: session, placement: record.placement,
        sourcePath: embeddedPath, embeddingDepth: embeddedPath == nil ? 0 : 1)
    case .table(let rows):
      NoteTable(
        rowCount: rows.count, columnCount: rows.first?.count ?? 0, placement: record.placement,
        format: record.tableFormat, preferences: preferences,
        align: { record.columns.indices.contains($0) ? record.columns[$0] : nil },
        value: { row, column in rows[row].indices.contains(column) ? rows[row][column] : "" },
        onLink: follow)
    }
  }
}

/// A callout's text, shown as blocks when it holds lists, code or another callout.
struct CalloutBody: View {
  let model: Workspace
  let session: NoteSession
  let text: String
  var depth = 0
  var embeddedPath: String?
  let onLink: (String) -> Void

  static func holdsBlocks(_ text: String) -> Bool {
    text.split(separator: "\n").contains {
      $0.prefixMatch(of: /[ \t]*(?:[-+*] |\d+[.)] |> |```|~~~|\||#{1,6} |!\[)/) != nil
    }
  }

  var body: some View {
    if depth < 4, Self.holdsBlocks(text) {
      let nested = ReadingDocument(text)
      VStack(alignment: .leading, spacing: 0) {
        ForEach(nested.records.indices, id: \.self) { index in
          AnyView(
            ReadingPiece(
              model: model, session: session, record: nested.records[index], depth: depth + 1,
              embeddedPath: embeddedPath))
        }
      }.environment(\.noteMeasure, nil)
    } else {
      NoteText(markdown: text, preferences: model.preferences, onLink: onLink)
    }
  }
}
