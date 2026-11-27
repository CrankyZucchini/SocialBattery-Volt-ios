import Foundation
import SQLite3

final class CheckInStore {

    private var db: OpaquePointer?

    // sqlite3_destructor_type cast for transient (copied) string bindings
    private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init() {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("volt_checkins.db")
        guard sqlite3_open(url.path, &db) == SQLITE_OK else { return }
        createTable()
    }

    deinit { sqlite3_close(db) }

    func save(_ checkIn: CheckIn) {
        let sql = """
        INSERT INTO check_ins (timestamp, energy, context, device_count, hrv, is_home)
        VALUES (?, ?, ?, ?, ?, ?);
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_double(stmt, 1, checkIn.timestamp.timeIntervalSince1970)
        sqlite3_bind_int(stmt, 2, Int32(checkIn.energy))

        if let ctx = checkIn.context {
            sqlite3_bind_text(stmt, 3, ctx, -1, SQLITE_TRANSIENT)
        } else {
            sqlite3_bind_null(stmt, 3)
        }

        sqlite3_bind_int(stmt, 4, Int32(checkIn.deviceCount))

        if let hrv = checkIn.hrv {
            sqlite3_bind_double(stmt, 5, hrv)
        } else {
            sqlite3_bind_null(stmt, 5)
        }

        sqlite3_bind_int(stmt, 6, checkIn.isHome ? 1 : 0)
        sqlite3_step(stmt)

        pruneOldEntries()
    }

    func fetchRecent(limit: Int = 50) -> [CheckIn] {
        let sql = """
        SELECT timestamp, energy, context, device_count, hrv, is_home
        FROM check_ins ORDER BY timestamp DESC LIMIT ?;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int(stmt, 1, Int32(limit))

        var results: [CheckIn] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let context = sqlite3_column_type(stmt, 2) == SQLITE_NULL
                ? nil : String(cString: sqlite3_column_text(stmt, 2))
            let hrv = sqlite3_column_type(stmt, 4) == SQLITE_NULL
                ? nil : sqlite3_column_double(stmt, 4)
            results.append(CheckIn(
                timestamp: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 0)),
                energy: Int(sqlite3_column_int(stmt, 1)),
                context: context,
                deviceCount: Int(sqlite3_column_int(stmt, 3)),
                hrv: hrv,
                isHome: sqlite3_column_int(stmt, 5) == 1
            ))
        }
        return results
    }

    func latestTimestamp() -> Date? {
        let sql = "SELECT MAX(timestamp) FROM check_ins;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }

        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        let ts = sqlite3_column_double(stmt, 0)
        return ts > 0 ? Date(timeIntervalSince1970: ts) : nil
    }

    // MARK: - Private

    private func createTable() {
        let sql = """
        CREATE TABLE IF NOT EXISTS check_ins (
            id           INTEGER PRIMARY KEY AUTOINCREMENT,
            timestamp    REAL NOT NULL,
            energy       INTEGER NOT NULL,
            context      TEXT,
            device_count INTEGER,
            hrv          REAL,
            is_home      INTEGER
        );
        """
        sqlite3_exec(db, sql, nil, nil, nil)
    }

    private func pruneOldEntries() {
        let sql = """
        DELETE FROM check_ins
        WHERE id NOT IN (
            SELECT id FROM check_ins ORDER BY timestamp DESC LIMIT 365
        );
        """
        sqlite3_exec(db, sql, nil, nil, nil)
    }
}
