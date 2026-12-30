import Foundation
import AkashicCore
import AkashicSQLite
import AkashicIndex

public struct QueryFilter: Equatable {
    /// 三種作者位置任一命中即選（#720）：person key 完全命中；已歸戶作者所指 person 的**某一個**名字
    /// （authorized 與 variant，即 index `people.names`）的子字串；未歸戶 literal 的子字串。
    /// 名字的比對以單一名字為單位：`people.names` 以 LF 接起各名字，查詢值含 LF 時不比對名字（會跨過接縫），
    /// 沒有名字的 person（空字串）也不從名字那一支命中。
    /// 子字串比對僅 ASCII 字母不分大小寫（SQLite `lower()`），`%`、`_`、`\` 照字面比對。
    public var author: String?
    public var yearFrom: Int?
    public var yearTo: Int?
    /// 期刊名 case-insensitive 完全命中。
    public var journal: String?
    public var tag: String?
    public var type: String?
    /// library key 完全命中（#13 membership views）；nil＝全集
    public var library: String?

    public init() {}
}

public struct EntrySummary: Equatable {
    public var uuid: String
    public var citekey: String
    public var type: String
    public var title: String
    public var year: Int?
    public var journal: String?
    public var authors: [String]

    public init(uuid: String, citekey: String, type: String, title: String,
                year: Int? = nil, journal: String? = nil, authors: [String] = []) {
        self.uuid = uuid
        self.citekey = citekey
        self.type = type
        self.title = title
        self.year = year
        self.journal = journal
        self.authors = authors
    }
}

public enum QueryError: Error, LocalizedError, SanitizedErrorDescription {
    case unknownCitekey(String)

    public var errorDescription: String? {
        switch self {
        // #149 verify F1：key 是 caller 輸入（lookup miss 的 citekey）——消毒
        case .unknownCitekey(let key): return "index 中找不到 citekey：\(displaySafeInvisible(key, max: 200))"
        }
    }
}

/// index 之上的結構化查詢。同作者/同期刊由 metadata 推導；
/// cites/related 讀 relations 表（entry 的 akashic.relations）。
public struct QueryEngine {
    let db: SQLiteDB

    public init(indexPath: URL) throws {
        db = try SQLiteDB(path: indexPath.path, readOnly: true)
    }

    package init<Value>(lookup: LibraryIndex.Lookup<Value>) throws {
        db = try lookup.database.get()
    }

    /// 空查詢結果仍需區分「沒有」與「可能在隔離檔中」。查不到計數時交給呼叫端重新確認。
    public func quarantinedCount() throws -> Int? {
        try db.query("SELECT quarantined FROM index_identity").first?["quarantined"] as? Int
    }

    private static let batchSize = 400

    package enum LiteralField { case author, venue }

    /// 同一作品的多筆判定共用查詢結果。用 Swift 的集合比對原文，
    /// 保留 Unicode 正規等價的判斷。已歸戶的鍵不算原文。
    package func workLiterals(for citekeys: Set<String>, field: LiteralField) throws -> [String: Set<String>] {
        let table = field == .author ? "authors" : "venue_refs"
        let keys = Array(citekeys)
        var result: [String: Set<String>] = [:]
        for start in stride(from: 0, to: keys.count, by: Self.batchSize) {
            let batch = Array(keys[start..<min(start + Self.batchSize, keys.count)])
            let placeholders = Array(repeating: "?", count: batch.count).joined(separator: ",")
            let rows = try db.query("""
                SELECT e.citekey, r.literal FROM entries e JOIN \(table) r ON r.entry_uuid = e.uuid
                WHERE e.citekey IN (\(placeholders)) AND r.literal IS NOT NULL
                """, bind: batch)
            for row in rows {
                if let key = row["citekey"] as? String, let literal = row["literal"] as? String {
                    result[key, default: []].insert(literal)
                }
            }
        }
        return result
    }

    // MARK: - 欄位篩選

    public func find(_ filter: QueryFilter) throws -> [EntrySummary] {
        var conditions: [String] = []
        var bind: [Any?] = []
        if let author = filter.author {
            // #720：已歸戶作者在 authors 表沒有名字（literal 是 NULL），名字只在 people.names——
            // 少了名字那一支，歸戶越完整、用名字查到的越少。
            // people.names 以 LF 接起各名字（讀端 GraphBuilder.personLabel 也以 LF 切），所以查詢值不含 LF 時，
            // 子字串必定落在單一名字之內；含 LF 就不比對名字（#720 verify 第 1 輪第 1 列）。看 UTF-8 位元組而不是
            // Character：Swift 把 CRLF 當成一個 Character，`contains("\n")` 對 "a\r\nb" 回 false。
            let matchNames = !author.utf8.contains(0x0A)
            let namesBranch = matchNames ? """
                            OR person_key IN (SELECT key FROM people
                                              WHERE names <> ''
                                                AND lower(names) LIKE '%' || lower(?) || '%' ESCAPE '\\')
                """ : ""
            conditions.append("""
                uuid IN (SELECT entry_uuid FROM authors
                         WHERE person_key = ?
                \(namesBranch)
                            OR lower(literal) LIKE '%' || lower(?) || '%' ESCAPE '\\')
                """)
            bind.append(author)
            if matchNames { bind.append(Self.escapeLike(author)) }
            bind.append(Self.escapeLike(author))
        }
        if let from = filter.yearFrom {
            conditions.append("year >= ?")
            bind.append(from)
        }
        if let to = filter.yearTo {
            conditions.append("year <= ?")
            bind.append(to)
        }
        if let journal = filter.journal {
            conditions.append("lower(journal) = lower(?)")
            bind.append(journal)
        }
        if let tag = filter.tag {
            conditions.append("uuid IN (SELECT entry_uuid FROM tags WHERE tag = ?)")
            bind.append(tag)
        }
        if let library = filter.library {
            conditions.append("uuid IN (SELECT entry_uuid FROM entry_libraries WHERE library_key = ?)")
            bind.append(library)
        }
        if let type = filter.type {
            conditions.append("type = ?")
            bind.append(type)
        }
        let whereClause = conditions.isEmpty ? "" : "WHERE " + conditions.joined(separator: " AND ")
        return try summaries("SELECT * FROM entries \(whereClause) ORDER BY citekey", bind: bind)
    }

    // MARK: - 關係查詢（推導）

    public func sameJournal(as citekey: String) throws -> [EntrySummary] {
        let entry = try requireEntry(citekey)
        guard let journal = entry["journal"] as? String else { return [] }
        return try summaries(
            "SELECT * FROM entries WHERE lower(journal) = lower(?) AND citekey != ? ORDER BY citekey",
            bind: [journal, citekey])
    }

    /// #14 人物檢索：某 person 的著作（可選 library 過濾疊加）。
    public func personPublications(key: String, library: String?) throws -> [EntrySummary] {
        var sql = """
            SELECT DISTINCT e.* FROM entries e
            JOIN authors a ON a.entry_uuid = e.uuid
            WHERE a.person_key = ?
            """
        var bind: [Any?] = [key]
        if let library {
            sql += " AND e.uuid IN (SELECT entry_uuid FROM entry_libraries WHERE library_key = ?)"
            bind.append(library)
        }
        sql += " ORDER BY e.citekey"
        return try summaries(sql, bind: bind)
    }

    /// #304 venue 檢索：某 venue 的文章**編年 list**（依年升冪，同年依 citekey；
    /// 裁決五a）。空集合是合法答案（該 venue 零篇），與「查無此 venue」由呼叫端
    /// 以 venue 記錄存在與否區分——本查詢只回邊的反向。
    public func venueWorks(key: String, library: String? = nil) throws -> [EntrySummary] {
        var sql = """
            SELECT DISTINCT e.* FROM entries e
            JOIN venue_refs v ON v.entry_uuid = e.uuid
            WHERE v.venue_key = ?
            """
        var bind: [Any?] = [key]
        if let library {
            sql += " AND e.uuid IN (SELECT entry_uuid FROM entry_libraries WHERE library_key = ?)"
            bind.append(library)
        }
        sql += " ORDER BY e.year ASC, e.citekey ASC"
        return try summaries(sql, bind: bind)
    }

    /// 列載體時只需要篇數。與 venueWorks 相同，同一篇的多個同名載體只計一次。
    public func venueWorkCounts() throws -> [String: Int] {
        let rows = try db.query("""
            SELECT venue_key, COUNT(DISTINCT entry_uuid) AS n FROM venue_refs
            WHERE venue_key IS NOT NULL GROUP BY venue_key
            """)
        var result: [String: Int] = [:]
        for row in rows {
            if let key = row["venue_key"] as? String { result[key] = row["n"] as? Int }
        }
        return result
    }

    public struct CoAuthor: Equatable {
        public var personKey: String?
        public var name: String
        public var count: Int
    }

    /// #14：合著者統計——與該 person 同 entry 掛名的其他作者（key 或 literal）＋合作次數。
    /// library 過濾與 personPublications 對齊（聚合回應內部一致，R1 Codex 中#2）。
    public func coAuthors(of key: String, library: String? = nil) throws -> [CoAuthor] {
        var scope = "SELECT entry_uuid FROM authors WHERE person_key = ?"
        var bind: [Any?] = [key]
        if let library {
            scope += " AND entry_uuid IN (SELECT entry_uuid FROM entry_libraries WHERE library_key = ?)"
            bind.append(library)
        }
        bind.append(key)
        let rows = try db.query("""
            SELECT a.person_key AS pk, a.literal AS lit, p.display_name AS display_name,
                   COUNT(DISTINCT a.entry_uuid) AS n
            FROM authors a
            LEFT JOIN people p ON p.key = a.person_key
            WHERE a.entry_uuid IN (\(scope))
              AND (a.person_key IS NULL OR a.person_key != ?)
            GROUP BY a.person_key, a.literal
            ORDER BY n DESC, COALESCE(a.person_key, a.literal)
            """, bind: bind)
        return rows.map { row in
            let pk = row["pk"] as? String
            let lit = row["lit"] as? String
            return CoAuthor(personKey: pk, name: (row["display_name"] as? String) ?? pk ?? lit ?? "?",
                            count: row["n"] as? Int ?? 0)
        }
    }

    public func sameAuthor(as citekey: String) throws -> [EntrySummary] {
        let entry = try requireEntry(citekey)
        let uuid = entry["uuid"] as? String ?? ""
        return try summaries("""
            SELECT DISTINCT e.* FROM entries e
            JOIN authors a ON a.entry_uuid = e.uuid
            WHERE e.uuid != ? AND (
                (a.person_key IS NOT NULL AND a.person_key IN
                    (SELECT person_key FROM authors WHERE entry_uuid = ? AND person_key IS NOT NULL))
                OR
                (a.literal IS NOT NULL AND lower(a.literal) IN
                    (SELECT lower(literal) FROM authors WHERE entry_uuid = ? AND literal IS NOT NULL))
            )
            ORDER BY e.citekey
            """, bind: [uuid, uuid, uuid])
    }

    // MARK: - 關係查詢（儲存的 relations）

    public func cites(of citekey: String) throws -> [EntrySummary] {
        let entry = try requireEntry(citekey)
        let uuid = entry["uuid"] as? String ?? ""
        return try summaries("""
            SELECT DISTINCT e.* FROM entries e
            JOIN relations r ON (r.target = e.citekey OR r.target = e.uuid)
            WHERE r.from_uuid = ? AND r.kind = 'cites'
            ORDER BY e.citekey
            """, bind: [uuid])
    }

    public func citedBy(_ citekey: String) throws -> [EntrySummary] {
        let entry = try requireEntry(citekey)
        let uuid = entry["uuid"] as? String ?? ""
        return try summaries("""
            SELECT DISTINCT e.* FROM entries e
            JOIN relations r ON r.from_uuid = e.uuid
            WHERE r.kind = 'cites' AND (r.target = ? OR r.target = ?)
            ORDER BY e.citekey
            """, bind: [citekey, uuid])
    }

    public func related(to citekey: String) throws -> [EntrySummary] {
        let entry = try requireEntry(citekey)
        let uuid = entry["uuid"] as? String ?? ""
        return try summaries("""
            SELECT DISTINCT e.* FROM entries e
            WHERE e.uuid != ? AND (
                e.uuid IN (SELECT from_uuid FROM relations
                           WHERE kind = 'related' AND (target = ? OR target = ?))
                OR EXISTS (SELECT 1 FROM relations r WHERE r.from_uuid = ? AND r.kind = 'related'
                           AND (r.target = e.citekey OR r.target = e.uuid))
            )
            ORDER BY e.citekey
            """, bind: [uuid, citekey, uuid, uuid])
    }

    // MARK: - Internals

    /// LIKE 萬用字元 escape：使用者輸入的 % _ \ 一律當字面字元。
    static func escapeLike(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
    }

    func requireEntry(_ citekey: String) throws -> [String: Any] {
        guard let row = try db.query("SELECT * FROM entries WHERE citekey = ?",
                                     bind: [citekey]).first else {
            throw QueryError.unknownCitekey(citekey)
        }
        return row
    }

    func summaries(_ sql: String, bind: [Any?]) throws -> [EntrySummary] {
        let rows = try db.query(sql, bind: bind)
        // 只查命中的作者列。限制每批的 bind 數量，SQL 內插只產生問號與逗號。
        var result: [EntrySummary] = []
        result.reserveCapacity(rows.count)
        for start in stride(from: 0, to: rows.count, by: Self.batchSize) {
            let batch = rows[start..<min(start + Self.batchSize, rows.count)]
            let ids = batch.map { $0["uuid"] as? String ?? "" }
            let placeholders = Array(repeating: "?", count: ids.count).joined(separator: ",")
            let authorRows = try db.query("""
                SELECT entry_uuid, person_key, literal FROM authors
                WHERE entry_uuid IN (\(placeholders)) ORDER BY entry_uuid, position
                """, bind: ids)
            var authors: [String: [String]] = [:]
            for author in authorRows {
                guard let id = author["entry_uuid"] as? String,
                      let name = (author["person_key"] as? String) ?? (author["literal"] as? String)
                else { continue }
                authors[id, default: []].append(name)
            }
            for row in batch {
                let uuid = row["uuid"] as? String ?? ""
                result.append(EntrySummary(
                    uuid: uuid,
                    citekey: row["citekey"] as? String ?? "",
                    type: row["type"] as? String ?? "",
                    title: row["title"] as? String ?? "",
                    year: row["year"] as? Int,
                    journal: row["journal"] as? String,
                    authors: authors[uuid] ?? []))
            }
        }
        return result
    }
}
