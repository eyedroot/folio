import FolioCore
import FolioStrings
import SwiftUI

struct EmbeddedNoteView: View {
  let target: String
  let source: String
  let model: Workspace
  let session: NoteSession
  @State private var outcome: EmbeddedNoteLoader.Outcome?
  @State private var failedToLoad = false
  @State private var refresh = 0

  private struct Request: Equatable {
    let target: String
    let source: String
    let vaultID: String
    let noteCount: Int
    let refresh: Int
  }
  private var notePath: String? {
    switch outcome {
    case .content(let content): content.path
    case .recursive(let path), .missingHeading(let path), .tooLarge(let path): path
    default: nil
    }
  }
  private var modified: Date? { notePath.flatMap { model.rows.all[$0]?.modified } }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Button {
        model.follow(EmbeddedNoteLoader.link(target, from: source, notes: model.snapshot.notes))
      } label: {
        HStack(spacing: 7) {
          Image(systemName: "doc.richtext")
          Text(title).lineLimit(1)
          Spacer()
          Image(systemName: "arrow.up.right").interfaceFont(10)
        }.interfaceFont(12, weight: .medium).foregroundStyle(.secondary)
          .padding(.horizontal, 13).padding(.vertical, 9).contentShape(Rectangle())
      }.buttonStyle(.plain).help(L("Open note")).accessibilityLabel(L("Open note \(title)"))
      Divider()
      Group {
        switch outcome {
        case .content(let content):
          VStack(alignment: .leading, spacing: 0) {
            ForEach(content.records.indices, id: \.self) { index in
              AnyView(
                ReadingPiece(
                  model: model, session: session, record: content.records[index], depth: 1,
                  embeddedPath: content.path))
            }
            if content.truncated {
              Text(L("Open the note to see the rest.")).interfaceFont(.caption).foregroundStyle(
                .secondary
              )
              .padding(
                .top, 8)
            }
          }.environment(\.noteMeasure, nil)
        case .missing: message(L("The linked note was not found."))
        case .ambiguous: message(L("Several notes have this name. Choose one."))
        case .recursive: message(L("There is no preview because it would contain this note."))
        case .missingHeading: message(L("The heading was not found."))
        case .tooLarge: message(L("The note is too large for a preview."))
        case nil:
          if failedToLoad {
            message(L("Could not load the note."))
          } else {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity)
          }
        }
      }.padding(.horizontal, 14).padding(.vertical, 10)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 9))
    .overlay(RoundedRectangle(cornerRadius: 9).stroke(.primary.opacity(0.1)))
    .onChange(of: modified) { old, new in
      if old != nil, old != new { refresh += 1 }
    }
    .task(
      id: Request(
        target: target, source: source, vaultID: session.vault.identifier,
        noteCount: model.snapshot.notes.count, refresh: refresh)
    ) {
      let notes = model.snapshot.notes
      let vault = session.vault
      let target = target
      let source = source
      do {
        let result = try await EmbeddedNoteReader.shared.load(
          target: target, source: source, vault: vault, notes: notes, ancestors: Set([source]))
        guard !Task.isCancelled else { return }
        failedToLoad = false
        outcome = result
      } catch {
        guard !Task.isCancelled else { return }
        outcome = nil
        failedToLoad = true
      }
    }
  }

  private var title: String {
    let path = NoteResolver.split(target).path
    let fallback: String
    if case .content(let content) = outcome {
      fallback = content.title
    } else {
      fallback = path.isEmpty ? L("Note") : path.noteStem
    }
    return EmbeddedNoteLoader.title(target, fallback: fallback)
  }

  private func message(_ text: String) -> some View {
    Text(text).interfaceFont(.callout).foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}
