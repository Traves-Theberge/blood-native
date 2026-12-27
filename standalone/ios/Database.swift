import Foundation
import SQLite3

private enum DatabaseError: Error {
    case invalid, conflict, unavailable
}

private let copied = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

private func bind(_ value: Any, to statement: OpaquePointer, at index: Int32) throws {
    let status: Int32
    switch value {
    case is NSNull:
        status = sqlite3_bind_null(statement, index)
    case let text as String:
        status = sqlite3_bind_text(statement, index, text, Int32(text.utf8.count), copied)
    case let number as NSNumber:
        if CFNumberIsFloatType(number) {
            guard number.doubleValue.isFinite else { throw DatabaseError.invalid }
            status = sqlite3_bind_double(statement, index, number.doubleValue)
        } else {
            guard let integer = Int64(number.stringValue) else { throw DatabaseError.invalid }
            status = sqlite3_bind_int64(statement, index, integer)
        }
    case let object as [String: String]:
        guard object.count == 1, let encoded = object["base64"], let bytes = Data(base64Encoded: encoded), bytes.base64EncodedString() == encoded else {
            throw DatabaseError.invalid
        }
        status = bytes.isEmpty ? sqlite3_bind_zeroblob(statement, index, 0) : bytes.withUnsafeBytes {
            sqlite3_bind_blob(statement, index, $0.baseAddress, Int32($0.count), copied)
        }
    default:
        throw DatabaseError.invalid
    }
    guard status == SQLITE_OK else { throw DatabaseError.invalid }
}

private func column(_ statement: OpaquePointer, _ index: Int32) throws -> Any {
    switch sqlite3_column_type(statement, index) {
    case SQLITE_INTEGER: return sqlite3_column_int64(statement, index)
    case SQLITE_FLOAT:
        let value = sqlite3_column_double(statement, index)
        guard value.isFinite else { throw DatabaseError.invalid }
        return value
    case SQLITE_TEXT:
        let text = sqlite3_column_text(statement, index)
        let count = Int(sqlite3_column_bytes(statement, index))
        guard let text, let decoded = String(bytes: UnsafeBufferPointer(start: text, count: count), encoding: .utf8) else {
            throw DatabaseError.invalid
        }
        return decoded
    case SQLITE_BLOB:
        guard let bytes = sqlite3_column_blob(statement, index) else { return ["base64": ""] }
        return ["base64": Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, index))).base64EncodedString()]
    default: return NSNull()
    }
}

private func run(_ args: [Any], batch: Bool, file: URL) throws -> String {
    let commands: [[Any]]
    if batch {
        guard args.count == 1, let list = args.first as? [[Any]], !list.isEmpty else { throw DatabaseError.invalid }
        commands = list
    } else {
        commands = [args]
    }
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    var handle: OpaquePointer?
    defer { sqlite3_close(handle) }
    guard sqlite3_open_v2(file.path, &handle, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOFOLLOW, nil) == SQLITE_OK,
          let db = handle else { throw DatabaseError.unavailable }
    sqlite3_busy_timeout(db, 1000)
    guard sqlite3_exec(db, "PRAGMA foreign_keys = ON", nil, nil, nil) == SQLITE_OK else { throw DatabaseError.unavailable }
    if batch && sqlite3_exec(db, "BEGIN IMMEDIATE", nil, nil, nil) != SQLITE_OK { throw DatabaseError.unavailable }
    defer {
        sqlite3_set_authorizer(db, nil, nil)
        if sqlite3_get_autocommit(db) == 0 { sqlite3_exec(db, "ROLLBACK", nil, nil, nil) }
    }
    sqlite3_set_authorizer(db, { _, action, _, _, _, _ in
        switch action {
        case SQLITE_ATTACH, SQLITE_DETACH, SQLITE_PRAGMA, SQLITE_TRANSACTION, SQLITE_SAVEPOINT: return SQLITE_DENY
        default: return SQLITE_OK
        }
    }, nil)
    let results = try commands.map { try execute($0, batch: batch, db: db) }
    let object: Any = batch ? results : results[0]
    let data = try JSONSerialization.data(withJSONObject: object)
    if batch {
        sqlite3_set_authorizer(db, nil, nil)
        let status = sqlite3_exec(db, "COMMIT", nil, nil, nil)
        if status == SQLITE_CONSTRAINT { throw DatabaseError.conflict }
        guard status == SQLITE_OK else { throw DatabaseError.unavailable }
    }
    return String(decoding: data, as: UTF8.self)
}

private func batchVerb(_ sql: String) throws -> String {
    let verb = sql.prefix(while: { $0.isLetter }).uppercased()
    guard ["SELECT", "INSERT", "REPLACE", "DELETE", "UPDATE", "CREATE", "DROP", "ALTER"].contains(verb) else {
        throw DatabaseError.invalid
    }
    let chars = Array(sql.unicodeScalars)
    var end: Unicode.Scalar?
    var i = 0
    while i < chars.count {
        let c = chars[i]
        let next = i + 1 < chars.count ? chars[i + 1] : nil
        if let quote = end {
            if c == quote && next == quote && quote != "]" { i += 1 }
            else if c == quote { end = nil }
        } else if c == "'" || c == "\"" || c == "`" || c == "[" {
            end = c == "[" ? "]" : c
        } else if (c == ";" && next != nil) || (c == "-" && next == "-") || (c == "/" && next == "*") ||
                  c == ":" || c == "$" || c == "@" || (c == "?" && next?.properties.numericType == .decimal) {
            throw DatabaseError.invalid
        }
        i += 1
    }
    guard end == nil else { throw DatabaseError.invalid }
    return verb
}

private func execute(_ args: [Any], batch: Bool, db: OpaquePointer) throws -> [String: Any] {
    guard args.count == 2, let source = args[0] as? String, !source.utf8.contains(0),
          let values = args[1] as? [Any] else { throw DatabaseError.invalid }
    let sql = source.trimmingCharacters(in: .whitespacesAndNewlines)
    let verb = batch ? try batchVerb(sql) : ""
    var prepared: OpaquePointer?
    defer { sqlite3_finalize(prepared) }
    try sql.withCString { source in
        var tail: UnsafePointer<CChar>?
        guard sqlite3_prepare_v2(db, source, -1, &prepared, &tail) == SQLITE_OK,
              let tail, String(cString: tail).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DatabaseError.invalid
        }
    }
    guard let statement = prepared, sqlite3_bind_parameter_count(statement) == values.count else { throw DatabaseError.invalid }
    for (index, value) in values.enumerated() { try bind(value, to: statement, at: Int32(index + 1)) }
    let indices = 0..<sqlite3_column_count(statement)
    if batch && verb != "SELECT" && !indices.isEmpty { throw DatabaseError.invalid }
    let columns = indices.map { String(cString: sqlite3_column_name(statement, $0)) }
    var rows: [[Any]] = []
    var status = sqlite3_step(statement)
    while status == SQLITE_ROW {
        rows.append(try indices.map { try column(statement, $0) })
        status = sqlite3_step(statement)
    }
    if status == SQLITE_CONSTRAINT { throw DatabaseError.conflict }
    guard status == SQLITE_DONE else { throw DatabaseError.unavailable }
    let writes = ["INSERT", "REPLACE", "UPDATE", "DELETE"].contains(verb)
    return ["columns": columns, "rows": rows, "changes": !batch || writes ? sqlite3_changes(db) : 0]
}

extension Modules {
    func installDatabase(file: URL = URL.applicationSupportDirectory.appending(component: "blood-native.sqlite")) {
        let queue = DispatchQueue(label: "blood.native.database", qos: .userInitiated)
        for method in ["execute", "batch"] {
            register("sqlite", method) { args, finish in
                queue.async {
                    do { finish(true, 200, try run(args, batch: method == "batch", file: file)) }
                    catch DatabaseError.invalid { finish(false, 400, "Invalid statement, arguments or result") }
                    catch DatabaseError.conflict { finish(false, 409, "Constraint failed") }
                    catch { finish(false, 500, "Database unavailable") }
                }
            }
        }
    }
}
