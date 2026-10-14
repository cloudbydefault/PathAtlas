import Foundation
import SQLite3

enum SQLiteHelpers {
    static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    static func bindText(_ statement: OpaquePointer?, _ index: Int32, _ value: String) {
        _ = value.withCString { cString in
            sqlite3_bind_text(statement, index, cString, -1, transient)
        }
    }

    static func stringColumn(_ statement: OpaquePointer?, _ index: Int32) -> String {
        guard let cString = sqlite3_column_text(statement, index) else { return "" }
        return String(cString: cString)
    }

    static func optionalStringColumn(_ statement: OpaquePointer?, _ index: Int32) -> String? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else { return nil }
        return stringColumn(statement, index)
    }

    static func dateColumn(_ statement: OpaquePointer?, _ index: Int32) -> Date? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else { return nil }
        let seconds = sqlite3_column_double(statement, index)
        return Date(timeIntervalSinceReferenceDate: seconds)
    }
}
