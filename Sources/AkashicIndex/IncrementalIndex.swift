import Foundation
import Darwin
import AkashicCore
import AkashicSQLite
import AkashicStoreIO

extension LibraryIndex {
    /// 一批原地編輯或新增作品的寫前狀態。只適用於同一個庫、同一版索引。
    package struct EntryUpdate {
        fileprivate let keys: [UUID: String]
        fileprivate let inserting: Bool
        fileprivate let files: Set<String>
        fileprivate let source: IndexInputs
        fileprivate let generation: UInt64
        fileprivate let url: URL
    }

    /// 索引的兩個唯一鍵只在來源完全相符、沒有舊作品或隔離檔時才能證明定位唯一。
    /// 實際值仍讀自磁碟。索引缺失、資料可疑時交給原本的完整載入與寫入檢查。
    package func prepareEdit(citekey: String, matching records: Records? = nil) -> (entry: Entry, update: EntryUpdate)? {
        guard let batch = prepareEdits(citekeys: [citekey], matching: records),
              let entry = batch.load.entries.first else { return nil }
        return (entry, batch.update)
    }

    /// 僅供確定不需要參照其他記錄的編輯。規則型、文件型書單必須另查依據，
    /// 若指定了這類書單、遇到重複登記或任一筆不能定位，整批回到完整預檢。
    package func prepareEdits(citekeys: Set<String>, topic: String? = nil,
                              matching records: Records? = nil) -> (load: LibraryLoad, update: EntryUpdate)? {
        guard !citekeys.isEmpty, citekeys.allSatisfy(StoreKey.isValid),
              let generation = indexFileID(),
              let db = try? SQLiteDB(path: store.indexURL.path, readOnly: true) else { return nil }
        var keys: [UUID: String] = [:]
        let requested = Array(citekeys)
        for start in stride(from: 0, to: requested.count, by: 400) {
            let batch = Array(requested[start..<min(start + 400, requested.count)])
            let placeholders = Array(repeating: "?", count: batch.count).joined(separator: ",")
            guard let rows = try? db.query("SELECT uuid, citekey FROM entries WHERE citekey IN (\(placeholders))",
                                           bind: batch), rows.count == batch.count else { return nil }
            for row in rows {
                guard let raw = row["uuid"] as? String, let id = UUID(uuidString: raw),
                      let key = row["citekey"] as? String, citekeys.contains(key),
                      keys.updateValue(key, forKey: id) == nil else { return nil }
            }
        }
        guard Set(keys.values) == citekeys,
              let update = prepare(keys, inserting: false, generation: generation, db: db),
              records == nil || records?.inputs == update.source,
              let load = try? readWorks(update, libraryKey: topic), indexFileID() == generation else { return nil }
        if let topic {
            guard load.libraries.count == 1, let library = load.libraries.first, library.key == topic,
                  case .topic? = library.membership else { return nil }
        }
        return (load, update)
    }

    private func readWorks(_ plan: EntryUpdate, libraryKey: String? = nil) throws -> LibraryLoad? {
        let load = try store.readIndexedEntries(ids: Array(plan.keys.keys), libraryKey: libraryKey)
        guard load.quarantined.isEmpty, load.entries.count == plan.keys.count,
              load.entries.allSatisfy({ plan.keys[$0.id] == $0.citekey }) else { return nil }
        return load
    }

    /// 批次呼叫端仍要做自己的整批預檢。這裡只決定寫完後能否沿用其餘索引。
    package func prepareUpdates(_ entries: [Entry], inserting: Bool = false) -> EntryUpdate? {
        guard !entries.isEmpty, let generation = indexFileID() else { return nil }
        var keys: [UUID: String] = [:]
        for entry in entries {
            guard keys.updateValue(entry.citekey, forKey: entry.id) == nil else { return nil }
        }
        return prepare(keys, inserting: inserting, generation: generation)
    }

    private func prepare(_ keys: [UUID: String], inserting: Bool, generation: UInt64,
                         db: SQLiteDB? = nil) -> EntryUpdate? {
        let files = Set(keys.keys.map { store.entityURL(id: $0).lastPathComponent })
        guard store.usesEntitiesLayout, let source = IndexInputs(store, tracking: files),
              !source.hasLegacyWorks, source.trackedCount == (inserting ? 0 : keys.count),
              freshDatabase(for: source, using: db)?.quarantined == 0,
              indexFileID() == generation else { return nil }
        return EntryUpdate(keys: keys, inserting: inserting, files: files,
                           source: source, generation: generation, url: store.indexURL)
    }

    /// YAML 已經寫入，失效或無法完成的增量更新從磁碟重建。重建錯誤與等不到鎖交給原呼叫端。
    package func updateAfterWrite(_ plan: EntryUpdate?) throws {
        if let plan, try attempt(plan) != nil { return }
        try rebuild()
    }

    /// 增量更新的失敗交給完整重建，只有等不到鎖例外：完整重建要取同一把鎖，再等一次也沒有用。
    private func attempt(_ plan: EntryUpdate) throws -> (entries: [Entry], source: IndexInputs)? {
        do { return try apply(plan) }
        catch IndexError.lockTimedOut { throw IndexError.lockTimedOut }
        catch { return nil }
    }

    /// App 只替換既有作品的內容。排序鍵、檔案清單與其他記錄都必須維持原狀。
    package func updateAndLoad(_ plan: EntryUpdate?, reusing records: Records) throws -> Records {
        if let plan, !plan.inserting, plan.keys.count == 1, records.inputs == plan.source,
           let id = plan.keys.keys.first, let i = records.load.entries.firstIndex(where: { $0.id == id }),
           let result = try attempt(plan), let entry = result.entries.first,
           entry.citekey == records.load.entries[i].citekey,
           entry.unknownFields.isEmpty == records.load.entries[i].unknownFields.isEmpty {
            var load = records.load
            load.entries[i] = entry
            return Records(load: load, inputs: result.source)
        }
        return try rebuildAndLoad().records
    }

    private func apply(_ plan: EntryUpdate) throws -> (entries: [Entry], source: IndexInputs)? {
        let fm = FileManager.default
        let url = plan.url
        guard url == store.indexURL, indexFileID() == plan.generation,
              let source = IndexInputs(store, tracking: plan.files),
              source.trackedCount == plan.files.count,
              source.unaffectedDigest == plan.source.unaffectedDigest,
              try fm.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType == .typeRegular,
              !["-wal", "-shm", "-journal"].contains(where: { fm.fileExists(atPath: url.path + $0) })
        else { return nil }

        // 不直接修改已發布的 SQLite 檔。支援寫入時複製的檔案系統只需複製變動的頁面。
        let tmp = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).update-\(UUID())")
        if clonefile(url.path, tmp.path, 0) != 0 { try fm.copyItem(at: url, to: tmp) }
        defer {
            for suffix in ["", "-journal", "-wal", "-shm"] {
                try? fm.removeItem(atPath: tmp.path + suffix)
            }
        }
        guard try fm.attributesOfItem(atPath: tmp.path)[.type] as? FileAttributeType == .typeRegular else { return nil }
        let db = try SQLiteDB(path: tmp.path, readOnly: false)
        defer { db.closeForHandoff() }
        guard freshDatabase(for: plan.source, using: db)?.quarantined == 0,
              try db.query("SELECT 1 FROM sqlite_master WHERE type IN ('trigger','view') LIMIT 1").isEmpty
        else { return nil }

        // 以實際寫出的檔案為準，與完整重建使用同一套格式及正規化檢查。
        guard let changed = try readWorks(plan)?.entries else { return nil }
        try db.execute("BEGIN")
        for entry in changed {
            let id = entry.id
            if !plan.inserting {
                guard try db.query(Self.entrySQL, bind: [entry.citekey]).first?["uuid"] as? String == id.uuidString
                else { return nil }
                for table in ["authors", "venue_refs", "tags", "entry_libraries"] {
                    try db.execute("DELETE FROM \(table) WHERE entry_uuid = ?", bind: [id.uuidString])
                }
                // 只刪出邊。其他作品指向這篇的關係必須留下。
                try db.execute("DELETE FROM relations WHERE from_uuid = ?", bind: [id.uuidString])
                try db.execute("DELETE FROM entries WHERE uuid = ?", bind: [id.uuidString])
            }
            try Self.insert(entry, into: db)
        }
        try db.execute("UPDATE index_identity SET inputs = ?, built_at = ?, entry_count = entry_count + ?",
                       bind: [source.digest, ISO8601DateFormatter().string(from: Date()), plan.inserting ? changed.count : 0])
        try db.execute("COMMIT")
        db.closeForHandoff()
        // 複製到換檔間如有外部編輯或另一個寫入者已經換版，不能把這份副本宣告為最新。
        guard try publish(tmp, to: url, matching: source, generation: plan.generation) else { return nil }
        return (changed, source)
    }
}
