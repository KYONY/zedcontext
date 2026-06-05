import Foundation
import SQLite3

/// Reads Zed's workspace DB (read-only, immutable so it works while Zed has it
/// open) to learn which Claude Code sessions are Zed Agent Panel threads
/// (sidebar_threads.session_id where agent_id = 'claude-acp'). Maps session id →
/// thread title. Cached by the DB's mtime.
final class ZedThreadsReader {
    private var cachedMTime: Date?
    private var cached: [String: String] = [:]

    /// session_id → Zed thread title for all claude-acp threads.
    func zedSessions() -> [String: String] {
        guard let mtime = Paths.zedDB.mtime else { return [:] }
        if cachedMTime == mtime { return cached }
        cached = Self.query()
        cachedMTime = mtime
        return cached
    }

    private static func query() -> [String: String] {
        var db: OpaquePointer?
        let uri = "file:\(Paths.zedDB.path)?immutable=1"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            return [:]
        }
        defer { sqlite3_close(db) }

        var stmt: OpaquePointer?
        let sql = "SELECT session_id, title FROM sidebar_threads WHERE agent_id = 'claude-acp' AND session_id IS NOT NULL"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [:] }
        defer { sqlite3_finalize(stmt) }

        var out: [String: String] = [:]
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let sidC = sqlite3_column_text(stmt, 0) else { continue }
            let sid = String(cString: sidC)
            let title = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? ""
            out[sid] = title
        }
        return out
    }
}
