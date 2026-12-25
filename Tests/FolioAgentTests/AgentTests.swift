import FolioCore
import XCTest

@testable import FolioAgent

final class AgentTests: XCTestCase {
  func temporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    addTeardownBlock { try? FileManager.default.removeItem(at: url) }
    return url
  }
  func testReadOnlyAndPatchVersionAndUniqueMatch() throws {
    let root = try temporaryDirectory()
    try Data("hello hello".utf8).write(to: root.appendingPathComponent("note.md"))
    let vault = try Vault(root: root)
    let readOnly = AgentService(vault: vault)
    XCTAssertThrowsError(
      try readOnly.call("create_note", arguments: ["path": "new.md", "text": "x"]))
    let service = AgentService(vault: vault, allowWrite: true)
    let version = try XCTUnwrap(
      service.call("read_note", arguments: ["path": "note.md"])["version"] as? String)
    XCTAssertThrowsError(
      try service.call(
        "patch_note",
        arguments: ["path": "note.md", "version": version, "old": "hello", "new": "bye"]))
    let preview = try service.call(
      "patch_note",
      arguments: [
        "path": "note.md", "version": version, "old": "hello hello", "new": "bye", "dryRun": true,
      ])
    XCTAssertEqual(preview["dryRun"] as? Bool, true)
    XCTAssertEqual(
      try String(contentsOf: root.appendingPathComponent("note.md"), encoding: .utf8), "hello hello"
    )
    try Data("external".utf8).write(to: root.appendingPathComponent("note.md"))
    XCTAssertThrowsError(
      try service.call(
        "patch_note",
        arguments: [
          "path": "note.md", "version": version, "old": "hello hello", "new": "bye",
          "dryRun": false,
        ]))
    XCTAssertEqual(
      try String(contentsOf: root.appendingPathComponent("note.md"), encoding: .utf8), "external")
  }
  func testMCPHandshakeAndReadOnlyTools() throws {
    let server = MCPServer(service: AgentService(vault: try Vault(root: temporaryDirectory())))
    let initialized = try XCTUnwrap(
      server.handle(["jsonrpc": "2.0", "id": 1, "method": "initialize"]))
    XCTAssertNotNil(initialized["result"])
    XCTAssertNil(server.handle(["jsonrpc": "2.0", "method": "notifications/initialized"]))
    let response = try XCTUnwrap(
      server.handle(["jsonrpc": "2.0", "id": 2, "method": "tools/list"]))
    let result = try XCTUnwrap(response["result"] as? [String: Any])
    let tools = try XCTUnwrap(result["tools"] as? [[String: Any]])
    XCTAssertEqual(
      tools.compactMap { $0["name"] as? String },
      MCPServer.toolNames(allowWrite: false))
    for tool in tools {
      XCTAssertEqual((tool["annotations"] as? [String: Any])?["readOnlyHint"] as? Bool, true)
    }
  }
  func testCursorPreservesOtherRegistrationAndRefusesConflicts() throws {
    let home = try temporaryDirectory()
    let folder = home.appendingPathComponent(".cursor")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let config = folder.appendingPathComponent("mcp.json")
    try Data(#"{"other":true,"mcpServers":{"other":{"command":"existing"}}}"#.utf8).write(
      to: config)
    let installer = AgentInstaller(home: home)
    let setup = AgentInstallation(
      agent: .cursor, executableURL: URL(fileURLWithPath: "/tmp/folio"),
      vaultURL: URL(fileURLWithPath: "/tmp/vault"))
    XCTAssertEqual(try installer.status(setup), .notInstalled)
    try installer.install(setup)
    XCTAssertEqual(try installer.status(setup), .installed)
    try installer.install(setup)
    let different = AgentInstallation(
      agent: .cursor, executableURL: URL(fileURLWithPath: "/tmp/other"), vaultURL: setup.vaultURL)
    XCTAssertEqual(try installer.status(different), .conflict)
    XCTAssertThrowsError(try installer.remove(different))
    try installer.remove(setup)
    let result = try XCTUnwrap(
      JSONSerialization.jsonObject(with: Data(contentsOf: config)) as? [String: Any])
    XCTAssertEqual(result["other"] as? Bool, true)
    XCTAssertNotNil((result["mcpServers"] as? [String: Any])?["other"])
  }
  func testRegistrationCanBeReadAndMovedToAnotherFolder() throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: home) }
    let installer = AgentInstaller(home: home)
    func setup(_ folder: String, writes: Bool) -> AgentInstallation {
      AgentInstallation(
        agent: .cursor, executableURL: URL(fileURLWithPath: "/Applications/Folio.app/folio"),
        vaultURL: URL(fileURLWithPath: folder), allowWrite: writes)
    }
    XCTAssertNil(try installer.registration(.cursor))
    try installer.install(setup("/tmp/메모", writes: false))
    try installer.replace(with: setup("/tmp/메모/여행", writes: true))
    let current = try XCTUnwrap(installer.registration(.cursor)?.installation)
    XCTAssertEqual(current.vaultURL.path, "/tmp/메모/여행")
    XCTAssertTrue(current.allowWrite)

    let config = home.appendingPathComponent(".cursor/mcp.json")
    let foreign = Data(#"{"mcpServers":{"folio":{"command":"/usr/bin/other","args":[]}}}"#.utf8)
    try foreign.write(to: config)
    let other = try XCTUnwrap(installer.registration(.cursor))
    XCTAssertNil(other.installation)
    XCTAssertEqual(other.command, "/usr/bin/other")
    XCTAssertThrowsError(try installer.replace(with: setup("/tmp/메모", writes: false)))
    XCTAssertEqual(try Data(contentsOf: config), foreign)
  }

  private func setup(_ agent: AgentKind, writes: Bool = false) -> AgentInstallation {
    AgentInstallation(
      agent: agent, executableURL: URL(fileURLWithPath: "/Applications/Folio.app/folio"),
      vaultURL: URL(fileURLWithPath: "/tmp/내 메모"), allowWrite: writes)
  }
  private func fakeTool(_ body: String, in home: URL) throws -> URL {
    let file = home.appendingPathComponent("tool-" + UUID().uuidString)
    try Data(body.utf8).write(to: file)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
    return file
  }
  private func object(_ file: URL) throws -> NSDictionary {
    try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? NSDictionary)
  }

  func testAntigravityStartsFromAnEmptyFileAndKeepsALink() throws {
    let home = try temporaryDirectory()
    let folder = home.appendingPathComponent(".gemini/config")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let real = home.appendingPathComponent("dotfiles.json")
    try Data().write(to: real)
    let config = folder.appendingPathComponent("mcp_config.json")
    try FileManager.default.createSymbolicLink(at: config, withDestinationURL: real)
    let installer = AgentInstaller(home: home, searchesSystem: false)
    try installer.install(setup(.antigravity))
    XCTAssertEqual(
      try object(real),
      [
        "mcpServers": [
          "folio": [
            "command": "/Applications/Folio.app/folio",
            "args": ["--vault", setup(.antigravity).vaultURL.path, "mcp"],
          ]
        ]
      ])
    XCTAssertNoThrow(try FileManager.default.destinationOfSymbolicLink(atPath: config.path))
    try installer.replace(with: setup(.antigravity, writes: true))
    XCTAssertEqual(try installer.status(setup(.antigravity, writes: true)), .installed)
    // The Antigravity tool writes this field itself. A server turned off there is not connected.
    for (disabled, status) in [(false, AgentInstallStatus.installed), (true, .conflict)] {
      let text = """
        {"mcpServers":{"folio":{"disabled":\(disabled),"command":"/Applications/Folio.app/folio",
        "args":["--vault","/tmp/내 메모","--allow-write","mcp"]}}}
        """
      try Data(text.utf8).write(to: real)
      XCTAssertEqual(try installer.status(setup(.antigravity, writes: true)), status)
    }
  }

  func testOpenCodeUsesTheFormatOfTheInstalledVersion() throws {
    let command = [
      "/Applications/Folio.app/folio", "--vault", setup(.openCode).vaultURL.path, "mcp",
    ]
    for (version, expected) in [
      (
        "1.19.6",
        ["mcp": ["folio": ["type": "local", "command": command, "enabled": true]]] as NSDictionary
      ),
      ("2.0.1", ["mcp": ["servers": ["folio": ["type": "local", "command": command]]]]),
    ] {
      let home = try temporaryDirectory()
      let tool = try fakeTool("#!/bin/sh\necho \(version)\n", in: home)
      let installer = AgentInstaller(home: home, tools: [.openCode: tool], searchesSystem: false)
      XCTAssertTrue(installer.isAvailable(.openCode))
      try installer.install(setup(.openCode))
      let file = home.appendingPathComponent(".config/opencode/opencode.json")
      XCTAssertEqual(try object(file), expected)
      XCTAssertEqual(
        try installer.registration(.openCode)?.installation?.vaultURL.path, "/tmp/내 메모")
      try installer.remove(setup(.openCode))
      XCTAssertNil(try installer.registration(.openCode))
    }
  }

  func testOpenCodeFileWithCommentsIsReadButNotRewritten() throws {
    let home = try temporaryDirectory()
    let folder = home.appendingPathComponent(".config/opencode")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let file = folder.appendingPathComponent("opencode.jsonc")
    let text = Data("{\n  // 내 설정\n  \"theme\": \"dark\",\n}".utf8)
    try text.write(to: file)
    let installer = AgentInstaller(home: home, searchesSystem: false)
    XCTAssertEqual(try installer.status(setup(.openCode)), .notInstalled)
    XCTAssertThrowsError(try installer.install(setup(.openCode))) {
      XCTAssertEqual(($0 as? AgentFailure)?.code, "unsupported_config")
    }
    XCTAssertEqual(try Data(contentsOf: file), text)
    XCTAssertEqual(try installer.status(setup(.openCode)), .notInstalled)
  }

  func testGrokUsesUserScopeCommands() throws {
    let home = try temporaryDirectory()
    // Prints what `grok mcp list --json` prints: flat transport fields, name, scope and enabled.
    let tool = try fakeTool(
      #"""
      #!/usr/bin/python3
      import json, os, sys
      path = os.path.join(os.environ['HOME'], 'grok.json')
      servers = json.load(open(path)) if os.path.exists(path) else [{'name': 'other', 'scope': 'user', 'enabled': True, 'url': 'https://example.com'}]
      action = sys.argv[2]
      if action == 'list':
          print(json.dumps(servers))
      elif action == 'add':
          assert sys.argv[3:7] == ['--scope', 'user', 'folio', '--']
          servers.append({'name': 'folio', 'scope': 'user', 'enabled': True, 'command': sys.argv[7], 'args': sys.argv[8:]})
      elif action == 'remove':
          assert sys.argv[3:] == ['--scope', 'user', 'folio']
          servers = [x for x in servers if x['name'] != 'folio']
      json.dump(servers, open(path, 'w'))
      """#, in: home)
    let installer = AgentInstaller(home: home, tools: [.grok: tool], searchesSystem: false)
    XCTAssertNil(try installer.registration(.grok))
    try installer.install(setup(.grok))
    try installer.replace(with: setup(.grok, writes: true))
    XCTAssertEqual(try installer.registration(.grok)?.installation?.allowWrite, true)
    try installer.remove(setup(.grok, writes: true))
    XCTAssertNil(try installer.registration(.grok))
    XCTAssertFalse(AgentInstaller(home: home, searchesSystem: false).isAvailable(.grok))
  }

  func testManualCommandQuotesPathsForTheShell() throws {
    let setup = AgentInstallation(
      agent: .claudeCode, executableURL: URL(fileURLWithPath: "/Applications/Folio.app/folio"),
      vaultURL: URL(fileURLWithPath: "/tmp/내 메모's"))
    let command = try XCTUnwrap(AgentInstaller.command(setup))
    let process = Process()
    let output = Pipe()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = ["-c", "claude() { printf '%s\\n' \"$@\"; }; " + command]
    process.standardOutput = output
    try process.run()
    let lines = String(
      decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self
    ).split(separator: "\n").map(String.init)
    XCTAssertEqual(
      lines.suffix(4), ["/Applications/Folio.app/folio", "--vault", "/tmp/내 메모's", "mcp"])
  }

  func testCodexInstallerUsesScopedCommandsAndPreservesOtherServer() throws {
    let home = try temporaryDirectory()
    let fake = home.appendingPathComponent("fake-codex")
    let script = #"""
      #!/usr/bin/python3
      import json, os, sys
      path = os.path.join(os.environ['HOME'], 'fake-servers.json')
      servers = json.load(open(path)) if os.path.exists(path) else [{'name':'other','transport':{'type':'stdio','command':'other','args':[]}}]
      action = sys.argv[2]
      if action == 'list':
          print(json.dumps(servers))
      elif action == 'add':
          assert sys.argv[3:5] == ['folio', '--']
          servers.append({'name':'folio','enabled':True,'transport':{'type':'stdio','command':sys.argv[5],'args':sys.argv[6:],'env':None,'env_vars':[],'cwd':None},'startup_timeout_sec':None,'tool_timeout_sec':None,'disabled_reason':None,'auth_status':'unsupported'})
          json.dump(servers, open(path, 'w'))
      elif action == 'remove':
          assert sys.argv[3:] == ['folio']
          json.dump([x for x in servers if x['name'] != 'folio'], open(path, 'w'))
      else:
          sys.exit(1)
      """#
    try Data(script.utf8).write(to: fake)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: fake.path)
    let installer = AgentInstaller(home: home, tools: [.codex: fake])
    let setup = AgentInstallation(
      agent: .codex, executableURL: URL(fileURLWithPath: "/tmp/folio"),
      vaultURL: URL(fileURLWithPath: "/tmp/vault"))
    XCTAssertEqual(try installer.status(setup), .notInstalled)
    try installer.install(setup)
    XCTAssertEqual(try installer.status(setup), .installed)
    try installer.remove(setup)
    XCTAssertEqual(try installer.status(setup), .notInstalled)
    let stored = try XCTUnwrap(
      JSONSerialization.jsonObject(
        with: Data(contentsOf: home.appendingPathComponent("fake-servers.json")))
        as? [[String: Any]])
    XCTAssertEqual(stored.count, 1)
    XCTAssertEqual(stored.first?["name"] as? String, "other")
  }
  func testSearchRefreshesAnInjectedIndex() throws {
    let root = try temporaryDirectory()
    try Data("# Journey\nKyoto plans".utf8).write(to: root.appendingPathComponent("trip.md"))
    let service = AgentService(vault: try Vault(root: root), indexDirectory: nil)
    let result = try service.call("search_notes", arguments: ["query": "Kyoto"])
    let notes = try XCTUnwrap(result["notes"] as? [[String: Any]])
    XCTAssertEqual(notes.first?["path"] as? String, "trip.md")
  }
  func testClaudeInstallerUsesUserScopeAndPreservesOtherSettings() throws {
    let home = try temporaryDirectory()
    let fake = home.appendingPathComponent("fake-claude")
    let script = #"""
      #!/usr/bin/python3
      import json, os, sys
      path = os.path.join(os.environ['HOME'], '.claude.json')
      config = json.load(open(path)) if os.path.exists(path) else {'other': True, 'mcpServers': {'other': {'command': 'existing'}}}
      if sys.argv[2] == 'add':
          assert sys.argv[3:9] == ['--scope', 'user', '--transport', 'stdio', 'folio', '--']
          config['mcpServers']['folio'] = {'type': 'stdio', 'command': sys.argv[9], 'args': sys.argv[10:], 'env': {}}
      elif sys.argv[2] == 'remove':
          assert sys.argv[3:] == ['--scope', 'user', 'folio']
          del config['mcpServers']['folio']
      else:
          sys.exit(1)
      json.dump(config, open(path, 'w'))
      """#
    try Data(script.utf8).write(to: fake)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: fake.path)
    let installer = AgentInstaller(home: home, tools: [.claudeCode: fake])
    let setup = AgentInstallation(
      agent: .claudeCode, executableURL: URL(fileURLWithPath: "/tmp/folio"),
      vaultURL: URL(fileURLWithPath: "/tmp/vault"))
    try installer.install(setup)
    XCTAssertEqual(try installer.status(setup), .installed)
    try installer.remove(setup)
    let config = try XCTUnwrap(
      JSONSerialization.jsonObject(
        with: Data(contentsOf: home.appendingPathComponent(".claude.json"))) as? [String: Any])
    XCTAssertEqual(config["other"] as? Bool, true)
    XCTAssertNotNil((config["mcpServers"] as? [String: Any])?["other"])
  }
  func testPatchRejectsOverlappingMatches() throws {
    let root = try temporaryDirectory()
    try Data("aaa".utf8).write(to: root.appendingPathComponent("note.md"))
    let service = AgentService(vault: try Vault(root: root), allowWrite: true)
    let version = try XCTUnwrap(
      service.call("read_note", arguments: ["path": "note.md"])["version"] as? String)
    XCTAssertThrowsError(
      try service.call(
        "patch_note",
        arguments: [
          "path": "note.md", "version": version, "old": "aa", "new": "b", "dryRun": false,
        ]))
    XCTAssertEqual(
      try String(contentsOf: root.appendingPathComponent("note.md"), encoding: .utf8), "aaa")
  }

  func testLocalAgentCLIsInDisposableHomes() throws {
    let env = ProcessInfo.processInfo.environment
    guard let codex = env["FOLIO_TEST_CODEX"], let claude = env["FOLIO_TEST_CLAUDE"],
      let executable = env["FOLIO_TEST_CLI"]
    else {
      throw XCTSkip(
        "Set FOLIO_TEST_CODEX, FOLIO_TEST_CLAUDE and FOLIO_TEST_CLI for local integration")
    }
    for agent in [AgentKind.codex, .claudeCode] {
      let home = try temporaryDirectory()
      let notes = home.appending(path: "한글 메모")
      try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: false)
      try FileManager.default.createDirectory(
        at: home.appending(path: ".codex"), withIntermediateDirectories: false)
      let installer = AgentInstaller(
        home: home,
        tools: [
          .codex: URL(fileURLWithPath: codex), .claudeCode: URL(fileURLWithPath: claude),
        ])
      let setup = AgentInstallation(
        agent: agent, executableURL: URL(fileURLWithPath: executable),
        vaultURL: notes, allowWrite: false)
      XCTAssertEqual(try installer.status(setup), .notInstalled)
      try installer.install(setup)
      XCTAssertEqual(try installer.status(setup), .installed)
      try installer.remove(setup)
      XCTAssertEqual(try installer.status(setup), .notInstalled)
      print("FOLIO installer \(agent.rawValue) passed")
    }
  }

  func testMCPProtocolNegotiationAndInvalidPatchFlag() throws {
    let vault = try Vault(root: temporaryDirectory())
    let original = try vault.create("example.md", text: "original")
    let server = MCPServer(service: AgentService(vault: vault, allowWrite: true), allowWrite: true)
    for version in ["2025-11-25", "2025-06-18", "2025-03-26"] {
      let response = server.handle([
        "jsonrpc": "2.0", "id": 1, "method": "initialize", "params": ["protocolVersion": version],
      ])
      XCTAssertEqual(
        (response?["result"] as? [String: Any])?["protocolVersion"] as? String, version)
    }
    let arguments: [String: Any] = [
      "path": "example.md", "version": original.version, "old": "original", "new": "changed",
      "dryRun": 0,
    ]
    let response = server.handle([
      "jsonrpc": "2.0", "id": 2, "method": "tools/call",
      "params": ["name": "patch_note", "arguments": arguments],
    ])
    XCTAssertEqual((response?["result"] as? [String: Any])?["isError"] as? Bool, true)
    XCTAssertEqual(try vault.read("example.md").text, "original")
  }

  func testSearchIncludesLineNumberAndOriginalExcerpt() throws {
    let root = try temporaryDirectory()
    let vault = try Vault(root: root)
    _ = try vault.create("memo.md", text: "# 메모\r\n\r\n첫 문장\r\nFolio 한글 본문")
    let service = AgentService(vault: vault, indexDirectory: nil)
    let result = try service.call("search_notes", arguments: ["query": "folio"])
    let note = try XCTUnwrap((result["notes"] as? [[String: Any]])?.first)
    XCTAssertEqual(note["line"] as? Int, 4)
    XCTAssertEqual(note["excerpt"] as? String, "Folio 한글 본문")
  }
}
