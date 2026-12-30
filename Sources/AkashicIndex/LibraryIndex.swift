import Foundation
import Darwin
import AkashicCore
import AkashicStoreIO
import AkashicSQLite

public struct IndexStats: Equatable {
    /// 進了 index 的筆數——不含略過的 legacy 拷貝（`skippedLegacyCopies`）。
    public var entries: Int
    public var people: Int
    public var relations: Int
    /// #709：略過的 legacy 拷貝——同一筆記錄 `entities/` 也有一份，index 以那份為準（`LibraryLoad.shadowedLegacyCopies`）。
    public var skippedLegacyCopies: [ShadowedLegacyCopy]

    public init(entries: Int, people: Int, relations: Int, skippedLegacyCopies: [ShadowedLegacyCopy] = []) {
        self.entries = entries
        self.people = people
        self.relations = relations
        self.skippedLegacyCopies = skippedLegacyCopies
    }

    /// CLI「index rebuilt」那一行的附記（#709）；沒有略過就是空字串。是哪幾筆由 validate 的 #641 警告逐筆說（那裡已補「index 以
    /// entities/ 那份為準」），這裡只給筆數——同一件事不在兩處逐筆列。
    public var skippedLegacyCopiesNote: String {
        guard !skippedLegacyCopies.isEmpty else { return "" }
        return "（略過 \(skippedLegacyCopies.count) 份 legacy 拷貝：entities/ 有同一筆記錄，index 以那份為準——akashic validate 列出是哪幾筆，#709）"   // display-safe-exempt: count：Int
    }
}

/// index 重建器。index 是可全刪重建的衍生物——canonical 永遠是 entries/ 與 people/ 的 YAML。
///
/// 位置由 `store.indexURL` 決定，**不是**固定的 `.akashic/index.sqlite`（#37）：
/// 已註冊 store 走 `~/.akashic/index/<key>.sqlite`，未註冊才回落 in-store。
public struct LibraryIndex {
    /// index schema 版本（#13 verify）：加表/改欄位時遞增。
    /// 舊 binary 建的 index 撞新查詢（如 entry_libraries）會 no such table——
    /// 讀端先 isCurrent 檢查、stale 就 rebuild，不靠 mtime。
    /// **3**＝新增 `index_identity`（#122）：bump 讓所有無身分戳記的舊 index
    /// 判 stale、升級後第一次使用自動重建一次。
    /// **4**＝新增 `venue_refs`／`venues`（#304）：Entry.venues 二態 ref 的反向索引
    /// （編年查詢的資料面）。
    /// **6**：單筆讀取的 UUID、合著者顯示名、隔離檔數與來源檔案的失效條件。
    public static let schemaVersion: Int32 = 6

    let store: LibraryStore

    public init(store: LibraryStore) {
        self.store = store
    }

    /// index 是否 current：schema 版本相符 **且** 身分戳記指向同一個 store（#122）。
    ///
    /// 只看版本的病（皆實測過）：被誤寫的空 index 版本對就永不重建（#101 R2 DA）；
    /// registry 路徑被重新利用（舊 store 刪、新 store 同 key）時，`index/<key>.sqlite`
    /// 是**別的 store**建的，版本照樣點頭（#121 verify (c)）——查詢一直吃錯的資料
    /// 且無訊號。身分比對用 canonical path：tilde／symlink／`/var` 前綴的路徑別名
    /// 不是別的 store。
    public static func isCurrent(indexPath: URL, expectedRoot: URL,
                                 expectedIncarnation: String? = nil) -> Bool {
        // **整體 fail-safe**（#129 verify F3/C7）：index 是衍生物，任何讀取失敗
        // （非 SQLite 檔、Dropbox conflict copy、截斷寫入）都是「stale、重建」，
        // 不是往上炸——半 throw 半 swallow 的舊形狀讓 conflict copy 直接殺掉指令。
        // 若底層是持續性 I/O 問題，rebuild 自己會失敗並往上拋，不會靜默循環。
        guard FileManager.default.fileExists(atPath: indexPath.path) else { return false }
        guard let db = try? SQLiteDB(path: indexPath.path, readOnly: true) else { return false }
        return isCurrent(db, expectedRoot: expectedRoot, expectedIncarnation: expectedIncarnation)
    }

    private static func isCurrent(_ db: SQLiteDB, expectedRoot: URL, expectedIncarnation: String?) -> Bool {
        guard let rows = try? db.query("PRAGMA user_version") else { return false }
        let version = (rows.first?["user_version"] as? Int).map(Int32.init) ?? 0
        guard version == schemaVersion else { return false }
        // schema 相符 → 身分表必在（同一次 rebuild 寫入）。查不到＝手工拼裝的
        // 假 index，一樣 stale。
        guard let row = (try? db.query("SELECT store_root, store_id FROM index_identity"))?
            .first, let stamped = row["store_root"] as? String else { return false }
        guard stamped == canonicalRootPath(expectedRoot) else { return false }
        // #130：化身比對。**缺席一律視為未知並退回路徑比對**——既有 index 與既有
        // store 都沒有這個欄位／檔案，讓缺席等於「不符」會把全部既有 index 判 stale
        // （一次全庫重建，且每次呼叫都重來，因為新 index 也只在 store 有 id 時才寫）。
        //
        // 而 `nil` 不會誤信：真正的保護在**檔名**（index 檔名帶化身前綴），這一欄
        // 是縱深防禦，擋的是人工改名。兩者缺席時退回今日的純路徑行為，不是退步。
        let stampedID = (row["store_id"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        guard let expectedIncarnation, let stampedID else { return true }
        return stampedID == expectedIncarnation
    }

    /// stale（版本或**身分**不符）就 rebuild；current 則 no-op。回傳是否 rebuild 過。
    @discardableResult
    public func ensureCurrent() throws -> Bool {
        if Self.isCurrent(indexPath: store.indexURL, expectedRoot: store.root,
                          expectedIncarnation: store.incarnation) { return false }
        _ = try rebuild()
        return true
    }

    /// 在同一份磁碟資料上供畫面、健康檢查及索引共用。外部不能拿任意 LibraryLoad 偽造來源。
    public struct Records {
        public let load: LibraryLoad
        let inputs: IndexInputs?

        public func matches(_ store: LibraryStore) -> Bool {
            guard let inputs else { return false }
            return inputs == IndexInputs(store)
        }

        public func hasSameSource(as other: Records) -> Bool {
            inputs != nil && inputs == other.inputs
        }
    }

    public func readRecords() throws -> Records {
        let inputs = IndexInputs(store)
        return Records(load: try store.load(), inputs: inputs)
    }

    /// 需要反映外部編輯的讀取端使用。身分、資料來源都吻合時才重用索引。
    func freshDatabase(for inputs: IndexInputs?, using opened: SQLiteDB? = nil) -> (db: SQLiteDB, quarantined: Int)? {
        guard let inputs, let db = opened ?? (try? SQLiteDB(path: store.indexURL.path, readOnly: true)),
              Self.isCurrent(db, expectedRoot: store.root, expectedIncarnation: store.incarnation),
              let row = (try? db.query("SELECT inputs, quarantined FROM index_identity"))?.first,
              row["inputs"] as? String == inputs.digest, let count = row["quarantined"] as? Int, count >= 0
        else { return nil }
        return (db, count)
    }

    /// 只有真正重建時才回傳統計，讓呼叫端能正確回報本次做過的事。
    @discardableResult
    public func ensureFresh(reusing records: Records? = nil) throws -> IndexStats? {
        let inputs = IndexInputs(store)
        if freshDatabase(for: inputs) != nil { return nil }
        if let records, let inputs, records.inputs == inputs {
            return try publishRebuild(startingWith: records)?.stats
        }
        return try publishRebuild(startingWith: Records(load: store.load(), inputs: inputs))?.stats
    }

    /// canonical path（standardized + symlink 解析；輸入是 URL，`URL.path` 永遠
    /// 不以 `~` 開頭——tilde 展開屬收 String 的那一版）。
    /// 與 PR #121 的 `AkashicConfig.canonicalPath(String)` 同語意——merge 後應統一
    /// 為一個 helper（差異即 bug）；`..`＋symlink 的組合兩種求值順序在 macOS
    /// Foundation 實測同果（守衛測試釘住）。
    ///
    /// **誠實邊界（#129 verify C1）**：canonical path 是**位置**不是**化身**——
    /// 同路徑同 key 的「store 重生」（刪掉重建）會拿到同一個 canonical path、
    /// 通過身分比對。要分辨化身需要 store 自帶的 incarnation id（follow-up）。
    static func canonicalRootPath(_ root: URL) -> String {
        root.standardizedFileURL.resolvingSymlinksInPath().path
    }

    @discardableResult
    public func rebuild() throws -> IndexStats {
        try rebuildAndLoad().stats
    }

    public func rebuildAndLoad() throws -> (stats: IndexStats, records: Records) {
        try rebuildAndLoad(startingWith: readRecords())
    }

    func rebuildAndLoad(startingWith initial: Records) throws -> (stats: IndexStats, records: Records) {
        if let result = try publishRebuild(startingWith: initial) { return result }
        let records = try readRecords()
        return (Self.stats(of: records.load), records)
    }

    /// 建索引期間別的程式又寫了檔時，它可能也已經發布了與磁碟相符的索引，那就不必再建，回 nil。
    /// 不先問的話，另一個程式每隔幾秒寫一次就會讓查詢試滿三次而失敗。
    func publishRebuild(startingWith initial: Records) throws -> (stats: IndexStats, records: Records)? {
        for attempt in 0..<3 {
            let records = try attempt == 0 ? initial : readRecords()
            if let stats = try rebuild(using: records) { return (stats, records) }
            if freshDatabase(for: IndexInputs(store)) != nil { return nil }
        }
        throw IndexError.changedDuringUpdate
    }

    private static func stats(of load: LibraryLoad) -> IndexStats {
        let canonical = load.withoutShadowedLegacyCopies()
        return IndexStats(
            entries: canonical.entries.count, people: canonical.people.count,
            relations: canonical.entries.reduce(0) {
                $0 + $1.akashic.relations.cites.count + $1.akashic.relations.related.count
            },
            skippedLegacyCopies: load.shadowedLegacyCopies)
    }

    private func rebuild(using records: Records) throws -> IndexStats? {
        // **重建前提：root 得像一個 store**（#129 verify F1/F2 的配對）。身分比對
        // 讓 path flap（symlink 目標消失、volume unmount、CloudStorage 重掛）觸發
        // 重建，而 load() 對不可達的 root 會「成功地」回 0 筆——好 index 被一份
        // 蓋著正確身分戳記的**空 index** 取代，此後永遠自認 current。「可重建」
        // 不等於「有人會發現它壞了」（同檔 #7(a) 的教訓）；unmount 是暫時的，
        // 拒絕重建讓舊 index 留在原地，remount 後一切如常。
        guard LibraryStore.isLibraryRoot(store.root) else {
            throw IndexError.rootNotALibrary(store.root.path)
        }
        let load = records.load
        // #709（使用者 2026-09-30 裁決）：同一筆記錄一份在 entities/、一份是 legacy 拷貝時，以 entities/ 那份為準、略過 legacy 拷貝並回報。
        // 先前兩份一起插入：work 撞 entries 的 UNIQUE／PRIMARY KEY，整次重建失敗——寫入之後重建 index 的呼叫全部以錯誤收場，連不相干記錄的
        // 寫入也一樣。判準（同一種、同一個 id）只有一份，在 load 的 `markLegacyCopiesShadowedByEntities`；過濾也只有一份
        // （`withoutShadowedLegacyCopies`，匯出與 App 用同一個）。
        // 兩筆**不同**的記錄共用 citekey 不在此列（id 不同）——照舊撞 UNIQUE，這條規則不替真的重複選一筆。
        let canonical = load.withoutShadowedLegacyCopies()
        let entries = canonical.entries
        let people = canonical.people

        // 全刪重建：舊 index 直接移除，避免 schema 演化殘留
        // #37：index 不一定住在 akashicDir——已註冊 store 走 ~/.akashic/index/<key>.sqlite，
        // 該目錄不由 ensureLayout 建（它只管 store root 內的佈局）。一律建 indexURL 的父目錄。
        try FileManager.default.createDirectory(
            at: store.indexURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        // #7(a)：**先建到 temp、成功才 atomic 換位**。原本是先刪後建——rebuild 中途
        // 失敗（磁碟滿、病態檔擲錯、程序被殺）會留下一個空的／半套的 index，而查詢端
        // 看不出差別，只會安靜地回錯的答案。index 雖可重建，但「可重建」不等於「有人
        // 會發現它壞了」。
        let finalURL = store.indexURL
        let tmpURL = finalURL.deletingLastPathComponent()
            .appendingPathComponent(".\(finalURL.lastPathComponent).rebuild-\(UUID().uuidString)")
        try? FileManager.default.removeItem(at: tmpURL)
        // 失敗時清掉 temp——半套檔留在 index 目錄會累積且看起來像真的 index。
        defer { try? FileManager.default.removeItem(at: tmpURL) }
        let db = try SQLiteDB(path: tmpURL.path, readOnly: false)

        for sql in [
            """
            CREATE TABLE entries(
                uuid TEXT PRIMARY KEY, citekey TEXT UNIQUE, type TEXT, title TEXT,
                year INT, journal TEXT, status TEXT, orphaned INT)
            """,
            // #323：三態作者。**加欄而非重用 person_key**——把 organization 塞 person_key
            // 會讓 `idx_authors_key` 的反向查詢（personPublications）把團體當人回傳；
            // 塞 literal 則會讓 #303 的 literal 歸零 campaign 永遠把它算成待處理。
            // schema 是二態時兩個都錯，所以欄位集合要跟上正典邊的態數。
            "CREATE TABLE authors(entry_uuid TEXT, position INT, person_key TEXT, organization_key TEXT, literal TEXT)",
            "CREATE TABLE tags(entry_uuid TEXT, tag TEXT)",
            "CREATE TABLE entry_libraries(entry_uuid TEXT, library_key TEXT)",
            "CREATE TABLE relations(from_uuid TEXT, kind TEXT, target TEXT)",
            "CREATE TABLE people(key TEXT PRIMARY KEY, names TEXT, uuid TEXT NOT NULL, display_name TEXT NOT NULL)",
            // #304：venue 反向索引——邊存作品側，反向一律現算（第 14 條邊）
            "CREATE TABLE venue_refs(entry_uuid TEXT, position INT, venue_key TEXT, literal TEXT)",
            "CREATE TABLE venues(key TEXT PRIMARY KEY, type TEXT, names TEXT, uuid TEXT NOT NULL)",
            "CREATE INDEX idx_authors_entry ON authors(entry_uuid)",
            "CREATE INDEX idx_authors_key ON authors(person_key)",
            "CREATE INDEX idx_venue_refs_entry ON venue_refs(entry_uuid)",
            "CREATE INDEX idx_venues_key ON venue_refs(venue_key)",
            "CREATE INDEX idx_tags_entry ON tags(entry_uuid)",
            "CREATE INDEX idx_entry_libraries_key ON entry_libraries(library_key)",
            "CREATE INDEX idx_entry_libraries_entry ON entry_libraries(entry_uuid)",
            "CREATE INDEX idx_relations_from ON relations(from_uuid)",
            "CREATE INDEX idx_relations_target ON relations(target)",
            // #122：身分戳記——這份 index 是誰的、何時建的、當時多少筆
            // #130：`store_id` 是**縱深防禦**——主要保護在檔名（index 檔名帶化身
            // 前綴，換掉的 store 的 index 根本不叫這個名字）。這一欄擋的是人工
            // 改名。可空：既有 store 沒有 incarnation 檔。
            "CREATE TABLE index_identity(only_row INT PRIMARY KEY CHECK (only_row = 1), store_root TEXT NOT NULL, store_id TEXT, built_at TEXT NOT NULL, entry_count INT NOT NULL, inputs TEXT, quarantined INT NOT NULL)",
            "PRAGMA user_version = 6",   // = schemaVersion；同步遞增
        ] {
            try db.execute(sql)
        }
        try db.execute("INSERT INTO index_identity VALUES (1,?,?,?,?,?,?)",
                       bind: [Self.canonicalRootPath(store.root),
                              // 空字串＝缺席。**不用 SQL NULL** 是為了不動共用的
                              // `SQLiteDB` bind 層（它目前只認 Int/Int64/Double/String）
                              // ——在一個講化身的 change 裡改低階綁定會混進不相干的風險。
                              store.incarnation ?? "",
                              ISO8601DateFormatter().string(from: Date()),
                              entries.count, records.inputs?.digest, load.quarantined.count])

        try db.execute("BEGIN")
        for entry in entries { try Self.insert(entry, into: db) }
        // #670：key 重複（#669 起是跨記錄 error）時留第一筆、不讓整次重建失敗——index 是衍生層，選哪一筆是列舉順序、
        // 不是判定，validate 的 error 說明了它。在此之前重複的 venue／person key 讓 PRIMARY KEY 擲錯：寫入面在檔案落地
        // **之後**才重建 index，於是一次對不相干記錄的合法寫入回報失敗、index 停在舊的。doctor 在有跨記錄 error 時本來就不重建。
        for venue in load.venues {
            // 收全部名字（時間軸各段）——檢索不因沿革段落而異（同 people 的紀律）。
            try db.execute("INSERT OR IGNORE INTO venues VALUES (?,?,?,?)",
                           bind: [venue.key, venue.type.rawValue,
                                  venue.names.entries.map(\.value).joined(separator: "\n"), venue.id.uuidString])
        }
        for person in people {
            // #227：index 是搜尋用衍生層——收**全部**名字（authorized + variant），
            // 檢索不因指定與否而異。
            try db.execute("INSERT OR IGNORE INTO people VALUES (?,?,?,?)",   // #670：同上
                           bind: [person.key, person.names.all.joined(separator: "\n"),
                                  person.id.uuidString, person.displayName(in: .latn)])
        }
        try db.execute("COMMIT")
        db.closeForHandoff()   // 換位前必須關閉——SQLite 對已開啟檔案的搬移無定義行為

        guard try publish(tmpURL, to: finalURL, matching: records.inputs) else { return nil }
        return Self.stats(of: load)
    }

    /// 單篇與全庫建索引共用這份欄位、作者順序與關係投影。
    static func insert(_ entry: Entry, into db: SQLiteDB) throws {
        try db.execute(
            "INSERT INTO entries VALUES (?,?,?,?,?,?,?,?)",
            bind: [
                entry.id.uuidString, entry.citekey, entry.type.rawValue, entry.title,
                entry.date.flatMap(Self.extractYear),
                entry.fields["journaltitle"],
                entry.akashic.status,
                // 整筆 orphan（#609）：主來源已刪除，或沒有主來源而附加來源全部已刪除。只有部分附加來源被刪
                // 時作品仍連著上游，不算——判準與 `StoreHealth.orphanedCitekeys` 同一個（`Entry.zoteroLinkState`）。
                entry.zoteroLinkState == .orphaned ? 1 : 0,
            ])
        for (i, author) in entry.authors.enumerated() {
            switch author {
            case .key(let k):
                try db.execute("INSERT INTO authors VALUES (?,?,?,NULL,NULL)",
                               bind: [entry.id.uuidString, i, k])
            case .organization(let k):
                try db.execute("INSERT INTO authors VALUES (?,?,NULL,?,NULL)",
                               bind: [entry.id.uuidString, i, k])
            case .literal(let s):
                try db.execute("INSERT INTO authors VALUES (?,?,NULL,NULL,?)",
                               bind: [entry.id.uuidString, i, s])
            }
        }
        for (i, ref) in entry.venues.enumerated() {
            switch ref {
            case .key(let k):
                try db.execute("INSERT INTO venue_refs VALUES (?,?,?,NULL)",
                               bind: [entry.id.uuidString, i, k])
            case .literal(let s):
                try db.execute("INSERT INTO venue_refs VALUES (?,?,NULL,?)",
                               bind: [entry.id.uuidString, i, s])
            }
        }
        for tag in entry.akashic.tags {
            try db.execute("INSERT INTO tags VALUES (?,?)", bind: [entry.id.uuidString, tag])
        }
        for libraryKey in Set(entry.akashic.libraries) {   // 防禦性去重（上游已保證，fragile invariant 加固）
            try db.execute("INSERT INTO entry_libraries VALUES (?,?)",
                           bind: [entry.id.uuidString, libraryKey])
        }
        for cite in entry.akashic.relations.cites {
            try db.execute("INSERT INTO relations VALUES (?,'cites',?)",
                           bind: [entry.id.uuidString, cite])
        }
        for rel in entry.akashic.relations.related {
            try db.execute("INSERT INTO relations VALUES (?,'related',?)",
                           bind: [entry.id.uuidString, rel])
        }
    }

    /// 完整重建和增量更新共用最後的檢查與換檔。只鎖這一段，讀者仍可使用舊索引。
    /// 鎖定父目錄是因為被換掉的索引本身不再是同一個檔案。單靠原子換檔會讓
    /// 較早開始、較晚結束的重建把新版蓋回去，故取鎖後要再核對來源。
    func publish(_ tmpURL: URL, to finalURL: URL, matching source: IndexInputs?,
                 generation: UInt64? = nil) throws -> Bool {
        let fd = open(finalURL.deletingLastPathComponent().path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(fd) }
        // 不支援鎖時，增量更新無法保證舊索引還是原先那一份，交給完整重建。完整重建照常發布，仍在換檔前核對來源。
        if try IndexLock.acquire(fd) == .unsupported, generation != nil { return false }
        guard finalURL == store.indexURL, source == IndexInputs(store) else { return false }
        if let generation, indexFileID() != generation { return false }
        // atomic 換位：rename(2)，查詢端永遠看到「舊的完整 index」或「新的完整 index」，沒有中間態。temp 與 index 在同一個目錄，
        // 不跨 volume。目的檔在不在都是同一個呼叫——先前「在就 `replaceItemAt`、不在就 `moveItem`」是先看後做：兩個同時重建的程序都看到
        // 不在、都去 move，後到的撞上前一個剛放好的檔而失敗（`… couldn't be moved … because an item with the same name already exists`；
        // 6 個 `doctor` 同時跑約 2／120 次，b34 changelog 與 b36 verify 實測）。rename(2) 對已存在的目的檔原子取代，後到的照樣成功。
        let fm = FileManager.default
        if rename(tmpURL.path, finalURL.path) != 0 {
            let code = errno
            throw CocoaError(.fileWriteUnknown, userInfo: [
                NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(code)),
                NSFilePathErrorKey: finalURL.path,
            ])
        }
        // SQLite 的這三種旁檔屬於舊 index，換位後是孤兒，會讓新 index 讀到舊狀態。
        // 留著 -journal 還會讓之後每次編輯都改走完整重建，而 `doctor` 卻說可以增量更新。
        for suffix in ["-wal", "-shm", "-journal"] {
            try? fm.removeItem(at: URL(fileURLWithPath: finalURL.path + suffix))
        }
        return true
    }

    static func extractYear(_ date: String) -> Int? {
        guard let range = date.range(of: "[0-9]{4}", options: .regularExpression) else { return nil }
        return Int(date[range])
    }
}

public enum IndexError: Error, LocalizedError, Equatable, SanitizedErrorDescription {
    case changedDuringRead
    case changedDuringUpdate
    case lockTimedOut
    /// #129 verify F1/F2：root 不像一個 store（unmount／path flap／打錯路徑）時
    /// 拒絕重建——寫出一份身分正確的空 index 比留著舊 index 更糟。
    case rootNotALibrary(String)

    /// 讀到的零筆不代表庫裡沒有記錄，不能拿來回答「找不到」。
    var meansUnreadableStore: Bool {
        if case .rootNotALibrary = self { return true }
        return false
    }

    public var errorDescription: String? {
        switch self {
        case .changedDuringRead:
            return "查詢期間索引持續被替換，無法確認書目與關係屬於同一版本，請稍後再試"
        case .changedDuringUpdate:
            return "建索引期間文獻庫持續變更，未發布過期的索引。已寫入的 YAML 都保留。請在寫入結束後執行 akashic doctor"
        case .lockTimedOut:
            return "另一個程式一直在更新索引，等不到它完成。已寫入的 YAML 都保留，索引沒有更新。請稍後執行 akashic doctor"
        case .rootNotALibrary(let path):
            return "「\(displaySafeInvisible(path, max: 300))」不是 Akashic library（缺 entities/ 與 entries/）"
                 + "——拒絕重建 index。若這是暫時的（磁碟未掛載／同步中），恢復後重試即可；"
                 + "舊 index 原封未動。"
        }
    }
}
