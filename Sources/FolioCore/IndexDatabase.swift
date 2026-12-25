import FolioStrings
import Foundation
import SQLite3

struct IndexFailure: LocalizedError {
  var errorDescription: String? {
    L("The search index cannot be opened or updated. Check the free space and folder permissions.")
  }
  let code: Int32
}

final class IndexDatabase {
  private let connection: OpaquePointer
  private var prepared: [String: OpaquePointer] = [:]

  init(file: URL?) throws {
    var db: OpaquePointer?
    let status = sqlite3_open_v2(
      file?.path ?? ":memory:", &db,
      SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOMUTEX, nil)
    guard let db, status == SQLITE_OK else {
      sqlite3_close(db)
      throw IndexFailure(code: status)
    }
    connection = db
    sqlite3_busy_timeout(db, 3000)
  }

  deinit {
    for statement in prepared.values { sqlite3_finalize(statement) }
    sqlite3_close(connection)
  }

  func releaseUnusedPages() {
    sqlite3_db_release_memory(connection)
  }

  enum Value {
    case string(String)
    case number(Double)
    case int(Int)
  }

  struct Row {
    fileprivate let statement: OpaquePointer
    func string(_ column: Int32) -> String {
      guard let bytes = sqlite3_column_text(statement, column) else { return "" }
      return String(
        decoding: UnsafeBufferPointer(
          start: bytes, count: Int(sqlite3_column_bytes(statement, column))), as: UTF8.self)
    }
    func int(_ column: Int32) -> Int { Int(sqlite3_column_int64(statement, column)) }
    func double(_ column: Int32) -> Double { sqlite3_column_double(statement, column) }
  }

  func run(_ sql: String, _ arguments: [Value] = [], row: ((Row) throws -> Void)? = nil) throws {
    let statement: OpaquePointer
    if let cached = prepared[sql] {
      statement = cached
    } else {
      var result: OpaquePointer?
      let status = sqlite3_prepare_v2(connection, sql, -1, &result, nil)
      guard status == SQLITE_OK, let result else { throw IndexFailure(code: status) }
      statement = result
      prepared[sql] = statement
    }
    defer {
      sqlite3_reset(statement)
      sqlite3_clear_bindings(statement)
    }
    for (offset, value) in arguments.enumerated() {
      let index = Int32(offset + 1)
      let status: Int32
      switch value {
      case .string(let text):
        status = sqlite3_bind_text(
          statement, index, text, Int32(text.utf8.count),
          unsafeBitCast(-1, to: sqlite3_destructor_type.self))
      case .number(let double): status = sqlite3_bind_double(statement, index, double)
      case .int(let number): status = sqlite3_bind_int64(statement, index, Int64(number))
      }
      guard status == SQLITE_OK else { throw IndexFailure(code: status) }
    }
    while true {
      let status = sqlite3_step(statement)
      switch status {
      case SQLITE_ROW: try row?(Row(statement: statement))
      case SQLITE_DONE: return
      default: throw IndexFailure(code: status)
      }
    }
  }

  func transaction(_ body: () throws -> Void) throws {
    try run("BEGIN IMMEDIATE")
    do {
      try body()
      try run("COMMIT")
    } catch {
      try? run("ROLLBACK")
      throw error
    }
  }
}
