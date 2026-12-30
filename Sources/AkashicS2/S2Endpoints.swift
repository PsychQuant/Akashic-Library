import AkashicCore
import Foundation

/// S2 回應的 JSON 值。整數與小數分開存，原樣輸出時 `1000` 不會變成 `1000.0`。
public indirect enum S2JSON: Sendable, Equatable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([S2JSON])
    case object([String: S2JSON])
}

public struct S2Result: Sendable, Equatable {
    public let endpoint: String
    public let request: [String: S2JSON]
    public let total: Int?
    public let offset: Int
    public let data: S2JSON
    /// 還有沒有下一頁——**取自 S2 自己回的 `next`**，不從 `total`（另一個端點的計數）推：計數可以比 S2 實際給得出的筆數大、
    /// 也可以查不到。`nil` 表示這個端點本身不分頁（`paper`、`match`、`batch`、`recommend`），沒有續查這回事（#664 verify R1）。
    public let hasMore: Bool?

    public init(endpoint: String, request: [String: S2JSON], total: Int?, offset: Int, data: S2JSON, hasMore: Bool? = nil) {
        self.endpoint = endpoint; self.request = request; self.total = total
        self.offset = offset; self.data = data; self.hasMore = hasMore
    }
}

/// 字串 payload 在擲出端逃脫一次，描述原樣組句（#554）。上限以兩個整數表示——`nil` 表示沒有上限。
public enum S2ArgumentError: Error, Equatable, CustomStringConvertible, SanitizedErrorDescription {
    case emptyIdentifier(endpoint: String)
    case batchSize(Int)
    case limitOutOfRange(endpoint: String, limit: Int, min: Int, max: Int?)
    case negativeOffset(Int)
    case invalidIdentifier(endpoint: String, identifier: String)
    case unknownEndpoint(String)
    case missingArgument(endpoint: String, name: String)
    /// 不是 S2 認得的識別碼格式的一行（`S2Endpoints.isRecognizedPaperID`）：`batch` 的 id 會 POST 給第三方，送出前先擋。
    /// 只說第幾個，不回顯內容：那一行可能是使用者不該貼進來的東西，訊息會進終端或 agent 的對話。
    case malformedIdentifier(endpoint: String, position: Int)

    public var description: String {
        switch self {
        case .emptyIdentifier(let e): return "\(e) 需要非空的識別碼"   // display-safe-exempt: e 擲出端已 displaySafeInvisible 或是字面
        case .batchSize(let n): return "batch 一次要 1 到 500 個 id；收到 \(n) 個"   // display-safe-exempt: n 是 Int
        case .limitOutOfRange(let e, let l, let lo, let hi):
            if let hi { return "\(e) 的 --limit 要在 \(lo) 到 \(hi) 之間；收到 \(l)" }
            return "\(e) 的 --limit 至少 \(lo)；收到 \(l)"
        case .negativeOffset(let o): return "--offset 不得為負；收到 \(o)"   // display-safe-exempt: o 是 Int
        case .invalidIdentifier(let e, let id): return "\(e) 的識別碼「\(id)」含 . 或 .. 路徑片段，不接受"   // display-safe-exempt: e、id 擲出端已 displaySafeInvisible
        case .unknownEndpoint(let e):
            return "endpoint 必須是 \(S2Tool.endpointNames.joined(separator: "、")) 之一；收到「\(e)」"   // display-safe-exempt: S2Tool 的 endpointNames 是常量清單；e 擲出端已 displaySafeInvisible
        case .missingArgument(let e, let n): return "\(e) 需要參數 \(n)"   // display-safe-exempt: e、n 擲出端已 displaySafeInvisible
        case .malformedIdentifier(let e, let position): return "\(e) 的第 \(position) 個識別碼（空白的不算）不是 S2 的識別碼格式，不送出。收的格式：\(S2Endpoints.acceptedForms)；至多 \(S2Endpoints.maxIdentifierLength) 個字元、不含空白"   // display-safe-exempt: e 擲出端已 displaySafeInvisible；position 是 Int；S2Endpoints 的 acceptedForms、maxIdentifierLength 是常量
        }
    }
}

extension S2JSON: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null; return }
        if let b = try? c.decode(Bool.self) { self = .bool(b); return }
        if let i = try? c.decode(Int.self) { self = .int(i); return }
        if let d = try? c.decode(Double.self) { self = .double(d); return }
        if let s = try? c.decode(String.self) { self = .string(s); return }
        if let a = try? c.decode([S2JSON].self) { self = .array(a); return }
        if let o = try? c.decode([String: S2JSON].self) { self = .object(o); return }
        throw DecodingError.dataCorruptedError(in: c, debugDescription: "unsupported JSON value")
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let b): try c.encode(b)
        case .int(let i): try c.encode(i)
        case .double(let d): try c.encode(d)
        case .string(let s): try c.encode(s)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }

    public subscript(key: String) -> S2JSON? {
        if case .object(let o) = self { return o[key] }
        return nil
    }

    public var intValue: Int? {
        switch self {
        case .int(let i): return i
        case .double(let d) where d == d.rounded() && abs(d) < 9e15: return Int(d)
        default: return nil
        }
    }

    public var arrayValue: [S2JSON]? {
        if case .array(let a) = self { return a }
        return nil
    }
}

/// 八個端點的請求組裝與分頁。回傳的 `data` 是 S2 的資料，字串的顯示清理在 `S2Output`。
public struct S2Endpoints: Sendable {
    static let graph = "/graph/v1"
    static let recommendations = "/recommendations/v1"
    /// S2 單頁的上限；分頁端點一律用它向 S2 要，S2 回得比較少時照 `next` 繼續翻。
    static let pageSize = 1000
    static let batchRange = 1...500
    /// 一個識別碼的長度上限（DOI 與 URL 形式的 id 都遠短於此）。
    static let maxIdentifierLength = 512
    static let recommendRange = 1...500
    /// `author-search` 未指定 `--limit` 時的筆數。
    public static let defaultSearchLimit = 100
    /// 未指定欄位時：論文類端點與作者類端點各自的預設（CLI 與 MCP 共用）。
    public static let defaultPaperFields = ["title", "year", "authors"]
    public static let defaultAuthorFields = ["name", "paperCount"]

    let client: S2Client
    public init(client: S2Client) { self.client = client }

    public func paper(id: String, fields: [String]) async throws -> S2Result {
        let pid = Self.normalizePaperID(id)
        let data = try await get("paper", "\(Self.graph)/paper/\(try Self.segment(pid, endpoint: "paper"))",
                                 fields: fields, subject: pid)
        return S2Result(endpoint: "paper", request: ["id": .string(pid), "fields": Self.list(fields)],
                        total: nil, offset: 0, data: data)
    }

    public func match(title: String, year: String?, fields: [String]) async throws -> S2Result {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { throw S2ArgumentError.emptyIdentifier(endpoint: "match") }
        var extra = [URLQueryItem(name: "query", value: t)]
        if let year, !year.isEmpty { extra.append(URLQueryItem(name: "year", value: year)) }
        let page = try await get("match", "\(Self.graph)/paper/search/match", fields: fields, extra: extra, subject: t)
        var request: [String: S2JSON] = ["title": .string(t), "fields": Self.list(fields)]
        if let year, !year.isEmpty { request["year"] = .string(year) }
        return S2Result(endpoint: "match", request: request, total: nil, offset: 0,
                        data: page["data"] ?? .array([]))
    }

    public func batch(ids: [String], fields: [String]) async throws -> S2Result {
        // 空白的 id 丟掉——CLI 讀檔時本來就丟，MCP 與 CLI 在同一個地方做，兩面不會分岔。
        let cleaned = ids.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard Self.batchRange.contains(cleaned.count) else { throw S2ArgumentError.batchSize(cleaned.count) }
        for (index, id) in cleaned.enumerated() where !Self.isRecognizedPaperID(id) {
            throw S2ArgumentError.malformedIdentifier(endpoint: "batch", position: index + 1)   // display-safe-exempt: index + 1 是 Int（第幾個）
        }
        let normalized = cleaned.map(Self.normalizePaperID)
        let body = try JSONEncoder().encode(["ids": normalized])
        let request = S2Request(endpoint: "batch", method: .post, path: "\(Self.graph)/paper/batch",
                                query: Self.fieldsQuery(fields), body: body, subject: nil)
        let data = try Self.decode(try await client.send(request), endpoint: "batch")
        return S2Result(endpoint: "batch",
                        request: ["ids": .array(normalized.map(S2JSON.string)), "fields": Self.list(fields)],
                        total: data.arrayValue?.count, offset: 0, data: data)
    }

    public func references(id: String, fields: [String], limit: Int?, offset: Int) async throws -> S2Result {
        try await paperList("references", countField: "referenceCount", id: id, fields: fields, limit: limit, offset: offset)
    }

    public func citations(id: String, fields: [String], limit: Int?, offset: Int) async throws -> S2Result {
        try await paperList("citations", countField: "citationCount", id: id, fields: fields, limit: limit, offset: offset)
    }

    public func recommend(id: String, limit: Int, fields: [String]) async throws -> S2Result {
        guard Self.recommendRange.contains(limit) else {
            throw S2ArgumentError.limitOutOfRange(endpoint: "recommend", limit: limit, min: 1, max: 500)   // display-safe-exempt: limit 是 Int
        }
        let pid = Self.normalizePaperID(id)
        let page = try await get("recommend",
                                 "\(Self.recommendations)/papers/forpaper/\(try Self.segment(pid, endpoint: "recommend"))",
                                 fields: fields, extra: [URLQueryItem(name: "limit", value: "\(limit)")], subject: pid)
        let records = page["recommendedPapers"] ?? .array([])
        return S2Result(endpoint: "recommend",
                        request: ["id": .string(pid), "limit": .int(limit), "fields": Self.list(fields)],
                        total: records.arrayValue?.count, offset: 0, data: records)
    }

    public func authorSearch(name: String, fields: [String], limit: Int?, offset: Int) async throws -> S2Result {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { throw S2ArgumentError.emptyIdentifier(endpoint: "author-search") }
        let cap = limit ?? Self.defaultSearchLimit
        let (records, first, hasMore) = try await paginate("author-search", path: "\(Self.graph)/author/search",
                                                           query: [URLQueryItem(name: "query", value: n)] + Self.fieldsQuery(fields),
                                                           limit: cap, offset: offset, subject: n)
        return S2Result(endpoint: "author-search",
                        request: ["name": .string(n), "limit": .int(cap), "offset": .int(offset), "fields": Self.list(fields)],
                        total: first?["total"]?.intValue, offset: offset, data: .array(records), hasMore: hasMore)
    }

    public func authorPapers(id: String, fields: [String], limit: Int?, offset: Int) async throws -> S2Result {
        let aid = id.trimmingCharacters(in: .whitespacesAndNewlines)
        let seg = try Self.segment(aid, endpoint: "author-papers")
        let (records, _, hasMore) = try await paginate("author-papers", path: "\(Self.graph)/author/\(seg)/papers",
                                              query: Self.fieldsQuery(fields), limit: limit, offset: offset, subject: aid)
        let total = try? await get("author-papers", "\(Self.graph)/author/\(seg)",
                                   fields: ["paperCount"], subject: aid)["paperCount"]?.intValue
        return S2Result(endpoint: "author-papers",
                        request: ["id": .string(aid), "limit": limit.map(S2JSON.int) ?? .null,
                                  "offset": .int(offset), "fields": Self.list(fields)],
                        total: total ?? nil, offset: offset, data: .array(records), hasMore: hasMore)
    }

    // MARK: - 內部

    private func paperList(_ endpoint: String, countField: String, id: String, fields: [String],
                           limit: Int?, offset: Int) async throws -> S2Result {
        let pid = Self.normalizePaperID(id)
        let seg = try Self.segment(pid, endpoint: endpoint)
        let (records, _, hasMore) = try await paginate(endpoint, path: "\(Self.graph)/paper/\(seg)/\(endpoint)",
                                              query: Self.fieldsQuery(fields), limit: limit, offset: offset, subject: pid)
        // total 多花一次請求；失敗時回 nil，資料照回（design〈Implementation Contract〉）。
        let total = try? await get(endpoint, "\(Self.graph)/paper/\(seg)", fields: [countField], subject: pid)[countField]?.intValue
        return S2Result(endpoint: endpoint,
                        request: ["id": .string(pid), "limit": limit.map(S2JSON.int) ?? .null,
                                  "offset": .int(offset), "fields": Self.list(fields)],
                        total: total ?? nil, offset: offset, data: .array(records), hasMore: hasMore)
    }

    /// 照 `next` 翻頁，直到結果或 `limit` 用盡；`next` 沒有前進時停下，不會無限迴圈。
    /// `hasMore` 只有兩種來源：停在 `limit` 時 S2 最後一頁帶著前進的 `next`，或 S2 給的筆數超過 `limit` 剩下的額度；
    /// 讀到 S2 不再給 `next`（或給空頁）就是 false。
    private func paginate(_ endpoint: String, path: String, query: [URLQueryItem], limit: Int?, offset: Int,
                          subject: String) async throws -> (records: [S2JSON], first: S2JSON?, hasMore: Bool) {
        guard offset >= 0 else { throw S2ArgumentError.negativeOffset(offset) }
        if let limit, limit < 1 {
            throw S2ArgumentError.limitOutOfRange(endpoint: displaySafeInvisible(endpoint), limit: limit, min: 1, max: nil)   // display-safe-exempt: limit 是 Int
        }
        var records: [S2JSON] = []
        var cursor = offset
        var first: S2JSON?
        var hasMore = false
        while true {
            let want = limit.map { Swift.min(Self.pageSize, $0 - records.count) } ?? Self.pageSize
            guard want > 0 else { hasMore = true; break }   // 到這裡表示上一頁帶著前進的 next，而 limit 已經用盡
            let room = limit.map { $0 - records.count } ?? Int.max
            let q = query + [URLQueryItem(name: "offset", value: "\(cursor)"),
                             URLQueryItem(name: "limit", value: "\(want)")]
            let page = try Self.decode(try await client.send(
                S2Request(endpoint: endpoint, path: path, query: q, subject: subject)), endpoint: endpoint)
            if first == nil { first = page }
            let items = page["data"]?.arrayValue ?? []
            // 只有呼叫端的 `limit` 會截斷；S2 一頁給得比要的多時照收（#727）。以前截到這一頁要的筆數就停，沒給 `limit` 也會少資料。
            records.append(contentsOf: items.prefix(room))
            if items.count > room { hasMore = true; break }
            guard let next = page["next"]?.intValue, next > cursor, !items.isEmpty else { break }
            // 一頁多給時 `next` 可能只加了要的筆數：從收到的筆數之後接，同一筆不讀兩次。S2 給的 `next` 更遠時照它的。
            // `next` 是 S2 給的整數，沒有上限：加法溢位時照 `next` 接，不讓程式（MCP server 是整個行程）停掉。
            let (received, overflow) = cursor.addingReportingOverflow(items.count)
            cursor = overflow ? next : Swift.max(next, received)
        }
        return (records, first, hasMore)
    }

    private func get(_ endpoint: String, _ path: String, fields: [String], extra: [URLQueryItem] = [],
                     subject: String?) async throws -> S2JSON {
        let request = S2Request(endpoint: endpoint, path: path, query: extra + Self.fieldsQuery(fields), subject: subject)
        return try Self.decode(try await client.send(request), endpoint: endpoint)
    }

    static func decode(_ data: Data, endpoint: String) throws -> S2JSON {
        do { return try JSONDecoder().decode(S2JSON.self, from: data) } catch {
            throw S2Error.invalidResponse(endpoint: displaySafeInvisible(endpoint))
        }
    }

    static func fieldsQuery(_ fields: [String]) -> [URLQueryItem] {
        let f = fields.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return f.isEmpty ? [] : [URLQueryItem(name: "fields", value: f.joined(separator: ","))]
    }

    static func list(_ fields: [String]) -> S2JSON { .array(fields.map(S2JSON.string)) }

    /// `batch` 收的格式，錯誤訊息逐字列出。與 `isRecognizedPaperID` 同改。
    static let acceptedForms = "40 個十六進位字元的 S2 id、CorpusId:數字、MAG:數字、PMID:數字、PMCID:數字、DOI:10.…/…（可省略 DOI:）、ARXIV:…、ACL:…、URL:http(s) 網址（不帶帳號密碼）"

    /// `batch` 的一個 id 是不是 S2 文件列出的格式（#727）。封閉列舉，取自 S2 API 文件的 `paper_id` 說明（2026-12-30 讀）：
    /// sha，與 `CorpusId:`、`DOI:`、`ARXIV:`、`MAG:`、`ACL:`、`PMID:`、`PMCID:`、`URL:` 八個前綴（不分大小寫），加上會補 `DOI:` 的裸 DOI。
    /// `--ids-file` 指錯檔時，`API_KEY=…` 這種沒有空白的行會原樣 POST 給 S2，所以只送認得的。S2 新增前綴時要在這裡加。
    /// 分不出來的：剛好 40 個十六進位字元的機密，寫在 `ARXIV:`、`ACL:` 後面的任意文字，寫在 DOI 後半的，與寫在 `URL:` 網址其他部分裡的。
    /// S2 文件另外限定 `URL:` 只收五個網站；這裡不檢查網站，其他網站由 S2 回查無此筆。
    static func isRecognizedPaperID(_ id: String) -> Bool {
        guard id.count <= maxIdentifierLength, !id.unicodeScalars.contains(where: {
            CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0)
        }) else { return false }
        func digits(_ s: Substring) -> Bool { !s.isEmpty && s.utf8.allSatisfy { (0x30...0x39).contains($0) } }
        func doi(_ s: Substring) -> Bool {
            guard s.hasPrefix("10."), let slash = s.firstIndex(of: "/") else { return false }
            let registrant = s[..<slash].dropFirst(3)
            return registrant.split(separator: ".", omittingEmptySubsequences: false).allSatisfy(digits)
                && s.index(after: slash) < s.endIndex
        }
        guard let colon = id.firstIndex(of: ":") else {
            return doi(id[...]) || (id.utf8.count == 40 && id.utf8.allSatisfy { UInt8(ascii: "0")...UInt8(ascii: "9") ~= $0
                || UInt8(ascii: "a")...UInt8(ascii: "f") ~= ($0 | 0x20) })
        }
        let rest = id[id.index(after: colon)...]
        switch id[..<colon].lowercased() {
        case "corpusid", "mag", "pmid": return digits(rest)
        case "pmcid": return digits(rest.lowercased().hasPrefix("pmc") ? rest.dropFirst(3) : rest)
        case "doi": return doi(rest)
        case "arxiv", "acl": return !rest.isEmpty
        case "url":
            guard let url = URLComponents(string: String(rest)), ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
                  url.user == nil, url.password == nil, let host = url.host else { return false }
            return !host.isEmpty && !host.contains("@")   // `user%3Apass%40host` 解碼之後才看得出帳密
        default: return doi(id[...])   // 裸 DOI 的後半可以含冒號
        }
    }

    /// 以 `10.` 開頭的裸 DOI 補上 `DOI:`。
    public static func normalizePaperID(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.hasPrefix("10.") ? "DOI:" + t : t
    }

    /// 識別碼的路徑編碼：保留 `/` 與 `:`（S2 官方範例的 DOI 路徑不編碼 `/`），`?`、`#`、`%`、
    /// 空白等一律編碼。含 `.` 或 `..` 路徑片段的識別碼拒絕——正規化後可能指到別的端點。
    public static func segment(_ raw: String, endpoint: String) throws -> String {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { throw S2ArgumentError.emptyIdentifier(endpoint: displaySafeInvisible(endpoint)) }
        if t.split(separator: "/", omittingEmptySubsequences: false).contains(where: { $0 == "." || $0 == ".." }) {
            throw S2ArgumentError.invalidIdentifier(endpoint: displaySafeInvisible(endpoint), identifier: displaySafeInvisible(raw))
        }
        // `urlPathAllowed` 不含 `:`，但 S2 的識別碼語法（`DOI:…`、`CorpusId:…`）需要它原樣出現。
        let allowed = CharacterSet.urlPathAllowed.union(CharacterSet(charactersIn: ":"))
        guard let encoded = t.addingPercentEncoding(withAllowedCharacters: allowed) else {
            throw S2ArgumentError.invalidIdentifier(endpoint: displaySafeInvisible(endpoint), identifier: displaySafeInvisible(raw))
        }
        return encoded
    }
}
