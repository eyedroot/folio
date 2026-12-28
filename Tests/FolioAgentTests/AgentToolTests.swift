import FolioCore
import FolioSheets
import XCTest

@testable import FolioAgent

final class AgentToolTests: XCTestCase {
  private var root: URL!
  private var vault: Vault!
  private var service: AgentService!

  override func setUpWithError() throws {
    let base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    root = base.appending(path: "메모")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    addTeardownBlock { try? FileManager.default.removeItem(at: base) }
    let history = NoteHistory(directory: base.appending(path: "history"))
    vault = try Vault(root: root, history: history)
    service = AgentService(vault: vault, allowWrite: true, indexDirectory: nil, history: history)
    try vault.createFolder("일")
    _ = try vault.create(
      "일/배포.md",
      text: "---\ntags: [운영]\n---\n# 배포\n\n## 준비\n- [ ] 백업\n- [x] 공지\n\n## 결과\n\n[[없는 문서]] [[회의]]\n"
    )
    _ = try vault.create("회의.md", text: "# 회의\n\n금요일에 서버 배포를 정한다. #운영/회의\n")
    _ = try vault.create("일기.md", text: "# 일기\n\n맑음\n")
  }

  @discardableResult private func call(_ name: String, _ arguments: [String: Any] = [:]) throws
    -> [String: Any]
  { try service.call(name, arguments: arguments) }
  private func version(_ path: String) throws -> String { try vault.read(path).version }
  private func fails(
    _ code: String, _ name: String, _ arguments: [String: Any], line: UInt = #line
  ) {
    XCTAssertThrowsError(try call(name, arguments), line: line) {
      XCTAssertEqual(AgentFailure.code(of: $0), code, line: line)
    }
  }

  func testArtifactIsSavedOnceAndOnlyClaudePagesAreMarked() throws {
    func marked() throws -> [String: Bool] {
      Dictionary(
        uniqueKeysWithValues: try vault.scan(collectAttachments: true).otherFiles.map {
          ($0.path, $0.isClaudeArtifact)
        })
    }
    let page = "<!doctype html>\n<html><head lang=\"ko\"><title>보고서</title></head><p>본문</p></html>"
    func save(_ path: String, _ html: String, client: String?) throws -> String {
      var arguments = [String: Any]()
      if let client { arguments["clientInfo"] = ["name": client] }
      let server = MCPServer(service: service, allowWrite: true)
      _ = server.handle(
        ["jsonrpc": "2.0", "id": 1, "method": "initialize", "params": arguments])
      try call("save_artifact", ["path": path, "html": html])
      return try String(contentsOf: root.appending(path: path), encoding: .utf8)
    }
    let saved = try save("보고서.html", page, client: "claude-code")
    XCTAssertEqual(
      saved.replacing("\n<meta name=\"folio:source\" content=\"claude-code\">", with: ""), page)
    XCTAssertTrue(
      try save("조각.html", "<h1>조각</h1>", client: "claude-ai").hasPrefix("<!DOCTYPE html>"))
    XCTAssertFalse(
      try save("codex.html", page, client: "codex\"><script>").contains("<script>"))
    XCTAssertEqual(try save("cli.html", page, client: nil), page)
    let published = "<!DOCTYPE html><title>a</title>\n<META content='x' name='claude:search'>"
    try Data(published.utf8).write(to: root.appending(path: "게시.html"))
    try Data("<title>claude:search</title><p>name=claude:</p>".utf8).write(
      to: root.appending(path: "일반.html"))
    XCTAssertEqual(
      try marked(),
      [
        "보고서.html": true, "조각.html": true, "게시.html": true, "codex.html": false,
        "cli.html": false, "일반.html": false,
      ])
    XCTAssertEqual((try call("list_notes")["pages"] as? [String])?.count, 6)
    fails("exists", "save_artifact", ["path": "보고서.html", "html": page])
    fails("invalid_path", "save_artifact", ["path": "보고서.md", "html": page])
    fails("invalid_path", "save_artifact", ["path": "../밖.html", "html": page])
    fails("invalid_arguments", "save_artifact", ["path": "b.html", "html": "글자"])
  }

  func testOverviewTagsAndFilters() throws {
    let overview = try call("get_overview")
    XCTAssertEqual(overview["noteCount"] as? Int, 3)
    XCTAssertEqual(overview["folders"] as? [String], ["일"])
    let tags = try XCTUnwrap(call("list_tags")["tags"] as? [[String: Any]])
    XCTAssertEqual(tags.map { $0["tag"] as? String }, ["운영", "운영/회의"])
    func paths(_ name: String, _ arguments: [String: Any], key: String) throws -> [String] {
      try XCTUnwrap(call(name, arguments)[key] as? [[String: Any]]).compactMap {
        $0["path"] as? String
      }
    }
    XCTAssertEqual(
      Set(try paths("list_notes", ["tag": "#운영"], key: "files")), ["일/배포.md", "회의.md"])
    XCTAssertEqual(try paths("list_notes", ["folder": "일"], key: "files"), ["일/배포.md"])
    XCTAssertEqual(
      try paths("list_notes", ["modifiedAfter": "2999-01-01"], key: "files"), [])
    XCTAssertEqual(
      try paths("search_notes", ["query": "배포", "folder": "일"], key: "notes"), ["일/배포.md"])
    XCTAssertEqual(
      try paths("search_notes", ["query": "배포를 금요일에"], key: "notes"), ["회의.md"],
      "words in another order are found")
    fails("invalid_path", "list_notes", ["folder": "../밖"])
  }

  func testReadingPartsOfANote() throws {
    let part = try call("read_note", ["path": "일/배포.md", "section": "준비"])
    XCTAssertEqual(part["text"] as? String, "## 준비\n- [ ] 백업\n- [x] 공지\n\n")
    XCTAssertEqual(part["startLine"] as? Int, 6)
    XCTAssertEqual(
      try call("read_note", ["path": "일/배포.md", "startLine": 7, "lineCount": 1])["text"] as? String,
      "- [ ] 백업\n")
    fails("section_count", "read_note", ["path": "일/배포.md", "section": "없음"])
    fails("invalid_arguments", "read_note", ["path": "일/배포.md", "startLine": 99])
    let several = try XCTUnwrap(
      call("read_notes", ["paths": ["회의.md", "없음.md"]])["notes"] as? [[String: Any]])
    XCTAssertEqual(several[1]["error"] as? String, "not_found")
    let outline = try call("get_outline", ["path": "일/배포.md"])
    XCTAssertEqual((outline["properties"] as? [String: Any])?["tags"] as? [String], ["운영"])
    XCTAssertEqual((outline["headings"] as? [[String: Any]])?.count, 3)
  }

  func testLinkAndTaskReports() throws {
    let links = try call("check_links")
    XCTAssertEqual(
      links["unresolved"] as? [[String: String]], [["path": "일/배포.md", "target": "없는 문서"]])
    XCTAssertEqual(links["notesWithoutLinks"] as? [String], ["일기.md"])
    func tasks(_ status: String) throws -> [String] {
      try XCTUnwrap(call("list_tasks", ["status": status])["tasks"] as? [[String: Any]])
        .compactMap { $0["text"] as? String }
    }
    XCTAssertEqual(try tasks("open"), ["백업"])
    XCTAssertEqual(try tasks("done"), ["공지"])
    XCTAssertEqual(try tasks("all"), ["백업", "공지"])
    try call(
      "set_task",
      ["path": "일/배포.md", "version": try version("일/배포.md"), "line": 7, "done": true])
    XCTAssertEqual(try tasks("open"), [])
  }

  func testAppendingKeepsTheRestOfTheNote() throws {
    try call("append_to_note", ["path": "일/배포.md", "section": "준비", "text": "- [ ] 점검"])
    try call("append_to_note", ["path": "일/배포.md", "text": "끝"])
    XCTAssertEqual(
      try vault.read("일/배포.md").text,
      "---\ntags: [운영]\n---\n# 배포\n\n## 준비\n- [ ] 백업\n- [x] 공지\n- [ ] 점검\n\n## 결과\n\n[[없는 문서]] [[회의]]\n\n끝\n"
    )
    _ = try vault.create("윈도.md", text: "가\r\n나")
    try call("append_to_note", ["path": "윈도.md", "text": "다\n라"])
    XCTAssertEqual(try vault.read("윈도.md").text, "가\r\n나\r\n\r\n다\r\n라\r\n")
  }

  func testEditsPreviewFirstAndApplyTogether() throws {
    let before = try vault.read("회의.md")
    var arguments: [String: Any] = [
      "path": "회의.md", "version": before.version,
      "edits": [["old": "금요일", "new": "월요일"], ["old": "서버 ", "new": ""]],
    ]
    let preview = try call("patch_note", arguments)
    XCTAssertTrue(try XCTUnwrap(preview["diff"] as? String).contains("+월요일에 배포를 정한다."))
    XCTAssertEqual(try vault.read("회의.md").text, before.text)
    arguments["dryRun"] = false
    arguments["edits"] = [["old": "금요일", "new": "월요일"], ["old": "없는 글", "new": ""]]
    fails("match_count", "patch_note", arguments)
    XCTAssertEqual(try vault.read("회의.md").text, before.text, "nothing is saved in part")
    arguments["edits"] = [["old": "금요일", "new": "월요일"]]
    try call("patch_note", arguments)
    fails("version_conflict", "patch_note", arguments)

    let changed = try vault.read("회의.md")
    let revisions = try XCTUnwrap(
      call("list_revisions", ["path": "회의.md"])["revisions"] as? [[String: Any]])
    let id = try XCTUnwrap(revisions.first?["id"] as? String)
    XCTAssertEqual(
      try call("read_revision", ["path": "회의.md", "revision": id, "format": "text"])["text"]
        as? String, before.text)
    try call(
      "restore_revision",
      ["path": "회의.md", "version": changed.version, "revision": id, "dryRun": false])
    XCTAssertEqual(try vault.read("회의.md").text, before.text)
    XCTAssertEqual(
      (try call("list_revisions", ["path": "회의.md"])["revisions"] as? [Any])?.count, 2)
    fails("not_found", "read_revision", ["path": "회의.md", "revision": "../../x"])
  }

  func testReplacingASectionAndProperties() throws {
    var current = try version("일/배포.md")
    try call(
      "replace_section",
      ["path": "일/배포.md", "version": current, "section": "준비", "text": "없음", "dryRun": false])
    XCTAssertEqual(
      try vault.read("일/배포.md").text,
      "---\ntags: [운영]\n---\n# 배포\n\n## 준비\n\n없음\n\n## 결과\n\n[[없는 문서]] [[회의]]\n")
    current = try version("일/배포.md")
    try call(
      "set_properties",
      [
        "path": "일/배포.md", "version": current, "dryRun": false,
        "properties": ["tags": NSNull(), "done": true, "count": 2, "별칭": ["가", "나"]],
      ])
    XCTAssertTrue(
      try vault.read("일/배포.md").text.hasPrefix(
        "---\ncount: 2\ndone: true\n별칭:\n  - 가\n  - 나\n---\n# 배포"))
  }

  func testSettingDatesMovesANoteInTheListAndKeepsItsText() throws {
    let before = try vault.read("회의.md")
    func modifiedOrder() throws -> [String] {
      try XCTUnwrap(call("list_notes", ["sort": "modified"])["files"] as? [[String: Any]])
        .compactMap { $0["path"] as? String }
    }
    _ = try call("get_overview")
    let result = try call(
      "set_dates",
      [
        "path": "회의.md", "version": before.version, "createdAt": "2025-12-22T10:00:00+09:00",
        "modifiedAt": "2025-12-23T04:13:40Z",
      ])
    XCTAssertEqual(result["created"] as? String, "2025-12-22T01:00:00Z")
    XCTAssertEqual(result["modified"] as? String, "2025-12-23T04:13:40Z")
    XCTAssertEqual(
      (result["previous"] as? [String: String])?["modified"],
      ISO8601DateFormatter().string(from: before.modified))
    let after = try vault.read("회의.md")
    XCTAssertEqual(after.text, before.text)
    XCTAssertEqual(after.version, before.version)
    XCTAssertEqual(after.created, Date(timeIntervalSince1970: 1_766_365_200))
    XCTAssertEqual(after.modified, Date(timeIntervalSince1970: 1_766_463_220))
    XCTAssertEqual(try modifiedOrder().last, "회의.md")
    let recent = try XCTUnwrap(call("get_overview")["recent"] as? [[String: Any]])
    XCTAssertEqual(recent.last?["path"] as? String, "회의.md", "the index follows the new date")
    XCTAssertEqual(
      (try call("list_revisions", ["path": "회의.md"])["revisions"] as? [Any])?.count, 0)

    try call(
      "set_dates",
      ["path": "회의.md", "version": before.version, "modifiedAt": "2024-02-01T00:00:00Z"])
    let earlier = try vault.read("회의.md")
    XCTAssertEqual(earlier.created, earlier.modified, "a note is not older than its creation")
  }

  func testDatesAreCheckedBeforeTheyAreSet() throws {
    let before = try vault.read("일기.md")
    func refuses(_ code: String, _ dates: [String: Any], line: UInt = #line) {
      fails(
        code, "set_dates",
        ["path": "일기.md", "version": before.version].merging(dates) { $1 }, line: line)
    }
    refuses("invalid_arguments", [:])
    refuses("invalid_arguments", ["createdAt": "어제"])
    refuses("invalid_arguments", ["createdAt": "2025-12-22"])
    refuses("invalid_arguments", ["modifiedAt": "2999-01-01T00:00:00Z"])
    refuses(
      "invalid_arguments",
      ["createdAt": "2025-12-23T00:00:00Z", "modifiedAt": "2025-12-22T00:00:00Z"])
    refuses("version_conflict", ["version": "x", "createdAt": "2025-12-22T00:00:00Z"])
    let lock = try vault.acquireEditLock("일기.md")
    withExtendedLifetime(lock) { refuses("locked", ["createdAt": "2025-12-22T00:00:00Z"]) }
    let after = try vault.read("일기.md")
    XCTAssertEqual(after.created, before.created)
    XCTAssertEqual(after.modified, before.modified)
  }

  func testImportedNoteKeepsItsDates() throws {
    try call(
      "create_note",
      [
        "path": "가져온 메모.md", "text": "본문", "createdAt": "2025-12-22T01:00:00Z",
        "modifiedAt": "2025-12-23T04:13:40Z",
      ])
    let note = try vault.read("가져온 메모.md")
    XCTAssertEqual(note.created, Date(timeIntervalSince1970: 1_766_365_200))
    XCTAssertEqual(note.modified, Date(timeIntervalSince1970: 1_766_463_220))
    fails(
      "invalid_arguments", "create_note",
      ["path": "잘못된 날짜.md", "text": "본문", "modifiedAt": "2999-01-01T00:00:00Z"])
    XCTAssertThrowsError(try vault.read("잘못된 날짜.md"))
  }

  func testLockedNoteIsNotChanged() throws {
    let lock = try vault.acquireEditLock("일기.md")
    withExtendedLifetime(lock) {
      fails("locked", "append_to_note", ["path": "일기.md", "text": "비"])
    }
    XCTAssertEqual(try vault.read("일기.md").text, "# 일기\n\n맑음\n")
  }

  func testWorkbooksKeepFormulasAndValues() throws {
    let created = try call(
      "create_workbook",
      ["path": "예산.xlsx", "sheet": "가계", "rows": [["항목", "금액"], ["식비", 10], ["합", "=B2*2"]]])
    var arguments: [String: Any] = [
      "path": "예산.xlsx", "version": try XCTUnwrap(created["version"]),
      "cells": ["B2": 25, "A3": NSNull()],
    ]
    try call("update_cells", arguments)
    XCTAssertEqual(
      try XLSXCodec.decode(vault.readWorkbook("예산.xlsx").bytes).sheets[0].cells[
        CellAddress(row: 1, column: 1)], "10", "a preview does not save")
    arguments["dryRun"] = false
    try call("update_cells", arguments)
    fails("version_conflict", "update_cells", arguments)
    let sheet = try call("read_workbook", ["path": "예산.xlsx"])
    XCTAssertEqual(sheet["range"] as? String, "A1:B3")
    XCTAssertEqual(sheet["formulas"] as? [String: String], ["B3": "=B2*2"])
    let rows = try XCTUnwrap(sheet["rows"] as? [[Any]])
    XCTAssertEqual(rows[2][1] as? Double, 50)
    XCTAssertTrue(rows[2][0] is NSNull)
    fails("invalid_arguments", "read_workbook", ["path": "예산.xlsx", "range": "B2:A1"])
    let overview = try call("get_overview")
    XCTAssertEqual(overview["workbooks"] as? [String], ["예산.xlsx"])
  }

  func testArgumentsAreCheckedAgainstTheSchema() {
    fails("invalid_arguments", "read_note", [:])
    fails("invalid_arguments", "read_note", ["path": 3])
    fails("invalid_arguments", "read_note", ["path": "일기.md", "lines": 3])
    fails("invalid_arguments", "list_tasks", ["status": "later"])
    fails("invalid_arguments", "patch_note", ["path": "일기.md", "version": "x", "old": "a"])
    for tool in AgentTool.all {
      XCTAssertTrue(JSONSerialization.isValidJSONObject(tool.definition), tool.name)
    }
  }

  func testReadOnlyServiceRefusesEveryWritingTool() {
    let service = AgentService(vault: vault, indexDirectory: nil)
    for tool in AgentTool.all where tool.writes {
      XCTAssertThrowsError(try service.call(tool.name, arguments: [:])) {
        XCTAssertEqual(AgentFailure.code(of: $0), "write_disabled")
      }
    }
  }

  // MARK: Protocol

  private func ask(_ method: String, _ params: [String: Any] = [:]) throws -> [String: Any] {
    let server = MCPServer(service: service, allowWrite: true)
    let answer = try XCTUnwrap(
      server.handle(["jsonrpc": "2.0", "id": 1, "method": method, "params": params]))
    XCTAssertTrue(JSONSerialization.isValidJSONObject(answer), method)
    return answer
  }
  private func result(_ method: String, _ params: [String: Any] = [:]) throws -> [String: Any] {
    try XCTUnwrap(ask(method, params)["result"] as? [String: Any], method)
  }

  func testNotesAreResources() throws {
    let resources = try XCTUnwrap(result("resources/list")["resources"] as? [[String: Any]])
    XCTAssertEqual(resources.count, 3)
    for resource in resources {
      let uri = try XCTUnwrap(resource["uri"] as? String)
      XCTAssertNotNil(URL(string: uri))
      let contents = try result("resources/read", ["uri": uri])["contents"] as? [[String: Any]]
      XCTAssertEqual(
        contents?.first?["text"] as? String,
        try vault.read(XCTUnwrap(resource["name"] as? String)).text)
    }
    for uri in ["folio://note/..%2F밖.md", "file:///etc/passwd", "folio://note/없음.md"] {
      let error = try ask("resources/read", ["uri": uri])["error"] as? [String: Any]
      XCTAssertEqual(error?["code"] as? Int, -32002, uri)
    }
    for number in 0..<120 { _ = try vault.create("n\(number).md", text: "x") }
    let first = try result("resources/list")
    let second = try result("resources/list", ["cursor": try XCTUnwrap(first["nextCursor"])])
    XCTAssertEqual((second["resources"] as? [Any])?.count, 23)
    XCTAssertNil(second["nextCursor"])
  }

  func testPromptsAndCompletions() throws {
    let prompts = try XCTUnwrap(result("prompts/list")["prompts"] as? [[String: Any]])
    XCTAssertEqual(prompts.count, AgentPrompt.all.count)
    let summary = try result(
      "prompts/get", ["name": "summarize_note", "arguments": ["path": "일기.md"]])
    XCTAssertEqual((summary["messages"] as? [Any])?.count, 2)
    XCTAssertNotNil(try ask("prompts/get", ["name": "summarize_note"])["error"])
    let completion =
      try result(
        "completion/complete",
        [
          "ref": ["type": "ref/prompt", "name": "summarize_note"],
          "argument": ["name": "path", "value": "일"],
        ])["completion"] as? [String: Any]
    XCTAssertEqual(Set(completion?["values"] as? [String] ?? []), ["일기.md", "일/배포.md"])
  }

  func testInstructionsMatchThePermission() throws {
    let writing = try XCTUnwrap(result("initialize")["instructions"] as? String)
    XCTAssertTrue(writing.contains("dryRun"))
    let server = MCPServer(service: AgentService(vault: vault, indexDirectory: nil))
    let reading = server.handle(["jsonrpc": "2.0", "id": 1, "method": "initialize"])?["result"]
    XCTAssertTrue(
      try XCTUnwrap((reading as? [String: Any])?["instructions"] as? String).contains("read-only"))
  }
}
