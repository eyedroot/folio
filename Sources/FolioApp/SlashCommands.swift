import FolioCore
import FolioEditor
import FolioStrings
import Foundation

@MainActor enum SlashCommands {
  private static let noteLimit = 30

  static func configure(model: Workspace, editor: VisualEditing) {
    editor.controller.interfaceFont = { [preferences = model.preferences] in
      preferences.interfaceFont
    }
    editor.controller.slashProvider = { [weak model] query in
      guard let model else { return [] }
      return items(query, notes: model.snapshot.notes, current: model.current)
    }
    editor.controller.slashAction = { [weak editor] item in
      guard let editor else { return }
      switch item.action {
      case .format(let action): editor.perform(action)
      case .block(let markdown): editor.insertCommandBlock(markdown)
      default: break
      }
    }
  }
  static func items(_ query: String, notes: [NoteSummary], current: String?) -> [SlashItem] {
    let input = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let folded = input.folding(
      options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    let notePrefixes: [(String, Bool)] = [
      ("링크 ", false), ("link ", false), ("임베드 ", true), ("embed ", true),
    ]
    if let prefix = notePrefixes.first(where: { query.lowercased().hasPrefix($0.0) }) {
      let search = String(query.dropFirst(prefix.0.count))
        .trimmingCharacters(in: .whitespacesAndNewlines)
      let ranked = (try? NoteIndex.rank(notes, matching: search, limit: noteLimit + 60)) ?? []
      return ranked.lazy.filter { note in
        note.path != current
          && (note.path.lowercased().hasSuffix(".md") || note.path.isWebPagePath
            || note.path.isPDFPath || note.path.vaultFileKind == .json)
      }.prefix(noteLimit).map { note in
        let relative = NoteResolver.relativePath(note.path, from: current ?? "")
        let ambiguous =
          relative != note.path
          && notes.contains {
            $0.path != note.path
              && $0.path.localizedCaseInsensitiveCompare(relative ?? "") == .orderedSame
          }
        let path = encodeLinkPath((ambiguous ? "/" : "") + note.path)
        let alias =
          ambiguous
          ? "|"
            + note.title.replacingOccurrences(of: "]", with: "").replacingOccurrences(
              of: "|", with: " ") : ""
        let markdown = (prefix.1 ? "!" : "") + "[[" + path + alias + "]]"
        return SlashItem(
          id: note.path, title: note.title, detail: note.path,
          symbol: prefix.1 ? "doc.richtext" : "link",
          action: prefix.1 ? .block(markdown) : .insert(markdown))
      }
    }
    let candidates: [(SlashItem, String)] = [
      (
        SlashItem(
          id: "link", title: L("Link to Note"), detail: L("Link to another note"), symbol: "link",
          action: .searchNotes(embedded: false)), "링크 link note 메모"
      ),
      (
        SlashItem(
          id: "embed", title: L("Embed Note"), detail: L("Show another note in this one"),
          symbol: "doc.on.doc",
          action: .searchNotes(embedded: true)), "임베드 embed 삽입 메모"
      ),
      (
        SlashItem(
          id: "image", title: L("Insert Image"), detail: L("File or URL"),
          symbol: "photo", action: .insertImage), "이미지 URL 이미지 주소 사진 그림 image url img photo picture"
      ),
      (
        SlashItem(
          id: "h1", title: L("Heading \(1)"), detail: L("Large heading"),
          symbol: "textformat.size.larger",
          action: .format(.heading(1))), "제목 heading h1 큰"
      ),
      (
        SlashItem(
          id: "h2", title: L("Heading \(2)"), detail: L("Medium heading"),
          symbol: "textformat.size",
          action: .format(.heading(2))), "제목 heading h2 중간"
      ),
      (
        SlashItem(
          id: "h3", title: L("Heading \(3)"), detail: L("Small heading"),
          symbol: "textformat.size.smaller",
          action: .format(.heading(3))), "제목 heading h3 작은"
      ),
      (
        SlashItem(
          id: "paragraph", title: L("Body"), detail: L("Plain text"), symbol: "text.alignleft",
          action: .format(.paragraph)), "본문 문단 paragraph text"
      ),
      (
        SlashItem(
          id: "bullet", title: L("Bulleted List"), detail: L("List"), symbol: "list.bullet",
          action: .format(.bulletList)), "글머리 기호 목록 bullet list"
      ),
      (
        SlashItem(
          id: "ordered", title: L("Numbered List"), detail: L("List in order"),
          symbol: "list.number",
          action: .format(.numberedList)), "번호 목록 순서 ordered numbered list"
      ),
      (
        SlashItem(
          id: "task", title: L("Checklist"), detail: L("To Do"), symbol: "checklist",
          action: .format(.checkbox)
        ), "체크리스트 할 일 task todo checkbox"
      ),
      (
        SlashItem(
          id: "quote", title: L("Quote"), detail: L("Quotation"), symbol: "text.quote",
          action: .format(.quote)),
        "인용 quote"
      ),
      (
        SlashItem(
          id: "code", title: L("Code Block"), detail: L("Code with a language"),
          symbol: "chevron.left.forwardslash.chevron.right", action: .block("```\n\n```")),
        "코드 블록 code block"
      ),
      (
        SlashItem(
          id: "table", title: L("Table"), detail: L("Markdown table"), symbol: "tablecells",
          action: .block("| \(L("Item")) | \(L("Details")) |\n| --- | --- |\n|  |  |")), "표 table"
      ),
      (
        SlashItem(
          id: "rule", title: L("Divider"), detail: L("Horizontal line"), symbol: "minus",
          action: .block("---")),
        "구분선 horizontal rule divider"
      ),
      (
        SlashItem(
          id: "bold", title: L("Bold"), detail: L("Strong text"), symbol: "bold",
          action: .format(.bold)),
        "굵게 강조 bold"
      ),
      (
        SlashItem(
          id: "italic", title: L("Italic"), detail: L("Slanted text"), symbol: "italic",
          action: .format(.italic)),
        "기울임 italic"
      ),
      (
        SlashItem(
          id: "highlight", title: L("Highlighter"), detail: L("Highlight text"),
          symbol: "highlighter",
          action: .format(.highlight)), "형광펜 하이라이트 highlight"
      ),
      (
        SlashItem(
          id: "h4", title: L("Heading \(4)"), detail: L("Small heading"), symbol: "textformat.size",
          action: .format(.heading(4))), "제목 heading h4"
      ),
      (
        SlashItem(
          id: "h5", title: L("Heading \(5)"), detail: L("Small heading"), symbol: "textformat.size",
          action: .format(.heading(5))), "제목 heading h5"
      ),
      (
        SlashItem(
          id: "h6", title: L("Heading \(6)"), detail: L("Small heading"), symbol: "textformat.size",
          action: .format(.heading(6))), "제목 heading h6"
      ),
    ]
    return candidates.filter {
      folded.isEmpty || $0.1.localizedStandardContains(folded)
        || $0.0.title.localizedStandardContains(folded)
    }.map(\.0)
  }

  private static func encodeLinkPath(_ path: String) -> String {
    path.replacingOccurrences(of: "%", with: "%25")
      .replacingOccurrences(of: "#", with: "%23")
      .replacingOccurrences(of: "|", with: "%7C")
      .replacingOccurrences(of: "[", with: "%5B")
      .replacingOccurrences(of: "]", with: "%5D")
  }
}
