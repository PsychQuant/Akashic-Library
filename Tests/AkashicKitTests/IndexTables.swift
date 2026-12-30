import XCTest
import AkashicStoreIO
import AkashicSQLite
import AkashicIndex

/// 索引的逐表比對。只略過重建時間；SQLite 內部列號不在 `SELECT *` 裡。
enum IndexTables {
    static func contents(_ store: LibraryStore) throws -> [String: [String]] {
        let db = try SQLiteDB(path: store.indexURL.path, readOnly: true)
        var tables: [String: [String]] = [:]
        for name in ["entries", "authors", "venue_refs", "tags", "entry_libraries", "relations",
                     "people", "venues", "index_identity"] {
            tables[name] = try db.query("SELECT * FROM \(name)").map { row in
                var value = row
                value.removeValue(forKey: "built_at")
                let data = try JSONSerialization.data(withJSONObject: value, options: .sortedKeys)
                return String(decoding: data, as: UTF8.self)
            }.sorted()
        }
        return tables
    }

    static func assertMatchesRebuild(_ index: LibraryIndex, _ store: LibraryStore,
                                     file: StaticString = #filePath, line: UInt = #line) throws {
        let updated = try contents(store)
        try index.rebuild()
        XCTAssertEqual(try contents(store), updated, file: file, line: line)
    }
}
