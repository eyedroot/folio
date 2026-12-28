import CoreFoundation
import Foundation

/// One tool as agents see it. The service checks arguments against the same description.
public struct AgentTool: Sendable {
  enum Kind: Sendable {
    case string, integer, boolean, scalar, strings, edits, properties, cells, rows
    case choice([String])

    var schema: [String: Any] {
      let scalar: [String: Any] = ["type": ["string", "number", "boolean", "null"]]
      switch self {
      case .string: return ["type": "string"]
      case .integer: return ["type": "integer", "minimum": 0]
      case .boolean: return ["type": "boolean"]
      case .scalar: return scalar
      case .strings: return ["type": "array", "items": ["type": "string"]]
      case .choice(let values): return ["type": "string", "enum": values]
      case .edits:
        return [
          "type": "array", "minItems": 1,
          "items": [
            "type": "object", "required": ["old", "new"], "additionalProperties": false,
            "properties": ["old": ["type": "string"], "new": ["type": "string"]],
          ] as [String: Any],
        ]
      case .properties:
        return [
          "type": "object",
          "additionalProperties": [
            "type": ["string", "number", "boolean", "array", "null"], "items": ["type": "string"],
          ] as [String: Any],
        ]
      case .cells: return ["type": "object", "additionalProperties": scalar]
      case .rows: return ["type": "array", "items": ["type": "array", "items": scalar]]
      }
    }

    func accepts(_ value: Any) -> Bool {
      let isBoolean = CFGetTypeID(value as CFTypeRef) == CFBooleanGetTypeID()
      switch self {
      case .string: return value is String
      case .integer:
        guard !isBoolean, let number = value as? NSNumber else { return false }
        return number.doubleValue >= 0 && number.doubleValue == Double(number.int64Value)
      case .boolean: return isBoolean
      case .scalar: return value is String || value is NSNumber || value is NSNull
      case .strings: return value is [String]
      case .choice(let values): return (value as? String).map(values.contains) ?? false
      case .edits:
        return (value as? [[String: String]]).map {
          !$0.isEmpty && $0.allSatisfy { Set($0.keys) == ["old", "new"] }
        } ?? false
      case .properties:
        return (value as? [String: Any])?.values.allSatisfy {
          Kind.scalar.accepts($0) || $0 is [String]
        } ?? false
      case .cells: return (value as? [String: Any])?.values.allSatisfy(Kind.scalar.accepts) ?? false
      case .rows: return (value as? [[Any]])?.joined().allSatisfy(Kind.scalar.accepts) ?? false
      }
    }
  }

  struct Parameter: Sendable {
    let name: String
    let kind: Kind
    let required: Bool
    let about: String
  }

  public let name: String
  public let title: String
  public let about: String
  public let writes: Bool
  let parameters: [Parameter]
  /// Whether a call can replace or remove something that was there before.
  let replaces: Bool

  private init(
    _ name: String, _ title: String, _ about: String, writes: Bool = false, replaces: Bool = false,
    _ parameters: [Parameter] = []
  ) {
    self.name = name
    self.title = title
    self.about = about
    self.writes = writes
    self.replaces = replaces
    self.parameters = parameters
  }

  var definition: [String: Any] {
    [
      "name": name, "title": title, "description": about,
      "inputSchema": [
        "type": "object", "additionalProperties": false,
        "properties": Dictionary(
          uniqueKeysWithValues: parameters.map { item in
            (item.name, item.kind.schema.merging(["description": item.about]) { $1 })
          }),
        "required": parameters.filter(\.required).map(\.name),
      ] as [String: Any],
      "annotations": [
        "title": title, "readOnlyHint": !writes, "destructiveHint": replaces,
        "idempotentHint": !writes, "openWorldHint": false,
      ] as [String: Any],
    ]
  }

  func validate(_ arguments: [String: Any]) throws {
    if let unknown = arguments.keys.sorted().first(where: { key in
      !parameters.contains { $0.name == key }
    }) {
      let names = parameters.map(\.name).joined(separator: ", ")
      throw AgentFailure(
        "invalid_arguments", "Unknown argument \(unknown). \(name) accepts: \(names)")
    }
    for item in parameters {
      guard let value = arguments[item.name] else {
        if item.required { throw AgentFailure("invalid_arguments", "Missing \(item.name)") }
        continue
      }
      guard item.kind.accepts(value) else {
        throw AgentFailure("invalid_arguments", "Invalid \(item.name): \(item.about)")
      }
    }
  }

  private static func required(_ name: String, _ kind: Kind, _ about: String) -> Parameter {
    Parameter(name: name, kind: kind, required: true, about: about)
  }
  private static func optional(_ name: String, _ kind: Kind, _ about: String) -> Parameter {
    Parameter(name: name, kind: kind, required: false, about: about)
  }
  private static let path = required(
    "path", .string, "Path relative to the vault, such as Travel/Kyoto.md")
  private static let workbook = required(
    "path", .string, "Path relative to the vault, ending in .xlsx")
  private static let version = required(
    "version", .string,
    "The version returned when the file was last read. The call fails if it changed.")
  private static let folder = optional(
    "folder", .string, "Only this folder and the folders inside it")
  private static let offset = optional("offset", .integer, "nextPage of the previous result")
  private static let dryRun = optional(
    "dryRun", .boolean, "true (default) returns the changes only. false saves them.")

  private static let createdAt = optional(
    "createdAt", .string,
    "ISO 8601 date with time and time zone, such as 2026-05-04T09:30:00+09:00")
  private static let modifiedAt = optional(
    "modifiedAt", .string, "Same format as createdAt, and not earlier than it")

  public static let all: [AgentTool] = [
    AgentTool(
      "get_overview", "Vault overview",
      "Start here in an unfamiliar vault: number of notes, folders, workbooks, common tags and the notes changed last."
    ),
    AgentTool(
      "list_notes", "List notes",
      "List notes with title and date, folders and workbooks, 100 notes per page.",
      [
        folder, optional("tag", .string, "Only notes with this tag"),
        optional(
          "sort", .choice(["path", "modified"]), "path (default), or modified for the newest first"),
        optional("modifiedAfter", .string, "Only notes changed at or after this ISO 8601 date"),
        offset,
      ]),
    AgentTool(
      "search_notes", "Search notes",
      "Search titles, aliases, paths and full text. Returns matching lines with their numbers. If the phrase is not found, notes that contain every word are returned.",
      [
        required("query", .string, "Words or a phrase; case does not matter"), folder,
        optional("tag", .string, "Only notes with this tag"),
        optional("limit", .integer, "Number of notes, 100 at most and by default"),
      ]),
    AgentTool(
      "read_note", "Read a note",
      "Read a note, or only one section or a range of lines of a long one. Use the returned version to edit.",
      [
        path,
        optional(
          "section", .string, "Title of a heading, or Parent > Child if several have that title"),
        optional("startLine", .integer, "First line, counted from 1"),
        optional("lineCount", .integer, "Number of lines from startLine"),
      ]),
    AgentTool(
      "read_notes", "Read several notes",
      "Read up to 20 notes at once. A note that cannot be read has an error in its place.",
      [required("paths", .strings, "Paths relative to the vault")]),
    AgentTool(
      "get_outline", "Outline of a note",
      "Headings with line numbers, properties, tags and tasks, without the text. Useful before reading a long note.",
      [path]),
    AgentTool(
      "get_links", "Links of a note",
      "Notes this note links to, notes that link here and links that lead nowhere.", [path]),
    AgentTool(
      "check_links", "Check links",
      "Links in the whole vault that lead to no note or to several, and notes without any links."),
    AgentTool(
      "list_tags", "List tags", "All tags with the number of notes, most used first.",
      [folder]),
    AgentTool(
      "list_tasks", "List tasks",
      "Checklist items across notes with path, line and heading, 200 per page.",
      [
        folder,
        optional("status", .choice(["open", "done", "all"]), "open (default), done or all"), offset,
      ]),
    AgentTool(
      "list_revisions", "List revisions",
      "Earlier versions of a note that Folio kept when it was saved, newest first.", [path]),
    AgentTool(
      "read_revision", "Read a revision",
      "Compare an earlier version with the current note, or read its text.",
      [
        path, required("revision", .string, "id from list_revisions"),
        optional("format", .choice(["diff", "text"]), "diff (default) or text"),
      ]),
    AgentTool(
      "read_workbook", "Read a workbook",
      "Read values and formulas from an Excel workbook, 2,000 cells at most per call.",
      [
        workbook, optional("sheet", .string, "Sheet name; the first sheet by default"),
        optional("range", .string, "Such as A1:D20; the used area by default"),
      ]),
    AgentTool(
      "create_note", "Create a note",
      "Create a Markdown note. Fails if the file exists. Create its folder first if needed. Pass createdAt and modifiedAt to keep the dates of a note imported from another app.",
      writes: true, [path, required("text", .string, "Markdown text"), createdAt, modifiedAt]),
    AgentTool(
      "create_folder", "Create a folder", "Create a folder in an existing folder.", writes: true,
      [required("path", .string, "Path relative to the vault")]),
    AgentTool(
      "append_to_note", "Append to a note",
      "Add Markdown at the end of a note or of one of its sections. Saves at once and keeps the existing text.",
      writes: true,
      [
        path, required("text", .string, "Markdown text"),
        optional("section", .string, "Title of a heading, or Parent > Child"),
      ]),
    AgentTool(
      "patch_note", "Edit a note",
      "Replace exact text. Pass old and new, or edits to make several changes in one save. Each old text must occur exactly once. Shows the changes first; set dryRun to false to save.",
      writes: true, replaces: true,
      [
        path, version, optional("old", .string, "Exact text to replace"),
        optional("new", .string, "Replacement"),
        optional("edits", .edits, "List of {old, new}, applied in order"), dryRun,
      ]),
    AgentTool(
      "replace_section", "Replace a section",
      "Replace everything below a heading up to the next heading of the same or a higher level. The heading stays. Shows the changes first; set dryRun to false to save.",
      writes: true, replaces: true,
      [
        path, version, required("section", .string, "Title of a heading, or Parent > Child"),
        required("text", .string, "New Markdown for the section, without its heading"), dryRun,
      ]),
    AgentTool(
      "set_properties", "Set properties",
      "Set or remove properties in the YAML front matter. Other properties and comments stay as they are. Shows the changes first; set dryRun to false to save.",
      writes: true, replaces: true,
      [
        path, version,
        required(
          "properties", .properties,
          "Names with a text, number, boolean or list of texts. null removes the property."),
        dryRun,
      ]),
    AgentTool(
      "set_dates", "Set the dates of a note",
      "Change when the note file was created and last modified, which decides its place in lists sorted by date. The text and its properties stay as they are. Saves at once and returns the previous dates. Any later edit sets the modification date to the current time, so call this last.",
      writes: true, replaces: true, [path, version, createdAt, modifiedAt]),
    AgentTool(
      "set_task", "Check off a task", "Mark one checklist item as done or open. Saves at once.",
      writes: true,
      [
        path, version, required("line", .integer, "Line number from list_tasks or get_outline"),
        required("done", .boolean, "true for done"),
      ]),
    AgentTool(
      "restore_revision", "Restore a revision",
      "Bring back an earlier version. The current text is kept as a revision. Shows the changes first; set dryRun to false to save.",
      writes: true, replaces: true,
      [path, version, required("revision", .string, "id from list_revisions"), dryRun]),
    AgentTool(
      "save_artifact", "Save an artifact",
      "Save an artifact or another HTML page as a file in the vault. Folio lists it with the notes, opens it as a full page and marks pages made with Claude. Pass the complete HTML with its styles and data. Scripts and network access stay off until the user allows them for the file. Fails if the file exists: use a new name for a new version.",
      writes: true,
      [
        required("path", .string, "Path relative to the vault, ending in .html"),
        required("html", .string, "The complete HTML of the page, up to 16 MiB"),
      ]),
    AgentTool(
      "create_workbook", "Create a workbook",
      "Create an Excel workbook with one sheet. Fails if the file exists.", writes: true,
      [
        workbook, optional("sheet", .string, "Sheet name"),
        optional("rows", .rows, "Rows of cells. Text that starts with = is a formula."),
      ]),
    AgentTool(
      "update_cells", "Edit cells",
      "Change cells of an Excel workbook and keep its other contents. Workbooks with parts Folio cannot edit safely are refused. Shows the changes first; set dryRun to false to save.",
      writes: true, replaces: true,
      [
        workbook, version, optional("sheet", .string, "Sheet name; the first sheet by default"),
        required(
          "cells", .cells,
          "Addresses with values, such as {\"B2\": 10, \"B3\": \"=B2*2\"}. null empties the cell."),
        dryRun,
      ]),
  ]
  static let byName = Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0) })
}
