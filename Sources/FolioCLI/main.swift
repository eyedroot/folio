import FolioAgent
import FolioCore
import Foundation

func fail(_ error: Error) -> Never {
  let code = AgentFailure.code(of: error)
  let result = ["code": code, "message": error.localizedDescription]
  if let bytes = try? JSONSerialization.data(withJSONObject: result),
    let text = String(data: bytes, encoding: .utf8)
  {
    FileHandle.standardError.write(Data((text + "\n").utf8))
  }
  exit(1)
}
func emit(_ object: [String: Any]) throws {
  let bytes = try JSONSerialization.data(
    withJSONObject: object, options: [.sortedKeys, .fragmentsAllowed])
  FileHandle.standardOutput.write(bytes)
  FileHandle.standardOutput.write(Data("\n".utf8))
}
func run() throws {
  var args = Array(CommandLine.arguments.dropFirst())
  if args == ["--version"] {
    print("folio " + MCPServer.version)
    return
  }
  if args == ["--help"] || args == ["help"] || args.isEmpty {
    print(
      """
      folio --vault /absolute/path [--allow-write] <command> [--json]
        list [folder] [--offset N]
        search <query>
        read <note.md>
        links <note.md>
        create <note.md> --stdin
        patch <note.md> --if-version VERSION --stdin [--dry-run | --apply]
        tools
        call <tool> [--stdin]
        mcp
      `tools` lists every MCP tool with its arguments. `call` runs one with a JSON object from stdin.
      Writes require --allow-write. Patch reads {"old":"text","new":"replacement"} and defaults to preview.
      """)
    return
  }
  guard let vaultIndex = args.firstIndex(of: "--vault"), vaultIndex + 1 < args.count else {
    throw AgentFailure("invalid_arguments", "Specify --vault PATH")
  }
  let vaultPath = args[vaultIndex + 1]
  args.removeSubrange(vaultIndex...vaultIndex + 1)
  let allowWrite = args.contains("--allow-write")
  args.removeAll { $0 == "--allow-write" || $0 == "--json" }
  guard !vaultPath.isEmpty, vaultPath.hasPrefix("/"), !args.isEmpty else {
    throw AgentFailure("invalid_arguments", "Use an absolute vault path and a command")
  }
  let service = AgentService(
    vault: try Vault(root: URL(fileURLWithPath: vaultPath), history: allowWrite ? .standard : nil),
    allowWrite: allowWrite, history: .standard)
  let command = args.removeFirst()
  if command == "mcp" {
    guard args.isEmpty else { throw AgentFailure("invalid_arguments", "Unexpected arguments") }
    let server = MCPServer(service: service, allowWrite: allowWrite)
    while let line = readLine() {
      do {
        guard
          let request = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
        else {
          try emit([
            "jsonrpc": "2.0", "id": NSNull(),
            "error": ["code": -32600, "message": "Invalid request"],
          ])
          continue
        }
        try autoreleasepool {
          if let response = server.handle(request) { try emit(response) }
        }
      } catch {
        try emit([
          "jsonrpc": "2.0", "id": NSNull(), "error": ["code": -32700, "message": "Parse error"],
        ])
      }
    }
    return
  }
  if command == "tools" {
    try emit(MCPServer.list(allowWrite: allowWrite))
    return
  }
  func positional(_ index: Int) throws -> String {
    guard args.indices.contains(index) else {
      throw AgentFailure("invalid_arguments", "Missing argument")
    }
    return args[index]
  }
  var payload: [String: Any] = [:]
  let tool: String
  switch command {
  case "list":
    tool = "list_notes"
    if let index = args.firstIndex(of: "--offset") {
      guard index + 1 < args.count, let offset = Int(args[index + 1]), offset >= 0 else {
        throw AgentFailure("invalid_arguments", "--offset requires a nonnegative integer")
      }
      payload["offset"] = offset
      args.removeSubrange(index...index + 1)
    }
    guard args.count <= 1 else {
      throw AgentFailure("invalid_arguments", "Unexpected list arguments")
    }
    if !args.isEmpty { payload["folder"] = args[0] }
  case "search":
    tool = "search_notes"
    payload["query"] = try positional(0)
  case "read":
    tool = "read_note"
    payload["path"] = try positional(0)
  case "links":
    tool = "get_links"
    payload["path"] = try positional(0)
  case "create":
    tool = "create_note"
    payload["path"] = try positional(0)
    guard args.contains("--stdin") else {
      throw AgentFailure("invalid_arguments", "create requires --stdin")
    }
    guard let text = String(data: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8)
    else {
      throw AgentFailure("invalid_arguments", "stdin must be UTF-8")
    }
    payload["text"] = text
  case "patch":
    tool = "patch_note"
    payload["path"] = try positional(0)
    guard let index = args.firstIndex(of: "--if-version"), index + 1 < args.count,
      args.contains("--stdin")
    else {
      throw AgentFailure(
        "invalid_arguments", "patch requires --if-version VERSION and --stdin JSON with old and new"
      )
    }
    payload["version"] = args[index + 1]
    guard
      let input = try JSONSerialization.jsonObject(
        with: FileHandle.standardInput.readDataToEndOfFile()) as? [String: String],
      let old = input["old"], let new = input["new"]
    else { throw AgentFailure("invalid_arguments", "stdin must contain old and new strings") }
    guard !(args.contains("--dry-run") && args.contains("--apply")) else {
      throw AgentFailure("invalid_arguments", "Choose --dry-run or --apply")
    }
    payload["old"] = old
    payload["new"] = new
    payload["dryRun"] = !args.contains("--apply")
  case "call":
    tool = try positional(0)
    if args.contains("--stdin") {
      guard
        let input = try JSONSerialization.jsonObject(
          with: FileHandle.standardInput.readDataToEndOfFile()) as? [String: Any]
      else { throw AgentFailure("invalid_arguments", "stdin must contain a JSON object") }
      payload = input
    }
  default: throw AgentFailure("invalid_arguments", "Unknown command")
  }
  try emit(service.call(tool, arguments: payload))
}
do { try run() } catch { fail(error) }
