import Foundation

public enum AgentKind: String, CaseIterable, Sendable {
  case codex, claudeCode, cursor, antigravity, grok, openCode

  /// The command line tool, when the agent has one that Folio runs.
  var tool: String? {
    switch self {
    case .codex: "codex"
    case .claudeCode: "claude"
    case .grok: "grok"
    case .openCode: "opencode"
    case .cursor, .antigravity: nil
    }
  }
}
public enum AgentInstallStatus: Equatable, Sendable { case notInstalled, installed, conflict }
public struct AgentInstallation: Sendable {
  public let agent: AgentKind
  public let executableURL: URL
  public let vaultURL: URL
  public let allowWrite: Bool
  public init(agent: AgentKind, executableURL: URL, vaultURL: URL, allowWrite: Bool = false) {
    self.agent = agent
    self.executableURL = executableURL
    self.vaultURL = vaultURL
    self.allowWrite = allowWrite
  }
}
/// The `folio` server an agent currently has, whoever added it.
public struct AgentRegistration: Sendable {
  /// Set only when Folio added the entry and it is unchanged, so Folio may replace or remove it.
  public let installation: AgentInstallation?
  public let command: String
}
public struct AgentInstaller: Sendable {
  private let home: URL
  private let tools: [AgentKind: URL]
  private let searchesSystem: Bool
  /// `tools` replaces the lookup of a command line tool. With `searchesSystem` off, only those
  /// tools and files under `home` count.
  public init(
    home: URL = FileManager.default.homeDirectoryForCurrentUser, tools: [AgentKind: URL] = [:],
    searchesSystem: Bool = true
  ) {
    self.home = home
    self.tools = tools
    self.searchesSystem = searchesSystem
  }
  private static func arguments(_ installation: AgentInstallation) -> [String] {
    ["--vault", installation.vaultURL.path] + (installation.allowWrite ? ["--allow-write"] : []) + [
      "mcp"
    ]
  }
  /// The shell command that registers the server, or nil for an agent without a command line tool.
  public static func command(_ installation: AgentInstallation) -> String? {
    let server = ([installation.executableURL.path] + arguments(installation)).map(quoted)
    let prefix =
      switch installation.agent {
      case .codex: "codex mcp add folio --"
      case .claudeCode: "claude mcp add --scope user --transport stdio folio --"
      case .antigravity: "agy mcp add folio --"
      case .grok: "grok mcp add --scope user folio --"
      case .cursor, .openCode: ""
      }
    return prefix.isEmpty ? nil : prefix + " " + server.joined(separator: " ")
  }
  private static func quoted(_ argument: String) -> String {
    let plain = argument.unicodeScalars.allSatisfy {
      $0.isASCII && (CharacterSet.alphanumerics.contains($0) || "/-_.".unicodeScalars.contains($0))
    }
    return plain ? argument : "'" + argument.replacingOccurrences(of: "'", with: "'\\''") + "'"
  }
  /// The JSON for clients that are set up with a file.
  public static func configuration(_ installation: AgentInstallation) throws -> String {
    let entry = jsonEntry(installation, openCodeV2: false)
    let object: [String: Any] =
      installation.agent == .openCode
      ? ["mcp": ["folio": entry]] : ["mcpServers": ["folio": entry]]
    let data = try JSONSerialization.data(
      withJSONObject: object,
      options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    return String(decoding: data, as: UTF8.self)
  }
  private static func jsonEntry(_ installation: AgentInstallation, openCodeV2: Bool) -> [String:
    Any]
  {
    guard installation.agent == .openCode else {
      return ["command": installation.executableURL.path, "args": arguments(installation)]
    }
    var entry: [String: Any] = [
      "type": "local", "command": [installation.executableURL.path] + arguments(installation),
    ]
    if !openCodeV2 { entry["enabled"] = true }
    return entry
  }
  private enum Entry {
    case missing, malformed
    case found([String: Any])
  }
  private func entry(_ agent: AgentKind) throws -> Entry {
    switch agent {
    case .cursor, .claudeCode, .antigravity:
      guard let value = (try jsonConfig(agent)["mcpServers"] as? [String: Any])?["folio"]
      else { return .missing }
      return (value as? [String: Any]).map(Entry.found) ?? .malformed
    case .openCode:
      for url in openCodeFiles where FileManager.default.fileExists(atPath: url.path) {
        guard let servers = try readJSON(url, comments: true)["mcp"] as? [String: Any],
          let value = (servers["servers"] as? [String: Any])?["folio"] ?? servers["folio"]
        else { continue }
        guard var fields = value as? [String: Any] else { return .malformed }
        // OpenCode keeps the executable and its arguments in one list.
        if let command = fields["command"] as? [String], let executable = command.first {
          fields["command"] = executable
          fields["args"] = Array(command.dropFirst())
        }
        return .found(fields)
      }
      return .missing
    case .codex, .grok:
      let output = try runCLI(agent, ["mcp", "list", "--json"])
      guard let list = try JSONSerialization.jsonObject(with: output) as? [[String: Any]] else {
        throw AgentFailure("installer_error", "Could not inspect the MCP configuration")
      }
      return list.first { $0["name"] as? String == "folio" }.map(Entry.found) ?? .missing
    }
  }
  public func registration(_ agent: AgentKind) throws -> AgentRegistration? {
    let entry = try entry(agent)
    switch entry {
    case .missing: return nil
    case .malformed: return AgentRegistration(installation: nil, command: "")
    case .found(let fields):
      let server = fields["transport"] as? [String: Any] ?? fields
      let command = server["command"] as? String ?? server["url"] as? String ?? ""
      let arguments = server["args"] as? [String] ?? []
      guard command.hasPrefix("/"), arguments.count >= 3, arguments[0] == "--vault" else {
        return AgentRegistration(installation: nil, command: command)
      }
      let installation = AgentInstallation(
        agent: agent, executableURL: URL(fileURLWithPath: command),
        vaultURL: URL(fileURLWithPath: arguments[1]),
        allowWrite: arguments.contains("--allow-write"))
      return AgentRegistration(
        installation: status(installation, entry: entry) == .installed ? installation : nil,
        command: command)
    }
  }
  /// Moves Folio's own entry to another folder, permission or app location.
  public func replace(with installation: AgentInstallation) throws {
    guard let current = try registration(installation.agent) else {
      return try install(installation)
    }
    guard let previous = current.installation else {
      throw AgentFailure("registration_conflict", "An existing Folio registration differs")
    }
    try remove(previous)
    do { try install(installation) } catch {
      try? install(previous)
      throw error
    }
  }
  public func isAvailable(_ agent: AgentKind) -> Bool {
    switch agent {
    case .codex, .claudeCode, .grok: return executable(agent) != nil
    case .cursor: return isPresent("Cursor.app", folders: [".cursor"])
    case .antigravity:
      return isPresent(
        "Antigravity.app", folders: [".gemini/antigravity", ".gemini/antigravity-cli"])
    case .openCode:
      return executable(agent) != nil
        || isPresent("OpenCode.app", folders: [".config/opencode"])
    }
  }
  private func isPresent(_ app: String, folders: [String]) -> Bool {
    let places =
      (folders + ["Applications/" + app]).map { home.appendingPathComponent($0) }
      + (searchesSystem ? [URL(fileURLWithPath: "/Applications/" + app)] : [])
    return places.contains { FileManager.default.fileExists(atPath: $0.path) }
  }
  public func status(_ installation: AgentInstallation) throws -> AgentInstallStatus {
    status(installation, entry: try entry(installation.agent))
  }
  private func status(_ installation: AgentInstallation, entry: Entry) -> AgentInstallStatus {
    let fields: [String: Any]
    switch entry {
    case .missing: return .notInstalled
    case .malformed: return .conflict
    case .found(let found): fields = found
    }
    let nested = fields["transport"] as? [String: Any] ?? fields
    guard nested["command"] as? String == installation.executableURL.path,
      nested["args"] as? [String] == Self.arguments(installation)
    else { return .conflict }
    let allowed: Set<String> =
      switch installation.agent {
      case .codex:
        [
          "name", "transport", "enabled", "startup_timeout_sec", "tool_timeout_sec", "auth_status",
          "disabled_reason",
        ]
      case .grok: ["name", "scope", "enabled", "command", "args", "env"]
      case .openCode: ["type", "command", "args", "enabled", "environment", "disabled"]
      case .antigravity: ["command", "args", "env", "disabled"]
      case .claudeCode, .cursor: ["command", "args", "type", "env"]
      }
    guard fields["enabled"] as? Bool != false, fields["disabled"] as? Bool != true,
      (fields["environment"] as? [String: Any] ?? [:]).isEmpty,
      installation.agent != .grok || fields["scope"] as? String == "user"
    else { return .conflict }
    if installation.agent == .codex {
      guard
        Set(nested.keys).isSubset(of: Set(["type", "command", "args", "env", "env_vars", "cwd"])),
        nested["type"] as? String == "stdio", fields["enabled"] as? Bool == true,
        fields["startup_timeout_sec"] == nil || fields["startup_timeout_sec"] is NSNull,
        fields["tool_timeout_sec"] == nil || fields["tool_timeout_sec"] is NSNull
      else { return .conflict }
    } else if let type = nested["type"] as? String,
      type != (installation.agent == .openCode ? "local" : "stdio")
    {
      return .conflict
    }
    guard Set(fields.keys).isSubset(of: allowed),
      nested["env"] == nil || nested["env"] is NSNull
        || (nested["env"] as? [String: String])?.isEmpty == true,
      nested["cwd"] == nil || nested["cwd"] is NSNull,
      (nested["env_vars"] as? [String] ?? []).isEmpty
    else { return .conflict }
    guard let marker = try? Data(contentsOf: markerURL(installation.agent)),
      marker == (try? markerData(installation))
    else { return .conflict }
    return .installed
  }
  private func markerURL(_ agent: AgentKind) -> URL {
    home.appendingPathComponent(
      "Library/Application Support/Folio/AgentRegistrations/\(agent.rawValue).json")
  }
  private func markerData(_ installation: AgentInstallation) throws -> Data {
    try JSONSerialization.data(
      withJSONObject: [
        "command": installation.executableURL.path, "args": Self.arguments(installation),
      ],
      options: [.sortedKeys])
  }
  public func install(_ installation: AgentInstallation) throws {
    guard installation.executableURL.path.hasPrefix("/"), installation.vaultURL.path.hasPrefix("/")
    else { throw AgentFailure("invalid_arguments", "Absolute paths are required") }
    switch try status(installation) {
    case .installed: return
    case .conflict:
      throw AgentFailure("registration_conflict", "An existing Folio registration differs")
    case .notInstalled: break
    }
    switch installation.agent {
    case .codex:
      _ = try runCLI(
        .codex,
        ["mcp", "add", "folio", "--", installation.executableURL.path]
          + Self.arguments(installation))
    case .claudeCode:
      _ = try runCLI(
        .claudeCode,
        [
          "mcp", "add", "--scope", "user", "--transport", "stdio", "folio", "--",
          installation.executableURL.path,
        ] + Self.arguments(installation))
    case .grok:
      _ = try runCLI(
        .grok,
        ["mcp", "add", "--scope", "user", "folio", "--", installation.executableURL.path]
          + Self.arguments(installation))
    case .cursor, .antigravity, .openCode: try updateFile(installation, remove: false)
    }
    let marker = markerURL(installation.agent)
    try FileManager.default.createDirectory(
      at: marker.deletingLastPathComponent(), withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    try markerData(installation).write(to: marker, options: .atomic)
    guard try status(installation) == .installed else {
      throw AgentFailure("installer_error", "Registration could not be verified")
    }
  }
  public func remove(_ installation: AgentInstallation) throws {
    switch try status(installation) {
    case .notInstalled: return
    case .conflict:
      throw AgentFailure("registration_conflict", "An existing Folio registration differs")
    case .installed: break
    }
    switch installation.agent {
    case .codex: _ = try runCLI(.codex, ["mcp", "remove", "folio"])
    case .claudeCode: _ = try runCLI(.claudeCode, ["mcp", "remove", "--scope", "user", "folio"])
    case .grok: _ = try runCLI(.grok, ["mcp", "remove", "--scope", "user", "folio"])
    case .cursor, .antigravity, .openCode: try updateFile(installation, remove: true)
    }
    try FileManager.default.removeItem(at: markerURL(installation.agent))
  }
  private func configFile(_ agent: AgentKind) -> URL {
    let path =
      switch agent {
      case .cursor: ".cursor/mcp.json"
      case .antigravity: ".gemini/config/mcp_config.json"
      default: ".claude.json"
      }
    return home.appendingPathComponent(path)
  }
  /// OpenCode merges both files, and the first one wins.
  private var openCodeFiles: [URL] {
    ["opencode.jsonc", "opencode.json"].map {
      home.appendingPathComponent(".config/opencode/" + $0)
    }
  }
  private func jsonConfig(_ agent: AgentKind) throws -> [String: Any] {
    try readJSON(configFile(agent), comments: false)
  }
  private func readJSON(_ url: URL, comments: Bool) throws -> [String: Any] {
    guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
    let data = try Data(contentsOf: url)
    // Antigravity creates an empty file before the first server is added.
    if data.allSatisfy({ [9, 10, 13, 32].contains($0) }) { return [:] }
    guard
      let object = try? JSONSerialization.jsonObject(
        with: data, options: comments ? .json5Allowed : []) as? [String: Any]
    else {
      throw comments
        ? AgentFailure("installer_error", "Invalid agent configuration")
        : AgentFailure("unsupported_config", "The configuration is not plain JSON")
    }
    return object
  }
  private func updateFile(_ installation: AgentInstallation, remove: Bool) throws {
    var url = configFile(installation.agent)
    if installation.agent == .openCode {
      let files = openCodeFiles.filter { FileManager.default.fileExists(atPath: $0.path) }
      let current = try files.first {
        let servers = try readJSON($0, comments: true)["mcp"] as? [String: Any]
        return servers?["folio"] != nil || (servers?["servers"] as? [String: Any])?["folio"] != nil
      }
      url = current ?? files.last ?? openCodeFiles[1]
    }
    // Writing back a file with comments would drop them, so only plain JSON is changed.
    var config = try readJSON(url, comments: false)
    let entry: [String: Any]?
    var path = ["mcpServers"]
    if installation.agent == .openCode {
      let servers = (config["mcp"] as? [String: Any])?["servers"] as? [String: Any]
      let nested = servers != nil && servers?["type"] == nil
      let isV2 = nested || (config["mcp"] == nil && usesOpenCodeV2)
      path = isV2 ? ["mcp", "servers"] : ["mcp"]
      entry = Self.jsonEntry(installation, openCodeV2: isV2)
    } else {
      entry = Self.jsonEntry(installation, openCodeV2: false)
    }
    func update(_ object: [String: Any], _ path: ArraySlice<String>) throws -> [String: Any] {
      var object = object
      guard let key = path.first else {
        object["folio"] = remove ? nil : entry
        return object
      }
      guard object[key] == nil || object[key] is [String: Any] else {
        throw AgentFailure("installer_error", "Invalid MCP configuration")
      }
      object[key] = try update(object[key] as? [String: Any] ?? [:], path.dropFirst())
      return object
    }
    config = try update(config, path[...])
    // An atomic write would replace a link to a file kept elsewhere.
    let file = url.resolvingSymlinksInPath()
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONSerialization.data(
      withJSONObject: config, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    ).write(to: file, options: .atomic)
  }
  /// Version 2 moved the servers from `mcp` to `mcp.servers`.
  private var usesOpenCodeV2: Bool {
    guard executable(.openCode) != nil, let output = try? runCLI(.openCode, ["--version"])
    else { return false }
    let version = String(decoding: output, as: UTF8.self).firstMatch(of: /(\d+)\.\d+/)
    return version.flatMap { Int($0.1) }.map { $0 >= 2 } ?? false
  }
  private func executable(_ agent: AgentKind) -> URL? {
    if let override = tools[agent] { return override }
    guard searchesSystem, let name = agent.tool else { return nil }
    let path = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":")
    let folders =
      [
        home.appendingPathComponent(".local/bin").path, "/opt/homebrew/bin", "/usr/local/bin",
        home.appendingPathComponent(".grok/bin").path,
        home.appendingPathComponent(".opencode/bin").path,
      ]
      + path.map(String.init)
    return folders.lazy.map { URL(fileURLWithPath: $0).appendingPathComponent(name) }
      .first { FileManager.default.isExecutableFile(atPath: $0.path) }
  }
  private func runCLI(_ agent: AgentKind, _ arguments: [String]) throws -> Data {
    guard let executable = executable(agent) else {
      throw AgentFailure("installer_error", "The agent's command line tool was not found")
    }
    let process = Process()
    let pipe = Pipe()
    process.executableURL = executable
    process.arguments = arguments
    let workingDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(
      UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(
      at: workingDirectory, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: workingDirectory) }
    process.currentDirectoryURL = workingDirectory
    var environment = ProcessInfo.processInfo.environment
    environment["HOME"] = home.path
    if agent == .codex { environment["CODEX_HOME"] = home.appendingPathComponent(".codex").path }
    for name in ["CLAUDE_CONFIG_DIR", "GROK_HOME", "GROK_CONFIG", "GROK_CONFIG_PATH"] {
      environment.removeValue(forKey: name)
    }
    process.environment = environment
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    try process.run()
    let output = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      throw AgentFailure("installer_error", "Agent registration command failed")
    }
    return output
  }
}
