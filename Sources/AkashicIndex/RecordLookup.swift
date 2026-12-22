import Foundation
import AkashicCore
import AkashicSQLite
import AkashicStoreIO

extension LibraryIndex {
    static let entrySQL = "SELECT uuid FROM entries WHERE citekey = ?"

    /// 單筆預檢與全文讀取的捷徑。索引能建成代表作品 UUID 與 citekey 都唯一，
    /// 但索引會排除舊檔拷貝，因此有舊檔或隔離檔時一律交還完整的定位檢查。
    /// 這裡不重建，不寫檔。需要修改時由 prepareEdit 另外核對來源。
    package func currentUniqueEntry(citekey: String) -> Entry? {
        guard let inputs = IndexInputs(store), !inputs.hasLegacyWorks,
              let hit = currentLookup(.work, key: citekey, sql: Self.entrySQL, id: \Entry.id,
                                      inputs: inputs, select: { $0.entries.first { $0.citekey == citekey } }),
              hit.quarantinedCount == 0 else { return nil }
        return hit.record
    }

    /// 僅供下列唯讀操作在查詢期間使用。不得在閉包中寫入或保留連線。
    package struct Lookup<Value> {
        package let record: Value?
        package let quarantinedCount: Int
        package let database: SQLiteDB
    }

    package func withEntry<R>(citekey: String, _ read: (Lookup<Entry>) throws -> R) throws -> R {
        try lookup(.work, key: citekey, sql: Self.entrySQL, id: \.id, read: read) {
            $0.entries.first { $0.citekey == citekey }
        }
    }

    package func withPerson<R>(key: String, _ read: (Lookup<Person>) throws -> R) throws -> R {
        try lookup(.person, key: key, sql: "SELECT uuid FROM people WHERE key = ?", id: \.id, read: read) {
            $0.people.first { $0.key == key }
        }
    }

    package func withVenue<R>(key: String, _ read: (Lookup<Venue>) throws -> R) throws -> R {
        try lookup(.venue, key: key, sql: "SELECT uuid FROM venues WHERE key = ?", id: \.id, read: read) {
            $0.venues.first { $0.key == key }
        }
    }

    private func currentLookup<Value>(_ kind: EntityKind, key: String, sql: String,
                                      id: KeyPath<Value, UUID>, inputs: IndexInputs?,
                                      select: (LibraryLoad) -> Value?) -> Lookup<Value>? {
        guard let current = freshDatabase(for: inputs),
              let rows = try? current.db.query(sql, bind: [key]) else { return nil }
        if rows.isEmpty || !StoreKey.isValid(key) {
            return Lookup(record: nil, quarantinedCount: current.quarantined, database: current.db)
        }
        guard rows.count == 1, let raw = rows.first?["uuid"] as? String, let uuid = UUID(uuidString: raw),
              let one = try? store.readIndexedRecord(id: uuid, kind: kind, key: key),
              let record = select(one), record[keyPath: id] == uuid else { return nil }
        return Lookup(record: record, quarantinedCount: current.quarantined, database: current.db)
    }

    /// macOS 在索引原子換檔後，舊連線即使仍在唯讀交易中，讀取未快取的頁面
    /// 也可能收到 SQLITE_IOERR_VNODE。把定位、原始檔及反向關係視為同一次讀取。
    /// 只在索引確實被替換時重試一次，其他錯誤保留原本的語意。
    private func lookup<Value, R>(_ kind: EntityKind, key: String, sql: String,
                                  id: KeyPath<Value, UUID>, read: (Lookup<Value>) throws -> R,
                                  select: (LibraryLoad) -> Value?) throws -> R {
        for _ in 0..<2 {
            var generation = indexFileID()
            let hit: Lookup<Value>
            if let current = currentLookup(kind, key: key, sql: sql, id: id,
                                           inputs: IndexInputs(store), select: select) {
                hit = current
            } else {
                // 重建時已取得記錄，不再解碼第二次。
                let records = try rebuildAndLoad().records
                generation = indexFileID()
                let db: SQLiteDB
                if let inputs = records.inputs {
                    guard let fresh = freshDatabase(for: inputs) else { continue }
                    db = fresh.db
                } else {
                    db = try SQLiteDB(path: store.indexURL.path, readOnly: true)
                }
                hit = Lookup(record: select(records.load.withoutShadowedLegacyCopies()),
                             quarantinedCount: records.load.quarantined.count, database: db)
            }
            let result = Result { try read(hit) }
            if let generation, generation == indexFileID() { return try result.get() }
        }
        throw IndexError.changedDuringRead
    }

    func indexFileID() -> UInt64? {
        let attributes = try? FileManager.default.attributesOfItem(atPath: store.indexURL.path)
        return (attributes?[.systemFileNumber] as? NSNumber)?.uint64Value
    }
}
