import FolioAgent
import FolioCore
import FolioStrings
import SwiftUI

extension AgentKind {
  var label: String {
    switch self {
    case .codex: "Codex"
    case .claudeCode: "Claude Code"
    case .cursor: "Cursor"
    case .antigravity: "Antigravity"
    case .grok: "Grok"
    case .openCode: "OpenCode"
    }
  }
  var symbol: String {
    switch self {
    case .codex: "chevron.left.forwardslash.chevron.right"
    case .claudeCode: "terminal"
    case .cursor: "cursorarrow.rays"
    case .antigravity: "arrow.up.circle"
    case .grok: "slash.circle"
    case .openCode: "curlybraces"
    }
  }
}

/// What the settings show for one agent, compared with the folder and permission chosen there.
enum AgentConnection: Equatable {
  case checking, unavailable, disconnected
  case connected(folder: URL, allowWrite: Bool, matches: Bool)
  case foreign(command: String)
  case failed(String)

  init(_ agent: AgentKind, installer: AgentInstaller, wanted: AgentInstallation) {
    guard installer.isAvailable(agent) else {
      self = .unavailable
      return
    }
    do {
      guard let registration = try installer.registration(agent) else {
        self = .disconnected
        return
      }
      guard let current = registration.installation else {
        self = .foreign(command: registration.command)
        return
      }
      self = .connected(
        folder: current.vaultURL, allowWrite: current.allowWrite,
        matches: current.vaultURL.path == wanted.vaultURL.path
          && current.allowWrite == wanted.allowWrite
          && current.executableURL.path == wanted.executableURL.path)
    } catch { self = .failed(agentMessage(error)) }
  }
}

func agentMessage(_ error: any Error) -> String {
  switch (error as? AgentFailure)?.code {
  case "installer_error":
    L("Could not read or change the agent’s settings. Check that the agent runs normally.")
  case "unsupported_config":
    L(
      "The settings file has comments or a different format, so it was not changed. Paste the text from Manual Setup below."
    )
  case "registration_conflict": L("Another folio server is registered, so nothing was changed.")
  default: error.localizedDescription
  }
}

struct ServerCheck: Equatable, Sendable {
  let version: String
  let tools: [String]
  let milliseconds: Int

  /// Starts the server the way an agent does and asks for its tools.
  static func run(_ installation: AgentInstallation) throws -> ServerCheck {
    guard FileManager.default.isExecutableFile(atPath: installation.executableURL.path) else {
      throw AgentFailure("helper", L("The MCP server is missing from the Folio app."))
    }
    let process = Process()
    process.executableURL = installation.executableURL
    process.arguments =
      ["--vault", installation.vaultURL.path]
      + (installation.allowWrite ? ["--allow-write"] : []) + ["mcp"]
    let input = Pipe()
    let output = Pipe()
    process.standardInput = input
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    let start = ContinuousClock.now
    try process.run()
    let requests = """
      {"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"Folio","version":"1"}}}
      {"jsonrpc":"2.0","method":"notifications/initialized"}
      {"jsonrpc":"2.0","id":2,"method":"tools/list"}

      """
    try input.fileHandleForWriting.write(contentsOf: Data(requests.utf8))
    try input.fileHandleForWriting.close()
    let answers = output.fileHandleForReading.readDataToEndOfFile().split(separator: 10)
    process.waitUntilExit()
    let elapsed = start.duration(to: .now)
    func result(_ line: Data) throws -> [String: Any]? {
      (try JSONSerialization.jsonObject(with: line) as? [String: Any])?["result"] as? [String: Any]
    }
    guard process.terminationStatus == 0, answers.count == 2,
      let server = try result(Data(answers[0]))?["serverInfo"] as? [String: Any],
      let tools = try result(Data(answers[1]))?["tools"] as? [[String: Any]],
      case let names = tools.compactMap({ $0["name"] as? String }),
      names == MCPServer.toolNames(allowWrite: installation.allowWrite)
    else { throw AgentFailure("server", L("The server did not send a valid response.")) }
    return ServerCheck(
      version: server["version"] as? String ?? "", tools: names,
      milliseconds: Int(elapsed / .milliseconds(1)))
  }
}

func toolSummary(_ name: String) -> String? {
  switch name {
  case "get_overview": L("Folders, tags and recent notes at a glance")
  case "list_notes": L("List notes and folders")
  case "search_notes": L("Search titles and text")
  case "read_note": L("Read a note with its version")
  case "read_notes": L("Read several notes at once")
  case "get_outline": L("Read the headings of a note")
  case "get_links": L("Links and backlinks of a note")
  case "check_links": L("Find broken links")
  case "list_tags": L("List tags")
  case "list_tasks": L("List tasks")
  case "list_revisions": L("List the revisions of a note")
  case "read_revision": L("Read an earlier version")
  case "read_workbook": L("Read the cells of a workbook")
  case "create_note": L("Create a note, never over an existing one")
  case "create_folder": L("Create a folder")
  case "append_to_note": L("Add text to a note")
  case "patch_note": L("Replace one part, unless the note has changed")
  case "replace_section": L("Replace the text under a heading")
  case "set_properties": L("Change the properties of a note")
  case "set_dates": L("Change the dates of a note")
  case "set_task": L("Check or uncheck a task")
  case "restore_revision": L("Restore an earlier version")
  case "save_artifact": L("Save an artifact or web page")
  case "create_workbook": L("Create a workbook")
  case "update_cells": L("Change cells in a workbook")
  default: nil
  }
}

struct AgentSettings: View {
  let model: Workspace
  let installer: AgentInstaller
  @State private var folder = ""
  @State private var allowWrite = false
  @State private var connections: [AgentKind: AgentConnection] = [:]
  @State private var adopted = false
  @State private var busy: AgentKind?
  @State private var pending: Change?
  @State private var failure: String?
  @State private var check: Result<ServerCheck, AgentFailure>?
  @State private var checking = false
  @State private var client = AgentKind.claudeCode
  @State private var copied = false

  private struct Change: Equatable {
    let agent: AgentKind
    let removes: Bool
  }
  private struct Wanted: Hashable {
    let root: URL?
    let folder: String
    let allowWrite: Bool
  }
  private var helper: URL {
    if Bundle.main.bundleURL.pathExtension == "app" {
      return Bundle.main.bundleURL.appending(path: "Contents/Helpers/folio")
    }
    return Bundle.main.executableURL!.deletingLastPathComponent().appending(path: "folio-cli")
  }

  private func installation(_ agent: AgentKind, root: URL) -> AgentInstallation {
    AgentInstallation(
      agent: agent, executableURL: helper,
      vaultURL: folder.isEmpty ? root : root.appending(path: folder), allowWrite: allowWrite)
  }

  var body: some View {
    if let root = model.vault?.root {
      Form {
        scopeSection
        agentSection(root)
        serverSection(root)
        manualSection(root)
      }
      .formStyle(.grouped).scrollContentBackground(.hidden)
      .task(id: Wanted(root: root, folder: folder, allowWrite: allowWrite)) {
        check = nil
        failure = nil
        await refresh(root)
      }
      .confirmationDialog(
        pending.map {
          $0.removes ? L("Disconnect \($0.agent.label)?") : L("Connect to \($0.agent.label)?")
        }
          ?? "",
        isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
        presenting: pending
      ) { change in
        Button(
          change.removes ? L("Disconnect") : L("Connect"), role: change.removes ? .destructive : nil
        ) {
          apply(change, root: root)
        }
        Button(L("Cancel"), role: .cancel) {}
      } message: { change in
        Text(
          change.removes
            ? L(
              "This removes the folio server from the user settings of \(change.agent.label). Your notes stay as they are."
            )
            : L(
              "This adds the folio server to the user settings.\nFolder: \(installation(change.agent, root: root).vaultURL.path)\nAccess: \(permission(allowWrite))"
            )
        )
      }
    } else {
      ContentUnavailableView(
        L("No Open Vault"), systemImage: "folder",
        description: Text(L("Open a vault to choose the folder and access for agents.")))
    }
  }

  static func scopeFolders(_ folders: [String]) -> [String] {
    folders.filter { !$0.isEmpty && !$0.hasPrefix(".") && !$0.contains("/") }
  }

  private var scopeSection: some View {
    Section {
      Picker(L("Folder"), selection: $folder) {
        Text(L("Entire vault (\(model.name))")).tag("")
        ForEach(Self.scopeFolders(model.snapshot.folders), id: \.self) { Text($0).tag($0) }
      }
      Picker(L("Access"), selection: $allowWrite) {
        Text(L("Read only")).tag(false)
        Text(L("Read and write")).tag(true)
      }.pickerStyle(.segmented)
    } header: {
      Text(L("Scope"))
    } footer: {
      Text(
        allowWrite
          ? L(
            "Agents can create notes and change parts of them. The text before each change stays in the revision history."
          )
          : L("Agents can only find and read notes.")
      ).foregroundStyle(.secondary)
      Text(
        L(
          "Claude can save the artifacts it makes, for example in Claude Code, in this vault. They open as full pages and have a claude badge in the note list. Saving needs read and write access."
        )
      ).foregroundStyle(.secondary)
    }
  }

  private func agentSection(_ root: URL) -> some View {
    Section {
      ForEach(AgentKind.allCases, id: \.self) { agent in
        agentRow(agent, root: root)
      }
      if let failure {
        Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
      }
    } header: {
      HStack {
        Text(L("Agent"))
        Spacer()
        Button {
          Task { await refresh(root) }
        } label: {
          Label(L("Refresh"), systemImage: "arrow.clockwise").font(.system(size: 11)).hitTarget(6)
        }.buttonStyle(.plain).foregroundStyle(.secondary).disabled(busy != nil)
      }
    } footer: {
      Text(L("Restart the agent after you connect or change it.")).foregroundStyle(.secondary)
    }
  }

  private func agentRow(_ agent: AgentKind, root: URL) -> some View {
    let connection = connections[agent] ?? .checking
    return HStack(spacing: 12) {
      Image(systemName: agent.symbol).font(.system(size: 14, weight: .medium))
        .frame(width: 32, height: 32)
        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
      VStack(alignment: .leading, spacing: 3) {
        HStack(spacing: 7) {
          Text(agent.label).fontWeight(.medium)
          status(connection)
        }
        Text(detail(connection, root: root)).font(.system(size: 11)).foregroundStyle(.secondary)
          .lineLimit(2).truncationMode(.middle)
      }
      Spacer(minLength: 8)
      if busy == agent || connection == .checking {
        ProgressView().controlSize(.small)
      } else {
        switch connection {
        case .disconnected:
          Button(L("Connect…")) { pending = Change(agent: agent, removes: false) }
        case .connected(_, _, let matches):
          if !matches {
            Button(L("Apply Changes…")) { pending = Change(agent: agent, removes: false) }
          }
          Button(L("Disconnect…")) { pending = Change(agent: agent, removes: true) }
        default: EmptyView()
        }
      }
    }
    .padding(.vertical, 3).disabled(busy != nil || model.isolated)
  }

  private func status(_ connection: AgentConnection) -> some View {
    let (title, color): (String, Color) =
      switch connection {
      case .checking: (L("Checking"), .secondary)
      case .unavailable: (L("Not installed"), .secondary)
      case .disconnected: (L("Not connected"), .secondary)
      case .connected(_, _, true): (L("Connected"), .green)
      case .connected(_, _, false): (L("Different settings"), .orange)
      case .foreign: (L("Added manually"), .orange)
      case .failed: (L("Check failed"), .orange)
      }
    return HStack(spacing: 4) {
      Circle().fill(color).frame(width: 6, height: 6)
      Text(title).font(.system(size: 11)).foregroundStyle(.secondary)
    }
  }

  private func detail(_ connection: AgentConnection, root: URL) -> String {
    switch connection {
    case .checking: return L("Reading the registration.")
    case .unavailable: return L("Not found on this Mac.")
    case .disconnected: return L("Connects with the folder and access chosen above.")
    case .connected(let folder, let writes, _):
      let name =
        folder.path == root.path
        ? L("Entire vault")
        : folder.path.hasPrefix(root.path + "/")
          ? String(folder.path.dropFirst(root.path.count + 1))
          : (folder.path as NSString).abbreviatingWithTildeInPath
      return "\(name) · \(permission(writes))"
    case .foreign:
      return L(
        "There is a folio server that Folio did not add. Remove it in the agent’s settings, then connect."
      )
    case .failed(let message): return message
    }
  }

  private func permission(_ writes: Bool) -> String {
    writes ? L("Read and write") : L("Read only")
  }

  private func serverSection(_ root: URL) -> some View {
    Section {
      LabeledContent {
        HStack(spacing: 10) {
          if checking {
            ProgressView().controlSize(.small)
          } else {
            switch check {
            case .success(let result):
              Label(
                L(
                  "Working · Version \(result.version) · Tools: \(result.tools.count) · \(result.milliseconds) ms"
                ),
                systemImage: "checkmark.circle.fill"
              ).foregroundStyle(.green)
            case .failure(let error):
              Label(error.localizedDescription, systemImage: "xmark.circle.fill")
                .foregroundStyle(.orange)
            case nil: EmptyView()
            }
          }
          Button(L("Test")) { runCheck(root) }.disabled(checking)
        }
      } label: {
        Text(L("Local server"))
        Text(
          L("Uses stdio. The agent runs it on this Mac when needed, and it opens no network port."))
      }
      ForEach(MCPServer.toolNames(allowWrite: true), id: \.self) { name in
        let writes = !MCPServer.toolNames(allowWrite: false).contains(name)
        HStack(spacing: 10) {
          Text(name).font(.system(size: 12, design: .monospaced)).frame(
            width: 124, alignment: .leading)
          Text(toolSummary(name) ?? "").foregroundStyle(.secondary)
          Spacer(minLength: 8)
          Text(writes ? (allowWrite ? L("Write") : L("Not allowed")) : L("Read")).font(
            .system(size: 11, weight: .medium)
          )
          .foregroundStyle(writes && allowWrite ? Color.orange : .secondary)
          .padding(.horizontal, 7).padding(.vertical, 2)
          .background(.primary.opacity(0.06), in: Capsule())
        }.opacity(writes && !allowWrite ? 0.5 : 1)
      }
    } header: {
      Text(L("MCP Server and Tools"))
    }
  }

  private func manualSection(_ root: URL) -> some View {
    let text = manualText(root)
    return Section {
      Picker(L("Agent"), selection: $client) {
        ForEach(AgentKind.allCases, id: \.self) { Text($0.label).tag($0) }
      }
      VStack(alignment: .trailing, spacing: 8) {
        Text(text).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading).padding(10)
          .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
        Button {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(text, forType: .string)
          copied = true
        } label: {
          Label(copied ? L("Copied") : L("Copy"), systemImage: copied ? "checkmark" : "doc.on.doc")
        }
      }.onChange(of: text) { copied = false }
    } header: {
      Text(L("Manual Setup"))
    } footer: {
      Text(
        manualFile.map {
          L("Merge this into \($0). Other apps that use mcpServers can take the text for Cursor.")
        }
          ?? L("Remove a server you added in Terminal from the agent, not here.")
      )
      .foregroundStyle(.secondary)
    }
  }

  private var manualFile: String? {
    switch client {
    case .cursor: "~/.cursor/mcp.json"
    case .openCode: "~/.config/opencode/opencode.json"
    default: nil
    }
  }

  private func manualText(_ root: URL) -> String {
    let setup = installation(client, root: root)
    return AgentInstaller.command(setup) ?? (try? AgentInstaller.configuration(setup)) ?? ""
  }

  private func refresh(_ root: URL) async {
    let installer = installer
    await withTaskGroup(of: (AgentKind, AgentConnection).self) { group in
      for agent in AgentKind.allCases {
        let wanted = installation(agent, root: root)
        group.addTask {
          await Task.detached {
            (agent, AgentConnection(agent, installer: installer, wanted: wanted))
          }.value
        }
      }
      for await (agent, connection) in group where !Task.isCancelled {
        connections[agent] = connection
      }
    }
    guard !Task.isCancelled, !adopted else { return }
    adopted = true
    // Start from what is already connected instead of reporting it as different.
    for case .connected(let current, let writes, false) in connections.values {
      let name =
        current.path == root.path ? "" : String(current.path.dropFirst(root.path.count + 1))
      guard
        current.path == root.path
          || (current.path.hasPrefix(root.path + "/")
            && Self.scopeFolders(model.snapshot.folders).contains(name))
      else { continue }
      folder = name
      allowWrite = writes
      break
    }
  }

  private func apply(_ change: Change, root: URL) {
    let wanted = installation(change.agent, root: root)
    let installer = installer
    busy = change.agent
    failure = nil
    Task {
      defer { busy = nil }
      do {
        try await Task.detached {
          if change.removes {
            if let current = try installer.registration(change.agent)?.installation {
              try installer.remove(current)
            }
          } else {
            _ = try ServerCheck.run(wanted)
            try installer.replace(with: wanted)
          }
        }.value
      } catch { failure = "\(change.agent.label): \(agentMessage(error))" }
      await refresh(root)
    }
  }

  private func runCheck(_ root: URL) {
    let wanted = installation(.codex, root: root)
    checking = true
    Task {
      defer { checking = false }
      check = await Task.detached {
        do { return .success(try ServerCheck.run(wanted)) } catch {
          return .failure(
            error as? AgentFailure ?? AgentFailure("server", error.localizedDescription))
        }
      }.value
    }
  }
}
