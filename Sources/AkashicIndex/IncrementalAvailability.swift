import AkashicSQLite
import AkashicStoreIO

/// 下一次編輯作品時不能增量更新索引的原因。封閉列舉，與規格 `library-index` 的清單一致。
/// 「索引過期」不在內：`doctor` 先重建才檢查，那個原因不會留下來。
public enum IncrementalBlocker: Equatable, Sendable, CustomStringConvertible {
    case quarantined(Int)
    case legacyWorks
    case lockingUnsupported
    case sourcesUnreadable

    /// CLI 與 MCP 的 `doctor` 共用的說法。只含固定字串與個數。
    public var description: String {
        switch self {
        case .quarantined(let count): return "隔離檔 \(count) 個"   // display-safe-exempt: count 是 Int
        case .legacyWorks: return "舊佈局的作品檔"
        case .lockingUnsupported: return "檔案系統不支援鎖"
        case .sourcesUnreadable: return "無法取得來源檔案的清單"
        }
    }
}

extension LibraryIndex {
    /// 重建索引之後呼叫。空的代表下一次編輯作品可以增量更新。只讀，不改索引。
    public func incrementalBlockers() -> [IncrementalBlocker] {
        var blockers: [IncrementalBlocker] = []
        if let db = try? SQLiteDB(path: store.indexURL.path, readOnly: true),
           let count = (try? db.query("SELECT quarantined FROM index_identity"))?.first?["quarantined"] as? Int,
           count > 0 {
            blockers.append(.quarantined(count))
        }
        if let inputs = IndexInputs(store) {
            if inputs.hasLegacyWorks || !store.usesEntitiesLayout { blockers.append(.legacyWorks) }
        } else {
            blockers.append(.sourcesUnreadable)
        }
        if !IndexLock.isSupported(in: store.indexURL.deletingLastPathComponent()) {
            blockers.append(.lockingUnsupported)
        }
        return blockers
    }
}
