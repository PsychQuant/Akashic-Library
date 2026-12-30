import Foundation
import AkashicCore
import AkashicStoreIO
import AkashicEntity
import AkashicZoteroImport
import AkashicWoSImport
import AkashicExport
import AkashicIndex
import AkashicQuery
import AkashicGraph

public enum ServiceError: Error, LocalizedError, SanitizedErrorDescription {
    case notFound(String)
    case invalid(String)
    /// #227 verify R2 C6：store 有讀不進來的檔時，「存在性」**無法判定**——這不是
    /// `notFound`（那是確定的否），拋錯類型與訊息前綴都不得宣稱不存在，否則依
    /// 錯誤種類或「找不到」字面分支的呼叫端（含 LLM）會把未知當成否。
    case undeterminable(String)

    public var errorDescription: String? {
        switch self {
        // #142 / #149 verify F3：what 由 throw 站點組裝並消毒 caller payload
        // （見 notFound(…) 各呼叫端的 displaySafe），此處**不再**消毒——displaySafe
        // 會跳脫反斜線本身、不 idempotent，兩層會把 \u{001B} 變成 \u{005C}u{001B}
        // 並讓外層 max 對已膨脹字串二次截斷。`ServiceError` 自 R29 起是 `SanitizedErrorDescription`（D81）：每一個擲出站點的 payload
        // 都在擲出端逃（`SanitizationBoundaryTests.testEveryThrowSiteEscapesEachPayloadExactlyOnce` 對本型別每個 case 的每個擲出站點逐引數
        // 比對；`.invalid(let why): return why` 這種**裸回傳**自 R31 起被判成「描述端原樣 → 擲出端必逃」，R30 把它判成沒用到、149 個站點
        // 一個都沒檢查——R30 verify 第 5／7／11 列），所有 Error → 文字的入口對它只截。站點數不寫在這裡：寫死的數字會與集合分岔。
        case .notFound(let what): return "找不到：\(what)"   // display-safe-exempt: what 由 throw 站點消毒（見上方註解）
        case .invalid(let why): return why
        case .undeterminable(let what): return "無法判定：\(what)"   // display-safe-exempt: 同 notFound——what 由 throw 站點消毒
        }
    }
}

/// akashic-mcp 的 handler 核心（可測試、不含 MCP 佈線）。
/// 單筆讀取由索引定位原始檔。來源變更時更新索引，等值編輯保留可用索引。
public final class AkashicService {
    /// MCP 匯出的位元組上限（#171 verify 171-2 的附帶發現）。
    ///
    /// **CLI 沒有這個上限、MCP 有**，因為兩邊的下游不同：`export-bib > refs.bib`
    /// 收 200 MB 沒問題，MCP 的 tool result 進的是 LLM context，200 MB 會炸掉
    /// 任何 context 而且無從恢復。
    ///
    /// 超量的處置是**拒絕並指路**，不是截斷——截一半的 .bib 是壞掉的 .bib，
    /// 而它壞得很安靜（大括號不閉合，下游解析器才報錯）。8 MB 遠大於任何
    /// 正常書目庫（實測本 store 898 筆 ≈ 1.2 MB），小到不會毀掉 context。
    static let maxExportBytes = 8 * 1024 * 1024

    /// #18 多檔案：use 切換時重指（session-scoped）；store/index 為 computed，全部跟隨。
    private(set) var root: URL
    /// #37：index 位置取決於 registry key。與 root 同生命週期——`use` 切換時
    /// 兩者必須一起換，否則會用 A 的 index 查 B 的 store。nil＝未註冊（in-store 回落）。
    private(set) var storeKey: String?
    let configURL: URL
    /// #37：注入用——測試必須能把 index 導向假 home，否則會寫進使用者真實的
    /// `~/.akashic/index/`（`testFilesUseSwitchesUniverseCompletely` 實際踩到）。
    let environment: [String: String]

    /// `resolve_people` 歧義清單的上限（#231）。
    ///
    /// 與 `person()` 的候選上限（50）同值、同理由：**MCP 結果直灌 LLM context**，
    /// 而歧義筆數是 `O(出現次數)`，由 store 內容決定、無自然上界。verify 席用真 binary
    /// 實測：201 筆歧義未設限時產出 176 KB（約 44k tokens），單一次工具呼叫即可吃掉
    /// 整個 context。超出時回 `truncated: true` 與 `ambiguityTotal`，讓使用端知道
    /// 自己看到的不是全部——**靜默截斷會讓「沒有更多」與「沒給你更多」無法區分**。
    static let ambiguityLimit = 50
    /// `candidates` 的列數上限。**與 `ambiguityLimit` 同值但不同決定**（#236 R4）：
    /// 先前 candidates 直接借用上面那個常數，而它的 doc 講的是歧義清單——一個常數
    /// 承載兩個決定，日後為了其中一個調數字就會安靜地改到另一個。
    static let candidateLimit = 50
    /// 單筆歧義最多回幾個 person ref。同名的人數**無上界**（實測一筆歧義 60 人），
    /// 只限列數等於沒限 payload——見 `resolvePeople` 的三軸說明。
    static let refsPerAmbiguity = 20
    /// `people` 區塊最多幾筆。第三軸是「每筆多大」，由下方的 name 預算限制。
    static let peopleLimit = 60
    /// 歧義區塊的**位元組**預算（#236 R3）。
    ///
    /// 計數上限擋不住內容——`max:` 的單位是 scalar，而 `displaySafe` 逃脫後每個
    /// scalar 在 JSON 裡最多 9 bytes。實測：三軸計數上限都設了，最壞仍 125 KB。
    /// 位元組預算是唯一與內容無關的界。
    static let ambiguityByteBudget = 48 * 1024
    /// 每人最多送幾個異名。`names` 是**最弱**的區辨欄位（正規化後相同才會歧義），
    /// 而 `displaySafe` 是 8 倍膨脹器，所以壓得很低。
    ///
    /// 具名而非兩處各寫 `2`：預算估算（`personEntryBytes`）與實際輸出必須用同一個
    /// 數，否則預算會安靜地估錯——而估低正是讓位元組預算失效的那個方向。
    static let namesPerPerson = 2

    /// `candidates` 那一半的位元組預算（#236 R4 CRITICAL）。
    ///
    /// 先前它**只有列數上限、沒有位元組上限**，於是四軸都設好之後真 binary 仍吐出
    /// 281,919 bytes；而 `candidates[].id` 是 `"<citekey>:<index>"`、citekey 是原始
    /// store 內容而 `StoreKey.pattern` **沒有長度上限**——單一列實測 1,208,606 bytes。
    ///
    /// `id` 不能截斷：它是 `--apply` 要送回來的把手，截了就再也對不回去。所以改成
    /// **吃不下的整列不印**，並在 `candidateRowsDropped` 說出來——與 ambiguities 那
    /// 半同一種處置。代價是那筆候選在 MCP 這條路上套用不了（CLI 仍可），這比回一個
    /// 對不回去的 id、或回一個 1.2 MB 的 payload 誠實。
    static let candidateByteBudget = 48 * 1024

    /// 一個 JSON 值序列化後的**實際**位元組數。
    ///
    /// **不要手寫估算式。** 先前這裡是 `personEntryBytes`——一條手維護的加總；本輪
    /// 加了 `formerAffiliationEnd`／`formerAffiliationAttested`／`namesTotal` 卻沒同步
    /// 更新它，實測**低估達 5.9 倍**、48 KB 的預算被超出 15%（#236 R4 HIGH）。
    ///
    /// 估算式與被估的東西是**兩份會各自演化的規格**，而漂移是安靜的：預算看起來還在，
    /// 只是不再守住任何東西。直接量輸出的那一份就不可能漂——這是型別／結構層的解，
    /// 不是「記得同步更新」的紀律層的解。
    ///
    /// 包成陣列再量：任何 JSON 值都可序列化，多出的 2 bytes 是保守方向。
    ///
    /// **量的是 compact 序列化，實際輸出（`jsonString`）是 `.prettyPrinted`**（R17 verify DA 第 23 列，記在這裡不改：兩者的差是縮排與
    /// 分隔符，2026-09-16 實測巢狀三層的一則 `recordIssues.first` 項目每則多 85–113 bytes，20 則約 1.7 KB ＝ 48 KiB 預算的 3.5%；方向
    /// 恆為低估。三個消費端——`resolve_people` 的候選列、rejected 列、doctor 的 `first`——都吃同一個偏差，預算對它留有餘裕。要真的
    /// 「量輸出那一份」得把量測綁到與 `jsonString` 同一組 options，而巢狀深度讓 pretty 的位元組數取決於它在 payload 裡的位置——
    /// 那不是本函式能單獨回答的，所以上面那句「實際位元組數」要讀成「compact 的實際位元組數」。）
    ///
    /// #569 起量的是**逃脫之後**的位元組（與 `jsonString` 同一道 `escapingUnsafeScalars`）：ZWJ／ZWNJ 在 JSON 裡是六個位元組的
    /// `\u200C`，不是三個位元組的 UTF-8——量逃脫之前的會低估。
    static func jsonBytes(_ v: Any) -> Int {
        guard let data = try? JSONSerialization.data(withJSONObject: [v], options: []) else { return 0 }
        return UnsafeToEmitScalar.escapingUnsafeScalars(inSerializedJSON: String(decoding: data, as: UTF8.self)).utf8.count
    }

    public init(root: URL, key: String? = nil, configURL: URL? = nil,
                environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.root = root
        self.storeKey = key
        // configURL 與 environment 必須同源（#110，AppState 同款）——預設由
        // env-aware 的 AkashicHome 解析，而非寫死真實家目錄。
        self.configURL = configURL ?? AkashicHome.configURL(environment: environment)
        self.environment = environment
    }

    /// #37：index 位置取決於 registry key（`storeKey`；nil＝未註冊 → in-store 回落）。
    var store: LibraryStore { LibraryStore(root: root, key: storeKey, environment: environment) }

    // MARK: - 讀

    public func search(author: String? = nil, journal: String? = nil, tag: String? = nil,
                       type: String? = nil, yearFrom: Int? = nil, yearTo: Int? = nil,
                       library: String? = nil) throws -> String {
        let engine = try freshEngine()
        var filter = QueryFilter()
        filter.author = author
        filter.journal = journal
        filter.tag = tag
        filter.type = type
        filter.yearFrom = yearFrom
        filter.yearTo = yearTo
        filter.library = library
        let hits = try engine.find(filter)
        if hits.isEmpty { try assertEmptinessIsDeterminable("search", count: engine.quarantinedCount()) }
        return try jsonString(hits.map(summaryDict))
    }

    public func getEntry(citekey: String) throws -> String {
        try LibraryIndex(store: store).withEntry(citekey: citekey) {
            try entryPayload(citekey: citekey, lookup: $0)
        }
    }

    private func entryPayload(citekey: String, lookup: LibraryIndex.Lookup<Entry>) throws -> String {
        guard let entry = lookup.record else {
            // 「查不到」與「讀不進來」是兩件事（#294 的同一條紀律）。
            let count = lookup.quarantinedCount
            if count > 0 {
                throw ServiceError.undeterminable(
                    "citekey「\(displaySafeInvisible(citekey, max: 200))」——store 另有 "
                    + "\(count) 個檔 quarantined（可能是未遷移的舊形狀，"   // display-safe-exempt: count 是 Int
                    + "該 citekey 或許在其中）；見 akashic doctor")
            }
            throw ServiceError.notFound("citekey「\(displaySafeInvisible(citekey, max: 200))」")
        }
        var d = entryDict(entry)

        // **反向邊在這裡加，不在 `entryDict` 裡**（#260）。
        //
        // `entryDict` 的職責是「這筆 entry 身上**存了**什麼」；反向邊依
        // `entity-backlink-completeness` 是**現算不儲存**的。分在兩個函式，讓那條
        // 紀律在程式碼結構上看得見——而不是靠註解說「這幾個鍵是算出來的」。
        //
        // 兩條衍生鏈**都已存在**（`QueryEngine` 走 SQLite 的 `relations` 表），修法
        // 純粹是接線。這與該規則失敗史的原句同形：「衍生鏈完整，但只有 MCP 接上去」。
        let engine = try QueryEngine(lookup: lookup)

        // `citedBy` ＝ 封閉列舉第 2 條邊（`cites`）的反向。
        let citedBy = try engine.citedBy(entry.citekey)
        if !citedBy.isEmpty {
            d["citedBy"] = citedBy.map { displaySafe($0.citekey, max: 200) }.sorted()
        }

        // `related` 是**對稱邊**（封閉列舉第 3 條）。規則明文：「存在 entry 側是
        // **約定**、非推導」——所以只顯示本側的那一半是實作巧合，不是語意。
        // `QueryEngine.related(to:)` 的 SQL 已同時查兩個方向，直接用。
        //
        // 覆蓋 `entryDict` 寫入的單向 `related`：兩者同名而後者是完整集合，留兩個鍵
        // 會讓消費端得猜哪個才算數。
        let related = try engine.related(to: entry.citekey)
        var akashic = (d["akashic"] as? [String: Any]) ?? [:]
        if related.isEmpty {
            akashic.removeValue(forKey: "related")
        } else {
            akashic["related"] = related.map { displaySafe($0.citekey, max: 200) }.sorted()
        }
        if !akashic.isEmpty { d["akashic"] = akashic }

        return try jsonString(d)
    }

    public func relations(citekey: String, kind: String) throws -> String {
        let engine = try freshEngine()
        let result: [EntrySummary]
        switch kind {
        case "same-journal": result = try engine.sameJournal(as: citekey)
        case "same-author": result = try engine.sameAuthor(as: citekey)
        case "cites": result = try engine.cites(of: citekey)
        case "cited-by": result = try engine.citedBy(citekey)
        case "related": result = try engine.related(to: citekey)
        default:
            throw ServiceError.invalid("kind 必須是 same-journal / same-author / cites / cited-by / related")
        }
        if result.isEmpty { try assertEmptinessIsDeterminable("relations", count: engine.quarantinedCount()) }
        return try jsonString(result.map(summaryDict))
    }

    public func graph(focus: String, depth: Int, format: String) throws -> String {
        try ensureFreshIndex()
        let builder = try GraphBuilder(indexPath: store.indexURL)
        let neighborhood = try builder.neighborhood(focus: focus, depth: depth)
        // 與 `export` 同一個邊界（#171 verify 171-4）：整份圖當 tool result 回 LLM，
        // 三個 renderer 的 escape 只管各自格式的 metacharacter，不管 C0／bidi。
        switch format {
        case "mermaid": return documentSafe(GraphRenderer.mermaid(neighborhood), forLLM: true)
        case "dot": return documentSafe(GraphRenderer.dot(neighborhood), forLLM: true)
        case "graphml": return documentSafe(GraphRenderer.graphml(neighborhood), forLLM: true)
        default: throw ServiceError.invalid("format 必須是 mermaid / dot / graphml")
        }
    }

    public func export(citekeys: [String]?, format: String) throws -> String {
        let load = try store.load().withoutShadowedLegacyCopies()   // #709：同一筆記錄的 legacy 拷貝不匯出，以 entities/ 那份為準
        var entries = load.entries
        if let wanted = citekeys {
            let wantedSet = Set(wanted)
            entries = entries.filter { wantedSet.contains($0.citekey) }
            let missing = wantedSet.subtracting(entries.map(\.citekey))
            guard missing.isEmpty else {
                let safeNames = Self.listCapped(missing.sorted()) { displaySafeInvisible($0, max: 200) }   // #562：筆數也有上限
                // 與 `person()` 完全同型（#294）：**指名的 citekey 查無，而 store 另有
                // 讀不進來的檔——存在性無法判定**。先前一律擲 `notFound`，依 error kind
                // 分支的呼叫端會把「或許在 quarantine 裡」當成「確定不存在」。
                if !load.quarantined.isEmpty {
                    throw ServiceError.undeterminable(
                        "citekeys：\(safeNames)——store 另有 \(load.quarantined.count) 個檔 "   // display-safe-exempt: safeNames：names 在上方建構時已逐項 displaySafeInvisible(max: 200)；displaySafe 不冪等，再包一次會逃脫反斜線自身。count 是 Int
                        + "quarantined（可能是未遷移的舊形狀，該 citekey 或許在其中）；"
                        + "見 akashic doctor")
                }
                throw ServiceError.notFound("citekeys：\(safeNames)")   // display-safe-exempt: safeNames 已逐項 displaySafeInvisible（R32：註記要具名 binding）
            }
        }
        // 未指名 citekey（匯出全庫）而結果為空——同一條紀律的列表面。
        if citekeys == nil, entries.isEmpty { try assertEmptinessIsDeterminable("export") }
        // #165：**這是本 repo 最強的威脅模型**——匯出全文當 MCP tool result 直接進
        // LLM context。verify 席行為探針實測 `title`／`authors`／`fields` 裡的
        // raw ESC、U+202E、U+2028 **原樣通過** biblatex 層——它跳脫的是 TeX specials
        // （`{}` `\` `%` `&`），與 C0／bidi／LS-PS 是兩組**不相干的字元集**。
        // 「跳脫由 biblatex 層負責」這句話字面成立、實質全假。
        //
        // 消毒住**輸出邊界**而非 `BibExport`／`CSLExport`：同一份內容，去**檔案**
        // 時必須保真（消毒會破壞 .bib 的正確性，下游 BibTeX 引擎會壞），去**顯示**
        // 時必須消毒。CLI 的 `--output` 分支同理不消毒、stdout 分支消毒。
        //
        // **用 `documentSafe` 不用 `displaySafe`**（#171 verify 171-2）：後者跳脫
        // 反斜線（反偽造），而反斜線在 .bib 與 JSON 裡**是內容語法**——套上去會
        // 讓 `\\textit{}` 變 `\\u{005C}textit{}`、讓 JSON 的 `\\"` 變成不合法。
        //
        // **超量就拒絕，不截斷**（171-3）：截一半的文件是壞掉的文件，而 MCP 的
        // 回傳直接進 LLM context——200 MB 會炸掉任何 context。行長限制同樣拿掉：
        // `BibWriter` 一個欄位一行，abstract 是常態欄位，4000 上限會把它截成
        // 大括號不閉合的無效 .bib，且靜默。
        func safe(_ s: String, json: Bool = false) throws -> String {
            // **量消毒之後的長度**（#171 複驗 b′）：`documentSafe` 是 6 倍膨脹器
            // （實測 1 MB 全 ESC → 6 MB），量 `s` 會讓最壞情況真正進 context 的是
            // 48 MB 而不是 8 MB——「小到不會毀掉 context」在對抗性內容下不成立。
            let out = json ? documentSafeJSON(s) : documentSafe(s, forLLM: true)
            guard out.utf8.count <= Self.maxExportBytes else {
                // **指路只能指呼叫端真的有的旋鈕**（#171 複驗 b）：`akashic_export`
                // 的 schema 只有 `citekeys` 與 `format`——原本寫的 `--library`／`--tag`
                // 這裡不存在，而 MCP client 一般也跑不了 CLI。三個建議裡兩個是假的。
                throw ServiceError.invalid(
                    "匯出 \(out.utf8.count / 1024) KB 超過 MCP 上限 "   // display-safe-exempt: Int 算術
                    + "\(Self.maxExportBytes / 1024) KB（本庫 \(entries.count) 筆）"   // display-safe-exempt: Self.maxExportBytes 是 Int
                    + "——tool result 進的是 LLM context。改傳 citekeys 分批匯出"
                    + "（本工具唯一的縮小方式）；要全庫請在終端跑 "
                    + "akashic export-bib --output <path>")
            }
            return out
        }
        switch format {
        case "bib":
            // #326：APA7 完整性報告。MCP 沒有 stderr 通道（CLI 走那裡），所以報告以
            // biblatex 註解（`%`）前置——輸出仍是合法 `.bib`，而 LLM 消費端看得到缺漏。
            // 兩面**載體不同、能力相同**，屬 `mcp-cli-parity` 允許的有記錄差異
            // （同 `resolve-people` 的兩面契約差異）。
            let report = BibExport.apa7Report(entries: entries, people: load.people, venues: load.venues)
            var header = ""
            for issue in report.issues {
                header += "% [\(issue.severity.rawValue.uppercased())] "
                    + "\(displaySafe(issue.citekey, max: 200)): "
                    + "\(displaySafe(issue.message, max: 300))\n"   // display-safe-exempt: 未消毒——BibExport 的 message 只由欄位名常量組成，不是 ValidationIssue 那一族（R28 D80）
            }
            if !report.uncheckedCitekeys.isEmpty {
                header += "% note: \(report.uncheckedCitekeys.count) 筆的 entry type "   // display-safe-exempt: Int
                    + "不在 APA7 必要欄位表內，未經檢查（見 #325）\n"
            }
            if !header.isEmpty { header += "\n" }
            return try safe(header + BibExport.bibFile(entries: entries, people: load.people,
                                                       venues: load.venues))
        case "csl-json":
            return try safe(CSLExport.cslJSON(entries: entries, people: load.people, venues: load.venues), json: true)
        default: throw ServiceError.invalid("format 必須是 bib / csl-json")
        }
    }

    public func people(query: String?) throws -> String {
        // #709 R3 verify：同一筆 person 的 legacy 拷貝不列（`akashic people` 先前把同一個 key 列兩次、其中一份是舊名字）；與 index、匯出、App 同一個視圖
        var people = try store.load().withoutShadowedLegacyCopies().people
        if let q = query?.lowercased(), !q.isEmpty {
            people = people.filter { person in
                person.key.lowercased().contains(q)
                    || person.names.all.contains { $0.lowercased().contains(q) }
            }
        }
        let dicts = people.map { person -> [String: Any] in
            // #227：讀取面的 "names" 維持**聯集**（舊 names 欄位本來就是聯集）——
            // 讀取契約零變更；指定資訊的呈現面另計（非本 change 範圍）。
            var d: [String: Any] = ["key": displaySafe(person.key, max: 200),
                                    "names": person.names.all.map { displaySafe($0, max: 200) }]
            // #219：與 person() 的 personDict 同待遇——orcid/openalex 雖有寫入面
            // 格式驗證，讀取面仍一律消毒（同一 payload 進 MCP tool result 與 CLI）
            if let orcid = person.orcid { d["orcid"] = displaySafe(orcid.normalized, max: 200) }
            if let openalex = person.openalex { d["openalex"] = displaySafe(openalex, max: 200) }
            if !person.unknownFields.isEmpty {   // #31：同 entryDict，只給 key
                d["unknownFields"] = person.unknownFields.map { displaySafe($0.key, max: 200) }.sorted()
            }
            return d
        }
        if dicts.isEmpty { try assertEmptinessIsDeterminable("people") }
        return try jsonString(dicts)
    }

    public func doctor() throws -> String {
        let load = try store.load()
        var d: [String: Any] = ["library": displaySafe(root.path, max: 800)]   // #164：與同 dict 其他值對齊

        // #35（鏡射 CLI doctor 的順序；#138 verify F1）：跨記錄檢查必須在 rebuild
        // **之前**。重複 citekey / person key 時 rebuild 會撞 UNIQUE constraint——
        // consumer 拿到的是 SQLite 內部錯誤，而不是「你有兩筆同 citekey 的記錄」。
        // 診斷工具在這種狀態下正是最該說話的時候，不是最該掛掉的時候。
        // #709 起同一筆記錄的 legacy 拷貝不再讓重建失敗、它造成的重複降為 warning，doctor 照常重建（與 CLI 同）。
        // severity 逐條攜帶（#138 verify F3）：✗/⚠ 之別在 CLI 面有、MCP 面就不能丟。
        // #263：健康事實的**單一來源**是 `StoreHealth`——App 的健康總覽讀同一個型別。
        // 先前 App 完全不呼叫本函式、六個數字自己算，那是第三條獨立實作路徑（會分岔），
        // 而非 doctor 的子集（只會少）。
        //
        // rebuild 與其後的統計**仍是本函式的職責**——`doctor()` 不是唯讀的，那正是
        // App 不能直接呼叫它的原因（每次刷新都重建 index 不可接受）。
        let health = store.health(from: load)
        let cross = health.crossRecordIssues
        let fatalCross = health.fatalCrossRecordIssues
        if !cross.isEmpty {
            d["crossRecordIssues"] = [
                "count": cross.count,
                "first": cross.prefix(20).map {
                    ["severity": $0.severity == .error ? "error" : "warning",
                     "message": displaySafeClipOnly($0.message, max: 300)]   // display-safe-exempt: $0.message：已消毒（crossRecordIssues 在生產端 displaySafeInvisible，R27 D75／R28 D80），只截——R27 verify 第 2／4 列
                },
            ] as [String: Any]
        }
        // #416：per-entry 驗證。先前這一族只有 CLI 的 `validate` 看得到——`doctor()`
        // 與 App 面各 0，而落差裡有一條是 **error** 級（citekey 不符 pattern）。
        // 邏輯單一路徑在 `StoreHealth`；此處只渲染（同 `sources` 的既有形狀）。
        // 截斷 20 則與 `crossRecordIssues` 同——MCP 輸出進 LLM context，呼叫端無法
        // 在收到後丟棄已付的代價（#236 的既有威脅模型）。`count` 送分母讓消費端
        // 判斷得出「我看到的是不是全部」。
        let perRec = health.perRecordIssues
        if !perRec.isEmpty {
            var first: [[String: Any]] = []
            var firstBytes = 0, firstCapped = false
            for o in perRec.prefix(20) {
                let item: [String: Any] = ["severity": o.issue.severity == .error ? "error" : "warning",
                                           "kind": o.kind,
                                           "key": displaySafe(o.owner, max: 200),
                                           "message": displaySafeClipOnly(o.issue.message, max: 1_000)]   // display-safe-exempt: o.issue.message：訊息在 validate 裡已逐項消毒，只截（R16／R17）
                let cost = Self.jsonBytes(item)
                if !first.isEmpty, firstBytes + cost > Self.candidateByteBudget { firstCapped = true; break }
                firstBytes += cost
                first.append(item)
            }
            d["recordIssues"] = [
                // `count`／`errors` 數的是**訊息則數**（概括句也是一則）：有記錄被截時它們也是下限——每筆記錄至多 20 則進來、其餘一句概括
                // （R20，D59；R19 verify logic 第 7 列：R19 寫「count 本身完整」，而被截掉的正是 error 級訊息）。
                "count": perRec.count,
                "errors": perRec.filter { $0.issue.severity == .error }.count,
                // 名冊要與 `StoreHealth` 的家族存取子一一對應（R20；R19 verify DA 第 12 列：doctor 少了這兩族、App 少了後者，而反射守衛
                // 只看 stored property、對 computed 的家族從來沒生效——`StoreHealthSurfaceTests.testEveryFamilyAccessorIsConsumedByDoctorAndTheApp` 改掃源碼）
                "deadVerdicts": health.deadVerdicts.count,   // display-safe-exempt: Int
                "contradictoryVerdicts": health.contradictoryVerdicts.count,   // display-safe-exempt: Int
                // #554 D64：同一記錄對同一配對 ≥2 筆判定——rename 自 D62 起原樣帶到新鍵、下一次合併收成一筆，中間沒有面看得見（R22 verify 第 14 列）
                "duplicateVerdictRecords": health.duplicateVerdictRecords.count,   // display-safe-exempt: Int
                // #582：D64 的非判定鏡像——同一記錄裡 ≥2 筆 canonical 相等的非判定 reference
                "duplicateReferences": health.duplicateReferences.count,   // display-safe-exempt: Int
                // #453：本機缺承重存檔的計數——per-record 逐條在 `first`（截 20），計數讓呼叫端分得出
                // 「整批」（其他 clone 上 sources/ 沒同步）與「零星」（一筆捏造）。
                "danglingSources": health.danglingSources.count,
                // #499：venue 的記錄檔逼近讀取上限（#645 起量位元組）——計數讓呼叫端不必掃 first 就看見有哪本刊在長。
                "venueVerdictBudgetWarnings": health.venueVerdictBudgetWarnings.count,
                // #645：person／organization 的同一族（未決記錄不退役，#619／#643）
                "holderVerdictBudgetWarnings": health.holderVerdictBudgetWarnings.count,   // display-safe-exempt: Int
                // #450：拆分後錨失效的兩種 warning——孤兒 verdict（owner 是持有者）與各段全不在的拆分記錄
                // （owner 是 work）。計數分開：前者要人去重新消歧，後者只是提醒記錄留著供 un-split。
                "orphanedSplitVerdicts": health.orphanedSplitVerdicts.count,
                "staleSplitRecords": health.staleSplitRecords.count,   // display-safe-exempt: Int
                "contradictedRemovalRecords": health.contradictedRemovalRecords.count,
                "staleReplacementRecords": health.staleReplacementRecords.count,   // display-safe-exempt: Int（#742 D8）
                "unmergeableDivergences": health.unmergeableDivergences.count,   // display-safe-exempt: Int（#555 R2 D90：第 24 列的觸發條件）
                // #554 配對唯一性的兩半（D28／D36）——計數讓呼叫端不必掃 first（截 20）就看見（R14 verify regression 第 22 列）
                "duplicateVenueEdges": health.duplicateVenueEdges.count,   // display-safe-exempt: Int
                "confirmedLiteralAmbiguities": health.confirmedLiteralAmbiguities.count,   // display-safe-exempt: Int
                // **家族計數是下限**（R18 D54；R17 verify Codex 第 2 列：R17 在這裡寫「各族計數永遠完整」，而 `StoreHealth` 的 doc 說
                // 被截的記錄上家族計數 ＝ min(受影響數, 20)——同一個 diff 裡的兩份描述）：每筆記錄至多 `Entry.perRecordWarningCap` 則進家族，
                // `cappedRecords` 說有幾筆記錄被截（以記錄計，R19 D56）；CLI `validate` 不加面級截斷但同受 per-record 上限（R24 D66）。
                // `count`／`errors` 是訊息則數，被截時同樣是下限（D59）。
                "cappedRecords": health.cappedRecords.count,   // display-safe-exempt: Int
                "first": first,
                // **`first` 受位元組預算約束**（R17；R16 verify regression 第 8 列：R16 把單則上限 300 → 1,000 只為了「只截不逃」，卻把這個
                // 沒有位元組預算的 block 放大 3.3×——逃脫後一個 scalar 是 8 個字元，20 則最壞 160 KB；`resolve_people` 的候選列早就受
                // `candidateByteBudget` 管，這裡是同一個威脅模型）。截掉時揭露；這一層的截斷**不影響** `count`（它數的是進 `first` 之前的訊息則數），但 per-record 上限那一層仍讓 `count`／`errors`／各族都是下限（見上，D59）。
                "firstCappedByBudget": firstCapped,   // display-safe-exempt: Bool
            ] as [String: Any]
        }
        // #107：佈局殘留（報告不動手刪）。與 CLI 同：排在 fatal 早退之前——
        // 重複 citekey 的 store 正是最需要看清全貌的時候。
        let residue = health.layoutResidue
        if !residue.isEmpty {
            d["layoutResidue"] = residue.map { displaySafe($0, max: 300) }
        }
        // #224：blob ↔ index 一致性（audit 邏輯單一路徑在 SourceStore；此處只渲染）。
        // 四類皆空才不出現——沉默即健康；有事必須說（audit sidecar 的腐爛全靠這裡可見）。
        // audit 自身失敗不得吞掉整份報告（d 到最後才序列化——中途 throw 連已算好的
        // crossRecordIssues 都會消失，MCP 面比 CLI 面更慘；verify reg F1 實測）。
        if let srcAudit = health.sourcesAudit {
            if !srcAudit.isEmpty {
                var src: [String: Any] = [
                    "orphanBlobs": srcAudit.orphanBlobs,          // digest 形（StoreKey 同級安全字元）
                    "danglingIndexEntries": srcAudit.danglingEntries,
                    "malformedIndexLines": srcAudit.malformedLines,
                    "unreadableShards": srcAudit.unreadableShards.map { displaySafe($0, max: 120) },
                ]
                // #703 R1：中斷的存檔留下的暫存檔（只報不刪；同一時間正在進行的存檔也長這樣）。每則路徑＋大小；至多 20 則、總數另給。
                // R2 verify 第 28 則：LLM 呼叫端最可能照「stray」去刪，撞上另一個終端機裡正在進行的複製——每則附 `ageSeconds`（最後修改到現在；
                // 讀不到或在未來超過容忍是 null）與 `possiblyInProgress`（一小時內還在動，或時間不可信——b29 V5：疑問往「不要刪」的方向），
                // 讀的人分得出「一秒前還在寫」與「三天前被殺掉」
                if !srcAudit.strayTemporaryFiles.isEmpty {
                    src["strayTemporaryFiles"] = srcAudit.strayTemporaryFiles.prefix(Entry.perRecordWarningCap).map {
                        ["path": displaySafe($0.path, max: 200), "bytes": $0.bytes,   // display-safe-exempt: bytes 是 Int
                         "ageSeconds": $0.ageSeconds().map { $0 as Any } ?? NSNull(),   // display-safe-exempt: Int 或 null
                         "possiblyInProgress": $0.possiblyInProgress()] as [String: Any]   // display-safe-exempt: Bool
                    }
                    src["strayTemporaryFilesTotal"] = srcAudit.strayTemporaryFiles.count   // display-safe-exempt: Int
                }
                // #703 R2 verify 第 5、6、15 則：位址上不是普通檔、或普通檔大小與 index 不同（只報不刪）。至多 20 則、總數另給
                if !srcAudit.occupantProblems.isEmpty {
                    src["occupantProblems"] = srcAudit.occupantProblems.prefix(Entry.perRecordWarningCap).map { p -> [String: Any] in
                        var item: [String: Any] = ["path": p.path]   // display-safe-exempt: 只含 hex
                        switch p.kind {
                        case .notRegularFile(let kind):
                            item["kind"] = "notRegularFile"
                            item["occupant"] = kind   // display-safe-exempt: SourceOccupant 的三個固定字串
                        case .sizeMismatch(let stored, let indexed):
                            item["kind"] = "sizeMismatch"
                            item["storedBytes"] = stored   // display-safe-exempt: Int
                            item["indexedBytes"] = indexed   // display-safe-exempt: Int
                        }
                        return item
                    }
                    src["occupantProblemsTotal"] = srcAudit.occupantProblems.count   // display-safe-exempt: Int
                }
                d["sources"] = src
            }
        }
        if let auditError = health.sourcesAuditError {
            d["sourcesAuditError"] = displaySafeClipOnly(auditError, max: 512)   // display-safe-exempt: 已消毒（StoreHealth 以 displaySafeError 產出，CLI 上限 2,400），MCP payload 再截 512（R31；R30 verify 第 16／17／21／30 列：三面共用的 producer 只有這一格沒再截）
        }
        // #76：divergence 計數無條件給（0 也是資訊）；同樣在 fatal 早退之前。
        d["divergences"] = health.divergenceCount
        if !health.quarantined.isEmpty {
            // R11（R10-verify M19）：reason 含 Yams 展開的逐字檔案內容且不截斷——
            // MCP 情境下是直接灌進 LLM context 的無上限未信任字串。
            d["quarantined"] = health.quarantined.map {
                ["file": displaySafeInvisible($0.file, max: 300), "reason": displaySafeClipOnly($0.reason, max: 512)]   // display-safe-exempt: $0.reason：reason 已消毒（QuarantinedFile 生產端，R27 D75／R28 D80），只截；file 是原始檔名——R27 verify 第 3 列
            }
        }
        // #23 tolerant-preserve：較新 schema 的檔案可用但應提示升級
        if !health.unknownFieldFiles.isEmpty {
            d["unknownFieldFiles"] = health.unknownFieldFiles.map { displaySafeInvisible($0, max: 200) }
        }
        // 由記錄**內容**算出來的讀數取 entities/ 那份（#709 R2 verify）——與 CLI doctor 同一個視圖、同一組函式；
        // 先前這裡的普查讀數吃完整的 load，`people: 25` 與 `noAuthorizedName.people: 50` 出現在同一份 payload。
        let census = load.withoutShadowedLegacyCopies()
        guard fatalCross.isEmpty else {
            d["entries"] = census.entries.count
            d["indexRebuilt"] = false
            d["note"] = "index 未重建——先修好 crossRecordIssues 內 severity=error 的重複"
            return try jsonString(d)
        }

        let index = LibraryIndex(store: store)
        let stats = try index.rebuild()
        d["indexRebuilt"] = true
        let blockers = index.incrementalBlockers()   // #893：與 CLI doctor 同一個檢查
        d["incrementalIndex"] = ["available": blockers.isEmpty,
                                 "reasons": blockers.map(\.description)] as [String: Any]
        d["entries"] = stats.entries
        d["people"] = stats.people
        d["relations"] = stats.relations
        d["unresolvedAuthorLiterals"] = health.unresolvedAuthorLiterals
        d["orphaned"] = health.orphanedCitekeys.map { displaySafe($0, max: 200) }
        // #609：主連結仍在、至少一個附加來源已在 Zotero 端刪除的 entry——與 `orphaned` 不相交（整筆 orphan 的已刪除附加來源由脫鉤一併處理）。
        // 先前除了 get_entry 與當次匯入報告沒有任何地方看得到；處置在 App 裁決台（拿掉已刪除的附加來源）
        d["orphanedAdditionalSources"] = health.orphanedAdditionalSourceCitekeys.map { displaySafe($0, max: 200) }
        // #146：digest 形式的 source 殘留。**這一項是本檔案自己那條規矩的直接
        // 應用**——「CLI doctor 的普查面 MCP 也要有，同一個 store 不得從兩個
        // consumer 看到不同的事實」（#138 verify F3，見下方註解）。第一版只加了
        // CLI 側，席位實測 MCP 的 doctor 回傳裡完全沒有 digest 相關項，而同一份
        // store 的 CLI doctor 報 22。
        d["digestSources"] = ProvenanceMigration.residualDigestSources(load: census)
            .map { "\(displaySafe($0.record, max: 200)).\(displaySafe($0.field, max: 120))" }
            .sorted()
        // #81 / #82 / #67（#138 verify F3）：CLI doctor 的普查面 MCP 也要有——
        // 「同一個 store 不得從兩個 consumer 看到不同的事實」是本 change 的主旨。
        let nameGaps = census.recordsWithoutAuthorizedName()
        d["noAuthorizedName"] = [
            "people": nameGaps.people.count,
            "organizations": nameGaps.organizations.count,
            "firstPeople": nameGaps.people.prefix(10).map { displaySafe($0, max: 120) },
        ] as [String: Any]
        d["authorizedOnlyByCitationForm"] = census.recordsAuthorizedOnlyByCitationForm().count
        let deceasedOpen = census.recordsDeceasedWithOpenAffiliation()
        if !deceasedOpen.isEmpty {
            // 與 CLI 同：待人處理的工作清單，列全部不截斷
            d["deceasedWithOpenAffiliation"] = deceasedOpen.map { displaySafe($0, max: 120) }
        }
        return try jsonString(d)
    }

    /// #581：`akashic_doctor` 帶 `owner` 時——**單筆記錄的完整 per-record 明細**。
    ///
    /// 不帶 owner 時，組合式六族在產生訊息那一步就每筆記錄至多 `Entry.perRecordWarningCap` 則、其餘一句概括，被截的那幾則在三個面都
    /// 沒有出口（只能讀 YAML）。這裡對**一筆**記錄不套那一層（`PerRecordListing.full`）：上限存在的理由是對整份未信任 store 求值的界限，
    /// 呼叫端指名一筆之後，輸出上界就是那一筆自己的組合數。組內與整筆的逐對求值上限照舊（CPU 的界限，不是列出的界限）。
    ///
    /// **面的呈現上限仍在**：輸出進 LLM context、呼叫端無法在收到後丟棄已付的代價（#236 的威脅模型），所以逐則受
    /// `candidateByteBudget` 約束——與不帶 owner 時的 `recordIssues.first` 同一個預算、同一個單則截斷；截掉時 `truncated` 為 true、
    /// `total` 是完整則數。要一則不漏看：CLI `validate --owner`（不截、不受位元組預算）。
    ///
    /// 與 `doctor()` 不同：**唯讀**——不重建 index、不算跨記錄檢查與 quarantine（它們不屬於任何一筆記錄）。
    /// 單筆明細裡的一則訊息：截到 1,000 字元，並說出有沒有截。單則被截也要讓 `truncated` 為 true（#581 C2b verify，Codex）——
    /// 先前只有整則被位元組預算省略時才設，一則被截短的訊息讓呼叫端以為拿到了全部。今天各族的訊息在產生端就已截過
    /// （實測 268／368 字元），這一格是守未來的訊息。
    static func detailMessage(_ raw: String) -> (message: String, clipped: Bool) {
        let message = displaySafeClipOnly(raw, max: 1_000)   // display-safe-exempt: 訊息在 validate 裡已逐項消毒，只截（與 doctor 的 first 同一個上限）
        return (message, message != raw)
    }

    public func recordIssueDetail(owner rawOwner: String) throws -> String {
        let address = try RecordAddress.parse(rawOwner)
        let load = try store.load()
        let issues = try store.perRecordIssues(from: load, owner: address)
        var listed: [[String: Any]] = []
        var listedBytes = 0, truncated = false
        for o in issues {
            let (message, clipped) = Self.detailMessage(o.issue.message)
            if clipped { truncated = true }
            let item: [String: Any] = ["severity": o.issue.severity == .error ? "error" : "warning",
                                       "message": message]
            let cost = Self.jsonBytes(item)
            if !listed.isEmpty, listedBytes + cost > Self.candidateByteBudget { truncated = true; break }
            listedBytes += cost
            listed.append(item)
        }
        return try jsonString([
            "library": displaySafe(root.path, max: 800),
            "owner": ["kind": address.kind.rawValue, "key": displaySafe(address.key, max: 200)] as [String: Any],
            // `listing` 說這份明細是哪一種：`full`＝不套每筆記錄的列出上限（#581）。
            "listing": "full",
            "total": issues.count,
            "errors": issues.filter { $0.issue.severity == .error }.count,
            "issues": listed,
            "truncated": truncated,
            "scope": "只含這一筆記錄的 per-record 問題：不套每筆 \(Entry.perRecordWarningCap) 則的列出上限（組合式六族）；近重複的逐對求值上限照舊，觸頂時訊息自己會說。"
                + "跨記錄檢查、quarantine、index 統計不在範圍內、index 不重建——看全部用不帶 owner 的 akashic_doctor；一則不漏看用 CLI validate --owner。",
        ])
    }

    /// #76：divergence 的 list-only 投影——「載入了幾筆、各是什麼」是可觀察性
    /// （#71 第 7 條自身的要求），與 doctor 計數同層。**不做**過濾與圖形化
    /// （那才是 #71 的「範圍外：歧異查詢或圖形化」）。
    public func listDivergences() throws -> String {
        let load = try store.load()
        return try jsonString([
            "count": load.divergences.count,
            "divergences": load.divergences
                .sorted { $0.id.uuidString < $1.id.uuidString }
                .map { d in
                    [
                        "id": d.id.uuidString,
                        "question": displaySafe(d.question, max: 400),
                        "candidates": d.candidates.map {
                            ["key": displaySafe($0.key, max: 200), "shape": $0.shape.rawValue]   // display-safe-exempt: shape 是 EntityKind 的 enum rawValue，值域封閉
                        },
                        "hasJudgement": d.judgement != nil,
                    ] as [String: Any]
                },
        ])
    }

    // MARK: - 寫（衍生層 only）

    /// #18 多檔案：registry 檢視與 session 內切換（互不相通——切換即整個 universe 換掉）。
    /// use 不寫 config（server 是讀者；持久預設由 CLI file use 管）。
    /// 存一份 source 的位元組（#264）。
    ///
    /// `SourceStore.storeSource` 的寫入面防護在 #224 就完成了（換行守衛、O_APPEND、
    /// index 過閘、腐壞拒寫），但**全樹零 production 呼叫端**——「存一份 source」這個
    /// 能力先前只有寫 Swift 的人做得到。與 #206 對匯入面的判準同形：能不能做，不該
    /// 取決於使用者會不會寫 script。
    ///
    /// ## D1：收檔案路徑，不收 stdin、不收 base64
    ///
    /// MCP 面沒有 stdin，所以 stdin 會讓兩面分岔成不同輸入形狀；base64 把二進位塞進
    /// JSON 會膨脹 4/3 倍且整份進 LLM context（`export` 的既有威脅模型，#165）。
    /// 檔案路徑兩面都成立，也與 `akashic_files` 的既有形狀一致。
    ///
    /// ## D2：`retrieved` 必填，入口不填 `now()`
    ///
    /// 它的語意是「呼叫端**何時取得**這份內容」，不是「何時存進來」。自動填會讓
    /// 「三個月前抓的檔案今天才入庫」給出錯誤答案。
    ///
    /// ## D3：`exclusionVerified` 只回報，不重複判斷
    ///
    /// `SourceStore` 已在寫入前用 git 自身的忽略判定確認、未生效即拒寫
    /// （`replace-endnote-and-zotero`：「不得為了任何便利放寬它」）。入口自己再判一次
    /// 會製造兩處會分岔的判斷，而這道閘是**承重**的。
    /// `store_source` 的必填欄位——只看參數；CLI 的 `validate()` 呼叫同一個函式（#654）。讀檔是執行期的事，不在這裡。
    public static func checkStoreSourceArguments(mediaType: String, retrieved: String,
                                                 origin: String, acquisition: String) throws {
        // 必填欄位**具名**拒絕——「參數不足」不告訴呼叫端該補哪個。
        for (label, value) in [("mediaType", mediaType), ("retrieved", retrieved),
                               ("origin", origin), ("acquisition", acquisition)] {
            guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw ServiceError.invalid("\(label) 不可為空")   // display-safe-exempt: label 是編譯期字面
            }
        }
    }

    public func storeSource(path: String, mediaType: String, retrieved: String,
                            origin: String, acquisition: String,
                            note: String? = nil) throws -> String {
        try storeSource(path: path, mediaType: mediaType, retrieved: retrieved, origin: origin,
                        acquisition: acquisition, note: note, limit: LibraryStore.maxSourceBytes)
    }

    /// `limit`（#703）是大小上限的測試接縫；對外的入口一律是唯一一份常數 `LibraryStore.maxSourceBytes`（256 MiB）。
    ///
    /// ## D4（#703）：逐塊，不整份讀進記憶體；超過上限整個拒絕
    ///
    /// 以 descriptor 開檔（`O_NONBLOCK`：FIFO 不會讓開檔卡住）、`fstat` 確認是普通檔；0 byte 與超過上限在讀任何一個位元組之前拒絕，
    /// 訊息說出**哪一個檔**、多大、上限多少。內容由 `SourceStore.storeSource(contentsOf:)` 逐塊算 digest、逐塊複製，每塊讀完即釋放
    /// （#703 R1：記憶體不隨檔案大小成長——`SourceIntakeMemoryCLITests` 以真 binary 的尖峰 RSS 釘住）。
    /// 單檔的呼叫就是一整批，所以「略過並具名」在這一面是整個呼叫拒絕、零寫入、不截斷。
    func storeSource(path: String, mediaType: String, retrieved: String, origin: String, acquisition: String,
                     note: String? = nil, limit: Int) throws -> String {
        try Self.checkStoreSourceArguments(mediaType: mediaType, retrieved: retrieved,
                                           origin: origin, acquisition: acquisition)
        let fd = Darwin.open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else {
            throw ServiceError.invalid("讀不到 \(displaySafeInvisible(path, max: 800))")
        }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var st = stat()
        guard fstat(fd, &st) == 0, st.st_mode & S_IFMT == S_IFREG else {
            throw ServiceError.invalid("讀不到 \(displaySafeInvisible(path, max: 800))——不是普通檔（目錄、FIFO 之類不是一份內容）")
        }
        // #546：真正的閘在 `SourceStore.storeSource`（所有呼叫端都經過它）；這裡只是讓訊息說出**哪一個**檔——
        // 批次存檔時「0 byte」而不點名是查不下去的（#546 R1 verify）。#703 的上限同一個理由。
        if st.st_size == 0 { throw Self.emptySourceFile(path) }
        if st.st_size > limit { throw Self.oversizedSourceFile(path, bytes: Int(st.st_size), limit: limit) }
        // SourceStore 擲出的錯（index 腐壞、排除未驗證）**原樣往上傳**，不吞——那些是
        // 承重的 fail-closed 判斷，包裝過會弄丟指路訊息。
        let receipt: LibraryStore.SourceReceipt
        switch try store.storeSource(
            contentsOf: handle, provenance: LibraryStore.SourceProvenance(
                mediaType: mediaType, retrieved: retrieved, origin: origin,
                acquisition: acquisition, note: note), limit: limit) {
        case .stored(let r): receipt = r
        case .refused(.empty): throw Self.emptySourceFile(path)
        case .refused(.tooLarge(let bytes)): throw Self.oversizedSourceFile(path, bytes: bytes, limit: limit)
        case .refused(.changed):
            throw ServiceError.invalid("「\(displaySafeInvisible(path, max: 800))」在讀取期間內容變了（算 digest 與複製兩遍讀到的不同）——沒有存；檔案不再變動之後重跑")
        }

        var d: [String: Any] = [
            "digest": receipt.digest,                       // display-safe-exempt: SHA-256 十六進位，由本 binary 計算
            "exclusionVerified": receipt.exclusionVerified,  // display-safe-exempt: Bool
            "indexEntryCreated": receipt.indexEntryCreated,  // display-safe-exempt: Bool
            // #703 R2 verify 第 4、6 則：位元組是這一次才存的（true）還是早就在（false，位址上已有大小相同的一份）——與 `indexEntryCreated`
            // 是兩件事（index 有條目而 blob 被清過時，這一次存了位元組、卻不新增條目）
            "bytesWritten": receipt.bytesWritten,  // display-safe-exempt: Bool
        ]
        // **冪等早退時交來卻沒被寫入的敘述必須可見**（`lossless-intake`「丟棄必須可見」）。
        // 回的是**呼叫端這次交來**的內容，不是既有條目的——後者無法讓呼叫端分辨
        // 「早已記過」與「你這份敘述沒被寫入」。
        if let discarded = receipt.discardedProvenance {
            var dp: [String: Any] = [
                "mediaType": displaySafe(discarded.mediaType, max: 200),
                "retrieved": displaySafe(discarded.retrieved, max: 200),
                "origin": displaySafe(discarded.origin, max: 800),
                "acquisition": displaySafe(discarded.acquisition, max: 800),
            ]
            if let n = discarded.note { dp["note"] = displaySafe(n, max: 800) }
            d["discardedProvenance"] = dp
        }
        return try jsonString(d)
    }

    /// 0 byte 的檔（#546）：說出是哪一個檔。
    private static func emptySourceFile(_ path: String) -> ServiceError {
        ServiceError.invalid("「\(displaySafeInvisible(path, max: 800))」是 0 byte——空內容的 digest 對所有空輸入都相同，不指認任何一份存檔。"
            + "這通常是一次失敗的抓取留下的空檔；重新取得內容再存")
    }

    /// 超過 `sources/` 單份上限的檔（#703）：說出是哪一個檔、多大、上限多少。不截斷、不存。
    private static func oversizedSourceFile(_ path: String, bytes: Int, limit: Int) -> ServiceError {
        ServiceError.invalid("「\(displaySafeInvisible(path, max: 800))」有 \(bytes) bytes，超過 sources/ 的單份上限 "   // display-safe-exempt: bytes 是 Int
            + "\(LibraryStore.sourceCapDescription(limit))——不截斷、不存（#703）")   // display-safe-exempt: LibraryStore.sourceCapDescription 只回數字與固定字，limit 是 Int
    }

    public func files(action: String, key: String?) throws -> String {
        switch action {
        case "list":
            let config = try AkashicConfig.read(from: configURL)
            let list = config.files.keys.sorted().map { k -> [String: Any] in
                ["key": k,   // display-safe-exempt: registry key 受 StoreKey.isValid 雙重把關（AkashicConfig decode + FileCommands）
                 "path": displaySafe(config.files[k]!, max: 800),
                 "current": k == config.current]
            }
            // #171 複驗 (e)：**同一個函式的 `use` 分支已經包了** `displaySafe(root.path)`，
            // 同一個 dict 裡的 `path` 也包了——只有這兩個沒有。config.yaml 的 path
            // **值**是自由字串，只有 **key** 過 `StoreKey.isValid`（AkashicConfig:86），
            // 值只過 `cleanValue`（剝引號／inline comment，不碰控制字元）。
            var out: [String: Any] = ["files": list,
                                      "active_root": displaySafe(root.path, max: 800)]
            if let legacy = config.library { out["legacy_library"] = displaySafe(legacy, max: 800) }
            return try jsonString(out)
        case "use":
            guard let key, !key.isEmpty else {
                throw ServiceError.invalid("use 需要 key")
            }
            let config = try AkashicConfig.read(from: configURL)
            guard let path = config.files[key] else {
                let known = config.files.keys.sorted().joined(separator: ", ")
                throw ServiceError.notFound("檔案 key「\(displaySafeInvisible(key, max: 200))」（已註冊：\(known.isEmpty ? "無" : displaySafeInvisible(known, max: 400))）")
            }
            let newRoot = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
            guard LibraryStore.isLibraryRoot(newRoot) else {
                throw ServiceError.invalid("「\(displaySafeInvisible(path, max: 300))」不是 Akashic library（缺 entries/ 目錄）")
            }
            root = newRoot
            storeKey = key          // #37：index 必須跟著切，否則用舊 store 的 index 查新 store
            return try jsonString(["active_root": displaySafe(root.path, max: 800),
                                   "key": key] as [String: Any])   // display-safe-exempt: key 受 StoreKey 約束
        default:
            throw ServiceError.invalid("未知 action「\(displaySafeInvisible(action, max: 120))」（list / use）")
        }
    }

    /// `person` 的參數檢查（空白拒絕、key 與 name 互斥、兩者至少其一）——只看參數，回傳 trim 過的值、恰一個非 nil。
    /// CLI 的 `validate()` 呼叫同一個函式（#654）。
    public static func personLookupArguments(key rawKey: String?, name rawName: String?) throws -> (key: String?, name: String?) {
        let key = rawKey?.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = rawName?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let key, key.isEmpty { throw ServiceError.invalid("key 不可為空白") }
        if let name, name.isEmpty { throw ServiceError.invalid("name 不可為空白") }
        if key != nil && name != nil {
            throw ServiceError.invalid("key 與 name 互斥——擇一使用")
        }
        if key == nil && name == nil {
            throw ServiceError.invalid("person 需要 key 或 name 至少其一")
        }
        return (key, name)
    }

    /// #14 人物檢索：person 聚合視圖。key 直查；模糊名回候選（絕不自動選）。
    /// key 與 name 互斥（同給擲錯）；空白輸入拒絕；候選上限 50。
    public func person(key rawKey: String?, name rawName: String?, library: String?) throws -> String {
        let (key, name) = try Self.personLookupArguments(key: rawKey, name: rawName)
        func personPayload(key: String, lookup: LibraryIndex.Lookup<Person>) throws -> String {
            let record = lookup.record
            let engine = try QueryEngine(lookup: lookup)
            // 存在性判準用全集（scoped 過濾不可誤報 notFound——person 可能只是不在該 library）
            let allPubs = try engine.personPublications(key: key, library: nil)
            guard record != nil || !allPubs.isEmpty else {
                // #227 verify R-4／R2 C6：「查不到」與「讀不進來」是兩件事（entity-
                // backlink-completeness 執行細節 4）。store 有 quarantined 檔時，
                // 存在性**無法判定**——擲 undeterminable（不是 notFound），錯誤類型
                // 與「無法判定」前綴讓機器與人都不會把未知當成否。
                let count = lookup.quarantinedCount
                if count > 0 {
                    throw ServiceError.undeterminable(
                        "person「\(displaySafeInvisible(key, max: 200))」——store 另有 "
                        + "\(count) 個檔 quarantined（可能是未遷移的舊形狀，"   // display-safe-exempt: count 是隔離檔數量（Int）
                        + "該 key 或許在其中）；見 akashic doctor / migrate-person-identity")
                }
                throw ServiceError.notFound("person「\(displaySafeInvisible(key, max: 200))」")
            }
            let pubs = library == nil ? allPubs
                : try engine.personPublications(key: key, library: library)
            let co = try engine.coAuthors(of: key, library: library)
            // #171 複驗 (g)：`record == nil` 但 `allPubs` 非空時（key 只出現在 entry 的
            // `.key(...)` 參照、沒有 person 記錄），呼叫端的字串原樣回吐——而同一個
            // 回應的 `publications[].authors` 裡那同一份字串是包了的。
            var personDict: [String: Any] = ["key": displaySafe(key, max: 200)]
            if let record {
                personDict["names"] = record.names.all.map { displaySafe($0, max: 200) }
        if !record.unknownFields.isEmpty {   // #31
                    personDict["unknownFields"] =
                        record.unknownFields.map { displaySafe($0.key, max: 200) }.sorted()
                }
                if let orcid = record.orcid { personDict["orcid"] = displaySafe(orcid.normalized, max: 200) }
                // **隸屬必須看得到**（#218 verify HIGH）。`profile.affiliations` 是
                // `entity-backlink-completeness` 封閉列舉的第 7 條，而且是**存在 person
                // 自己身上**的邊——連反向現算都不需要。先前這個聚合面沒有它，於是那條
                // 規則被它自己舉為範例的命令當天違反，README 的「隸屬哪裡」也沒有入口。
                //
                // `.key` 與 `.literal` **分開兩個欄位**，不折成一欄：未歸戶不得冒充
                // identity（同 `EntityRef` 的立場）。歸戶與否由 `OrgRef` 的 case 表達，
                // 不另設旗標——兩個欄位可以互相矛盾，一個 sum type 不會。（先前這裡引用
                // `RelationalExport` 的「缺席即資訊」；#596 起那句對扁平的匯出表已不成立。）
                //
                // **`DateRange` 有四個欄位，四個都要帶**（#218 R2 verify HIGH，四個 lens
                // 獨立命中）。第一版只搬 `start`／`end`，於是：
                //
                //   start:2003, end:nil, ended:false（在職）      → {start:"2003"}
                //   start:2003, end:nil, ended:true （已離職）    → **逐位元組相同**
                //   attested:[2019,2021]（僅觀測點）              → {} 與「無時間資訊」同形
                //
                // `endedUnknown` 的 doc 指名的正是這個失效：「43 位退休 PI 只有『已退休』
                // 的事實、沒有年份——`end: nil` 的既有語意（進行中）會把整批算成現職」。
                // 而 `RelationalExport` 有輸出它（`ended_unknown` 欄、`affiliation_status
                // = retired`），所以漏掉等於讓兩個衍生面對同一筆記錄互相矛盾。
                //
                // **缺席看得出來，冒充看不出來** ——R1 的缺口是可見的，這一版若照舊
                // 就是對真人的假陳述，而且同時出現在 CLI 與直達 LLM 的 MCP 回應裡。
                //
                // 順序用 `inSerializationOrder` 而非 `sorted`：後者是**相等性比較器**，
                // `Temporal.swift:158` 逐字寫著「**不要拿它當序列化順序**（#69）」——
                // 它在無日期段上完全由 `value` 決勝（#69 的實例：主名被推到英文名之後）。
                let affs = record.profile.affiliations.inSerializationOrder.map { seg -> [String: Any] in
                    var d: [String: Any] = [:]
                    switch seg.value {
                    case .key(let k):     d["organization_key"] = displaySafe(k, max: 200)
                    case .literal(let s): d["literal"] = displaySafe(s, max: 200)
                    }
                    if let st = seg.range.start { d["start"] = displaySafe(st, max: 40) }
                    if let en = seg.range.end { d["end"] = displaySafe(en, max: 40) }
                    if seg.range.endedUnknown { d["ended"] = true }   // display-safe-exempt: Bool
                    if !seg.range.attested.isEmpty {
                        d["attested"] = seg.range.attested.map { displaySafe($0, max: 40) }
                    }
                    return d
                }
                // **空集合也要出現**（規則執行細節 4，同一輪剛把 co_authors 的省略判為 bug）：
                // 缺席時分辨不出「這個人沒有隸屬記錄」與「這個欄位掉了」。
                personDict["affiliations"] = affs
                // **verdict 是掛在這筆記錄上的邊（第 13 條）——檢視就要看得到**（#270）。
                // resolver 沉底段按建構只列仍可觀測的配對；stale 的（rename 前、entry 已刪、
                // literal 已移位）在這裡才有列舉面。state 的判定見 `verdictObservationState`
                // （與 venue 檢視共用）：literal 仍在作者列 → observed；confirmed 且作者列已是這個人
                // 的 key → applied（#761）；否則 stale。
                let (vs, malformed) = ResolutionLedger.verdicts(references: record.references)
                let decidedKeys = Self.decidedPairingKeys(record.references)
                let holders = Set(vs.lazy.filter { $0.holderKind == .work }.map(\.holder))
                let authors = try engine.workLiterals(for: holders, field: .author)
                // 作者列有這個人 key 的作品就是上面的著作全集（不受 library 篩選），不必再查一次
                let ownWorks = Set(allPubs.map(\.citekey))
                personDict["verdicts"] = vs.map { v -> [String: Any] in
                    // org 族：不對 entry 判 stale
                    let literalPresent = v.holderKind != .work || authors[v.holder]?.contains(v.literal) == true
                    let ownKeyPresent = v.holderKind == .work && ownWorks.contains(v.holder)
                    var d: [String: Any] = ["kind": v.kind.rawValue,   // display-safe-exempt: VerdictKind 是封閉列舉 rawValue
                            "holder_kind": v.holderKind.rawValue,   // display-safe-exempt: 同上
                            "holder": displaySafe(v.holder, max: 200),
                            "literal": displaySafe(v.literal, max: 200),
                            "rule": displaySafe(v.rule, max: 200),
                            "state": Self.verdictObservationState(kind: v.kind, literalPresent: literalPresent,
                                                                  ownKeyPresent: ownKeyPresent)]
                    // change `resolution-verdict-states`（#619）：未決記錄逐筆印查了什麼——它的內容就是那份查證
                    if v.kind == .undecided {
                        d["statement"] = displaySafe(v.statement, max: 800)
                        // 有界（R1 verify security：檢視面進 LLM context，未決記錄設計上會累積）——前 5 個 digest ＋ 總數
                        d["restsOn"] = v.restsOn.prefix(5).map { displaySafe($0, max: 80) }
                        if v.restsOn.count > 5 { d["restsOnTotal"] = v.restsOn.count }
                        // 配對被判定之後，未決記錄是查證歷史不是過期資料（spec：保留、不退役）。「已判定」看同一個 holder 對這個
                        // 正規化配對實際持有的 confirmed／rejected，不看觀測得到與否（R2 verify：work 消失、literal 被移除都觀測
                        // 不到而沒有任何判定；反過來 reject 之後 literal 仍在，觀測得到而已判定）
                        if decidedKeys.contains(ProvenanceReference.verdictPairingKey(value: ProvenanceReference.VerdictPairingValue(holderKind: v.holderKind, holder: v.holder, literal: v.literal).encoded) ?? "") { d["state"] = "history" }
                    }
                    return d
                }
                if !malformed.isEmpty {
                    personDict["verdictMalformed"] = malformed.map { displaySafe($0, max: 300) }
                }
            }
            return try jsonString([
                "person": personDict,
                "publications": pubs.map(summaryDict),
                "co_authors": co.map { c -> [String: Any] in
                    var d: [String: Any] = ["count": c.count]
                    if let pk = c.personKey {
                        // #171 複驗 (f)：**下一行**的 `name` fallback 就是 `pk` 本身且包了，
                        // 同函式 :391 的另一個分支也包了。作者 key 讀寫兩端都沒有
                        // StoreKey 驗證——與 171-5(b) 的 `relations.cites` 完全同源。
                        d["person_key"] = displaySafe(pk, max: 200)
                        d["name"] = displaySafe(c.name, max: 200)
                    } else {
                        d["name"] = displaySafe(c.name, max: 200)
                    }
                    return d
                },
            ] as [String: Any])
        }
        if let key {
            return try LibraryIndex(store: store).withPerson(key: key) {
                try personPayload(key: key, lookup: $0)
            }
        }
        if let name {
            // 模糊名 → 候選清單（case-insensitive 子字串；單趟預算 pub counts；上限 50）
            let load = try store.load()
            let needle = name.lowercased()
            var keyPubCount: [String: Int] = [:]
            var literalCounts: [String: Int] = [:]
            // 篇數是讀數，取以 entities/ 為準的視圖（#709 第三次 verify：一對 legacy 拷貝先前讓 `publications: 2`，key 查找同一個人列 1 篇）。
            // 候選的 person 列照舊來自完整的 load——名字查找是查找面，改名留下的舊 key 也要查得到
            for entry in load.withoutShadowedLegacyCopies().entries {
                // per-entry 去重：publications 是「篇數」不是「掛名次數」
                //（同篇重複 author identity 只計一次，與 DISTINCT 語意對齊）
                var seenKeys = Set<String>()
                var seenLiterals = Set<String>()
                for author in entry.authors {
                    switch author {
                    case .key(let k): seenKeys.insert(k)
                    // #323：團體作者**不計入 person 的著作數**——這個計數餵的是
                    // people 搜尋的 publications 欄位，把 organization 算進去會讓
                    // 某個人的著作數包含他沒參與的團體掛名。
                    case .organization: break
                    case .literal(let s):
                        if s.lowercased().contains(needle) { seenLiterals.insert(s) }
                    }
                }
                for k in seenKeys { keyPubCount[k, default: 0] += 1 }
                for s in seenLiterals { literalCounts[s, default: 0] += 1 }
            }
            var candidates: [[String: Any]] = []
            for p in load.people where p.names.all.contains(where: { $0.lowercased().contains(needle) })
                || p.key.lowercased().contains(needle) {
                candidates.append(["person_key": displaySafe(p.key, max: 200),
                                   "names": p.names.all.map { displaySafe($0, max: 200) },
                                   "publications": keyPubCount[p.key] ?? 0])   // display-safe-exempt: keyPubCount[p.key]：dict 查找，值是 Int 計數
            }
            for (literal, count) in literalCounts.sorted(by: { $0.key < $1.key }) {
                // #141 verify 實測：`literal` 是 Zotero 匯入的作者原字串（第三方最
                // 直接的來源），先前**裸送**進 MCP 回應。守衛沒抓到是因為 token 是
                // `.literal`（帶點）而這裡是裸變數名——正是 #141 記載的 bare-變數盲區。
                // 對照上方 :348 的 `person_key` 有消毒，同一個回應裡兩種待遇。
                candidates.append(["literal": displaySafe(literal, max: 200),
                                   "publications": count])
            }
            let capped = Array(candidates.prefix(50))
            var out: [String: Any] = ["candidates": capped]
            if candidates.count > 50 { out["truncated"] = true }
            // R3 C6 缺口：name 查找是回清單不擲錯的契約——但零候選 + quarantine 非空
            // 時，「空清單」是無法判定不是否。additive 欄位把不確定性說出來。
            if capped.isEmpty, !load.quarantined.isEmpty {
                out["quarantined"] = load.quarantined.count
                out["note"] = "零候選但 store 有 \(load.quarantined.count) 個檔 quarantined"
                    + "（可能是未遷移的舊形狀）——該名字或許在其中，存在性無法判定；"
                    + "見 akashic doctor / migrate-person-identity"
            }
            return try jsonString(out)
        }
        // personLookupArguments 保證 key 與 name 恰一個非 nil；走到這裡是那個保證被改壞了——不崩潰，出聲
        throw ServiceError.invalid("內部錯誤：person 的參數檢查應已保證 key 或 name 恰一個")
    }

    /// #642：library 成員性質的寫入參數——CLI 旗標（`--kind --venue --type --exclude --document --source`）與 MCP 參數同形。
    /// 只看參數的檢查在 `parseLibraryMembership`（CLI 的 `validate()` 呼叫同一個函式，#654）。
    public struct LibraryMembershipInput: Equatable {
        public var kind: String?
        public var venue: String?
        public var types: [String]
        public var excluded: [String]
        public var document: String?
        public var source: String?
        public init(kind: String? = nil, venue: String? = nil, types: [String] = [], excluded: [String] = [],
                    document: String? = nil, source: String? = nil) {
            self.kind = kind; self.venue = venue; self.types = types; self.excluded = excluded
            self.document = document; self.source = source
        }
        public var isEmpty: Bool {
            kind == nil && venue == nil && types.isEmpty && excluded.isEmpty && document == nil && source == nil
        }
    }

    /// 規則型的 `source`（來歷）上限：只記「從哪裡取得」，一行就夠。
    public static let maxLibrarySourceBytes = 512

    /// #642：只看參數。`nil` ＝沒有給 kind（也沒有給任何伴隨參數）。每一種性質只收自己的參數——
    /// 兩個參數互相矛盾（topic 帶 venue）時拒絕，不猜哪一個才是本意。
    public static func parseLibraryMembership(_ input: LibraryMembershipInput) throws -> LibraryMembership? {
        guard let kind = input.kind else {
            guard input.isEmpty else {
                throw ServiceError.invalid("venue／types／excluded／document／source 只伴隨 kind（topic／rule／document）")
            }
            return nil
        }
        let k = displaySafeInvisible(kind, max: 60)
        func forbid(_ present: Bool, _ what: String) throws {
            if present { throw ServiceError.invalid("kind \(k) 不收 \(what)——每一種性質只收自己的參數（#642）") }   // display-safe-exempt: k 已以 displaySafeInvisible 消毒、what 是呼叫端字面量
        }
        func storeKey(_ v: String, _ what: String) throws -> String {
            guard StoreKey.isValid(v) else {
                throw ServiceError.invalid("\(what)「\(displaySafeInvisible(v, max: 200))」不符合 \(StoreKey.pattern)")   // display-safe-exempt: StoreKey.pattern：what 是本函式的字面常量、pattern 是常量
            }
            return v
        }
        switch kind {
        case "topic":
            try forbid(input.venue != nil, "venue"); try forbid(!input.types.isEmpty, "types")
            try forbid(!input.excluded.isEmpty, "excluded"); try forbid(input.document != nil, "document")
            try forbid(input.source != nil, "source")
            return .topic
        case "document":
            try forbid(input.venue != nil, "venue"); try forbid(!input.types.isEmpty, "types")
            try forbid(!input.excluded.isEmpty, "excluded"); try forbid(input.source != nil, "source")
            guard let d = input.document else {
                throw ServiceError.invalid("kind document 需要 document（文件的 citekey——它的 cites 即成員）")
            }
            return .document(citekey: try storeKey(d, "document"))
        case "rule":
            try forbid(input.document != nil, "document")
            guard let v = input.venue else {
                throw ServiceError.invalid("kind rule 需要 venue（venue key——成員必須有一條指向它的 key 邊）")
            }
            var types: [WorkType] = []
            for raw in input.types {
                guard let t = WorkType(rawValue: raw) else {
                    throw ServiceError.invalid("types「\(displaySafeInvisible(raw, max: 120))」不是 entry type（\(WorkType.domainDescription)）")   // display-safe-exempt: WorkType.domainDescription：domainDescription 是封閉值域的常量
                }
                guard !types.contains(t) else { throw ServiceError.invalid("types 有重複的「\(t.rawValue)」") }   // display-safe-exempt: t.rawValue：WorkType.rawValue 是封閉值域
                types.append(t)
            }
            var excluded: [String] = []
            for ck in input.excluded {
                let ck = try storeKey(ck, "excluded")
                guard !excluded.contains(ck) else { throw ServiceError.invalid("excluded 有重複的「\(ck)」") }   // display-safe-exempt: ck 已通過 StoreKey 文法
                excluded.append(ck)
            }
            var source: String?
            if let raw = input.source {
                let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !s.isEmpty else { throw ServiceError.invalid("source 是空的——不記來歷就不要給這個參數") }
                guard s.utf8.count <= maxLibrarySourceBytes else {
                    throw ServiceError.invalid("source 超過 \(maxLibrarySourceBytes) 位元組——只記來歷（例如 openalex:S45419345）")   // display-safe-exempt: maxLibrarySourceBytes 是常量
                }
                source = s
            }
            return .rule(LibraryRule(venue: try storeKey(v, "venue"), types: types, excluded: excluded, source: source))
        default:
            throw ServiceError.invalid("kind「\(k)」不在值域內（\(LibraryMembership.kinds.joined(separator: "／"))）")   // display-safe-exempt: k 已以 displaySafeInvisible 消毒；LibraryMembership.kinds 是封閉值域的常量
        }
    }

    /// 規則指涉的東西要在庫——寫入的依據要查得到（`source-of-truth-over-consent` 第 4 條）。建檔與 set-kind 共用。
    static func requireMembershipReferents(_ m: LibraryMembership, in load: LibraryLoad) throws {
        switch m {
        case .topic:
            return
        case .rule(let r):
            guard load.venues.contains(where: { $0.key == r.venue }) else {
                throw ServiceError.notFound("venue「\(displaySafeInvisible(r.venue, max: 200))」——規則型 library 以在庫的 venue 界定成員，先建那筆 venue")
            }
            guard !load.venues.unlocatableVenueKeys.contains(r.venue) else {
                throw ServiceError.invalid("venue key「\(displaySafeInvisible(r.venue, max: 200))」有不只一筆記錄——分不出規則指的是哪一筆（#670）")
            }
            // 排除清單的 citekey 也是參照，同樣要在庫（#642 R1 verify）：打錯的 citekey 讓排除無聲失效——被排除的那筆照樣被收進來，
            // 而 create／set-kind 成功、basis 印「排除 1 筆」、validate 零診斷。改名與合併的守衛把 excluded 當必須保護的參照，
            // 建規則的這一端不能對「它是不是參照」給出相反的答案
            let entryKeys = Set(load.entries.map(\.citekey))
            let ghosts = r.excluded.filter { !entryKeys.contains($0) }
            guard ghosts.isEmpty else {
                throw ServiceError.notFound("excluded 的 citekey 不在庫：" + Self.listCapped(ghosts) { displaySafeInvisible($0, max: 200) }
                    + "——排除清單以在庫的 work 界定；打錯的 citekey 會讓排除無聲失效（該筆照樣被收進來）。"
                    + "檢查拼法，或先建那筆 work")
            }
        case .document(let ck):
            let hits = load.entries.filter { $0.citekey == ck }.count
            guard hits > 0 else {
                throw ServiceError.notFound("文件「\(displaySafeInvisible(ck, max: 200))」——文件型 library 的依據是一筆在庫的文件"
                    + "（寫作中的論文建成 unpublished-work），先建它")
            }
            guard hits == 1 else {
                throw ServiceError.invalid("文件 citekey「\(displaySafeInvisible(ck, max: 200))」有 \(hits) 筆——分不出是哪一份的參考文獻")   // display-safe-exempt: hits 是 Int
            }
        }
    }

    /// 成員性質的回應形（list／create／set-kind／check 共用）。`excluded` 截 50 筆、`excludedTotal` 說總數。
    static func membershipPayload(_ m: LibraryMembership?) -> [String: Any] {
        var d: [String: Any] = ["kind": m?.kind ?? "unmarked"]
        switch m {
        case .rule(let r)?:
            d["venue"] = displaySafe(r.venue, max: 200)
            if !r.types.isEmpty { d["types"] = r.types.map(\.rawValue) }
            if !r.excluded.isEmpty {
                d["excluded"] = r.excluded.prefix(50).map { displaySafe($0, max: 200) }
                d["excludedTotal"] = r.excluded.count   // display-safe-exempt: Int
            }
            if let s = r.source { d["source"] = displaySafe(s, max: 600) }
        case .document(let ck)?:
            d["document"] = displaySafe(ck, max: 200)
        case .topic?, nil:
            break
        }
        return d
    }

    /// #642：一個 library 的成員數與不符規則的成員（依 citekey 排序）。CLI `library check`／`set-kind` 全部渲染，
    /// MCP `check` 受位元組預算——判定只有 `LibraryMembershipCheck` 一份。唯讀。
    /// `basisProblem`：規則的依據本身有問題（venue key 重複、文件不在庫或重複）——零成員的 library 也照樣揭露。
    public func libraryViolations(key: String) throws
        -> (library: Library, members: Int, violations: [(citekey: String, violation: LibraryMembershipViolation)],
            basisProblem: LibraryMembershipViolation?) {
        guard StoreKey.isValid(key) else {
            throw ServiceError.invalid("library key「\(displaySafeInvisible(key, max: 200))」不符合 \(StoreKey.pattern)")   // display-safe-exempt: StoreKey.pattern：pattern 是常量
        }
        let load = try store.load()
        guard let lib = load.libraries.first(where: { $0.key == key }) else {
            throw ServiceError.notFound("library「\(displaySafeInvisible(key, max: 200))」")
        }
        // 成員數與不符清單取 entities/ 那份、依據看完整的 load（`membershipReading`，#709 R2／第三次 verify）
        let r = load.membershipReading(of: lib, view: load.withoutShadowedLegacyCopies().entries)
        return (lib, r.members, r.violations, r.basisProblem)
    }

    /// `set-kind` 的結果：改寫後的 library、**被換掉的先前性質**（整值替換，舊值不回顯就無從核對——#642 R1 verify）、
    /// 現有成員對新規則的判定。
    public struct LibraryKindChange {
        public let library: Library
        public let previous: LibraryMembership?
        public let members: Int
        public let violations: [(citekey: String, violation: LibraryMembershipViolation)]
        public let basisProblem: LibraryMembershipViolation?
    }

    /// #642：標一個既有 library 的成員性質與規則（**整值替換**——`types`／`excluded`／`source` 沒再給就是清掉）。
    /// - 規則指涉的東西要在庫（`requireMembershipReferents`，含排除清單）。
    /// - **替換一條既有的性質時**（原本不是 nil、且新值不同），registry 檔要在 git 裡 tracked、clean——舊值只剩 git 那一份
    ///   （與 #573 一族同一支閘，涵蓋 registry 檔）。從未標性質標成任何一種不需要這道：沒有東西被換掉。
    /// - 現有成員不符新規則時只列出、不自動移除（移除是另一個寫入）。
    /// CLI 與 MCP 共用這一個函式；CLI 直接渲染回傳值（不必再 load 一次）。
    public func setLibraryKind(key: String, membership input: LibraryMembershipInput) throws -> LibraryKindChange {
        guard StoreKey.isValid(key) else {
            throw ServiceError.invalid("library key「\(displaySafeInvisible(key, max: 200))」不符合 \(StoreKey.pattern)")   // display-safe-exempt: StoreKey.pattern：pattern 是常量
        }
        guard let membership = try Self.parseLibraryMembership(input) else {
            throw ServiceError.invalid("set-kind 需要 kind（topic／rule／document）")
        }
        let load = try store.load()
        guard var lib = load.libraries.first(where: { $0.key == key }) else {
            throw ServiceError.notFound("library「\(displaySafeInvisible(key, max: 200))」")
        }
        try Self.requireMembershipReferents(membership, in: load)
        let previous = lib.membership
        if let previous, previous != membership {
            try assertRecordsRecoverable(
                [], libraries: [(key, "library「\(displaySafeInvisible(key, max: 200))」")],
                action: "set-kind 會整值替換 library「\(displaySafeInvisible(key, max: 200))」既有的成員性質與規則（\(previous.kindLabel)）",   // display-safe-exempt: previous.kindLabel 是常量
                issue: "#642")
        }
        lib.membership = membership
        try store.updateLibrary(lib)
        let r = load.membershipReading(of: lib, view: load.withoutShadowedLegacyCopies().entries)   // 同 libraryViolations
        return LibraryKindChange(library: lib, previous: previous, members: r.members,
                                 violations: r.violations, basisProblem: r.basisProblem)
    }

    /// #13 多 library：registry 管理 + 成員操作（衍生層寫入邊界內）。#642 起多兩個 action：`set-kind`（標性質與規則）、
    /// `check`（列出不符規則的成員）；`create` 要求性質；`add` 對規則型／文件型逐筆比對、不符的不寫。
    public func libraries(action: String, key: String?, name: String?,
                          description: String?, citekey: String?,
                          membership input: LibraryMembershipInput = LibraryMembershipInput()) throws -> String {
        if !input.isEmpty, action != "create", action != "set-kind" {
            throw ServiceError.invalid("kind／venue／types／excluded／document／source 只伴隨 create 與 set-kind")
        }
        switch action {
        case "list":
            let load = try store.load()
            let view = load.withoutShadowedLegacyCopies().entries   // 同 CLI library list（#709 R2 verify）：成員數是讀數
            var counts: [String: Int] = [:]
            for entry in view {
                for k in Set(entry.akashic.libraries) { counts[k, default: 0] += 1 }
            }
            return try jsonString(load.libraries.map { lib -> [String: Any] in
                var d: [String: Any] = ["key": displaySafe(lib.key, max: 200),
                                        "name": displaySafe(lib.name, max: 200),
                                        "members": counts[lib.key] ?? 0]   // display-safe-exempt: counts[lib.key]：dict 查找，值是 Int 計數
                // #156 verify R4：library 的自由文字，與 name 同源（上面兩行已消毒）
                if let desc = lib.description {
                    d["description"] = displaySafe(desc, max: 800)
                }
                // #642：性質與規則——問使用者要掛哪個 library 的地方要看得到它（不再只靠讀描述）
                d.merge(Self.membershipPayload(lib.membership)) { a, _ in a }
                if lib.membership != nil {
                    d["nonconforming"] = load.membershipReading(of: lib, view: view).violations.count   // display-safe-exempt: Int；依據看完整的 load（#709 第三次 verify）
                }
                return d
            })
        case "create":
            guard let key, let name else {
                throw ServiceError.invalid("create 需要 key 與 name")
            }
            // 驗證先行：未驗證 key 不得進任何路徑組合（存在性 oracle 防護）
            guard StoreKey.isValid(key) else {
                throw ServiceError.invalid("library key「\(displaySafeInvisible(key, max: 200))」不符合 \(StoreKey.pattern)，拒絕寫入")   // display-safe-exempt: StoreKey.pattern：pattern 是常量
            }
            guard let membership = try Self.parseLibraryMembership(input) else {
                throw ServiceError.invalid("create 需要 kind（topic／rule／document）——library 的成員性質是寫入時查證的依據，不標就無從查證（#642）")
            }
            guard !FileManager.default.fileExists(atPath: store.libraryURL(key: key).path) else {
                throw ServiceError.invalid("library「\(displaySafeInvisible(key, max: 200))」已存在")
            }
            // 主題型不指涉任何東西——不必為它讀整份 store（#642 R1 verify：先前每次建 library 都 load）
            if membership != .topic { try Self.requireMembershipReferents(membership, in: try store.load()) }
            _ = try store.writeLibrary(Library(key: key, name: name, description: description, membership: membership))
            return try jsonString(["created": key, "membership": Self.membershipPayload(membership)] as [String: Any])
        case "set-kind":
            guard let key else { throw ServiceError.invalid("set-kind 需要 key") }
            let change = try setLibraryKind(key: key, membership: input)
            var out: [String: Any] = ["key": displaySafe(key, max: 200), "membership": Self.membershipPayload(change.library.membership),
                                      "basis": LibraryMembershipCheck.basis(of: change.library.membership),
                                      // 整值替換：被換掉的先前性質與規則（excluded 至多 50 筆、excludedTotal 說總數；CLI `library check` 印全部）
                                      "previous": Self.membershipPayload(change.previous),
                                      "previousBasis": LibraryMembershipCheck.basis(of: change.previous),
                                      "nonconforming": change.violations.count]   // display-safe-exempt: Int
            if let problem = change.basisProblem { out["basisProblem"] = problem.message }   // display-safe-exempt: message 已逐項消毒
            if !change.violations.isEmpty {
                out["first"] = change.violations.prefix(20).map { ["citekey": displaySafe($0.citekey, max: 200), "reason": $0.violation.message] }   // display-safe-exempt: $0.violation.message：message 已逐項消毒
                out["note"] = "現有成員有 \(change.violations.count) 筆不符這條規則——不自動移除；逐筆看 action check，確認後用 action remove"   // display-safe-exempt: Int
            }
            return try jsonString(out)
        case "check":
            guard let key else { throw ServiceError.invalid("check 需要 key") }
            let (lib, members, bad, basisProblem) = try libraryViolations(key: key)
            var items: [[String: Any]] = []
            var bytes = 0, capped = false
            for b in bad {
                let item: [String: Any] = ["citekey": displaySafe(b.citekey, max: 200), "reason": b.violation.message]   // display-safe-exempt: b.violation.message：message 已逐項消毒
                let cost = Self.jsonBytes(item)
                if !items.isEmpty, bytes + cost > Self.candidateByteBudget { capped = true; break }
                bytes += cost
                items.append(item)
            }
            var out: [String: Any] = ["key": displaySafe(key, max: 200), "membership": Self.membershipPayload(lib.membership),
                                      "basis": LibraryMembershipCheck.basis(of: lib.membership),
                                      "members": members,   // display-safe-exempt: Int
                                      "nonconforming": items, "total": bad.count, "truncated": capped]   // display-safe-exempt: Int／Bool
            if lib.membership == nil { out["note"] = Library.unmarkedMessage }
            if let basisProblem { out["basisProblem"] = basisProblem.message }   // display-safe-exempt: message 已逐項消毒
            return try jsonString(out)
        case "add", "remove":
            guard let key, let citekey else {
                throw ServiceError.invalid("\(displaySafeInvisible(action, max: 120)) 需要 key 與 citekey")
            }
            // 單筆＝批次的薄包裝（#455）：一條實作路徑
            let report = try setMembership(action: action, key: key, citekeys: [citekey])
            guard report.writeFailures.isEmpty else {
                throw ServiceError.invalid("寫入失敗：" + (report.writeFailures.first?.error ?? "未知"))
            }
            var out: [String: Any] = ["citekey": displaySafe(citekey, max: 200),
                                      "libraries": report.libraries[citekey] ?? [],   // display-safe-exempt: report.libraries[citekey]：library key 由 StoreKey 文法保證只含 [a-z0-9-]（寫入端 assertEntryWritable 驗過）
                                      "written": report.written.contains(citekey)]   // display-safe-exempt: report.written、citekey：Bool（contains 的結果；citekey 只是查找鍵，不進結果）
            if action == "add" { out["basis"] = report.basis }
            if let skip = report.skipped.first { out["skipped"] = skip.reason }   // display-safe-exempt: reason 已逐項消毒（LibraryMembershipViolation.message）
            if let failure = report.indexFailure {
                Self.noteIndexUpdateFailure(failure, in: &out, written: report.written.isEmpty ? "書單沒有改動。" : "書單已經寫入，不必重試。")
            }
            return try jsonString(out)
        default:
            throw ServiceError.invalid("未知 action「\(displaySafeInvisible(action, max: 120))」（list/create/add/remove/set-kind/check）")
        }
    }

    /// membership 批次形的回報（#455）。可預期的失敗（key 文法、library 不存在、citekey 不存在）在動磁碟前
    /// 整批 throw；這裡只有磁碟層的逐筆結果。
    public struct MembershipReport: Equatable {
        public struct WriteFailure: Equatable { public let citekey: String; public let error: String }
        /// #642：不符成員規則而沒寫的一筆。`reason` 已逐項消毒（`LibraryMembershipViolation.message`）。
        public struct Skip: Equatable { public let citekey: String; public let reason: String }
        /// 成功寫入的 citekey（依呼叫順序）。
        public var written: [String] = []
        /// 符合規則而且已是要求的狀態，與不符規則的 skipped 分開。
        public var unchanged: [String] = []
        public var writeFailures: [WriteFailure] = []
        /// 不符 library 成員規則、沒寫的（依呼叫順序）——「要求／依據／實際寫入」的第三格（#642）。
        public var skipped: [Skip] = []
        /// 這個 library 的成員依據（人讀；add 才有意義，remove 不查依據）。
        public var basis: String = ""
        /// 寫入或略過的 citekey 當下的 membership（略過的是未改動的原值）。
        public var libraries: [String: [String]] = [:]
        /// 索引沒有更新時的原因（已消毒）；書單有沒有寫入看 `written`。只擲錯會連逐筆的寫入失敗一起丟掉（#893）。
        public var indexFailure: String?
        public init() {}
    }

    /// library membership 的批次 add／remove（#455 同族）：**一次** `load()`、整批驗證（library 存在＋每個
    /// citekey 存在，任一不在 → 整批拒絕零寫入）、逐筆寫（I/O 失敗收容）、**一次** rebuild。
    /// 單筆的 `libraries(action:"add"|"remove")` 是它的薄包裝。
    /// #642：add 先要求 library 已標性質（未標＝整批拒絕），再逐筆問 `LibraryMembershipCheck`——不符的不寫、進 `skipped`。
    public func setMembership(action: String, key: String, citekeys: [String]) throws -> MembershipReport {
        guard action == "add" || action == "remove" else {
            throw ServiceError.invalid("未知 action「\(displaySafeInvisible(action, max: 120))」（add/remove）")
        }
        guard !citekeys.isEmpty else { throw ServiceError.invalid("citekeys 不得為空") }
        guard StoreKey.isValid(key) else {
            throw ServiceError.invalid("library key「\(displaySafeInvisible(key, max: 200))」不符合 \(StoreKey.pattern)")   // display-safe-exempt: StoreKey.pattern：pattern 是常量
        }
        let store = self.store
        let index = LibraryIndex(store: store)
        let selected = index.prepareEdits(citekeys: Set(citekeys), topic: action == "add" ? key : nil)
        let records: LibraryIndex.Records?
        let load: LibraryLoad
        if let selected {
            records = nil
            load = selected.load
        } else {
            let all = try index.readRecords()
            records = all
            load = all.load
        }
        // add 要求 registry 存在；remove 不要求——dangling membership（spec 允許）
        // 必須能用正式介面清理
        var rule: LibraryMembershipCheck?
        if action == "add" {
            guard let lib = load.libraries.first(where: { $0.key == key }) else {
                throw ServiceError.notFound("library「\(displaySafeInvisible(key, max: 200))」")
            }
            // #642：未標性質＝查不到成員的依據 → 不寫（source-of-truth-over-consent 第 4 條）。remove 不查依據：
            // 清掉錯的成員關係永遠可以
            guard lib.membership != nil else {
                throw ServiceError.invalid("library「\(displaySafeInvisible(key, max: 200))」：\(Library.unmarkedMessage)——整批拒絕、零寫入")   // display-safe-exempt: Library.unmarkedMessage 是常量
            }
            rule = LibraryMembershipCheck(library: lib, entries: load.entries, venues: load.venues)
        }
        var byCitekey: [String: Entry] = [:]
        for e in load.entries { byCitekey[e.citekey] = e }
        // 1. 整批驗證，零寫入
        var planned: [Entry] = []
        var skipped: [MembershipReport.Skip] = []
        var currentLibraries: [String: [String]] = [:]
        var seen = Set<String>()
        let unlocatableCK = load.entries.unlocatableCitekeys   // #628：byCitekey 後者勝——重複或共用 id 時會猜是哪一筆
        for ck in citekeys where seen.insert(ck).inserted {
            if unlocatableCK.contains(ck) {
                throw ServiceError.invalid(
                    "work「\(displaySafeInvisible(ck, max: 200))」無法唯一定位（\(UnlocatableReason.work)）——"
                    + "整批拒絕、零寫入；先修好（#628／#641）")
            }
            guard var entry = byCitekey[ck] else {
                throw ServiceError.notFound("citekey「\(displaySafeInvisible(ck, max: 200))」——整批拒絕，零寫入")
            }
            if let rule {
                // #642：不符規則的不寫——不是拒絕整批、也不是照寫：改成正確的再寫（使用者 2026-09-25，Clarity row 1）
                if let v = rule.violation(of: entry) {
                    let already = entry.akashic.libraries.contains(key) ? "（它已經是成員——不該在的用 library remove 移除）" : ""
                    skipped.append(.init(citekey: ck, reason: v.message + already))
                    currentLibraries[ck] = entry.akashic.libraries
                    continue
                }
                if !entry.akashic.libraries.contains(key) { entry.akashic.libraries.append(key) }
            } else {
                entry.akashic.libraries.removeAll { $0 == key }
            }
            planned.append(entry)
        }
        // 2. 逐筆寫，I/O 失敗收容
        var report = MembershipReport()
        report.skipped = skipped
        report.basis = rule?.basis ?? ""
        report.libraries = currentLibraries
        let changes = planned.filter { byCitekey[$0.citekey] != $0 }
        let update = selected?.load.entries.count == changes.count ? selected?.update : index.prepareUpdates(changes)
        for entry in planned {
            do {
                if let old = byCitekey[entry.citekey], try store.canKeepFile(old, entry) {
                    report.unchanged.append(entry.citekey)
                } else {
                    try store.writeEntry(entry)
                    report.written.append(entry.citekey)
                }
                report.libraries[entry.citekey] = entry.akashic.libraries
            } catch {
                report.writeFailures.append(.init(citekey: entry.citekey, error: displaySafeError(error, max: 512)))
            }
        }
        if !report.written.isEmpty {
            do {
                try index.updateAfterWrite(report.writeFailures.isEmpty && report.written.count == changes.count ? update : nil)
            } catch {
                report.indexFailure = displaySafeError(error, max: 512)
            }
        } else if !report.unchanged.isEmpty, let records {
            // 沒有改動時也不讓索引的錯誤蓋掉報告：呼叫端要知道那些作品本來就是（或本來就不是）成員
            do { try index.ensureFresh(reusing: records) } catch { report.indexFailure = displaySafeError(error, max: 512) }
        }
        return report
    }

    /// `set_status` 的三態守衛（#258）——只看參數。CLI 的 `validate()` 呼叫同一個函式（#654：用法錯誤要早於開 store、回 64）。
    public static func checkStatusArguments(status: String?, clear: Bool) throws {
        // #258：三態守衛住 service——CLI 與 MCP 共用同一份判準（單一實作路徑，
        // entity-backlink 執行細節 2）。守衛原只在 CLI 側（#219），MCP schema 卻寫
        // 「省略＝清除」——LLM 產 JSON、省略即 valid 的那個面恰無守衛，DA 實測
        // 靜默清空成功。從此省略不再有語意：要嘛給 status、要嘛顯式 clear。
        switch (status, clear) {
        case (nil, false):
            throw ServiceError.invalid("要嘛給 status，要嘛給 clear——省略不是清除（#258）")
        case (.some, true):
            throw ServiceError.invalid("status 與 clear 互斥")
        default:
            break
        }
    }

    public func setStatus(citekey: String, status: String?, clear: Bool = false) throws -> String {
        try Self.checkStatusArguments(status: status, clear: clear)
        _ = try editEntry(citekey) { $0.akashic.status = status }
        // #156 verify R5：**寫入 tool 自己的回應就吐原文**——攻擊路徑不是「寫進去
        // 再讀回來」，而是單一 MCP 來回：`akashic_set_status(status: "\u{1B}[31m…")`
        // 的回應直接把 raw ESC 送進 LLM context。比 `journal` 那條**更短**（那條還
        // 需要先毒化一份 Zotero 匯入）。而 `status` 的寫入路徑上**零格式驗證**
        // （全庫 grep `guard`/`throw`/`isValid`/`pattern` 對它零命中）。
        return try jsonString(["citekey": displaySafe(citekey, max: 200),
                               "status": status.map { displaySafe($0, max: 200) }
                                   ?? NSNull()] as [String: Any])
    }

    /// `tag` 的零參數守衛（#258）——只看參數；CLI 的 `validate()` 呼叫同一個函式（#654）。
    public static func checkTagArguments(add: [String], remove: [String]) throws {
        // #258 同形第二例：MCP 零參數原是 no-op 成功、CLI 拒絕——契約收斂到拒絕
        //（守衛同樣下沉 service，兩面共用）
        guard !add.isEmpty || !remove.isEmpty else {
            throw ServiceError.invalid("add 與 remove 至少要給一個")
        }
    }

    public func tag(citekey: String, add: [String], remove: [String]) throws -> String {
        try Self.checkTagArguments(add: add, remove: remove)
        let entry = try editEntry(citekey) {
            Self.update(&$0.akashic.tags, adding: add, removing: remove)
        }
        // #156 verify R5：同 setStatus——`akashic_tag` 是 MCP 暴露的 tool，`tags`
        // 寫入路徑零驗證，回應直接吐原文。這是**同一個檔案裡的第三次同形**
        // （`literal`／`journal`／此處）：相鄰兩行，上面的 citekey 消毒了、下面的沒有。
        return try jsonString(["citekey": displaySafe(citekey, max: 200),
                               "tags": entry.akashic.tags.map { displaySafe($0, max: 200) }])
    }

    /// `link` 的 kind 值域——只看參數。先前在讀 entry 之後才判（#654：CLI 的 `validate()` 呼叫同一個函式，用法錯誤早於開 store）。
    public static func checkLinkKind(_ kind: String) throws {
        guard kind == "cites" || kind == "related" else {
            throw ServiceError.invalid("kind 必須是 cites / related")
        }
    }

    public func link(citekey: String, kind: String, add: [String], remove: [String]) throws -> String {
        try Self.checkLinkKind(kind)
        let entry = try editEntry(citekey) {
            if kind == "cites" {
                Self.update(&$0.akashic.relations.cites, adding: add, removing: remove)
            } else {
                Self.update(&$0.akashic.relations.related, adding: add, removing: remove)
            }
        }
        return try jsonString([
            "citekey": displaySafe(citekey, max: 200),
            // #171 verify 171-5(b)：`cites`／`related` 讀寫兩端**都沒有** StoreKey
            // 驗證（`load` 只驗 `citekey` 與 `libraries`，`writeEntry` 同樣），所以
            // 是完全自由的字串。實測 raw U+202E 經 `link()` 逐字回到 tool result。
            "cites": entry.akashic.relations.cites.map { displaySafe($0, max: 200) },
            "related": entry.akashic.relations.related.map { displaySafe($0, max: 200) },
        ] as [String: Any])
    }

    /// apply=nil → 只列候選；apply=["citekey:index", …] → 逐候選套用（#5 的 MCP 面）。
    ///
    /// reject=["citekey:index", …] → 對候選寫 `resolution-rejected` verdict（#232
    /// design D6）——entry **不動**。apply 在改寫 entry 的同一動作內寫
    /// `resolution-confirmed`。兩者都是顯式人為動作；無 rowID 不發生任何寫入。
    ///
    /// **apply 與 reject 的組合呼叫是兩段式**（#272 解禁；原 verify DA (a) 禁令）：
    /// v1 禁組合是因為兩腿以同一 stale 快照寫同批 person 檔互相蓋寫。解禁的三前置
    /// 由構造滿足——(1) reject 腿**完整提交**（含 rebuild）後，(2) apply 腿以遞迴
    /// 呼叫重新 load＋重解析（rejected 集合已含剛寫入的否決、候選表重推導），
    /// (3) 回應按腿分段（`legs.reject`／`legs.apply`），apply 腿的錯誤被收容進
    /// `legs.apply.error`——reject 已提交的事實不會被 apply 的失敗掩蓋。
    /// 剛被 reject 腿否決的 apply id 以 `skippedBecauseRejected` 回報（不是錯誤——
    /// LLM 一次 triage 常兩邊都點到同一列）。單腿呼叫回應形狀**不變**。
    public func resolvePeople(apply: [String]?, reject: [String]? = nil,
                              confirmTiers: [String]? = nil,
                              judge: [String]? = nil,
                              refute: [String]? = nil,
                              undecided: [String]? = nil,
                              restsOn: [String]? = nil) throws -> String {
        // 判定（change `per-work-judged-authorship`）：與 apply／reject 是**不同種類的
        // 主張**——後兩者作用在 resolver 提名出來的候選上，判定作用在一個由呼叫端
        // 指名的作者位（提名器可能根本沒提名它，例如歧義列）。因此走獨立分支、
        // 提早返回，不與兩腿協調邏輯糾纏。
        // #635：judge／refute 各自單獨呼叫，**顯式拒絕組合**。先前靠提早返回隱含達成——其餘腿
        // 被靜默丟掉、回應照樣成功，呼叫端以為否決或套用已寫入。與結構腿（#443）同一個理由。
        let present = { (x: [String]?) in !(x ?? []).isEmpty }
        // change `resolution-verdict-states`：rests_on 只伴隨未決腿——單獨出現是一句沒有對象的話
        if present(restsOn) && !present(undecided) {
            throw ServiceError.invalid("rests_on 只伴隨 undecided 使用（它是未決記錄查了什麼的證據，#619）")
        }
        if present(judge) || present(refute) || present(undecided) {
            let legs = [present(judge), present(refute), present(undecided), present(apply), present(reject)]
                .filter { $0 }.count
            if legs > 1 {
                throw ServiceError.invalid(
                    "judge／refute／undecided 各自單獨呼叫，不得與彼此或 apply／reject 組合（#635）——"
                    + "它們是不同種類的主張，混在一批裡其餘的腿不會被執行；分次呼叫")
            }
        }
        if let specs = undecided, !specs.isEmpty {
            return try recordUndecidedAuthorships(specs, restsOn: restsOn ?? [])
        }
        if let specs = judge, !specs.isEmpty {
            return try judgeAuthorships(specs, kind: .confirmed)
        }
        // 否決是判定的**鏡像**，不是 reject 的變體：既有 `reject` 只吃 resolver 提名出來的
        // 候選，歧義列一律 notFound。而對共用 literal 來說「不是他」才是絕大多數的答案。
        if let specs = refute, !specs.isEmpty {
            return try judgeAuthorships(specs, kind: .rejected)
        }
        if let ap = apply, !ap.isEmpty, let rj = reject, !rj.isEmpty {
            func parsed(_ s: String) throws -> [String: Any] {
                (try JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any]) ?? [:]
            }
            // 腿 1：reject 完整提交（失敗即整體 throw——什麼都還沒動到 apply）。
            // R3-fix R4-1：跨腿協調用 **內部未截斷的配對**（rowID＋personKey，經
            // inout 回傳），不用 JSON 回音——回音經 displaySafe 截斷（max 200），
            // 超長 citekey 會讓比對失效、重演 R2-1 全滅（`rename` 收 210 字元
            // citekey，一個出貨命令之遙）。配對級比對同時修 L1：同列
            // 「reject A＋apply B（pinned）」不再誤標 skipped——B 進 apply 腿，
            // 在寫入後快照上重解析、成立則落地。
            var rejectedRows: [(rowID: String, personKey: String)] = []
            let rejectDict = try parsed(resolvePeopleCore(apply: nil, reject: rj,
                                                          rejectedRowsOut: &rejectedRows))
            func splitID(_ id: String) -> (row: String, person: String?) {
                let parts = id.split(separator: ":").map(String.init)
                return parts.count >= 3 ? ("\(parts[0]):\(parts[1])", parts[2]) : (id, nil)
            }
            func isRejected(_ id: String) -> Bool {
                let (row, person) = splitID(id)
                return rejectedRows.contains {
                    $0.rowID == row && (person == nil || person == $0.personKey)
                }
            }
            let applyIDs = ap.filter { !isRejected($0) }
            let skipped = ap.filter { isRejected($0) }
            // 腿 2：在寫入後的新快照上跑（遞迴呼叫從 store.load() 重來）
            var applyDict: [String: Any]
            if applyIDs.isEmpty {
                applyDict = ["applied": [String]()]
            } else {
                do {
                    applyDict = try parsed(try resolvePeople(apply: applyIDs, reject: nil, confirmTiers: confirmTiers))
                } catch {
                    applyDict = [
                        "error": displaySafeError(error, max: 512),
                        "note": "reject 腿已提交（見 legs.reject）——本錯誤只屬 apply 腿",
                    ]
                }
            }
            if !skipped.isEmpty {
                applyDict["skippedBecauseRejected"] = skipped.map { displaySafe($0, max: 200) }
            }
            return try jsonString(["legs": ["reject": rejectDict, "apply": applyDict]])
        }
        var ignored: [(rowID: String, personKey: String)] = []
        return try resolvePeopleCore(apply: apply, reject: reject,
                                     confirmTiers: confirmTiers, rejectedRowsOut: &ignored)
    }

    /// judge／refute 的一筆 id（只看參數的解析結果，#654）。
    struct JudgeSpec {
        let id: String
        let citekey: String
        let index: Int
        let personKey: String
        let judgement: String
    }

    /// CLI 的 `validate()` 用（#654）：`--judge`（`confirm: true`）與 `--refute` 只看參數的全部檢查——與服務在讀 store 之前跑的是同一個函式。
    public static func checkJudgeArguments(_ specs: [String], confirm: Bool) throws {
        _ = try parseJudgeSpecs(specs, isConfirm: confirm)
    }

    /// `citekey:authorIndex:personKey=理由` 的解析與只看參數的檢查（#654 從 `judgeAuthorships` 的迴圈頭原樣搬出）：
    /// 缺 `=`、不是三段形或索引為負、理由空白、同一個判定重複、歸戶時同一個作者位判給兩個人——全部整批拒絕。
    /// 先前這些檢查與 store 狀態的檢查交錯在同一個迴圈裡、排在讀 store 之後；現在全部在讀 store 之前，所以一次呼叫同時有
    /// 輸入錯與 store 狀態不符時，先報輸入錯。
    static func parseJudgeSpecs(_ specs: [String], isConfirm: Bool) throws -> [JudgeSpec] {
        var out: [JudgeSpec] = []
        var seen = Set<String>()
        var confirmSlots = Set<String>()   // #627 R2
        for spec in specs {
            guard let eq = spec.firstIndex(of: "=") else {
                throw ServiceError.invalid(
                    "判定「\(displaySafeInvisible(spec, max: 200))」缺少 `=`——格式是 "
                    + "citekey:authorIndex:personKey=判定理由")
            }
            let id = String(spec[..<eq])
            let judgement = String(spec[spec.index(after: eq)...])
            let parts = id.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 3, let idx = Int(parts[1]), idx >= 0 else {   // #627 R4：負索引是輸入錯，不是 store 狀態不符
                throw ServiceError.invalid(
                    "判定 id「\(displaySafeInvisible(id, max: 200))」不是三段形 "
                    + "citekey:authorIndex:personKey（authorIndex 是從 0 起的非負整數）")
            }
            let (citekey, personKey) = (parts[0], parts[2])
            // #627 R5：理由空白是**輸入**錯，要在任何 store 狀態分支之前擋——先前排在最後，
            // 已歸戶的位置會先走 no-op 分支，空白理由因此回報成功（DA 真 binary 重現）
            if judgement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw ServiceError.invalid(
                    "判定「\(displaySafeInvisible(id, max: 200))」的 judgement 是空白"
                    + "——judgement 是「憑什麼這樣判」的紀錄，沒有它的配對與猜測無法區分")
            }
            // #648：理由有界——與未決腿同一個常數。輸入錯，整批拒絕、零寫入、不截斷（`lossless-intake` 的有界拒絕）。
            // 在任何 store 狀態分支之前擋，理由同上一道（空白）：一筆過長的理由不得因為那一格恰好被略過而回報成功
            guard judgement.utf8.count <= Self.maxStatementBytes else {
                throw ServiceError.invalid(
                    "判定「\(displaySafeInvisible(id, max: 200))」的理由 \(judgement.utf8.count) 位元組，超過 \(Self.maxStatementBytes) 位元組"   // display-safe-exempt: judgement.utf8.count 與 Self.maxStatementBytes 是 Int
                    + "——精簡它，承重內容先用 store-source 存檔（理由與未決腿的說明同一個上限，#648）")
            }
            // #627 R3：以解析後的形式去重——`d:0:p` 與 `d:00:p` 是同一個判定，不得被下一道
            // 「判給了兩個人」的檢查接住（那句話對同一人是假的）
            guard seen.insert("\(citekey):\(idx):\(personKey)").inserted else {   // display-safe-exempt: 集合鍵，不輸出
                throw ServiceError.invalid(
                    "判定 id「\(displaySafeInvisible(id, max: 200))」重複——同一個作者位不得在一次"
                    + "呼叫裡判兩次（兩句 judgement 只有一句會留下）")
            }
            // #627 R2：歸戶時同一個作者位只能判給一個人——兩個人的 confirm 是兩句互相矛盾的話，
            // 迴圈只會套用第一句，第二句卻照樣寫 verdict（DA 真 binary 重現）。輸入矛盾 → 整批拒絕。
            // 否決不受此限：同一個位置否決兩個人選是合法的。
            if isConfirm, !confirmSlots.insert("\(citekey):\(idx)").inserted {   // display-safe-exempt: 集合鍵，不輸出
                throw ServiceError.invalid(
                    "作者位「\(displaySafeInvisible(citekey, max: 200)):\(idx)」在一次呼叫裡判給了兩個人——"   // display-safe-exempt: idx 是 Int
                    + "一個作者位只能歸戶給一個人，整批拒絕、零寫入")
            }
            out.append(JudgeSpec(id: id, citekey: citekey, index: idx, personKey: personKey, judgement: judgement))
        }
        return out
    }

    /// 單腿本體（R4-1 抽出）。`rejectedRowsOut`：reject 腿實際否決的配對
    /// （**未截斷**的 rowID＋personKey）——combined 分支的跨腿協調吃這個，
    /// 不吃經消毒截斷的 JSON 回音。
    /// 逐篇判定（change `per-work-judged-authorship`）。
    ///
    /// 收 `<citekey>:<authorIndex>:<personKey>=<judgement>`，**以第一個 `=` 切**
    /// ——judgement 是自由文字，本來就可能含等號。
    ///
    /// **literal 由 store 讀、不由呼叫端提供**：少一個能打錯的欄位，且天然強制
    /// 「該位置現在是一個 literal」——已歸戶的位置在讀取階段就被擋下。
    ///
    /// **先全部驗證再寫**：任一筆不合法即整體 throw，零副作用。半批寫入對「判定」
    /// 這種需要逐筆負責的動作是錯的預設——使用者無從知道哪幾筆進去了。
    private func judgeAuthorships(_ specs: [String],
                                  kind: ResolutionLedger.VerdictKind) throws -> String {
        let isConfirm = kind == .confirmed
        let parsedSpecs = try Self.parseJudgeSpecs(specs, isConfirm: isConfirm)
        let storeFormat = (try? StoreVersion.read(root: store.root)) ?? 1
        guard storeFormat >= 8 else {
            throw ServiceError.invalid(
                "judgement 要寫 resolution-confirmed verdict，需要 store format ≥ 8"
                + "（本 store 是 \(storeFormat)）")   // display-safe-exempt: storeFormat 是 Int
        }
        let load = try store.load()
        let byCitekey = Dictionary(load.entries.map { ($0.citekey, $0) },
                                   uniquingKeysWith: { _, last in last })
        let unlocatableCK = load.entries.unlocatableCitekeys   // #627
        // #641：person 側的同一件事——key 重複，或 load 判定它的檔案寫入時會被拒。先前判定寫完 work 才寫 person，
        // person 那一格在寫入當下被 #631 拒絕時作者位已升格、verdict 卻沒寫（R2 verify 真 binary 重現）
        let unlocatablePK = load.people.unlocatablePersonKeys
        let byKey = Dictionary(load.people.map { ($0.key, $0) },
                               uniquingKeysWith: { a, _ in a })

        // ── 全部解析 + 驗證（此段不寫任何東西）──
        var pairings: [JudgedPairing] = []
        var skipped: [(id: String, why: String)] = []
        var alreadyJudged: [String] = []     // #627 R4：已有逐篇判定 verdict 的重跑（no-op）
        // change `resolution-verdict-states`（#636）：作者位已歸給同一人、只差一筆逐篇判定——只寫 verdict、不動 entry
        var verdictOnly = Set<String>()
        var coexisting = Set<String>()       // 與既有的提名層 verdict 並存的判定（回應帶 coexistsWith）
        var verdictSuppressed = Set<String>() // format 18：作者位照常歸戶，但不寫會與提名層並存的逐篇判定
        for ps in parsedSpecs {   // 只看參數的檢查已在讀 store 之前做完（`parseJudgeSpecs`，#654）
            let (id, judgement, citekey, idx, personKey) = (ps.id, ps.judgement, ps.citekey, ps.index, ps.personKey)
            guard byKey[personKey] != nil else {
                throw ServiceError.notFound("person「\(displaySafeInvisible(personKey, max: 200))」")
            }
            // ── 以下三項是 store **狀態**不符，不是輸入語法錯 ──
            // spec：「that pairing SHALL be skipped … SHALL NOT abort the remaining
            // pairings」。與 `apply` 既有三道守衛同語意：一筆過期的判定不該讓其餘九筆
            // 進不去，但也**不得靜默**——每一筆略過都具名回報。
            // #627：citekey 重複時以 citekey 定位會猜是哪一筆，猜錯就寫到另一筆 work 的另一個作者。
            // store 狀態不符 → 該筆略過並具名（與下方「work 不存在」同語意），其餘照寫
            guard !unlocatableCK.contains(citekey) else {
                skipped.append((id, "work「\(displaySafe(citekey, max: 200))」無法唯一定位（\(UnlocatableReason.work)）——略過（#627／#641）"))
                continue
            }
            // #641：寫入 person 的那一半同樣在第一次寫入之前擋——否則 work 已升格才撞上 person 檔的拒絕
            guard !unlocatablePK.contains(personKey) else {
                skipped.append((id, "person「\(displaySafe(personKey, max: 200))」無法唯一定位（\(UnlocatableReason.person)）——略過（#641）"))
                continue
            }
            guard let entry = byCitekey[citekey] else {
                skipped.append((id, "work「\(displaySafe(citekey, max: 200))」不存在"))
                continue
            }
            guard entry.authors.indices.contains(idx) else {
                skipped.append((id, "作者索引 \(idx) 超出範圍（0…\(entry.authors.count - 1)）"))   // display-safe-exempt: idx／count 是 Int
                continue
            }
            // 否決**不動 entry**，所以「該位置已歸戶」對它不是障礙——已歸戶的位置
            // 仍可留下「另一個候選不是他」的判定。只有歸戶路徑需要這道守衛。
            // 已歸戶的位置：從持有者的 verdict 取回原 literal（literal 已不在 entry 上）——取不到或
            // 不只一個就不猜。verdict 不帶作者位索引，所以同一筆 work 的兩個作者位歸給同一人時會有兩個。
            func recoveredLiterals(holder k: String) -> [String] {
                let vs = ResolutionLedger.verdicts(references: load.people.first(where: { $0.key == k })?.references ?? []).verdicts
                // 以正規化鍵去重（R1 verify DA：work 攣生合併後，同一人可對同一 work 留下 nominated 與 judged 兩筆
                // confirmed、literal 只差位元組——逐位元組去重會數成兩個 literal，之後 judge／refute 永遠「不猜」地略過）。
                // 正規化相同的拼法是同一個配對；取首見的那個拼法。
                var seenLit = Set<String>(), out: [String] = []
                for v in vs where v.kind == .confirmed && v.holderKind == .work && v.holder == citekey
                    && seenLit.insert(NameNormalization.matchingKey(v.literal)).inserted { out.append(v.literal) }
                return out
            }
            var literal: String
            if case let .literal(l) = entry.authors[idx] {
                literal = l
            } else if case let .key(k) = entry.authors[idx], !isConfirm, k == personKey {
                // #627 R5：否決「目前歸給這個人」的位置會寫出 confirmed 與 rejected 並存的矛盾對，
                // 作者位卻不變——本面沒有退回 literal 的操作（R5 DA 實測點亮 validate 的矛盾警告）
                skipped.append((id, "該作者位目前就歸給這個人——否決會與既有歸戶矛盾；本面沒有把歸戶退回 literal 的操作"))
                continue
            } else if case let .key(k) = entry.authors[idx], !isConfirm {
                // 已歸戶：literal 已不在 entry 上，改由持有者的 confirmed verdict 取——取不到、或這筆 work 有不只一個
                // 不同的 literal（verdict 不帶作者位索引）就略過，不猜（#627 R6 verify：先前 `.first` 會挑一個）
                let lits = recoveredLiterals(holder: k)
                guard lits.count == 1, let recovered = lits.first else {
                    skipped.append((id, lits.isEmpty ? "該作者位已歸戶且找不到原 literal——無從否決"
                                        : "該作者位已歸戶，但這筆 work 有 \(lits.count) 個不同的 confirmed literal——不知道是哪一個作者位，不猜"))   // display-safe-exempt: count 是 Int
                    continue
                }
                literal = recovered
            } else if case let .key(k) = entry.authors[idx], k == personKey {
                // #627 R4／R5：已經歸給同一個人——從持有者的 confirmed verdict 取回原 literal，取不到或不只一個就不猜。
                // 取得之後交給下方的層級檢查：已有逐篇判定 → no-op 或略過；只有提名層（例如 --apply）→ 寫一筆逐篇判定
                // 與它並存、作者位不動（change `resolution-verdict-states`，#636——在此之前這一格具名略過）
                let lits = recoveredLiterals(holder: k)
                guard lits.count == 1, let lit = lits.first else {
                    skipped.append((id, lits.isEmpty
                        ? "該作者位已歸給這個人，但找不到記錄原 literal 的 verdict——無從記錄判定"
                        : "該作者位已歸給這個人，但這筆 work 有 \(lits.count) 個不同的 confirmed literal——不知道是哪一個作者位，不猜"))   // display-safe-exempt: count 是 Int
                    continue
                }
                literal = lit
                verdictOnly.insert("\(citekey):\(idx):\(personKey)")   // display-safe-exempt: 集合鍵，不輸出
            } else {
                // 已歸給**另一個人**才是真的衝突。先前的指路「要改判請先否決既有 verdict」照做會留下
                // confirmed 與 rejected 並存的矛盾對，而 refute 不動 entry、之後 judge 仍會略過（R4 DA 實測）
                skipped.append((id, "該作者位已歸戶給另一個人——判定不覆寫既有歸戶；"
                                    + "本面沒有把歸戶退回 literal 的操作，否決既有 verdict 也不會改變作者位"))
                continue
            }
            guard let p = JudgedPairing(citekey: citekey, authorIndex: idx,
                                        literal: literal, personKey: personKey,
                                        judgement: judgement) else {
                throw ServiceError.invalid(
                    "判定「\(displaySafeInvisible(id, max: 200))」的 judgement 是空白"
                    + "——judgement 是「憑什麼這樣判」的紀錄，沒有它的配對與猜測無法區分")
            }
            // change `resolution-verdict-states`（#636）：同一配對同方向的既有判定分兩個層級看——
            //   - 已有**逐篇判定**：同一句理由＝no-op（alreadyJudged）；理由不同＝略過（記錄鍵相同，新理由無處另存）
            //   - 只有**提名層**（apply／reject）：寫一筆逐篇判定與它並存——需要 format ≥ 19（舊 binary 會把兩筆收成一筆）
            // change `resolution-verdict-states`（#636）：同一配對同方向的既有判定分兩個層級看。**層級檢查只在「作者位不會變」
            // 時決定 no-op 或略過**（R1 verify Codex HIGH／regression：先前對仍是 literal 的作者位也適用，已有逐篇判定時回報
            // alreadyJudged 而作者位從未歸戶——verdict 不帶作者位索引，既有記錄代表不了這一格的狀態）：
            //   - 作者位會被改寫（confirm 且位置仍是 literal）：照常歸戶；verdict 只在不會造出 format 18 不允許的形狀時寫
            //     （已有同層級的由記錄鍵去重、已有提名層而 format < 19 時不寫這筆——那是 format 18 的既有語意）
            //   - 作者位不變（refute，或已歸給同一人）：已有逐篇判定＝同一句理由則 no-op（比 statement 與 rests-on，不比 literal
            //     的位元組——只差拼法不是理由不同，R1 verify logic）、否則具名略過；只有提名層＝寫一筆並存（需 format ≥ 19）
            let pin = "\(citekey):\(idx):\(personKey)"   // display-safe-exempt: 集合鍵，不輸出
            let slotChanges = isConfirm && !verdictOnly.contains(pin)
            let newRef = ResolutionLedger.record(judged: p, kind: kind)
            let sameField = (byKey[personKey]?.references ?? []).filter {
                $0.field == newRef.field
                    && ProvenanceReference.verdictEqualityKey(field: $0.field, value: $0.value)
                    == ProvenanceReference.verdictEqualityKey(field: newRef.field, value: newRef.value)
            }
            let hasJudged = sameField.contains { $0.verdictClass == .judged }
            let hasNominated = sameField.contains { $0.verdictClass == .nominated }
            if hasJudged && !slotChanges {
                if sameField.contains(where: { $0.verdictClass == .judged && $0.kindByteKey == newRef.kindByteKey }) {
                    alreadyJudged.append(id)
                } else {
                    skipped.append((id, "該配對已有逐篇判定，但理由不同——同一層級的判定以配對去重，新的理由無處另存（#636）"))
                }
                verdictOnly.remove(pin)
                continue
            }
            if hasNominated && !hasJudged {
                if storeFormat >= 19 {
                    coexisting.insert(pin)
                } else if slotChanges {
                    verdictSuppressed.insert(pin)   // 照常歸戶，逐篇判定不另寫（format 18 不允許兩層級並存）
                } else {
                    skipped.append((id, "該配對已有提名層的判定（例如 --apply／--reject）；逐篇判定與它並存需要 store format ≥ 19"
                                        + "（本 store 是 \(storeFormat)——舊 binary 的合併會把兩筆收成一筆）"))   // display-safe-exempt: Int
                    verdictOnly.remove(pin)
                    continue
                }
            }
            pairings.append(p)
        }

        // ── 算出寫入集合（entry → person verdict），先不寫 ──
        // #648：先前 entry 在 person 之前就落盤，person 那一筆若被寫入閘拒絕（例如長過讀取上限），作者位已歸戶而 verdict
        // 沒寫——撕裂。現在整個寫入集合先算好、逐筆過 `preflightWrite`（writeX 在寫入當下跑的每一道），全部通過才寫。
        var wroteEntries = 0
        var entriesToWrite: [Entry] = []
        if isConfirm {
            let pinned = { (p: JudgedPairing) in "\(p.citekey):\(p.authorIndex):\(p.personKey)" }   // display-safe-exempt: 集合鍵，不輸出
            let updated = PersonResolver.apply(pairings.filter { !verdictOnly.contains(pinned($0)) }, to: load.entries)
            // #627 R2：confirm 的 verdict 只寫給真的改到的作者位——apply 會略過它無法唯一定位的格，
            // 那些判定沒有落地，寫 verdict 等於 ledger 宣稱一次沒發生的歸戶（#232 D6）
            let changed = PersonResolver.changedSlots(before: load.entries, after: updated)
            entriesToWrite = zip(load.entries, updated).filter { $0.0 != $0.1 }.map(\.1)
            let landed = { (p: JudgedPairing) in
                verdictOnly.contains(pinned(p)) || changed.contains("\(p.citekey):\(p.authorIndex)")   // display-safe-exempt: 集合鍵，不輸出
            }
            let unchanged = pairings.filter { !landed($0) }
            for p in unchanged {
                skipped.append(("\(p.citekey):\(p.authorIndex):\(p.personKey)",   // display-safe-exempt: 下方回應時逐一 displaySafe
                                "作者位沒有被改寫（無法唯一定位該筆 work）——未歸戶、未寫 verdict"))
            }
            pairings.removeAll { !landed($0) }
        }
        var grouped: [String: Person] = [:]
        // R2 verify 第 1／4／6／12 列：作者位歸戶了而判定理由沒寫進去時要說出來——回應把它列在 judged 而不標，
        // 呼叫端會以為理由已持久化（正是 #636 要修的「被去重吃掉、回報卻成功」）。兩個來源：format 18 不寫第二個層級、
        // 同一配對已有同層級而理由不同的逐篇判定（含同一次呼叫裡的另一個作者位）。同一句理由不算沒寫：它已經在。
        var verdictNotRecorded: [String: String] = [:]
        var refuteCollisions = Set<String>()
        for p in pairings {
            guard var person = grouped[p.personKey] ?? byKey[p.personKey] else {
                throw ServiceError.notFound("person「\(displaySafeInvisible(p.personKey, max: 200))」")
            }
            let pin = "\(p.citekey):\(p.authorIndex):\(p.personKey)"   // display-safe-exempt: 集合鍵，不輸出
            if verdictSuppressed.contains(pin) {
                verdictNotRecorded[pin] = "作者位已歸戶；這個配對已有提名層的判定，逐篇判定與它並存需要 store format ≥ 19"
                    + "（本 store 是 \(storeFormat)），這次的理由沒有寫入"   // display-safe-exempt: Int
                continue
            }
            let ref = ResolutionLedger.record(judged: p, kind: kind)
            if ResolutionLedger.appendIfAbsent(ref, to: &person.references) {
                grouped[p.personKey] = person
            } else if !person.references.contains(where: {
                $0.verdictRecordKey == ref.verdictRecordKey && $0.kindByteKey == ref.kindByteKey
            }) {
                if isConfirm {
                    verdictNotRecorded[pin] = "作者位已歸戶；這個配對已有一筆理由不同的逐篇判定——同一層級的判定以配對去重，"
                        + "這次的理由沒有寫入（#636）"
                } else {
                    // refute 不動作者位，沒有東西落地——同一次呼叫的另一個位置已對同一配對寫下理由不同的否決，
                    // 這一筆照 spec 具名略過，不列在 refuted（R3 verify Codex／requirements）
                    refuteCollisions.insert(pin)
                }
            }
        }
        for p in pairings where refuteCollisions.contains("\(p.citekey):\(p.authorIndex):\(p.personKey)") {   // display-safe-exempt: 集合鍵
            skipped.append(("\(p.citekey):\(p.authorIndex):\(p.personKey)",   // display-safe-exempt: 下方回應時逐一 displaySafe
                            "同一次呼叫的另一個作者位已對這個配對寫下理由不同的否決——verdict 不帶位置、同一層級以配對去重，"
                            + "這一筆沒有寫入（#636）"))
        }
        pairings.removeAll { refuteCollisions.contains("\($0.citekey):\($0.authorIndex):\($0.personKey)") }   // display-safe-exempt: 集合鍵
        // ── 寫入前的最後一道：整個寫入集合逐筆 preflight，任一筆不過零寫入（#648）──
        for e in entriesToWrite { try store.preflightWrite(e) }
        for key in grouped.keys.sorted() { try store.preflightWrite(grouped[key]!) }
        // ── 寫入（entry → person verdict → rebuild）──
        for e in entriesToWrite {
            try store.writeEntry(e)
            wroteEntries += 1
        }
        for key in grouped.keys.sorted() { try store.writePerson(grouped[key]!) }
        // #627 R2：不再吞掉 rebuild 失敗——CLI 會照回應印「index 已重建」，吞掉就是一句假話。
        // 什麼都沒寫時不重建：損壞態的 store 本來就重建不了，那時的錯誤會蓋掉逐筆的具名略過。
        if wroteEntries > 0 || !grouped.isEmpty { do {
            try LibraryIndex(store: store).rebuild()
        } catch {
            // 略過的逐筆 id 不能被 rebuild 錯誤吞掉——損壞態的 store 正是會略過的那種 store。
            // 理由不在此重印：它們已對 JSON 出口消毒過，再逃一次會雙重跳脫（displaySafe 不冪等）
            // 已落地與略過的 id 都列出——那時寫入已落地，呼叫端要對得上帳。**多行、每個 id 一行**：兩面的
            // sink 每行截在 400，單行訊息會先把清單截掉（R4 verify）。計數與略過清單在前（R2 要保住的是略過）；
            // 內嵌的 rebuild 錯誤壓在 200，不佔掉整行。各清單至多 50 行，其餘一句概括。
            let cap = 50
            let lines = { (ids: [String]) -> String in
                var out = ids.prefix(cap).map { "\n  " + displaySafeInvisible($0, max: 200) }.joined()
                if ids.count > cap { out += "\n  …另 " + String(ids.count - cap) + " 筆" }
                return out
            }
            let doneWord = isConfirm ? "已判定" : "已否決"
            let skippedLines = lines(skipped.map(\.id))
            let doneLines = lines(pairings.map { $0.citekey + ":" + String($0.authorIndex) + ":" + $0.personKey })
            throw ServiceError.invalid("index rebuild 失敗（本批已改寫 \(wroteEntries) 筆 work、\(grouped.count) 筆 person 記錄；\(doneWord) \(pairings.count) 筆、略過 \(skipped.count) 筆、已是這個判定 \(alreadyJudged.count) 筆，逐筆如下）：\(displaySafeError(error, max: 200))\n略過（store 狀態不符，例如 work 或 person 無法唯一定位（重複、共用 id，或檔案寫入時會被拒）、work 不存在、作者位的歸戶與這次的主張不合）：\(skippedLines)\n\(doneWord)（已落地）：\(doneLines)")   // display-safe-exempt: wroteEntries／count 是 Int；doneWord 是字面；skippedLines／doneLines 已逐筆 displaySafeInvisible
        } }

        return try jsonString([
            isConfirm ? "judged" : "refuted": pairings.map { p -> [String: Any] in
                ["id": "\(displaySafe(p.citekey, max: 200)):\(p.authorIndex):"   // display-safe-exempt: authorIndex 是 Int
                    + "\(displaySafe(p.personKey, max: 200))",
                 "literal": displaySafe(p.literal, max: 300),
                 "judgement": displaySafe(p.judgement, max: 800)]
                    .merging(coexisting.contains("\(p.citekey):\(p.authorIndex):\(p.personKey)")   // display-safe-exempt: p.citekey、p.personKey：集合鍵
                             ? ["coexistsWith": "nominated"] : [:]) { a, _ in a }
                    .merging(verdictNotRecorded["\(p.citekey):\(p.authorIndex):\(p.personKey)"]   // display-safe-exempt: p.citekey、p.personKey：集合鍵
                                .map { ["verdictNotRecorded": $0] } ?? [:]) { a, _ in a }   // display-safe-exempt: 本函式組裝的固定訊息，只插 Int
            },
            "skipped": skipped.map {
                ["id": displaySafe($0.id, max: 200), "why": $0.why]   // display-safe-exempt: why 由本函式組裝，內含值已消毒
            },
            "entriesRewritten": wroteEntries,
            "personsRewritten": grouped.count,
            // #627 R4：已歸給同一個人的判定——目標狀態早已成立，沒有寫入也不是略過
            "alreadyJudged": alreadyJudged.map { displaySafe($0, max: 200) },
        ])
    }

    private func resolvePeopleCore(apply: [String]?, reject: [String]?,
                                   confirmTiers: [String]? = nil,
                                   rejectedRowsOut: inout [(rowID: String, personKey: String)]) throws -> String {
        let load = try store.load()
        // #232 design D5：已否決配對從 verdict references 現算（never stored），
        // resolver 在候選生成層排除**恰為**該配對——同 literal 他 entry 照提。
        let rejectedPairings = ResolutionLedger.rejectedPairings(people: load.people)
        // #303 design D3：confirmed 配對同源現算——confirmed-elsewhere tier 的資料源
        let confirmedPairings = ResolutionLedger.confirmedPairings(people: load.people)
        let report = PersonResolver.resolve(entries: load.entries, people: load.people,
                                            rejected: rejectedPairings,
                                            confirmed: confirmedPairings)
        let candidates = report.candidates
        // R1-fix B8：id 釘 person——`citekey:authorIndex` 不含 key，而 apply/reject
        // 在**新的一次解析**上憑 id 找候選：confirmed-elsewhere 讓提名成為 apply 的
        // 不動點後，兩次呼叫之間同一位置的提名可能改指**別人**，舊 id 會安靜套到
        // 新對象上。列出的 id 自此為三段 `citekey:authorIndex:personKey`；apply/reject
        // 收兩段（legacy，僅當該位置的提名仍唯一存在）或三段（釘住——person 不符
        // 即拒絕並指名兩造）。StoreKey 文法無冒號，三段切分無歧義。
        let withIDs = candidates.map { c -> (id: String, candidate: ResolutionCandidate) in
            (c.pinnedID, c)   // 複合鍵與 pin 都住在型別上（#236 R4／R3-5）
        }
        let byID = Dictionary(withIDs.map { ($0.id, $0.candidate) }, uniquingKeysWith: { first, _ in first })
        let byRowID = Dictionary(candidates.map { ($0.rowID, $0) }, uniquingKeysWith: { first, _ in first })
        let byKey = Dictionary(load.people.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })

        /// id → 候選（B8 的唯一解析點）。三段：byID 直查，miss 時若同位置存在
        /// 不同 person 的提名 → 顯式「提名已改指」錯誤；兩段：legacy 直查 rowID。
        // #624 R2 verify：重複 citekey（被支援的損壞態）下，兩個位置可以共用同一個三段 id。
        // 取第一筆會讓 CLI 說「不套用」的那一列被寫進 verdict——拒絕、不猜哪一筆。
        // #627：以 **citekey** 判斷而不是以 id 的出現次數——兩段 id、以及兩個位置 id 不同
        // 的情形，出現次數都抓不到，而它們同樣在猜是哪一筆 entry（#624 R2 的 idMultiplicity
        // 只涵蓋三段 id 恰好相同那一格）。
        let unlocatableCK = load.entries.unlocatableCitekeys
        // #641：apply 寫完 work 才寫 person 的 confirmed verdict、reject 只寫 person——person 那一格在寫入當下被拒時，
        // apply 留下已升格而沒有 verdict 的作者位。與 citekey 同一個語意：整批拒絕，在任何寫入之前
        let unlocatablePK = load.people.unlocatablePersonKeys
        func candidate(for id: String) throws -> ResolutionCandidate {
            let c = try locateCandidate(for: id)
            if unlocatablePK.contains(c.personKey) {
                throw ServiceError.invalid(
                    "候選 id「\(displaySafeInvisible(id, max: 200))」的 person「\(displaySafeInvisible(c.personKey, max: 200))」無法唯一定位"
                    + "（\(UnlocatableReason.person)）——"
                    + "整批拒絕、零寫入；先修好再套用（#641）")
            }
            return c
        }
        func locateCandidate(for id: String) throws -> ResolutionCandidate {
            if let ck = id.split(separator: ":").first.map(String.init), unlocatableCK.contains(ck) {
                throw ServiceError.invalid(
                    "候選 id「\(displaySafeInvisible(id, max: 200))」所在的 work 無法唯一定位"
                    + "（\(UnlocatableReason.work)）——"
                    + "整批拒絕；先修好再套用（#627／#641）")
            }
            if let c = byID[id] { return c }
            let parts = id.split(separator: ":")
            if parts.count == 3 {
                let rowID = "\(parts[0]):\(parts[1])"
                if let now = byRowID[rowID] {
                    throw ServiceError.invalid(
                        "候選 id「\(displaySafeInvisible(id, max: 200))」的提名已改指："
                        + "該位置現在提名的是「\(displaySafeInvisible(now.personKey, max: 200))」"
                        + "（tier \(now.tier.rawValue)）——重新列出候選後再決定")   // display-safe-exempt: now.tier.rawValue：tier.rawValue 封閉 enum
                }
            } else if parts.count == 2, let c = byRowID[id] {
                // #624 R1 verify：兩段形只指到位置、沒點名人。淘汰而得的唯一候選是「原本
                // 有別人、被否決後只剩它」——舊的兩段 id 可能是在否決之前拿到的，那時指的
                // 是另一個人。這一格要求三段形顯式點名，否則等於讓沒人點名過的人被寫入。
                if c.eliminatedPairings > 0 {
                    throw ServiceError.invalid(
                        "候選 id「\(displaySafeInvisible(id, max: 200))」指到淘汰而得的唯一候選"
                        + "「\(displaySafeInvisible(c.personKey, max: 200))」（此位置其他人選已被否決，"
                        + "沒有人點名過它）——請用三段形 citekey:authorIndex:personKey 顯式送（#624）")
                }
                // #760：同一個理由——共用的鍵裡姓的每一段都只有一個字母，多半是首字母，所以多半是另一個人；
                // 只給位置等於沒有人說過「就是他」。
                if c.initialAsFamilyOnly {
                    throw ServiceError.invalid(
                        "候選 id「\(displaySafeInvisible(id, max: 200))」指到只靠首字母當姓命中的候選"
                        + "「\(displaySafeInvisible(c.personKey, max: 200))」（共用的鍵裡姓的每一段都只有一個字母，"
                        + "多半是首字母而不是姓）——查證後請用三段形 citekey:authorIndex:personKey 顯式送（#760）")
                }
                return c   // legacy 兩段形——位置仍有唯一提名、且不屬於上面兩類時等價於未釘（apply 與 reject 同一條解析路徑）
            }
            throw ServiceError.notFound("候選 id「\(displaySafeInvisible(id, max: 200))」（先不帶 apply 列出候選）")
        }

        /// rowID 去重（保序）——LLM 消費端送重複 id 相當合理，而重複 id 曾把
        /// 同一配對的 verdict 寫成 N 筆、計數灌水 N 倍（verify F/S-6）。
        func dedupe(_ ids: [String]) -> [String] {
            var seen = Set<String>()
            return ids.filter { seen.insert($0).inserted }
        }

        // #232 verify NEW-2：verdict 需要 store format ≥ 8（writePerson 的 v8 gate
        // 是硬閘；這裡提前判是為了給對的錯誤形狀）。markerless legacy store 視同 1。
        let storeFormat = (try? StoreVersion.read(root: store.root)) ?? 1

        // reject（design D6）：**先驗證全部 rowID 再寫**；寫入 per-item 收容
        // （R7/M21 紀律——半批失敗要能對帳），rebuild 永遠嘗試（R9/M8）。
        if let rejectIDs = reject, !rejectIDs.isEmpty {
            // reject 的全部目的就是寫 verdict——format 不足時整個動作不可用，硬擋
            guard storeFormat >= 8 else {
                throw ServiceError.invalid(
                    "resolution verdict 需要 store format ≥ 8（本 store 是 \(storeFormat)）——"   // display-safe-exempt: storeFormat 是 Int
                    + "確認會碰這個 store 的 CLI/MCP/App 都已升級後，把 store.yaml 的 "
                    + "format: 改成 8")
            }
            let chosen = try dedupe(rejectIDs).map { try candidate(for: $0) }   // B8：釘 person
            // R4-1 協調用未截斷配對；R5：賦值移到寫入迴圈後（此處清空）——
            // 寫入失敗的配對不算「已否決」，讓同列 apply 被標 skipped 是假理由
            rejectedRowsOut = []
            // 同 person 多筆 verdict 收攏成一次寫入——writePerson 是整檔改寫。
            // appendIfAbsent：寫入邊界冪等，store 永不持有重複 verdict。
            var grouped: [String: Person] = [:]
            var rejectedByPerson: [String: [ResolutionCandidate]] = [:]
            for c in chosen {
                guard var p = grouped[c.personKey] ?? byKey[c.personKey] else {
                    throw ServiceError.notFound("person「\(displaySafeInvisible(c.personKey, max: 200))」")
                }
                ResolutionLedger.appendIfAbsent(ResolutionLedger.record(
                    .rejected, holderKind: .work, holder: c.citekey, literal: c.literal,
                    rule: ResolutionLedger.personRule(for: c.tier),
                    statement: "resolve reject：使用者否決此配對"), to: &p.references, allowCoexistence: storeFormat >= 19)
                grouped[c.personKey] = p
                rejectedByPerson[c.personKey, default: []].append(c)
            }
            var rejectWriteFailed: [String: String] = [:]
            for key in grouped.keys.sorted() {
                do { try store.writePerson(grouped[key]!) } catch {
                    rejectWriteFailed[displaySafe(key, max: 200)] =
                        displaySafeError(error, max: 512)
                }
            }
            // R5：協調配對在寫入之後、以落地者為準（過濾 rejectWriteFailed）
            let landed = chosen.filter { rejectWriteFailed[displaySafe($0.personKey, max: 200)] == nil }
            rejectedRowsOut = landed.map { ($0.rowID, $0.personKey) }
            var result: [String: Any] = [
                // 不誇報：只列 verdict 真的落地的配對（R8 紀律）
                // R4-8 三段 pinned 形；R5 raw 不截斷——citekey/personKey 受 load 端
                // StoreKey quarantine 把關（列表 id 同一 exempt 理由），截斷會讓
                // 超長 citekey 的回音 id 不可重用
                "rejected": landed.map { "\($0.citekey):\($0.authorIndex):\($0.personKey)" },   // display-safe-exempt: $0.citekey、$0.personKey、landed.map：StoreKey 受 quarantine 把關（#171）
                "personsRewritten": grouped.count - rejectWriteFailed.count,
            ]
            if !rejectWriteFailed.isEmpty { result["rejectWriteFailed"] = rejectWriteFailed }
            do {
                try LibraryIndex(store: store).rebuild()
            } catch {
                throw ServiceError.invalid(
                    "index rebuild 失敗：\(displaySafeError(error, max: 512))"
                    + "（本批已改寫 \(grouped.count - rejectWriteFailed.count) 筆 person；"
                    + "rejectWriteFailed \(rejectWriteFailed.count) 筆）")   // display-safe-exempt: 計數是 Int；error 已 displaySafe
            }
            return try jsonString(result)
        }
        guard let selected = apply else {
            // **#231：回應形狀由「候選陣列」改為物件。** 歧義（同一 literal 對到 2+ 人）
            // 先前與「沒人匹配」走同一條 continue，完全不留痕跡——而它才是需要人判斷的
            // 那個。陣列沒有地方放它，所以形狀必須改；`Server.swift` 的 tool description
            // 同步更新。

            // ## 上限必須量對軸（#236 R2）
            //
            // 第一版只限**列數**（50）。席位實測：**一筆**歧義即可產出 **758 KB**，
            // 而回應同時聲稱 `truncated: false` / `ambiguityTotal: 1`——比完全沒有上限
            // 更糟，因為那個 `false` 是會被 LLM 消費端信任的斷言。
            //
            // payload 有**三個**成長軸，列數只是其中一個：
            //
            // 1. **列數**：O(歧義位置數)
            // 2. **列寬**：`personKeys` 長度 O(同名人數)，無上界（實測 60）
            // 3. **每筆 people 的大小**：`names` × `displaySafe`，而 displaySafe 是
            //    repo 自己文件化的 **8 倍膨脹器**——`max: 200` 可以輸出 1600 字元
            //
            // 三個都要限，而且 `truncated` 要反映**整個回應**、不只 ambiguities 陣列。
            // ## 預算按**列**分配，不按 key（#236 R3 CRITICAL）
            //
            // 第一版用全域排序後 `prefix(peopleLimit)` 取 key，再逐列 `compactMap` 查表。
            // 後果：排序落在 60 名之後的列**refs 全被丟光，而列照樣印出來**——實測
            // 50 列中 47 列 `personRefs: []`。一筆記錄說「這個名字對到 2+ 人、請你
            // 判斷」，然後列出零個人。
            //
            // 更危險的是**恰好剩一個 ref** 的列：LLM 讀起來像「已解析的唯一命中」，
            // 而那筆記錄標著「不可套用」。`AmbiguousMatch.init?` 拒絕 `count < 2` 正是
            // 為了讓這個狀態在型別層不可表達——而序列化邊界把它又造了出來。
            //
            // 修法：**逐列吃預算，吃不下就整列不印**（計入截斷）。一列的 refs 要嘛
            // 完整（至少 2 個）、要嘛整列不存在——不留「半截的歧義」。
            // 三軸的**列數／列寬／筆數**都是計數，而真正要守的是**位元組**。
            // `max:` 的單位是 scalar，但膨脹後每個 scalar 在 JSON 裡最多 9 bytes
            // （`\u{XXXX}` 再被 JSON 逃脫反斜線）——靜態算計數永遠追不上內容。
            // 實測：三軸都設了上限，最壞仍是 125 KB。所以**逐列累加實際位元組**，
            // 超過預算就停——這是唯一與內容無關的界。
            // 一筆 person 條目——**建一次，量測與輸出共用同一份**。先前是「估算式」
            // 與「輸出」兩份規格各自演化，本輪就漂了 5.9 倍（見 `jsonBytes`）。
            var entryCache: [String: [String: Any]] = [:]
            func personEntry(_ raw: String) -> [String: Any] {
                if let e = entryCache[raw] { return e }
                let p = byKey[raw]
                let allNames = p?.names.all ?? []
                var d: [String: Any] = [
                    "key": displaySafe(raw, max: 200),
                    // `names` 是**最弱**的區辨欄位（正規化後相同才會歧義），而 displaySafe
                    // 是 8 倍膨脹器，所以壓得很低。
                    "names": allNames.prefix(Self.namesPerPerson).map { displaySafe($0, max: 80) },
                ]
                // 丟了才報，而且報**總數**不報「丟了幾個」——使用端要判斷的是「我看到的
                // 是不是全部」，那需要分母。缺席即「沒丟」。
                if allNames.count > Self.namesPerPerson { d["namesTotal"] = allNames.count }
                // **缺席就不輸出**，不要送空字串——那會讓「沒有 ORCID」與「ORCID 是
                // 空字串」在 JSON 上不再有分別（同本檔 :185／:375 的慣例）。
                if let o = p?.orcid { d["orcid"] = displaySafe(o.normalized, max: 60) }
                if let o = p?.openalex { d["openalex"] = displaySafe(o, max: 60) }
                if let x = p?.died { d["died"] = displaySafe(x, max: 40) }
                // 只看 current 會讓「只有已結束隸屬」的人看起來毫無隸屬資訊。
                // `endedUnknown`(#63)／`attested`(#70) 被 `isOpen` 正確排除在現職外，
                // 但那不代表沒有資訊。三種過去狀態**各自有自己的欄位名**——把觀測點
                // 叫成 end 是捏造（#236 R4）。
                //
                // **「former」只給宣稱已結束的段**（#663）：只被觀測到的段是 `observedAffiliation`／
                // `observedAffiliationAt`——被看到過不等於離開了，匯出端對這種人說 `undetermined`（#661）。
                // 混合情形兩組都送。舊鍵 `formerAffiliationAttested` 退場、不改語意沿用：讀它的呼叫端得到缺席，
                // 不是一個換了意思的值。推導只有 `TimelineOf.standing` 一份（與匯出端、CLI、App 同）。
                if let s = p?.profile.affiliations.standing {
                    if let a = s.current?.value {
                        d["currentAffiliation"] = displaySafe(a.displayName, max: 120)
                    } else {
                        if let ended = s.lastEnded {
                            d["formerAffiliation"] = displaySafe(ended.value.displayName, max: 120)
                            if let e = ended.range.end { d["formerAffiliationEnd"] = displaySafe(e, max: 40) }
                            else if ended.range.endedUnknown { d["formerAffiliationEnd"] = "unknown" }
                        }
                        if let seen = s.lastObserved {
                            d["observedAffiliation"] = displaySafe(seen.value.displayName, max: 120)
                            if let a = seen.range.attested.max() { d["observedAffiliationAt"] = displaySafe(a, max: 40) }
                        }
                    }
                }
                entryCache[raw] = d
                return d
            }
            // change `resolution-verdict-states`（#619）：歧義條目也揭露查過未決的次數（跨它的全部人選加總）
            let ambiguityUndecided = ResolutionLedger.undecidedChecks(holders: load.people.map { ($0.key, $0.references) })
            func ambiguityRow(_ a: AmbiguousMatch, _ refs: [String]) -> [String: Any] {
                let checks = a.personKeys.reduce(0) {
                    $0 + ResolutionLedger.undecidedChecks(in: ambiguityUndecided, holder: a.citekey, literal: a.literal, judgedKey: $1)
                }
                // #760：refs 與 personKeys 的前綴逐位對應；key 只用來挑，送出的是 ref
                let initialRefs = zip(a.personKeys, refs)
                    .filter { a.initialAsFamilyOnlyKeys.contains($0.0) }.map(\.1)
                var row: [String: Any] = [
                    "entryID": a.entryID.uuidString,   // display-safe-exempt: UUID 的 uuidString 恆為 [0-9A-F-]
                    "citekey": displaySafe(a.citekey, max: 200),
                    "authorIndex": a.authorIndex,
                    "literal": displaySafe(a.literal, max: 400),
                    // ref 而非 key —— 見 `people` 的說明。送出的是**生成的** ref，
                    // store 衍生的 `personKeys` 只當查表鍵、不進輸出。
                    "personRefs": refs,   // display-safe-exempt: 生成的 ref（`p0`/`p1`…，恆為 [a-z0-9]）
                    // #303：碰撞發生在哪個提名層（initials 碰撞 ≠ exact 同名）
                    "tier": a.tier.rawValue,   // display-safe-exempt: 封閉 enum rawValue
                    // #760：`personRefs` 裡只靠「首字母當姓」命中的那幾個
                    "initialAsFamilyOnlyRefs": initialRefs,   // display-safe-exempt: initialRefs 是 `refs` 的子集，同上
                ]
                if checks > 0 { row["undecidedChecks"] = checks }
                return row
            }

            var refByKey: [String: String] = [:]
            var rows: [(AmbiguousMatch, [String])] = []
            var droppedRows = 0
            var anyRefsTruncated = false
            var bytes = 0
            for a in report.ambiguities.prefix(Self.ambiguityLimit) {
                let wanted = Array(a.personKeys.prefix(Self.refsPerAmbiguity))
                if wanted.count < a.personKeys.count { anyRefsTruncated = true }
                let newKeys = wanted.filter { refByKey[$0] == nil }
                // 暫定 ref：與下方真正指派用同一條規則，讓量到的就是會送出去的那份
                var provisional = refByKey
                for (i, k) in newKeys.enumerated() { provisional[k] = "p\(refByKey.count + i)" }
                let cost = Self.jsonBytes(ambiguityRow(a, wanted.compactMap { provisional[$0] }))
                    + newKeys.reduce(0) { $0 + Self.jsonBytes(personEntry($1)) }
                guard refByKey.count + newKeys.count <= Self.peopleLimit,
                      bytes + cost <= Self.ambiguityByteBudget else {
                    droppedRows += 1   // 預算容不下這一列的**全部**候選 → 整列不印
                    continue
                }
                bytes += cost
                refByKey = provisional
                rows.append((a, wanted))
            }
            let shown = rows.map(\.0)
            let shownRefKeys = rows.map(\.1)
            let refKeys = refByKey.keys.sorted()

            // ## candidates 那一半也要位元組預算（#236 R4 CRITICAL）
            //
            // 先前只有列數上限。`id` 是 `"<citekey>:<index>"`，citekey 是原始 store
            // 內容而 `StoreKey.pattern` 沒有長度上限——單列實測 1,208,606 bytes。
            // `id` 不能截斷（那是 `--apply` 的把手），所以吃不下的**整列不印**。
            // #232 design D7：三態計數（derived, never stored）。counts 掛在每個
            // 候選列上（該列所屬 rule 的計數——v1 恰一類 author-name-exact），
            // pendingTotal 頂層可見（censoring 不可隱藏）。**無比率欄位**——校準
            // 報計數不報比率，形狀上就不給（WoS/Crossref 不獨立，比率邀請貝氏相乘）。
            // R1-fix B2：pending 依候選自己的 tier-rule 分桶——四 tier 的待判量
            // 各自可見，不混進 exact 的校準史
            let activeTriples = candidates.map { c in
                (pairing: ResolutionPairing(holderKind: .work, holder: c.citekey,
                                            literal: c.literal, judgedKey: c.personKey),
                 rule: ResolutionLedger.personRule(for: c.tier))
            }
            let countsByRule = ResolutionLedger.counts(
                people: load.people, candidates: activeTriples)
            func countsJSON(_ rule: String) -> [String: Any] {
                let c = countsByRule[rule] ?? (confirmed: 0, rejected: 0, undecided: 0, pending: 0)
                return ["confirmed": c.confirmed, "rejected": c.rejected, "undecided": c.undecided, "pending": c.pending]
            }
            var candidateRows: [[String: Any]] = []
            var candidateBytes = 0
            var candidatesDropped = 0
            let unlocatableCK = load.entries.unlocatableCitekeys   // #627
            let unlocatablePK = load.people.unlocatablePersonKeys   // #641
            // change `resolution-verdict-states`（#619）：查過未決的配對照常提名，但揭露查過幾次——
            // CLI 的篩選式 --apply 據此排除；MCP 的 apply 是逐 id 顯式指名，不排除（同 #624 的面不對稱）
            let undecidedChecks = ResolutionLedger.undecidedChecks(holders: load.people.map { ($0.key, $0.references) })
            for pair in withIDs.prefix(Self.candidateLimit) {
                var row: [String: Any] = [
                    "id": pair.id,   // display-safe-exempt: 三段形 "<citekey>:<index>:<personKey>"——citekey 與 personKey 都受 load 端 StoreKey quarantine 把關（#171／R3-5）
                    "citekey": displaySafe(pair.candidate.citekey, max: 200),
                    "authorIndex": pair.candidate.authorIndex,
                    "literal": displaySafe(pair.candidate.literal, max: 400),
                    "personKey": displaySafe(pair.candidate.personKey, max: 200),
                    "reason": displaySafe(pair.candidate.reason, max: 400),
                    // #303 design D4：提名層（additive）——rawValue 是封閉四值的固定字面
                    "tier": pair.candidate.tier.rawValue,   // display-safe-exempt: 封閉 enum rawValue，非 store 衍生
                    // #624：淘汰而得的唯一候選（>0）——原本只寫在 reason 裡，程式讀不到。
                    // CLI 的篩選式批次據此排除；MCP 的 apply 是逐 id 顯式指名，不排除
                    "eliminatedPairings": pair.candidate.eliminatedPairings,
                    // #760：只靠「首字母當姓」的鍵命中——兩段 id 指不到它、CLI 的篩選式批次不套用它
                    "initialAsFamilyOnly": pair.candidate.initialAsFamilyOnly,
                    "counts": countsJSON(ResolutionLedger.personRule(for: pair.candidate.tier)),
                ]
                // #627 R1：citekey 在 store 裡不只一筆——apply／reject 這個 id 會整批拒絕。
                // 列表先標出來，呼叫端不必送出去才知道（CLI 列表的 ⟨citekey 重複⟩ 同一件事）
                if unlocatableCK.contains(pair.candidate.citekey) { row["unlocatableCitekey"] = true }
                // #641：person 那一格同理——apply／reject 這個 id 會整批拒絕、judge／refute／undecided 該筆略過
                if unlocatablePK.contains(pair.candidate.personKey) { row["unlocatablePersonKey"] = true }
                let n = ResolutionLedger.undecidedChecks(in: undecidedChecks, holder: pair.candidate.citekey,
                                                         literal: pair.candidate.literal,
                                                         judgedKey: pair.candidate.personKey)
                if n > 0 { row["undecidedChecks"] = n }
                let cost = Self.jsonBytes(row)
                guard candidateBytes + cost <= Self.candidateByteBudget else {
                    candidatesDropped += 1
                    continue
                }
                candidateBytes += cost
                candidateRows.append(row)
            }
            // 已否決**獨立成段、不隱藏**（design D7，verify 修訂）：曾把沉底列附進
            // `candidates` 陣列——列數超過文件宣稱的上限、`candidateTotal` 小於
            // 陣列長度、且沉底列沒有 id/reason 鍵（消費端無條件讀就炸）。改為
            // 頂層 `rejected` 陣列：candidates 形狀均勻、各自的 *Total 誠實。
            // **預算獨立**——先前共用候選預算且「沉底者先被擠掉」，等於最可能被
            // 截斷的正是記載人類決定的那段（verify DA (c)）。
            // 名單由 `observedRejections` 給——CLI 面用同一個來源（mcp-cli-parity）。
            // 同 entry 同 literal 的每個作者位置各一列（verify C-4）。
            let sunkAll = ResolutionLedger.observedRejections(people: load.people,
                                                              entries: load.entries)
            var rejectedRows: [[String: Any]] = []
            var rejectedBytes = 0
            var rejectedRowsDropped = 0
            for sunk in sunkAll.prefix(Self.candidateLimit) {
                let row: [String: Any] = [
                    "citekey": displaySafe(sunk.citekey, max: 200),
                    "authorIndex": sunk.authorIndex,
                    "literal": displaySafe(sunk.literal, max: 400),
                    "personKey": displaySafe(sunk.judgedKey, max: 200),
                    "verdict": "rejected",   // display-safe-exempt: 常數
                    "counts": countsJSON(sunk.rule),   // 該列**自己的** rule 的計數（verify S-4）
                ]
                let cost = Self.jsonBytes(row)
                guard rejectedBytes + cost <= Self.candidateByteBudget else {
                    rejectedRowsDropped += 1
                    continue
                }
                rejectedBytes += cost
                rejectedRows.append(row)
            }
            rejectedRowsDropped += max(0, sunkAll.count - Self.candidateLimit)
            // malformed verdict **必須可見**（lossless-intake「丟棄必須可見」；
            // verify G）：一筆解析不了的 verdict 既不計數也不抑制——不報出來，
            // 「判定壞了」與「沒判過」就成了同一個觀察。store 閘已拒收新寫入的
            // malformed；這裡涵蓋手改檔與他庫匯入。
            let malformedAll = ResolutionLedger.malformedVerdicts(people: load.people)
            let verdictMalformed = malformedAll.prefix(20).map { displaySafe($0, max: 300) }
            // 第四種丟棄：`people[ref]["names"]` 的 `prefix(2)`（#236 R4）。先前只算
            // 三軸（rows／refs／candidates），於是一個「每人五個異名、全部只送兩個」
            // 的回應仍宣稱 `truncated: false`——旗標按**自己的定義**說謊（下方 :745
            // 寫的是「整個回應……任一被截都算」），與 R3 抓到的 candidates 同型。
            let anyNamesDropped = refKeys.contains { (byKey[$0]?.names.all.count ?? 0) > Self.namesPerPerson }
            let truncated = report.ambiguities.count > Self.ambiguityLimit
                || anyRefsTruncated
                || droppedRows > 0
                || anyNamesDropped
            // 零候選 + 有 quarantine ＝ 無法判定（#294）。本 payload 已有
            // `candidateRowsDropped`／`rejectedTotal` 這類「我看到的是不是全部」的
            // 欄位——同一條紀律，只是先前漏了「讀不進來」這個來源。
            if candidateRows.isEmpty { try assertEmptinessIsDeterminable("resolve-people") }
            var payload: [String: Any] = [
                "candidates": candidateRows,
                "candidateRowsDropped": candidatesDropped,
                // 已否決獨立成段（排在 candidates 之後的閱讀順序由 tool description
                // 交代）；rejectedTotal 給分母——「我看到的是不是全部」需要它。
                "rejected": rejectedRows,
                "rejectedTotal": sunkAll.count,
                "rejectedRowsDropped": rejectedRowsDropped,
                // 未處理量頂層可見（design D7）——「還沒查」是 censoring，藏起來
                // 會讓計數看起來比實際完整。
                "pendingTotal": countsByRule.values.reduce(0) { $0 + $1.pending },
                "undecidedTotal": countsByRule.values.reduce(0) { $0 + $1.undecided },
                // **區辨欄位只送一次**（`people`），`ambiguities` 只帶 ref。先前每筆歧義
                // 都內嵌完整的 person 區塊——verify 席實測 201 筆產出 176 KB（約 44k
                // tokens），其中 201 份是同一區塊的逐字複本。MCP 結果直灌 LLM context，
                // 這是本 repo 明文的威脅模型（`TerminalOutputSafetyTests`：「MCP/LLM
                // context 的無上限灌注同型」）。
                //
                // ## 索引鍵是**不透明 ref**，不是消毒後的 person key
                //
                // 第一版用 `displaySafe(k)` 當 dictionary key —— **那會讓整個 MCP
                // process trap**（#236 R2，三個 lens 各自重現）：
                //
                // - `Dictionary(uniqueKeysWithValues:)` 對重複鍵是 **precondition
                //   failure（SIGTRAP）**，不是可捕捉的 error
                // - `displaySafe` 在 `max` 處截斷 → **非單射**
                // - `StoreKey.pattern` **沒有長度上限**
                //
                // 於是兩個共用 200 字元前綴的**合法** key 就能讓 server 崩潰，且只需
                // 兩次 `akashic_add_person` + 一筆 entry 即可觸發，之後每次呼叫都再崩。
                //
                // 根因是把**消毒函數當成識別函數**——`displaySafe` 的目的是安全顯示，
                // 不是保持區別，而這兩個目標在多對一的映射上直接衝突。ref 把兩者
                // 分開：ref 負責識別（生成即唯一），`key` 欄位負責顯示（消毒後）。
                //
                // 只為**實際回傳**的那些歧義建 `people`（`shown`），不是全部——否則
                // 上限只擋住較瘦的一半，而 `people` 條目比 `ambiguities` 條目肥。
                // 條目由上方的 `personEntry` 建（**量測與輸出同一份**），這裡只做
                // ref→條目的對應。ref 由生成器發，彼此必不同，故 `uniqueKeysWithValues`
                // 安全——用 `displaySafe(key)` 當鍵才會 trap。
                // unique-keys: ref 由生成器發、彼此必不同
                "people": Dictionary(uniqueKeysWithValues:
                    refKeys.map { (refByKey[$0]!, personEntry($0)) }),
                "ambiguityRowsDropped": droppedRows,
                "ambiguities": shown.enumerated().map { (i, a) in
                    ambiguityRow(a, shownRefKeys[i].compactMap { refByKey[$0] })
                },
                // **整個回應**的截斷旗標。任一軸被截都算——列數／每列 ref 數／異名數／
                // 位元組預算（兩半各自的），以及 candidates 的列數上限。
                // 每次漏算一軸，這個 `false` 就是一句會被 LLM 消費端信任的假話。
                "truncated": truncated
                    || withIDs.count > Self.candidateLimit
                    || candidatesDropped > 0
                    || rejectedRowsDropped > 0
                    || malformedAll.count > verdictMalformed.count,
                "candidateTotal": withIDs.count,
                "ambiguityTotal": report.ambiguities.count,
            ]
            // 缺席即「沒有 malformed」——空陣列不佔 payload（同 orcid 缺席不輸出的慣例）
            if !verdictMalformed.isEmpty {
                payload["verdictMalformed"] = Array(verdictMalformed)
                payload["verdictMalformedTotal"] = malformedAll.count
            }
            return try jsonString(payload)
        }
        let chosen = try selected.map { try candidate(for: $0) }   // B8：釘 person
        // #307：寬鬆 tier 的顯式承認——per-id 顯式不等於 tier 覺察（id 可手構、
        // 可從舊列表複製），apply 集含寬鬆 tier 候選時該 tier 必須列在
        // confirm_tiers，否則整批拒絕（零寫入）並指名缺席 tier。exact 免承認。
        let acknowledged = Set((confirmTiers ?? []).compactMap { ResolutionTier(rawValue: $0) })
        if let bad = (confirmTiers ?? []).first(where: { ResolutionTier(rawValue: $0) == nil }) {
            throw ServiceError.invalid(
                "confirm_tiers「\(displaySafeInvisible(bad, max: 60))」不是提名層——合法值："
                + ResolutionTier.allCases.map(\.rawValue).joined(separator: " / "))
        }
        let unacknowledged = Set(chosen.map(\.tier))
            .subtracting([.exact]).subtracting(acknowledged)
        if !unacknowledged.isEmpty {
            let need = unacknowledged.map(\.rawValue).sorted().joined(separator: "、")
            throw ServiceError.invalid(
                "apply 集含寬鬆提名層（\(need)）——請在 confirm_tiers 列出以顯式承認"   // display-safe-exempt: need：封閉 enum rawValue
                + "（寬鬆層 apply 前必查證；exact 免承認）")
        }
        let applied = PersonResolver.apply(chosen, to: load.entries)
        var written = 0
        var writeFailed: [String: String] = [:]
        // #627 R1／R2：apply 真的改到的作者位（以位置為單位，不以 citekey——同一筆 work 兩個候選、
        // 只改到一個時，另一個不能連帶算成已套用）。apply 會略過它無法唯一定位的格——那些候選
        // 沒有歸戶，就不得寫 confirmed verdict，也不得報成 applied。
        let changedSlots = PersonResolver.changedSlots(before: load.entries, after: applied)
        let slot = { (c: ResolutionCandidate) in "\(c.citekey):\(c.authorIndex)" }   // display-safe-exempt: 集合鍵，不輸出
        // R7（R6-verify M21）：per-item 收容——單筆 encode 拒寫不中斷批次、
        // index 照 rebuild、失敗照實回報
        for (before, after) in zip(load.entries, applied) where before != after {
            do {
                try store.writeEntry(after)
                written += 1
            } catch {
                writeFailed[after.citekey] = displaySafeError(error, max: 512)
            }
        }
        let notApplied = chosen.filter { !changedSlots.contains(slot($0)) }
        // #232 design D6：apply 的**同一動作**內寫 resolution-confirmed——只寫
        // entry 改寫成功的那些（誇報 verdict 比漏寫更糟：ledger 會宣稱一次沒有
        // 發生的歸戶）。verdict 落在被判定的 person 上，經既有 writePerson 閘。
        var confirmWriteFailed: [String: String] = [:]
        var confirmGrouped: [String: Person] = [:]
        // format < 8 的 store：apply 照常歸戶（那是它既有的職責），confirmed verdict
        // **跳過並在回應揭露**——把基本歸戶綁死在格式遷移上是錯的耦合，但跳過不說
        // 就是 ledger 靜默少記（verify NEW-2 的降級要 loud）。
        let verdictsSkippedNote: String? = storeFormat >= 8 ? nil :
            "store format \(storeFormat) < 8——resolution-confirmed 未記錄；"
            + "全部 binary 升級後把 store.yaml 的 format: 改成 8，之後的 apply 會記錄 verdict"
        for c in chosen where changedSlots.contains(slot(c))
                && writeFailed[c.citekey] == nil && verdictsSkippedNote == nil {
            guard var p = confirmGrouped[c.personKey] ?? byKey[c.personKey] else {
                // 候選的 personKey 恆來自 load.people——走到這裡是內部不變式破了，
                // 靜默 continue 會吞掉一筆該寫的 verdict（verify GAP-12）
                throw ServiceError.notFound("person「\(displaySafeInvisible(c.personKey, max: 200))」")
            }
            ResolutionLedger.appendIfAbsent(ResolutionLedger.record(
                .confirmed, holderKind: .work, holder: c.citekey, literal: c.literal,
                rule: ResolutionLedger.personRule(for: c.tier),
                statement: "resolve apply：使用者確認歸戶"), to: &p.references, allowCoexistence: storeFormat >= 19)
            confirmGrouped[c.personKey] = p
        }
        for key in confirmGrouped.keys.sorted() {
            do { try store.writePerson(confirmGrouped[key]!) } catch {
                confirmWriteFailed[displaySafeInvisible(key, max: 200)] =
                    displaySafeError(error, max: 512)
            }
        }
        // R9（R8-verify M8）：rebuild 擲錯不得吞掉 writeFailed 報告
        do {
            try LibraryIndex(store: store).rebuild()
        } catch {
            // #627 R2：沒套用的候選也列出——index 重建失敗時它們不能跟著消失
            let notAppliedIDs = notApplied.map {
                displaySafeInvisible($0.citekey, max: 200) + ":" + String($0.authorIndex) + ":" + displaySafeInvisible($0.personKey, max: 200)
            }.joined(separator: "、")
            // R10（R9-verify L17）：附已改寫數——operator 才能對帳磁碟狀態。
            // confirmWriteFailed 一併列（verify GAP-11——漏了它，rebuild 失敗那次
            // 「verdict 沒落地」的報告就整個消失）。
            throw ServiceError.invalid(
                "index rebuild 失敗：\(displaySafeError(error, max: 512))（本批已改寫 \(written) 檔；writeFailed \(writeFailed.count) 筆：\(writeFailed.map { "\(displaySafeInvisible($0.key, max: 200))（\($0.value)）" }.sorted().joined(separator: "; "))；confirmWriteFailed \(confirmWriteFailed.count) 筆：\(confirmWriteFailed.keys.sorted().joined(separator: "、"))；未套用 \(notApplied.count) 筆：\(notAppliedIDs)）")   // display-safe-exempt: written 是 Int；writeFailed 值與 confirmWriteFailed 鍵在插入時已 displaySafe（不冪等，不再包）；notAppliedIDs 已逐筆 displaySafeInvisible
        }
        // R8（R7-verify L15）：applied 不誇報——排除寫入失敗的候選
        // R3-1 附帶：applied 回音同列表三段 pinned 形；R5 raw 不截斷（同 rejected
        // 回音理由——StoreKey 受 quarantine 把關）
        let appliedActual = chosen.filter { changedSlots.contains(slot($0)) && writeFailed[$0.citekey] == nil }
            .map { "\($0.citekey):\($0.authorIndex):\($0.personKey)" }   // display-safe-exempt: $0.citekey、$0.personKey：StoreKey 受 quarantine 把關（#171）
        var result: [String: Any] = ["applied": appliedActual, "entriesRewritten": written]
        // #627 R1：沒套用的候選具名回報——不說就與「套用了」在回應裡長得一樣
        if !notApplied.isEmpty {
            result["notApplied"] = notApplied.map {
                "\($0.citekey):\($0.authorIndex):\($0.personKey)"   // display-safe-exempt: $0.citekey、$0.personKey：StoreKey 受 quarantine 把關（#171）
            }
            result["notAppliedReason"] = "這幾筆的作者位沒有被改寫（entry 無法唯一定位，"
                + "或作者位已不是候選的 literal）——未歸戶、未寫 verdict"
        }
        // subscript 賦值建字典——**不用** `Dictionary(uniqueKeysWithValues:)`：
        // displaySafe 截斷非單射，兩個共 200 字元前綴的合法 citekey 會碰撞成同鍵，
        // uniqueKeysWithValues 對重複鍵是 SIGTRAP（verify S-2；#236 R2 同型）。
        if !writeFailed.isEmpty {
            var safe: [String: String] = [:]
            // 值在插入時已 displaySafe——不再包（displaySafe 不冪等）；只消毒原始 key
            for (k, v) in writeFailed { safe[displaySafe(k, max: 200)] = v }
            result["writeFailed"] = safe
        }
        // verdict 寫入失敗**獨立回報**——entry 已改寫成功、只有 confirmed ref 沒落地
        // 的狀態必須可見（靜默會讓 ledger 少算一筆已發生的歸戶）。
        if !confirmWriteFailed.isEmpty { result["confirmWriteFailed"] = confirmWriteFailed }
        if let note = verdictsSkippedNote, !chosen.isEmpty {
            result["verdictsSkipped"] = note   // display-safe-exempt: 常數模板 + Int
        }
        return try jsonString(result)
    }

    /// 建一筆 work。`doi`／`pmid`／`isbn` 於 #394 加入——**這是本專案識別碼寫入面的
    /// 最後一格**（`mcp-cli-parity` 的「識別碼寫入面的裁決」那一節）。
    ///
    /// 理由與同日的 venue／organization 三格相同：欄位、型別、正規化都已存在，只差
    /// 一個參數；而建檔時本來就知道論文的 DOI。少了它得「先建再遷移」——而遷移只從
    /// `fields` 殘留搬值，所以要先把 DOI 寫進 `fields` 再跑一次遷移，兩步都不直觀。
    ///
    /// **識別碼走結構化欄位，不走 `fields`**：兩者同時可用時 `canonicalDOIs` 的既有
    /// 立場是「結構化那個才是正典」。呼叫端若把 DOI 塞進 `fields` 仍然有效（那是殘留，
    /// 遷移會處理），但**這條路直接寫到正典位置**。
    // MARK: - create（單筆＝批次的薄包裝，#455）

    /// 一筆待建記錄。CLI `create-entry --format json` 的元素、MCP `akashic_create_entry` 的參數，
    /// **兩面同一個形**——先前 CLI 自己有一份同名 struct 再逐欄轉呼叫（#455 起搬到這裡）。
    public struct EntryDraft: Equatable {
        public var type: String
        public var title: String
        public var authors: [String]
        public var date: String?
        public var fields: [String: String]
        public var doi: [String]
        public var pmid: [String]
        public var isbn: [String]
        /// 呼叫端指定的記錄 id（省略即新 UUID）。目的檔位置由它決定（entities 佈局檔名是 UUID）——
        /// 測試用它把某一筆的目的檔占住以注入 I/O 失敗；匯入類呼叫端要冪等重跑時也用得到。
        public var id: UUID?
        public init(type: String, title: String, authors: [String] = [], date: String? = nil,
                    fields: [String: String] = [:], doi: [String] = [], pmid: [String] = [],
                    isbn: [String] = [], id: UUID? = nil) {
            self.type = type; self.title = title; self.authors = authors; self.date = date
            self.fields = fields; self.doi = doi; self.pmid = pmid; self.isbn = isbn; self.id = id
        }
    }

    /// `createEntries` 的回報。**可預期的失敗不在這裡**——它們在動磁碟前就整批 throw；這裡只有
    /// 磁碟層的逐筆結果（`lossless-intake` 執行細節 3：部分寫入必須把已寫的與失敗的都列出來）。
    public struct BatchCreateReport: Equatable {
        public struct Created: Equatable {
            public let index: Int; public let citekey: String; public let id: UUID
        }
        public struct WriteFailure: Equatable {
            public let index: Int; public let title: String; public let citekey: String; public let error: String
        }
        /// #637：這一筆的 DOI 已在庫（或同一批稍早的一筆已用過）。**只回報、不拒絕**：DOI 相等依 `identity-is-judged-not-matched`
        /// 足以判定指的是同一篇，但 erratum 會與原文共用 DOI（識別碼終結指涉、不終結描述），拒絕會讓這類合法記錄建不進來。
        /// 要不要合併是攣生管線的事；要在建檔之前看到命中，用 `dryRun`。
        public struct DOIHit: Equatable {
            public let index: Int; public let citekey: String; public let doi: String; public let existing: [String]
        }
        public var created: [Created] = []
        public var writeFailures: [WriteFailure] = []
        public var doiHits: [DOIHit] = []
        /// 作品已寫入、索引沒有更新時的原因（已消毒）。只擲錯的話呼叫端拿不到剛產生的 citekey，重試會建出重複的作品（#893）。
        public var indexFailure: String?
        public init() {}
    }

    /// 批次 create（#455）：**一次** `load()`、逐筆驗證（零寫入）、逐筆 `writeEntryExclusive`、**一次** rebuild。
    ///
    /// 失敗語意（使用者裁決 2026-09-03）：
    /// - **可預期的失敗整批擋**：type 值域、識別碼形狀、欄位鍵、citekey 目的檔、format 閘、encode——任一筆
    ///   不過就 `ServiceError.invalid("第 N 筆「title」：…")`，此時**沒有任何檔被動過**。
    /// - **I/O 失敗逐筆收容**：exclusive 寫入失敗的那一筆進 `writeFailures`，其餘照寫；rebuild 照跑——
    ///   index 必須反映已落地的那些，否則「部分寫入」上再疊一層「index 過期」。
    ///
    /// 批次內的 citekey 唯一性：`Citekey.generate(existing:)` 看到的 `existing` **逐筆累積**——這是單筆版本
    /// 不會遇到的情況（同作者同年兩筆會撞成同一鍵）。preflight 與寫入端同一個 `assertEntryWritable`。
    ///
    /// `dryRun`（#637 R2）：跑完驗證與 DOI 命中比對後即返回，**不寫**——命中要在建檔之前看得到（`disambiguate-before-irreversible-writes`：
    /// 可以事前識別的歧義不得留到寫入之後）。乾跑時同批的其他筆算作「會被建的」，實寫時只算真的寫成功的。
    public func createEntries(_ drafts: [EntryDraft], dryRun: Bool = false) throws -> BatchCreateReport {
        guard !drafts.isEmpty else { throw ServiceError.invalid("drafts 不得為空") }
        let load = try store.load()
        // quarantined 檔 basename 佔住 citekey（Phase 1 合約：quarantined 檔永不被自動覆寫）
        var existing = Set(load.entries.map(\.citekey))
        for q in load.quarantined where q.file.hasPrefix("entries/") {
            let basename = String(q.file.dropFirst("entries/".count)).lowercased()
            if basename.hasSuffix(".yaml") {
                existing.insert(String(basename.dropLast(".yaml".count)))
            }
        }
        // format 只在某個閘真的需要時才讀、整批共用一次（同 assertOrganizationWritable 的 lazy 紀律）
        var cachedFormat: Int?
        let root = store.root
        let gateFormat: () throws -> Int = {
            if let c = cachedFormat { return c }
            let f = try StoreVersion.read(root: root); cachedFormat = f; return f
        }
        // 1. 逐筆驗證，零寫入
        var planned: [Entry] = []
        for (i, d) in drafts.enumerated() {
            do {
                planned.append(try validatedEntry(from: d, existing: &existing, format: gateFormat))
            } catch {
                throw ServiceError.invalid(
                    "第 \(i + 1) 筆「\(displaySafeInvisible(d.title, max: 120))」：\(displaySafeError(error, max: 400))——整批拒絕，零寫入")   // display-safe-exempt: i：Int；title 以性質逃脫（R28 E2E：TAG 字元曾原樣進 MCP 錯誤）
            }
        }
        var report = BatchCreateReport()
        // #637：DOI 命中既有記錄（或同一批稍早的一筆）時具名回報。比對走 `canonicalDOIs` 的正規形。
        // 比對表取 entities/ 那份（#709 R2 verify：一對 legacy 拷貝先前讓命中印成「已在：k、k」）；citekey 的佔用（上面的 `existing`）
        // 仍看完整的 load——legacy 檔的 citekey 在磁碟上佔著那個檔名
        var citekeysByDOI: [String: [String]] = [:]
        for e in load.withoutShadowedLegacyCopies().entries { for d in e.canonicalDOIs { citekeysByDOI[d.normalized, default: []].append(e.citekey) } }
        func recordHits(_ i: Int, _ e: Entry) {
            for d in e.canonicalDOIs {
                if let hits = citekeysByDOI[d.normalized], !hits.isEmpty {
                    report.doiHits.append(.init(index: i, citekey: e.citekey, doi: d.normalized, existing: hits))
                }
            }
            for d in e.canonicalDOIs { citekeysByDOI[d.normalized, default: []].append(e.citekey) }
        }
        if dryRun {
            for (i, entry) in planned.enumerated() { recordHits(i, entry) }
            return report
        }
        let index = LibraryIndex(store: store)
        let update = index.prepareUpdates(planned, inserting: true)
        // 2. 逐筆寫（exclusive：目的檔存在 fail-closed），I/O 失敗收容。命中只對寫成功的那筆報、也只把寫成功的那筆加進比對表——
        //    寫入失敗的同批記錄不在 store 裡，不得被後面的記錄當成「已在庫」（#637 R2 verify）
        for (i, entry) in planned.enumerated() {
            do {
                _ = try store.writeEntryExclusive(entry)
                report.created.append(.init(index: i, citekey: entry.citekey, id: entry.id))
                recordHits(i, entry)
            } catch {
                report.writeFailures.append(.init(index: i, title: entry.title, citekey: entry.citekey,
                                                  error: displaySafeError(error, max: 512)))
            }
        }
        // 3. 一次 rebuild（有寫入才跑）
        if !report.created.isEmpty {
            do {
                try index.updateAfterWrite(report.writeFailures.isEmpty ? update : nil)
            } catch {
                report.indexFailure = displaySafeError(error, max: 512)
            }
        }
        return report
    }

    /// 單筆驗證：從 draft 算出可寫的 `Entry`，並把它的 citekey 加進 `existing`。**不動磁碟**。
    private func validatedEntry(from d: EntryDraft, existing: inout Set<String>,
                                format: () throws -> Int) throws -> Entry {
        guard !d.type.trimmingCharacters(in: .whitespaces).isEmpty,
              !d.title.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw ServiceError.invalid("type 與 title 不可為空")
        }
        let family = d.authors.first.flatMap { $0.split(separator: " ").last.map(String.init) }
        let citekey = Citekey.generate(
            familyName: family, year: d.date, title: d.title, existing: existing)
        // 最後防線：legacy 目的檔已存在（含 quarantined/大小寫別名）→ 拒寫
        guard !FileManager.default.fileExists(atPath: store.entryURL(citekey: citekey).path) else {
            throw ServiceError.invalid("目的檔已存在：entries/\(displaySafeInvisible(citekey, max: 200)).yaml（可能是 quarantined 檔）")
        }
        // #325 階段二：type 是封閉列舉。**這是新資料入口**——LLM 呼叫端給的字串
        // 若不在值域，必須當場拒絕並列出值域，否則它會反覆猜。
        guard let workType = WorkType(rawValue: d.type) else {
            throw ServiceError.invalid(
                "type「\(displaySafeInvisible(d.type, max: 80))」不在封閉列舉"
                + "（\(WorkType.domainDescription)）")   // display-safe-exempt: WorkType.domainDescription：由 allCases 生成，編譯期常量
        }
        var entry = Entry(id: d.id ?? UUID(), citekey: citekey, type: workType, title: d.title,
                          authors: d.authors.map { .literal($0) }, date: d.date)
        // **識別碼：不合法即整個拒絕、零寫入**（#394）。與 venue／organization 的建檔面
        // 同型，而建檔面的拒絕比更新面更強：若只擋識別碼而讓記錄建了出來，結果是一筆
        // 「呼叫端以為帶 DOI、實際沒有」的 work——比明確失敗更糟。
        //
        // 相等看正規形（與 `IdentifierMigration.normalizedUnique` 同一條規則）。
        func parse<T: Identifier>(_ raws: [String], _ make: (String) -> T?,
                                  _ field: String) throws -> [T] {
            var out: [T] = []
            var seen = Set<String>()
            for r in raws where !r.trimmingCharacters(in: .whitespaces).isEmpty {
                guard let one = make(r) else {
                    throw ServiceError.invalid(
                        // **標記必須與被標記的那一行同行**——放在下一行守衛看不到
                        // （2026-08-28 實測被 `DisplaySinkCoverageTests` 擋下一次）。
                        "\(field)「\(displaySafeInvisible(r, max: 60))」不是合法的 \(field.uppercased())"   // display-safe-exempt: field 是三個呼叫端傳入的編譯期字面（"doi"／"pmid"／"isbn"），不含 store 資料
                        + "——拒絕整個呼叫，零寫入")
                }
                if seen.insert(one.normalized).inserted { out.append(one) }
            }
            return out
        }
        entry.doi = try parse(d.doi, DOI.init, "doi")
        entry.pmid = try parse(d.pmid, PMID.init, "pmid")
        entry.isbn = try parse(d.isbn, ISBN.init, "isbn")
        // **鍵在這一層正規化，不在呼叫端**（#206 verify C1）。
        //
        // `Entry.fields` 的鍵**直接**成為匯出的 biblatex 欄位名，所以一個帶空格或
        // 數字開頭的鍵不是難看，是讓**整份** library 的 `export-bib` 產物 biber
        // 解析不了（實測：一筆壞鍵 → `biber --tool` 報 syntax error 且完全不產出檔）。
        //
        // 第一版只在 CLI 的 `.bib` 路徑做正規化，於是 **JSON 路徑與整個 MCP 面**
        // 都繞得過去——而 `akashic_create_entry` 正是 LLM 會呼叫的那支。修在 service
        // 是因為這裡是**兩個介面唯一的交會點**；補在任一呼叫端都會留下另一個洞。
        var normalized: [String: String] = [:]
        var rejectedKeys: [String] = []
        for key in d.fields.keys.sorted() {           // 排序 → 撞鍵時的勝者是決定性的
            guard let value = d.fields[key] else { continue }
            guard let k = FieldKey.normalized(key) else {
                rejectedKeys.append(key); continue   // 無法表達成合法欄位名
            }
            if normalized[k] != nil { rejectedKeys.append(key); continue }  // 正規化後撞鍵
            normalized[k] = value
        }
        // **不可表達的鍵一律拒寫，不靜默丟。**（#206 verify M1／規則 §3）
        // 丟一個欄位而不說，會讓「store 沒有這個欄位」與「來源沒給」變成同一個
        // 觀察——那兩件事事後完全無法區分，正是本 change 的規則要防的。
        guard rejectedKeys.isEmpty else {
            throw ServiceError.invalid(
                "以下欄位名無法表達成合法的 biblatex 欄位（或正規化後與其他欄位相撞），"
                + "已拒絕寫入整筆——請改名後重試："
                + Self.listCapped(rejectedKeys) { displaySafeInvisible($0, max: 80) })   // #562
        }
        entry.fields = normalized
        // 寫入端的前置條件在動磁碟前全部跑一遍（與 writeEntry／writeEntryExclusive 同一個函式，#455）
        try LibraryStore.assertEntryWritable(entry, format: format)
        _ = try EntryYAML.encode(entry)
        existing.insert(citekey)
        return entry
    }

    /// 單筆 create——`createEntries([draft])` 的薄包裝（**一條實作路徑**）。
    /// 驗證失敗照舊 throw；exclusive 寫入失敗也 throw；成功回 `citekey`／`id`。
    public func createEntry(type: String, title: String, authors: [String],
                            date: String?, fields: [String: String],
                            doi: [String]? = nil, pmid: [String]? = nil,
                            isbn: [String]? = nil) throws -> String {
        let draft = EntryDraft(type: type, title: title, authors: authors, date: date, fields: fields,
                               doi: doi ?? [], pmid: pmid ?? [], isbn: isbn ?? [])
        let report = try createEntries([draft])
        guard let c = report.created.first else {
            throw ServiceError.invalid("寫入失敗：" + (report.writeFailures.first?.error ?? "未知"))
        }
        var out: [String: Any] = ["citekey": displaySafe(c.citekey, max: 200),
                                  "id": c.id.uuidString]   // display-safe-exempt: UUID
        // #637：DOI 已在庫時具名回報命中的 citekey（只回報、不拒絕——理由見 `BatchCreateReport.DOIHit`）
        if !report.doiHits.isEmpty {
            out["doiHits"] = report.doiHits.map {
                ["doi": displaySafeInvisible($0.doi, max: 200),
                 "existing": Self.cappedCitekeys($0.existing)] as [String: Any]
            }
        }
        if let failure = report.indexFailure {
            Self.noteIndexUpdateFailure(failure, in: &out, written: "作品已經建立，不要重試，重試會再建一筆。")
        }
        return try jsonString(out)
    }

    /// DOI 命中的 citekey 清單：逐項消毒、至多 20 個（一個被大量共用的 DOI 不得撐大回應）。
    public static func cappedCitekeys(_ keys: [String]) -> [String] {
        let shown = keys.prefix(20).map { displaySafe($0, max: 200) }
        return keys.count > 20 ? shown + ["…另 \(keys.count - 20) 筆"] : shown   // display-safe-exempt: Int
    }

    /// `add_person` 只看參數的檢查：key 的格式與 orcid 的形狀（#654）。回傳型別化的 ORCID。CLI 的 `validate()` 呼叫同一個函式。
    ///
    /// key 格式先前只在寫入閘（`assertPersonWritable`）擋——讀完整個 store、查過「已存在」之後才判，而它只看參數。
    public static func addPersonArguments(key: String, orcid: String?) throws -> ORCID? {
        guard StoreKey.isValid(key) else {
            throw ServiceError.invalid("person key「\(displaySafeInvisible(key, max: 200))」不符合 \(StoreKey.pattern)，拒絕寫入")   // display-safe-exempt: StoreKey.pattern 是編譯期常量；key 已消毒
        }
        // #394 task 3.3：orcid 是外部呼叫端（CLI／MCP）送進來的原始字串，維持
        // `String?` 簽章不動——與 UpdatePerson.swift 同紀律，寫入面驗證即拒絕，
        // 不靜默丟、不靜默保留非法形狀。
        guard let raw = orcid else { return nil }
        guard let o = ORCID(raw) else {
            throw ServiceError.invalid(
                "欄位「orcid」的值「\(displaySafeInvisible(raw, max: 120))」不是合法的 ORCID"
                + "（\(ORCID.shapeDescription)）")   // display-safe-exempt: ORCID.shapeDescription：型別的靜態常數（預期形狀說明），非 store 內容
        }
        return o
    }

    public func addPerson(key: String, names: [String], orcid: String?, openalex: String?) throws -> String {
        let typedORCID = try Self.addPersonArguments(key: key, orcid: orcid)
        let load = try store.load()
        guard !load.people.contains(where: { $0.key == key }) else {
            throw ServiceError.invalid("person key「\(displaySafeInvisible(key, max: 200))」已存在")
        }
        // quarantined people 檔同樣受保護：目的檔存在即拒寫
        guard !FileManager.default.fileExists(atPath: store.personURL(key: key).path) else {
            throw ServiceError.invalid("people/\(displaySafeInvisible(key, max: 200)).yaml 已存在（可能是 quarantined 檔），不覆寫")
        }
        // #227：add_person 產生的是尚未指定對外名字的記錄——全部進 variant，
        // authorized 留空（指定是人的判斷，不由建檔機械偽造）。
        let person = Person(key: key, names: PersonNames(variant: names),
                            orcid: typedORCID, openalex: openalex)
        try store.writePerson(person)
        try LibraryIndex(store: store).rebuild()
        // #171 verify 171-5(c)：單一 MCP 來回把呼叫端字串原樣吐回 LLM context——
        // 這就是 #156 verify R5 在 `setStatus` 上認定為真洩漏並修掉的同一形狀。
        return try jsonString(["key": key, "names": names.map { displaySafe($0, max: 200) }])
    }

    /// #77 層次 2：MCP 面的歧異記錄入口。LLM 驅動的補完流程遇到同一性疑問時
    /// **當場記錄而非當場判斷**（#71 的診斷點）。candidates 格式與 CLI 一致
    /// （`key:shape`）。刻意**無** MCP 版 resolve——消歧含合併＋全庫改寫＋刪檔，
    /// tracked+clean 前提與人工確認屬 CLI／App 的互動面。
    /// 候選的 `key:shape` 解析——只看參數。先前 CLI 的 `record-divergence` 另有一份一模一樣的解析（兩份描述），而且排在開 store 之後；
    /// 現在兩面同一個函式，CLI 在 `validate()` 呼叫它（#654）。
    public static func parseDivergenceCandidates(_ candidates: [String]) throws -> [(key: String, shape: EntityKind)] {
        try candidates.map { spec in
            let parts = spec.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2, let shape = EntityKind(rawValue: parts[1]) else {
                throw ServiceError.invalid(
                    "候選格式為 `key:shape`（shape ∈ \(EntityKind.allCases.filter { $0 != .divergence }.map(\.rawValue).joined(separator: " / "))），得到「\(displaySafeInvisible(spec, max: 120))」")   // display-safe-exempt: EntityKind、$0：封閉列舉的成員，rawValue 是編譯期字面量；spec 已 displaySafe
            }
            return (key: parts[0], shape: shape)
        }
    }

    public func recordDivergence(question: String, candidates: [String],
                                 judgement: String?, restsOn: [String],
                                 prefers: String? = nil) throws -> String {
        let parsed = try Self.parseDivergenceCandidates(candidates)
        let d = try store.recordDivergence(question: question, candidates: parsed,
                                           judgement: judgement, restsOn: restsOn,
                                           prefers: prefers)
        return try jsonString([
            "id": d.id.uuidString,
            // 與 :233 的列表回應一致（那裡本來就 displaySafe）。key 受
            // StoreKey.isValid 約束成 [a-z0-9-]，本身載不了控制字元——但同一份資料
            // 在同一個檔案裡有兩種待遇，遲早有人照沒消毒的那個抄。
            "candidates": d.candidates.map { displaySafe($0.key, max: 200) },
            "hasJudgement": d.judgement != nil,
            // #75 對一：傾向回傳給呼叫端——它是消歧會據以比對的結構化欄位
            "prefers": d.judgement?.prefers.map { displaySafe($0, max: 200) } ?? NSNull(),
            "note": "記下判斷不等於消歧——合併請由人工跑 akashic resolve-divergence",
        ] as [String: Any])
    }

    /// `claimLimit`（#684）：MCP 面截 `ambiguousSourceClaims`——至多這麼多個來源、每個來源至多這麼多個宣稱者（輸出進 LLM context，
    /// 呼叫端無法在收到後丟棄已付的代價；`akashic_enrich` 的 `itemLimit` 同一個理由）。截掉時 `ambiguousSourceClaimsTotal`
    /// 給完整的來源數、`ambiguousSourceClaimsTruncated` 為 true；nil＝全列（CLI 不經過這個函式，逐行印全部）。
    ///
    /// `listLimit`（#696）：同一個理由，套在報告其餘的 citekey 清單（`importReportCappedLists`）——每個清單至多這麼多筆
    /// （依 citekey 排序留前面的）；`listTotals` 給每個清單的完整筆數、`truncatedLists` 列出被截的清單。上限只截報告，不截寫入；nil＝全列。
    /// 失敗清單（`writeFailed`、`quarantineConflicts`）不截（R1 verify，見 `importReportPayload`）。
    public func importZotero(zoteroDb: String?, libraryID: Int?, claimLimit: Int? = nil, listLimit: Int? = nil) throws -> String {
        if let limit = claimLimit, limit < 1 {
            throw ServiceError.invalid("claimLimit 必須 ≥ 1（0 不是「全部」也不是「一個都不要」——要全部就不要給）")
        }
        if let limit = listLimit, limit < 1 {
            throw ServiceError.invalid("listLimit 必須 ≥ 1（0 不是「全部」也不是「一個都不要」——要全部就不要給）")
        }
        let path = ((zoteroDb ?? "~/Zotero/zotero.sqlite") as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: path) else {
            throw ServiceError.notFound("zotero.sqlite：\(displaySafeInvisible(path, max: 300))")
        }
        // #700（使用者 2026-10-05 裁決第 1 項）：讀不懂的 .gitignore 不擋匯入——不改寫它、照常匯入，回應帶 `gitignoreWarning`
        let ignoreProblem = try store.ensureLayout(sourcesIgnore: .report)
        let report = try ZoteroImporter(store: store)
            .run(zoteroDB: URL(fileURLWithPath: path), libraryID: libraryID)
        // R10（R9-verify M3/M5）：rebuild 擲錯不得吞掉整份 import report——
        // 磁碟滿等原因與 writeFailed 正相關，最需要報告的場景恰好最易被吞。
        // #610 R1 verify：先前那條分支只帶四個計數，`ambiguousSourceClaims`（有條目本趟被整個略過）與 `secondarySource*` 都消失——
        // 現在把成功時回傳的那一份報告原樣放進錯誤訊息，兩條路徑同一個 payload、不會再各漏各的。
        var payload = Self.importReportPayload(report, claimLimit: claimLimit, listLimit: listLimit)
        if let ignoreProblem { payload[Self.gitignoreWarningKey] = Self.gitignoreWarning(ignoreProblem, by: "akashic_import_zotero") }
        do {
            try LibraryIndex(store: store).ensureFresh()
        } catch {
            // #705 R1 verify 第 1 列：`writtenWithLegacyCopy` 不截——而嵌進錯誤訊息的 payload 會被錯誤出口的上限（96 KB／200 行）截掉。
            // importer 自己的範圍已經收下它們，外層（MCP 分派）什麼都沒收到；交給外層，它在格式化錯誤之後把人可讀報告放在回應最前面、不截，
            // 這裡的 payload 就不再帶（否則報兩次）。沒有外層範圍的呼叫端照舊帶在 payload 裡。
            var failurePayload = payload
            if !report.writtenWithLegacyCopy.isEmpty, LegacyCopyLedger.handToEnclosingScope(report.writtenWithLegacyCopy) {
                for key in [Self.writtenWithLegacyCopyKey, Self.writtenWithLegacyCopyTotalKey, Self.writtenWithLegacyCopyTruncatedKey,
                            Self.writtenWithLegacyCopyNotAppliedKey] {
                    failurePayload.removeValue(forKey: key)
                }
            }
            throw ServiceError.invalid(
                "index rebuild 失敗：\(displaySafeError(error, max: 512))（本趟 import 已落地，報告如下——清單有上限，被截的見 truncatedLists）：\n\(try jsonString(failurePayload))")   // display-safe-exempt: jsonString、failurePayload：jsonString 的輸出已由序列化器逐項消毒（escapingUnsafeScalars）；failurePayload 是這個函式自己組的 report 字典
        }
        return try jsonString(payload)
    }

    /// MCP 面有 `listLimit` 上限的 citekey 清單（#696）：鍵 → 報告裡的值、這一格是否永遠在（否＝只在非空時出現）。
    /// 這些清單描述的都是**寫進去了**的記錄：結果在 store 裡，這一趟改了哪些檔在 store 的 git diff 裡看得到，所以截掉的成員找得回來
    /// （`authorsPreserved`／`authorsOverwritten` 也一樣：#702 起寫入成功之後才記下，沒寫進去的那一筆只在不截的 `writeFailed` 或 `quarantineConflicts` 裡）。
    /// 不在這裡的集合：失敗清單 `writeFailed`／`quarantineConflicts`（**不截**——沒寫進去的那一步在 store 裡沒有痕跡、原因只在這份報告，
    /// 重跑是再寫一次、不是重播；`akashic_enrich` 的 writeFailed 同，R1 verify）；`writtenWithLegacyCopy`（#705：寫了、搬移後的 legacy
    /// 拷貝沒刪掉；R2 verify 起有自己的上限與鍵 `writtenWithLegacyCopyTotal`／`…Truncated`，同 `ambiguousSourceClaims`）；`ambiguousSourceClaims`（#684 自己的上限與鍵）；
    /// `residualFields` 與 `fieldsRemovedByPull`（鍵是欄位名、值是次數，筆數隨欄位種類、不隨一次匯入的筆數成長）。
    static func importReportCappedLists(_ r: ImportReport) -> [(key: String, list: [String], always: Bool)] {
        [("created", r.created, true), ("updated", r.updated, true), ("updatedHashOnly", r.updatedHashOnly, true),   // #694
         ("orphaned", r.orphaned, true), ("orphanCleared", r.orphanCleared, true),
         ("secondarySourceChanged", r.secondarySourceChanged, true),
         ("secondarySourceHashOnly", r.secondarySourceHashOnly, true),   // #608
         ("secondarySourceOrphaned", r.secondarySourceOrphaned, true),
         ("secondarySourceRestored", r.secondarySourceRestored, true),
         ("unnormalizedDates", r.unnormalizedDates, true),
         ("authorsPreserved", r.authorsPreserved, false),
         ("authorsOverwritten", r.authorsOverwritten, false)]   // R1 verify：pull 覆寫的未歸戶作者，先前只在 CLI
    }

    /// 欄位名 → 次數的表（`residualFields`、`fieldsRemovedByPull`）：鍵是第三方字串，消毒後可能相撞（截斷不是單射，#669）——
    /// 依原始鍵排序後留第一個，不 trap（同 fields 的既有處置）。
    private static func sanitizedFieldCounts(_ counts: [String: Int]) -> [String: Int] {
        Dictionary(counts.sorted { $0.key < $1.key }.map { (displaySafe($0.key, max: 200), $0.value) },
                   uniquingKeysWith: { first, _ in first })
    }

    /// `doiNominations` 的一列（#611）：`divergence` 只在有記錄時出現、`error` 只在 failed 時出現、`groupSize` 只在 groupTooLarge 時出現；
    /// groupTooLarge 沒有「另一筆」，所以那一列不帶 `other`。
    private static func doiNominationRow(_ n: DOINomination) -> [String: Any] {
        var row: [String: Any] = [
            "created": displaySafe(n.created, max: 200),
            "dois": n.dois.map { displaySafe($0, max: 200) },
            "status": n.status.rawValue,   // display-safe-exempt: 封閉五值的 rawValue
        ]
        if n.status != .groupTooLarge { row["other"] = displaySafe(n.other, max: 200) }
        if let id = n.divergenceID { row["divergence"] = id.uuidString }   // display-safe-exempt: UUID
        if let e = n.error { row["error"] = displaySafeClipOnly(e, max: 512) }   // display-safe-exempt: e 已消毒（`DOINomination.errorText` 產出：displaySafeErrorText 逃一次、換行接成一行、截 4,096），只截
        if let g = n.groupSize { row["groupSize"] = g }   // display-safe-exempt: Int
        return row
    }

    /// `import-zotero` 的報告 payload——rebuild 成功與失敗兩條路徑共用（#610 R1 verify）。
    ///
    /// #696：每個有上限的 citekey 清單（`importReportCappedLists`）依 citekey 排序後留前 `listLimit` 筆。揭露是**一對鍵**：
    /// `listTotals`（每個有上限的清單 → 完整筆數；每個名字都在，空清單是 0）與 `truncatedLists`（被截的清單名，排序；沒有截就是空陣列）。
    /// 兩個鍵永遠在，呼叫端不必猜「沒有鍵＝沒有截」。不逐清單加 `…Total`／`…Truncated`：十幾對鍵名會吃掉 tools/list 的位元組預算（#578）。
    /// **失敗清單不截**（R1 verify）：`writeFailed`、`quarantineConflicts` 全列、不在 `listTotals`——`akashic_enrich` 這個先例只截明細、
    /// 不截失敗清單，而 #696 初版把它們也截了，第 21 筆之後的失敗與原因從哪裡都拿不回來。
    /// 各清單自己的出現規則不變（`authorsPreserved`／`authorsOverwritten`／`quarantineConflicts`／`writeFailed`／`fieldsRemovedByPull` 只在非空時出現）。
    /// 計數（`unchanged`、`skippedLinkedAttachments`）永遠完整；`ambiguousSourceClaims` 維持 #684 自己的鍵。
    static func importReportPayload(_ report: ImportReport, claimLimit: Int? = nil, listLimit: Int? = nil) -> [String: Any] {
        var d: [String: Any] = [
            "unchanged": report.unchanged,
            // #171 verify 171-5(d)：key 是 Zotero 未映射的欄位名＝第三方字串，
            // 而同一份 payload 裡其餘的字串值全部消毒。
            // #206：欄位不再被丟棄，改以正規化後的原名入庫——鍵名跟著改，
            // 否則 MCP 面回給 LLM 的仍是「dropped」這個假訊號（verify H2）
            // #669：消毒截斷不是單射——兩個共用前綴的鍵會撞成同一個字串；依原始鍵排序後留第一個，不 trap（同 fields 的既有處置）
            "residualFields": sanitizedFieldCounts(report.residualFields),
            "skippedLinkedAttachments": report.skippedLinkedAttachments,
        ]
        // R1 verify：pull 整份替換 `fields` 拿掉的欄位（名 → 次數）——`lossless-intake`：丟棄必須可見，先前只在 CLI 印。
        // `updatedHashOnly` 那一格與 `updated` 同一段改寫，讀起來無害的分類底下照樣會拿掉手加的欄位。
        if !report.fieldsRemovedByPull.isEmpty {
            d["fieldsRemovedByPull"] = sanitizedFieldCounts(report.fieldsRemovedByPull)
        }
        var listTotals: [String: Int] = [:]
        var truncatedLists: [String] = []
        for (key, list, always) in importReportCappedLists(report) {
            listTotals[key] = list.count
            guard always || !list.isEmpty else { continue }
            let all = list.sorted()
            let shown = listLimit.map { Array(all.prefix($0)) } ?? all
            d[key] = shown.map { displaySafe($0, max: 200) }
            if shown.count < all.count { truncatedLists.append(key) }
        }
        // #610：同一個來源被多筆 entry 宣稱——本趟不更新、不新建。鍵消毒後可能相撞（截斷不是單射，#669），依原始鍵排序後留第一個
        // #684：MCP 面有上限（`claimLimit`）——來源數與每個來源的宣稱者數各截到上限，`…Total` 給完整的來源數，`…Truncated`
        // 說有沒有截（來源被截、或任一來源的宣稱者被截都算）。三個鍵同進同出：沒有歧義時都不出現。
        if !report.ambiguousSourceClaims.isEmpty {
            let all = report.ambiguousSourceClaims.sorted { $0.key < $1.key }
            let shown = claimLimit.map { Array(all.prefix($0)) } ?? all
            var ownersCut = false
            let rows: [(String, [String])] = shown.map { source, owners in
                let kept = claimLimit.map { Array(owners.prefix($0)) } ?? owners
                if kept.count < owners.count { ownersCut = true }
                return (displaySafe(source, max: 120), kept.map { displaySafe($0, max: 200) })
            }
            d["ambiguousSourceClaims"] = Dictionary(rows, uniquingKeysWith: { first, _ in first })
            d["ambiguousSourceClaimsTotal"] = all.count   // display-safe-exempt: Int
            d["ambiguousSourceClaimsTruncated"] = shown.count < all.count || ownersCut   // display-safe-exempt: Bool
        }
        // #611：新建的 work 與另一筆共用 DOI 時寫下的歧異提名，一列一對（groupTooLarge 是一個 DOI 一列），只在非空時出現。
        // **兩種列各自受 `listLimit`**（R1 verify 第 5 列：先前沒寫進 store 的三種列不截，legacy 佈局上一個大群組會回出數十萬列）：
        // 歧異記錄在 store 裡的（recorded／alreadyRecorded，`akashic_divergences` 列得出來）留前 N 列，沒記下來的（unlocatable／failed／groupTooLarge）
        // 也留前 N 列。`listTotals["doiNominations"]` 是全部列數，被截時進 `truncatedLists`；`doiNominationsUnrecorded` 是**沒記下來**的列數
        // （永遠完整、只在非零時出現）——那幾對重新匯入不會再提名（R1 verify 第 9 列），呼叫端不必掃整個清單就看得到。
        // 排序鍵含 DOI：groupTooLarge 的 `other` 恆為空，兩個不同 DOI 的過大群組若 `created` 相同就平手、順序取決於排序的穩定性（#611 R2 verify 第 46 列）
        let sortKey: (DOINomination) -> [String] = { [$0.created, $0.other] + $0.dois }
        let nominations = report.doiNominations.sorted { sortKey($0).lexicographicallyPrecedes(sortKey($1)) }
        let nominationsInStore = nominations.filter(\.status.isInStore)
        let nominationsNotRecorded = nominations.filter { !$0.status.isInStore }
        let keptInStore = listLimit.map { Array(nominationsInStore.prefix($0)) } ?? nominationsInStore
        let keptNotRecorded = listLimit.map { Array(nominationsNotRecorded.prefix($0)) } ?? nominationsNotRecorded
        listTotals["doiNominations"] = nominations.count
        if keptInStore.count < nominationsInStore.count || keptNotRecorded.count < nominationsNotRecorded.count {
            truncatedLists.append("doiNominations")
        }
        if !nominations.isEmpty {
            d["doiNominations"] = (keptInStore + keptNotRecorded)
                .sorted { sortKey($0).lexicographicallyPrecedes(sortKey($1)) }
                .map(doiNominationRow)
        }
        if !nominationsNotRecorded.isEmpty { d["doiNominationsUnrecorded"] = nominationsNotRecorded.count }   // display-safe-exempt: Int
        // 失敗清單不截（R1 verify）：沒寫進去的記錄在 store 裡沒有痕跡，截掉就拿不回來。只在非空時出現。
        if !report.quarantineConflicts.isEmpty {
            d["quarantineConflicts"] = report.quarantineConflicts.sorted().map { displaySafe($0, max: 200) }
        }
        if !report.writeFailed.isEmpty {
            let all = report.writeFailed.sorted { $0.key < $1.key }
            d["writeFailed"] = Dictionary(all.map { (displaySafeInvisible($0.key, max: 200), displaySafeClipOnly($0.value, max: 512)) }, uniquingKeysWith: { first, _ in first })   // display-safe-exempt: value 已消毒（ZoteroImporter 的 writeFailed 由 displaySafeError 產出，R29 D81），只截
        }
        // #705：寫了、只是搬移後的 legacy 拷貝沒刪掉——成功那一側。只在非空時出現，三個鍵同進同出。#705 R2 verify 第 13 列：
        // 給了 listLimit（MCP）時同樣有上限（`writtenWithLegacyCopyLimit`，截掉的由 `akashic validate` 逐筆列出）；nil＝全列。
        if !report.writtenWithLegacyCopy.isEmpty {
            d.merge(legacyCopyFields(rows: legacyCopyRows(report.writtenWithLegacyCopy), total: report.writtenWithLegacyCopy.count,
                                     notApplied: report.writtenWithLegacyCopy.filter(\.laterWriteRefused).count,   // 截斷之前數（#705 R3 verify）
                                     limit: listLimit == nil ? nil : writtenWithLegacyCopyLimit)) { _, new in new }
        }
        d["listTotals"] = listTotals   // display-safe-exempt: 鍵是封閉列舉的清單名、值是 Int
        d["truncatedLists"] = truncatedLists.sorted()   // display-safe-exempt: 封閉列舉的清單名
        return d
    }

    /// 逐筆 Zotero 補值的 MCP 面（#340）。
    ///
    /// 與 CLI `enrich-from-zotero` 走同一條 `ZoteroEnrichment.plan`——對映邏輯
    /// 只有一份（`entity-backlink-completeness` 執行細節 2）。
    ///
    /// **parity 判準的直接套用**：#206 的原話是「能不能無損匯入，不該取決於使用者
    /// 會不會寫 script」，#290 把它鏡像到 `import-wos`。同一句話在這裡是「能不能把
    /// 一筆跌破下限的記錄補回下限，不該取決於使用者用的是 MCP 還是 CLI」。
    ///
    /// **#298 的閘刻意不在這一面**：那個閘擋的是「篩選式批次寫入未指名目標」，
    /// 而本 tool 收的是**逐筆顯式指名**的 citekey 清單——與 `resolve-people` 的
    /// tier 閘同型不對稱（`mcp-cli-parity` 已載明）。
    public func enrichFromZotero(citekeys: [String], zoteroDb: String?,
                                 libraryID: Int?, dryRun: Bool) throws -> String {
        guard !citekeys.isEmpty else {
            throw ServiceError.invalid("citekeys 不得為空——本 tool 刻意不提供「全部」的寫法")
        }
        let path = ((zoteroDb ?? "~/Zotero/zotero.sqlite") as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: path) else {
            throw ServiceError.notFound("zotero.sqlite：\(displaySafeInvisible(path, max: 300))")
        }
        let load = try store.load()
        let read = try ZoteroReader.readItems(dbPath: path, libraryID: libraryID)
        let plan = ZoteroEnrichment.plan(entries: load.entries, items: read.items,
                                         citekeys: citekeys)

        var byCitekey: [String: Entry] = [:]
        for e in load.entries { byCitekey[e.citekey] = e }
        var written: [String] = []
        var writeFailed: [String: String] = [:]
        if !dryRun {
            for a in plan.additions {
                guard let entry = byCitekey[a.citekey] else { continue }
                do {
                    try store.writeEntry(ZoteroEnrichment.applied(a, to: entry))
                    written.append(a.citekey)
                } catch {
                    writeFailed[a.citekey] = displaySafeError(error, max: 512)
                }
            }
            if !written.isEmpty { try LibraryIndex(store: store).rebuild() }
        }

        // 四類「沒補到」全部回報。只回可補的那一半，會讓「查過、上游沒有」與
        // 「根本沒查」在輸出上變成同一件事（`lossless-intake` 執行細節 3）。
        var d: [String: Any] = [
            "dryRun": dryRun,
            "additions": plan.additions.sorted { $0.citekey < $1.citekey }.map { a -> [String: Any] in
                var one: [String: Any] = [
                    "citekey": displaySafe(a.citekey, max: 200),
                    "addedFields": Dictionary(a.addedFields.sorted { $0.key < $1.key }.map {   // display-safe-exempt: Dictionary：鍵與值在下一行各自 displaySafe（#669：截斷不是單射，依原始鍵排序後留第一個、不 trap）
                        (displaySafe($0.key, max: 80), displaySafe($0.value, max: 512))
                    }, uniquingKeysWith: { first, _ in first }),
                ]
                if let dt = a.addedDate { one["addedDate"] = displaySafe(dt, max: 200) }
                // 結構化識別碼與被拒項（#394 verify）——CLI 那面同步。
                if !a.addedDOIs.isEmpty {
                    one["addedDOIs"] = a.addedDOIs.map { displaySafe($0.normalized, max: 200) }
                }
                if !a.addedPMIDs.isEmpty {
                    one["addedPMIDs"] = a.addedPMIDs.map { displaySafe($0.normalized, max: 200) }
                }
                if !a.addedISBNs.isEmpty {
                    one["addedISBNs"] = a.addedISBNs.map { displaySafe($0.normalized, max: 200) }
                }
                if !a.partiallyParsedIdentifiers.isEmpty {
                    // 部分成功不是拒絕（#394 verify R9）——消費端是 LLM，它只看得到
                    // 鍵名的語意,借用 `refusedIdentifiers` 會讓它判定「這個被拒絕了」
                    // 而去補一個已經寫進去的值。
                    one["partiallyParsedIdentifiers"] =
                        a.partiallyParsedIdentifiers.map { displaySafe($0, max: 300) }
                }
                if !a.refusedIdentifiers.isEmpty {
                    one["refusedIdentifiers"] = a.refusedIdentifiers.map { displaySafe($0, max: 300) }
                }
                return one
            },
            "unchanged": plan.unchanged.sorted().map { displaySafe($0, max: 200) },
            "noProvenance": plan.noProvenance.sorted().map { displaySafe($0, max: 200) },
            "zoteroMissing": plan.zoteroMissing.sorted().map { displaySafe($0, max: 200) },
            "notInStore": plan.notInStore.sorted().map { displaySafe($0, max: 200) },
            // #628：citekey 重複或與另一筆 work 共用 id——無法確定是哪一筆，零寫入
            "unlocatable": plan.unlocatable.sorted().map { displaySafe($0, max: 200) },
            // 第六類：給了識別碼但刻意不收，且沒有別的可補。與 unchanged 不可混為一談。
            "refusedOnly": plan.refusedOnly.sorted { $0.citekey < $1.citekey }.map { a -> [String: Any] in
                ["citekey": displaySafe(a.citekey, max: 200),
                 "refusedIdentifiers": a.refusedIdentifiers.map { displaySafe($0, max: 300) },
                 "partiallyParsedIdentifiers":
                    a.partiallyParsedIdentifiers.map { displaySafe($0, max: 300) }]
            },
        ]
        if !dryRun { d["written"] = written.sorted().map { displaySafe($0, max: 200) } }
        if !writeFailed.isEmpty {
            d["writeFailed"] = Dictionary(writeFailed.sorted { $0.key < $1.key }.map {   // #669：截斷不是單射，不 trap
                (displaySafeInvisible($0.key, max: 200), displaySafeClipOnly($0.value, max: 512))   // display-safe-exempt: value 已消毒（displaySafeError 產出，R29 D81），只截——R28 verify 第 9 列
            }, uniquingKeysWith: { first, _ in first })
        }
        return try jsonString(d)
    }

    /// generic add-only 補值的 service 面（#458）——CLI `enrich` 與 MCP `akashic_enrich`
    /// **都走這一條**（`entity-backlink-completeness` 執行細節 2）。
    ///
    /// 一次 `load`、委派 `AddOnlyEnrichment.plan`（政策只有一份，Zotero 版是它的 adapter）、
    /// 逐筆 `writeEntry`、一次 rebuild——#455 批次面的形。失敗語意分兩類（#386）：
    /// 輸入語法錯由 core 整批擲出、零寫入；`ambiguous`／`notFound`／`rejected` 該筆略過並具名；
    /// **I/O 失敗逐筆收容**進 `writeFailed`，其餘照寫、rebuild 照跑（index 必須反映已落地的）。
    ///
    /// 同一筆記錄在同一批被提多次時**只寫一次**：core 依序計算、後面的提案看得到前面會補的鍵，
    /// 這裡把各筆 outcome 依序疊在同一份 entry 上再寫——否則第二次寫入會拿舊 load 的 entry
    /// 蓋掉第一次補的值。
    ///
    /// **#298 的閘刻意不在這一面**（同 `enrichFromZotero`）：那個閘擋的是「篩選式批次寫入未指名
    /// 目標」，而本函式收的是逐筆顯式指名（citekey 或 DOI）的清單；CLI 的 `--apply` 在命令層走閘。
    ///
    /// `itemLimit`：MCP 面截 items（輸出進 LLM context，#236 的預算）；`counts`／`written`／
    /// `writeFailed` 不受它截斷，`itemsTotal`／`truncated` 讓呼叫端知道自己看到的是不是全部。
    /// **例外（#669）**：`writeFailed` 以消毒後的 citekey 為鍵，兩筆 citekey 截斷或逃脫後相同時只列一筆
    /// （依原始 citekey 排序留第一個）——那是顯示面的取捨，寫入本身不受影響。
    /// CLI 面傳 nil（人的終端機可捲、可 pipe）。
    public func enrich(proposals: [AddOnlyEnrichment.Proposal], dryRun: Bool,
                       includeAbsentAuthors: Bool, itemLimit: Int? = nil) throws -> String {
        guard !proposals.isEmpty else {
            throw ServiceError.invalid("proposals 不得為空——每筆以 citekey 或 doi 指名一筆 work")
        }
        if let limit = itemLimit, limit < 1 {
            throw ServiceError.invalid("itemLimit 必須 ≥ 1（0 不是「全部」也不是「一個都不要」——要全部就不要給）")
        }
        let store = self.store
        let index = LibraryIndex(store: store)
        // 僅由 citekey 定位的提案可只讀命中的作品。DOI 可能同時出現在多篇，
        // 或由前一筆提案新增，仍要以完整候選集判斷。
        let selected = proposals.allSatisfy { $0.citekey != nil && $0.doi == nil }
            ? index.prepareEdits(citekeys: Set(proposals.compactMap(\.citekey))) : nil
        let load = try selected?.load ?? store.load()
        // #655：`date` 的來源 reference 是 format 20 的格子。**寫入前**就讀 marker，低於門檻時讓 core 省略那一格並具名，
        // 而不是讓寫入閘在 apply 時擋下整筆（那會連同值與其他欄位一起 writeFailed，dry-run 還說「會寫」）。
        // 門檻與寫入閘是同一個常數（`StoreVersion.workDateReferenceFormat`）。
        let dateReference: AddOnlyEnrichment.ReferenceCell
        let fieldsReference: AddOnlyEnrichment.ReferenceCell
        do {
            let f = try StoreVersion.read(root: store.root)
            let need = StoreVersion.workDateReferenceFormat, prior = need - 1
            dateReference = f >= need
                ? .writable
                : .unavailable(reason: "本 store 是 format \(f)，date 的來源 reference 需要 ≥ \(need)"
                    + "（format-\(prior) binary 讀到會整檔 quarantine）——date 照補、reference 不寫。"
                    + "三個 binary 都升級並把 store.yaml 改成 format: \(need) 之後，重跑也不會補上這一筆（date 已在，add-only 不再動它）"
                    + "，所以要記來源就先升級再補")
            // #668：`fields.<鍵>` 那一格是 format 17 的（#517 落地時沒有自己的閘）。同一個判斷、同一個常數與寫入閘共用。
            let fieldNeed = StoreVersion.workFieldReferenceFormat
            fieldsReference = f >= fieldNeed
                ? .writable
                : .unavailable(reason: "本 store 是 format \(f)，欄位的來源 reference（fields.<鍵>）需要 ≥ \(fieldNeed)"
                    + "（早於 #517 的 format-16 binary 讀到會整檔 quarantine）——值照補、reference 不寫。"
                    + "升級並把 store.yaml 改成 format: \(fieldNeed) 之後，重跑也不會補上這一筆（值已在，add-only 不再動它）"
                    + "，所以要記來源就先升級再補")
        } catch {
            // `load()` 剛解析過同一個 marker，走到這裡只剩兩次讀之間 marker 被改動。理由不帶錯誤原文：它會在 payload 端
            // 經 `displaySafe` 再逃一次（不冪等），而錯誤本身不改變處置——不確定收不收得下，就不寫。
            dateReference = .unavailable(reason: "讀不到 store format，無法確認這個 store 收得下 date 的來源 reference"
                + "——date 照補、reference 不寫")
            fieldsReference = .unavailable(reason: "讀不到 store format，無法確認這個 store 收得下欄位的來源 reference"
                + "——值照補、reference 不寫")
        }
        let plan: AddOnlyEnrichment.Result
        do {
            plan = try AddOnlyEnrichment.plan(entries: load.entries, proposals: proposals,
                                              includeAbsentAuthors: includeAbsentAuthors,
                                              dateReference: dateReference,
                                              fieldsReference: fieldsReference)
        } catch {
            // core 的 InputError 已指名第 N 筆與理由；欄位名來自呼叫端＝未信任字串，消毒後轉出。
            throw ServiceError.invalid(displaySafeError(error, max: 512))
        }

        var byCitekey: [String: Entry] = [:]
        for e in load.entries { byCitekey[e.citekey] = e }
        var order: [String] = []
        var ordered = Set<String>()
        for item in plan.items where item.category == .added {
            guard let ck = item.citekey, let current = byCitekey[ck] else { continue }
            if ordered.insert(ck).inserted { order.append(ck) }
            byCitekey[ck] = AddOnlyEnrichment.applied(item.outcome, to: current)
        }

        var written: [String] = []
        var writeFailed: [String: String] = [:]
        var indexRebuilt = false
        if !dryRun {
            let update = selected?.load.entries.count == order.count
                ? selected?.update : index.prepareUpdates(order.compactMap { byCitekey[$0] })
            for ck in order {
                do {
                    try store.writeEntry(byCitekey[ck]!)
                    written.append(ck)
                } catch {
                    writeFailed[ck] = displaySafeError(error, max: 512)
                }
            }
            if !written.isEmpty {
                // rebuild 擲錯不得吞掉整份報告（同 importZotero 的 R10 裁決）
                do {
                    try index.updateAfterWrite(writeFailed.isEmpty ? update : nil)
                    indexRebuilt = true
                } catch {
                    throw ServiceError.invalid(
                        "index rebuild 失敗：\(displaySafeError(error, max: 512))"
                        + "（本趟已落地 \(written.count) 筆："   // display-safe-exempt: Int
                        + "\(written.sorted().map { displaySafeInvisible($0, max: 200) }.joined(separator: ", "))）")
                }
            }
        }

        var counts: [String: Int] = [:]
        for c in AddOnlyEnrichment.Category.allCases { counts[c.rawValue] = 0 }
        for item in plan.items { counts[item.category.rawValue, default: 0] += 1 }
        let shown = itemLimit.map { Array(plan.items.prefix($0)) } ?? plan.items

        let writtenSet = Set(written)
        var d: [String: Any] = [
            "dryRun": dryRun,
            "proposals": proposals.count,   // display-safe-exempt: Int
            "counts": counts,   // display-safe-exempt: 鍵是封閉列舉的 rawValue、值是 Int
            "itemsTotal": plan.items.count,   // display-safe-exempt: Int
            "truncated": shown.count < plan.items.count,   // display-safe-exempt: Bool
            "items": shown.map { item -> [String: Any] in
                var one: [String: Any] = [
                    "index": item.proposalIndex,   // display-safe-exempt: Int
                    "category": item.category.rawValue,   // display-safe-exempt: 封閉列舉的 rawValue
                    "additions": item.additions.map { a -> [String: String] in
                        ["key": displaySafe(a.key, max: 80),
                         "kind": a.kind.rawValue,   // display-safe-exempt: 封閉列舉的 rawValue
                         "value": displaySafe(a.valueSummary, max: 512)]
                    },
                    "alreadyPresent": item.alreadyPresent.map { displaySafe($0, max: 80) },
                    "matches": item.matches.map { displaySafe($0, max: 200) },
                ]
                if let ck = item.citekey { one["citekey"] = displaySafe(ck, max: 200) }
                if let r = item.reason { one["reason"] = displaySafe(r, max: 512) }
                if let s = item.sourceDigest { one["sourceDigest"] = displaySafe(s, max: 200) }
                // #542：#517 讓來源三欄齊備時**把 retrieval reference 寫進 store**，而這個
                // payload 在此之前不帶那件事——MCP 消費端在結構上看不出 provenance 寫了沒，
                // 而 CLI 逐筆印著一句「只記在報告，不進 store」（#517 之前為真，之後為假）。
                // 兩面缺的是同一個欄位，所以補在這裡、兩面同源（`mcp-cli-parity` 讀取面的要求）。
                // 鍵名本身說出事實（#542 後續）：dry-run 什麼都沒寫，先前照樣帶 `provenanceWritten`，CLI 就印「已寫入」；
                // `--apply` 而那筆寫入失敗時同樣。計畫、落地、沒落地三種狀態各用一個鍵，消費端不必自己拿 dryRun 與
                // writeFailed 去交叉推論。
                if !item.outcome.addedReferences.isEmpty {
                    let refFields = item.outcome.addedReferences.map { displaySafe($0.field, max: 120) }
                    if dryRun {
                        one["provenancePlanned"] = refFields
                    } else if let ck = item.citekey, writtenSet.contains(ck) {
                        one["provenanceWritten"] = refFields
                    } else {
                        one["provenanceNotWritten"] = refFields
                    }
                }
                if let s = item.outcome.provenanceSkipped {
                    one["provenanceSkipped"] = displaySafe(s, max: 300)
                }
                // #655：來源齊備、值補了、reference 刻意不寫的欄位與理由（`authors` 一律；`date` 在 format < 20 時）。
                // 與上面三個狀態鍵正交：`date` 寫得進去時它在 provenancePlanned／Written 裡，寫不進去時在這裡。
                if !item.outcome.provenanceOmitted.isEmpty {
                    one["provenanceOmitted"] = Dictionary(item.outcome.provenanceOmitted.sorted { $0.key < $1.key }.map {   // #669：截斷不是單射，不 trap
                        (displaySafe($0.key, max: 80), displaySafe($0.value, max: 600))
                    }, uniquingKeysWith: { first, _ in first })
                }
                if !item.outcome.refused.isEmpty {
                    one["refused"] = item.outcome.refused.map { displaySafe($0, max: 300) }
                }
                if !item.outcome.partial.isEmpty {
                    one["partial"] = item.outcome.partial.map { displaySafe($0, max: 300) }
                }
                return one
            },
        ]
        if !dryRun {
            d["written"] = written.sorted().map { displaySafe($0, max: 200) }
            d["indexRebuilt"] = indexRebuilt
        }
        if !writeFailed.isEmpty {
            d["writeFailed"] = Dictionary(writeFailed.sorted { $0.key < $1.key }.map {   // #669：截斷不是單射，不 trap
                (displaySafeInvisible($0.key, max: 200), displaySafeClipOnly($0.value, max: 512))   // display-safe-exempt: value 已消毒（displaySafeError 產出，R29 D81），只截——R28 verify 第 9 列
            }, uniquingKeysWith: { first, _ in first })
        }
        return try jsonString(d)
    }

    /// WoS 匯入的 MCP 面（#290——#259 CLI-only 盤點唯一「需要」格；#206 鏡像：
    /// 無損匯入不該取決於面）。與 CLI `import-wos` 走 `WoSImport.run` 同一路徑：
    /// 具名對映＋殘餘收集、idempotent（citekey＋內容）、conflicts 不覆寫、
    /// enriched 只多不少、`droppedColumns` 可見（規則 §3）。
    ///
    /// `path` 是 **server 本機路徑**（stdio 同機前提，與 `importZotero` 一致），
    /// 不是內容上傳。
    public func importWoS(path: String, csv: Bool, dryRun: Bool) throws -> String {
        let expanded = (path as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: expanded) else {
            throw ServiceError.notFound("WoS 匯出檔：\(displaySafeInvisible(expanded, max: 300))")
        }
        let text = try String(contentsOf: URL(fileURLWithPath: expanded), encoding: .utf8)
        // #700（使用者 2026-10-05 裁決第 1 項）：讀不懂的 .gitignore 不擋匯入（含 dry_run）——不改寫它、照常匯入，回應帶 `gitignoreWarning`
        let ignoreProblem = try store.ensureLayout(sourcesIgnore: .report)
        let warning = ignoreProblem.map { Self.gitignoreWarning($0, by: "akashic_import_wos") }
        let report = try WoSImport.run(text: text, store: store,
                                       separator: csv ? "," : "\t", dryRun: dryRun)
        // rebuild 擲錯不得吞掉整份 import report（同 importZotero 的 R10 裁決）
        if !dryRun, !report.created.isEmpty {
            do {
                try LibraryIndex(store: store).rebuild()
            } catch {
                let warningSuffix = warning.map { "\n" + $0 } ?? ""
                throw ServiceError.invalid(
                    "index rebuild 失敗：\(displaySafeError(error, max: 512))"
                    + "（本趟 import 已落地：created \(report.created.count)、"
                    + "enriched \(report.enriched.count)）" + warningSuffix)   // display-safe-exempt: warningSuffix：gitignoreWarning 只含固定句、errno 說明與常數區塊（SourcesIgnoreProblem.warningLines）
            }
        }
        var d: [String: Any] = [
            "dryRun": dryRun,
            "created": report.created.map { displaySafe($0, max: 200) },
            "unchanged": report.unchanged.map { displaySafe($0, max: 200) },
            "enriched": report.enriched.map { displaySafe($0, max: 200) },
            "conflicts": report.conflicts.map { displaySafe($0, max: 200) },
        ]
        if !report.aliasGroups.isEmpty {
            d["aliasGroups"] = report.aliasGroups.map { g in g.map { displaySafe($0, max: 200) } }
        }
        if !report.skippedRows.isEmpty {
            d["skippedRows"] = report.skippedRows.map { displaySafe($0, max: 300) }
        }
        if !report.droppedColumns.isEmpty {
            // 欄位名是第三方字串——鍵值都消毒（同 importZotero 的 residualFields 慣例）
            d["droppedColumns"] = Dictionary(   // #669：截斷不是單射，不 trap
                report.droppedColumns.sorted { $0.key < $1.key }.map { (displaySafe($0.key, max: 200), $0.value) },
                uniquingKeysWith: { first, _ in first })
        }
        if let warning { d[Self.gitignoreWarningKey] = warning }
        return try jsonString(d)
    }

    /// 兩個匯入的回應鍵：`.gitignore` 沒加上 sources 排除區塊時的 warning（只在有問題時出現）。#700：使用者 2026-10-05 裁決第 1 項——
    /// 匯入不寫 `sources/`，讀不懂的 `.gitignore` 改成警告後繼續（同 `doctor`）；擋存檔進版控的防線在 `store-source`。
    public static let gitignoreWarningKey = "gitignoreWarning"

    /// `gitignoreWarningKey` 的值：與 CLI `doctor`／`import-zotero` 同一份文字（`SourcesIgnoreProblem.warningLines`），以換行接起來。
    /// 只含固定句、errno 數字與系統的固定英文說明、常數區塊——不含使用者資料。
    static func gitignoreWarning(_ problem: SourcesIgnoreProblem, by tool: String) -> String {
        problem.warningLines(by: tool, note: SourcesIgnoreProblem.importContinuedNote, rerun: SourcesIgnoreProblem.importRerun)
            .joined(separator: "\n")
    }

    // MARK: - Internals

    func requireEntry(_ citekey: String) throws -> Entry {
        try requireEntry(citekey, in: store.load().entries)
    }

    private func requireEntry(_ citekey: String, in entries: [Entry]) throws -> Entry {
        // #628（R1 verify）：tag／link／set-status 經這裡定位——`first(where:)` 在 citekey 重複或共用 id 時會猜是哪一筆
        if entries.unlocatableCitekeys.contains(citekey) {
            throw ServiceError.invalid(
                "work「\(displaySafeInvisible(citekey, max: 200))」無法唯一定位（\(UnlocatableReason.work)）——"
                + "拒絕寫入；先修好（#628／#641）")
        }
        guard let entry = entries.first(where: { $0.citekey == citekey }) else {
            throw ServiceError.notFound("citekey「\(displaySafeInvisible(citekey, max: 200))」")
        }
        return entry
    }

    /// 保留呼叫順序，先加再移除。同一次命令的多個值不逐一搜尋整個陣列。
    private static func update(_ values: inout [String], adding: [String], removing: [String]) {
        var seen = Set(values)
        for value in adding where seen.insert(value).inserted { values.append(value) }
        let excluded = Set(removing)
        values.removeAll { excluded.contains($0) }
    }

    /// 標籤、狀態與關係不改定位鍵。索引可證明唯一性時仍從原檔讀取、照常走寫入檢查。
    /// 沒有把握時用完整資料重新定位，成功寫入後重建。
    private func editEntry(_ citekey: String, change: (inout Entry) -> Void) throws -> Entry {
        let store = self.store
        let index = LibraryIndex(store: store)
        if let edit = index.prepareEdit(citekey: citekey) {
            var edited = edit.entry
            change(&edited)
            if try !store.canKeepFile(edit.entry, edited) {
                try store.writeEntry(edited)
                try index.updateAfterWrite(edit.update)
            }
            return edited
        }
        let (load, writer) = try store.loadForEditing(.work, key: citekey)
        let original = try requireEntry(citekey, in: load.entries)
        var entry = original
        change(&entry)
        if try writer.canKeepFile(original, entry) {
            try index.ensureFresh()
        } else {
            try writer.writeEntry(entry)
            try index.rebuild()
        }
        return entry
    }

    /// 版本、文獻庫身分與來源檔變更的判斷由各讀取入口共用。
    func ensureFreshIndex() throws {
        try LibraryIndex(store: store).ensureFresh()
    }

    func freshEngine() throws -> QueryEngine {
        try ensureFreshIndex()
        return try QueryEngine(indexPath: store.indexURL)
    }

    /// 空結果 + 有 quarantined 檔 ＝ **無法判定**，不是「沒有」（#294）。
    ///
    /// `person()`／`venue()` 早有這條紀律（#227 verify R-4／R2 C6）：單筆查無時若
    /// store 另有讀不進來的檔，擲 `undeterminable` 而非 `notFound`。本函式把同一條
    /// 紀律推廣到**列表面**——它們先前把「讀不進來」折成「空」，於是
    /// `akashic people` 回「無 person 記錄」、MCP 回 `[]` + `isError:false`，
    /// **LLM 消費端會據此斷言 library 是空的**。
    ///
    /// 依 `entity-backlink-completeness` 執行細節 4：「『這個人零篇著作』與『查不到
    /// 這個人』是兩件事……折成同一個輸出會讓使用者無法分辨。」
    ///
    /// **只在結果為空時呼叫**——判準需要 quarantine 計數而 `load()` 有成本，非空
    /// 路徑因此零開銷。
    ///
    /// ## 誠實邊界：非空但不完整的情況本函式不管
    ///
    /// 回傳 500 筆而另有 3 筆讀不進來時，結果是**不完整**（而非誤導），本函式放行。
    /// 要讓那個情況也可見需要在 payload 加欄位——四面都回 JSON 字串，附註文字會破壞
    /// 解析，而加欄位會動 published MCP contract。那是另一個範圍的裁決，已在 #294
    /// 的結案摘要具名交出，不在此靜默略過。
    func assertEmptinessIsDeterminable(_ what: String, count knownCount: Int? = nil) throws {
        let count = try knownCount ?? store.load().quarantined.count
        guard count == 0 else {
            throw ServiceError.undeterminable(
                "\(what)——查詢結果為空，但 store 另有 \(count) 個檔 "   // display-safe-exempt: what 是呼叫端的編譯期字面（"search"／"people"／…），非 store 衍生；count 是 Int
                + "quarantined（可能是未遷移的舊形狀，答案或許在其中）；"
                + "見 akashic doctor")
        }
    }

    func summaryDict(_ s: EntrySummary) -> [String: Any] {
        var d: [String: Any] = [
            // #164 第四方向抓到的：`type` 是 biblatex 型別，來自 Zotero 匯入的映射
            // ——值域**看起來**封閉，但 `Entry.validate()` 只驗「不可為空」，沒有
            // 白名單。與同一個 dict 裡已消毒的 citekey／title 同源。
            "citekey": displaySafe(s.citekey, max: 200),
            "type": displaySafe(s.type, max: 200),
            "title": displaySafe(s.title, max: 800),
            "authors": s.authors.map { displaySafe($0, max: 200) },
        ]
        if let year = s.year { d["year"] = year }   // display-safe-exempt: Int
        // #156 verify 156-15：`journal` 先前**裸送**。同一個檔案的 `entryDict` 自己
        // 寫著「fields 值是 biblatex 第三方內容（journal、booktitle…）——與 title
        // 同源」並在那裡消毒了——一處消毒、一處裸送，與 `bcd46d4` 剛修掉的
        // `["literal": literal]` 是同一個形狀。summaryDict 餵的是 publications／
        // search 回應，MCP 直達 LLM。
        if let journal = s.journal { d["journal"] = displaySafe(journal, max: 800) }
        return d
    }

    func entryDict(_ entry: Entry) -> [String: Any] {
        var d: [String: Any] = [
            "id": entry.id.uuidString,
            "citekey": displaySafe(entry.citekey, max: 200),
            "type": entry.type.rawValue,   // display-safe-exempt: 封閉列舉的 rawValue，編譯期常量（#325）
            "title": displaySafe(entry.title, max: 800),
            "authors": entry.authors.map { author -> [String: String] in
                switch author {
                case .key(let k): return ["key": displaySafe(k, max: 200)]
                // #323：團體作者。key 受 StoreKey 約束但仍消毒——與 person key 同待遇
                case .organization(let k): return ["organization": displaySafe(k, max: 200)]
                // literal 是 Zotero 匯入的第三方原文——掃描器對 case 行的短變數
                // 值是盲點（見 DisplaySinkCoverageTests doc），此站點靠人工 + 測試釘
                case .literal(let s): return ["literal": displaySafe(s, max: 400)]
                }
            },
            // fields 的**值**是 biblatex 第三方內容（journal、booktitle…）——與 title
            // 同源；**鍵**同樣是第三方輸入（import-wos 殘餘收集會照收未知欄位名），且
            // 是 load-time quarantine 唯一不檢查的裸格（#219 verify D3：citekey／
            // libraries 有 StoreKey 閘門，欄位鍵兩層皆空）——鍵值都要包。碰撞處置：
            // 消毒後兩個不同鍵可能撞同一字串，先依原始鍵排序再取第一個，避免
            // uniqueKeysWithValues trap 且結果決定性。
            "fields": Dictionary(
                entry.fields.sorted { $0.key < $1.key }
                    .map { (displaySafe($0.key, max: 200), displaySafe($0.value, max: 800)) },
                uniquingKeysWith: { first, _ in first }),
        ]
        if let date = entry.date { d["date"] = displaySafe(date, max: 200) }
        // **團體作者的成員名單**（#742）。鍵名沿用 YAML 的 `group-members`；團體名與成員是作品裡的第三方原文，逐一消毒。
        if !entry.groupMembers.isEmpty {
            d["group-members"] = entry.groupMembers.map { list -> [String: Any] in
                ["group": displaySafe(list.group, max: 400),
                 "rests-on": list.restsOn,   // display-safe-exempt: list.restsOn 在 decode 時過 isValidDigest（sha256: 加小寫十六進位）
                 "page": list.page,   // display-safe-exempt: Int
                 "members": list.members.map { displaySafe($0, max: 400) }]
            }
        }
        // **識別碼**（#425 verify HIGH）。在此之前 `entryDict` 一個都沒有——
        // `akashic get-entry` 與 MCP 兩面同時對 work 的識別碼失明，而它們自 §4 起
        // 就在磁碟上。與已修的 venue ISSN 是**同一族、換一個 entity kind**。
        //
        // 讀 `canonical*` 而非結構化欄位本身：遷移略過的記錄仍把值放在 `fields`
        // 殘留裡，而使用者要看的是「這筆有沒有 DOI」，不是「它存在哪一層」。
        if !entry.canonicalDOIs.isEmpty {
            d["doi"] = entry.canonicalDOIs.map { displaySafe($0.normalized, max: 200) }
        }
        if !entry.canonicalPMIDs.isEmpty {
            d["pmid"] = entry.canonicalPMIDs.map { displaySafe($0.normalized, max: 200) }
        }
        if !entry.canonicalISBNs.isEmpty {
            d["isbn"] = entry.canonicalISBNs.map { displaySafe($0.normalized, max: 200) }
        }
        // **載體**（封閉列舉的第 14 條邊，#304）。在此之前 `entryDict` 讀不到它——
        // 而它是 work 通往 venue 的**唯一**路徑，#394 之後 ISSN 就住在那個 venue 上。
        // 一個看不到 `venues` 的 `get-entry`，說不出這篇文章的 ISSN 是從哪裡來的（#426）。
        //
        // **二態原樣輸出，不折成顯示名**：`.literal` 是誠實狀態不是壞掉的 `.key`
        // （`literal-first-then-key` 第 2 段）。折成 `displayName` 會讓消費端無法分辨
        // 「已歸戶」與「還沒歸戶」，而那正是 campaign 的進度量測所依據的區分。
        // 形狀與上面的 `authors` 一致——同為二態 ref，不該有兩種渲染慣例。
        if !entry.venues.isEmpty {
            d["venues"] = entry.venues.map { v -> [String: String] in
                switch v {
                case .key(let k): return ["key": displaySafe(k, max: 200)]
                case .literal(let s): return ["literal": displaySafe(s, max: 400)]
                }
            }
        }
        // **學位論文的專屬事實**（#335 的 `ThesisFacts`）。APA7 §10.6 的匯出靠它，
        // 而兩個讀取面在 #426 之前都看不到它。
        //
        // `availability` 是帶關聯值的 enum，逐 case 展開而**不加預設**：`nil` ＝ 未查，
        // 型別 doc 明寫「不得折成任何預設值」。`published` 的 repository 與 url 都可選
        // ——手冊例 65／66 是已出版卻沒有典藏庫名的論文，折疊它們會逼人編造。
        if let thesis = entry.thesis {
            var th: [String: Any] = [:]
            if let degree = thesis.degree {
                th["degree"] = degree.rawValue   // display-safe-exempt: 封閉列舉的 rawValue
            }
            switch thesis.availability {
            case .unpublished:
                th["availability"] = "unpublished"   // display-safe-exempt: 編譯期常量
            case .published(let repository, let url):
                var pub: [String: Any] = [:]
                if let r = repository { pub["repository"] = displaySafe(r, max: 400) }
                if let u = url { pub["url"] = displaySafe(u, max: 800) }
                th["availability"] = "published"   // display-safe-exempt: 編譯期常量
                if !pub.isEmpty { th["published"] = pub }
            case nil:
                break   // 未查——不寫任何鍵，缺席即「不知道」
            }
            if !th.isEmpty { d["thesis"] = th }
        }
        // 欄位層級的 provenance（封閉列舉的第 15 條邊，#394 §5）。
        // 只列**它支撐哪個欄位與哪個值**——digest 與 statement 屬 `doctor` 的職責。
        if !entry.references.isEmpty {
            d["references"] = entry.references.map { r -> [String: Any] in
                var one: [String: Any] = ["field": displaySafe(r.field, max: 200)]
                if let v = r.value { one["value"] = displaySafe(v, max: 200) }
                return one
            }
        }
        if !entry.attachments.isEmpty {
            d["attachments"] = entry.attachments.map {
                [$0.kind.rawValue: displaySafe($0.path, max: 800)]
            }
        }
        // 單一 Zotero 來源的輸出形狀——主來源與附加來源共用（#605）。
        func provenanceDict(_ prov: Provenance) -> [String: Any] {
            // #171 verify 171-5(a)：與**下一行**的 `zotero_hash` 同一個 struct、同一個
            // 來源、同一個 dict——那行包了 displaySafe 而這行沒有。這正是本檔案已經
            // 記錄過三次的形狀（literal／journal／tags）：同資料兩種待遇。
            var p: [String: Any] = ["zotero_key": displaySafe(prov.zoteroKey, max: 200),
                                    "zotero_version": prov.zoteroVersion]
            if let lid = prov.libraryID { p["library_id"] = lid }   // display-safe-exempt: Int
            // #156 verify R4：Zotero 來源的字串（雖為 hash 形狀，但本 binary 未驗證
            // 它真的是 hash——那是 Zotero 寫進來的自由字串）
            if let hash = prov.zoteroHash {
                p["zotero_hash"] = displaySafe(hash, max: 200)
            }
            let iso = ISO8601DateFormatter()
            if let at = prov.importedAt { p["imported_at"] = iso.string(from: at) }
            if let at = prov.orphanedAt {
                p["orphaned"] = true
                p["orphaned_at"] = iso.string(from: at)
            }
            return p
        }
        if let prov = entry.provenance {
            d["provenance"] = provenanceDict(prov)
        }
        if !entry.additionalProvenance.isEmpty {
            d["provenance_additional"] = entry.additionalProvenance.map(provenanceDict)
        }
        var akashic: [String: Any] = [:]
        // #156 verify R4：`tags` 是自由文字，且 **#133 起 LLM 可經 MCP 寫入**
        // ——來源面與 divergence 的 judgement 同級，優先於其他幾條
        if !entry.akashic.tags.isEmpty {
            akashic["tags"] = entry.akashic.tags.map { displaySafe($0, max: 200) }
        }
        // libraries 刻意**不**包 displaySafe（#219 verify D4 探針證實安全）：load-time
        // quarantine 以 StoreKey.pattern 逐項驗證，結構上容不下控制字元／bidi；包了
        // 反而讓 key 被跳脫成不再等於 registry key 的字串，--json 消費者對不上 registry
        if !entry.akashic.libraries.isEmpty { akashic["libraries"] = entry.akashic.libraries }
        if let status = entry.akashic.status { akashic["status"] = displaySafe(status, max: 200) }
        // 同 171-5(b)：`link()` 與 `entryDict()` 兩端都吐，兩端都要包。
        if !entry.akashic.relations.cites.isEmpty {
            akashic["cites"] = entry.akashic.relations.cites.map { displaySafe($0, max: 200) }
        }
        if !entry.akashic.relations.related.isEmpty {
            akashic["related"] = entry.akashic.relations.related.map { displaySafe($0, max: 200) }
        }
        // 「這些已儲存的內容是本作品的副本」（store-format §2.4.1）。#614 起有寫入入口（`update-entry --add-source`），而讀取面在此之前
        // 一直看不到它——能寫不能讀（b11c R1 verify 第 11 列；#218／#219 的同一個形狀）。digest 只列，取得記錄在 `sources/index.jsonl`。
        if !entry.akashic.sources.isEmpty {
            akashic["sources"] = entry.akashic.sources   // display-safe-exempt: 每一項在 decode 時過 isValidDigest（sha256: 加小寫十六進位）
        }
        d["akashic"] = akashic
        // #31：讀取面必須露出「這筆記錄有本 binary 不認得的欄位」。只給 key 不給值——
        // 值是未信任的逐字原文，灌進 LLM context 沒有意義且是注入面；key 足以讓使用者
        // 知道「這裡有東西、你的 binary 看不懂」並去升級。
        if !entry.unknownFields.isEmpty {
            d["unknownFields"] = entry.unknownFields.map { displaySafe($0.key, max: 200) }.sorted()
        }
        return d
    }

    // MARK: - Venue（#304）

    /// venue 檢視：記錄＋刊名沿革＋**文章編年 list**（依年升冪；裁決五a）。
    /// 空集合顯式報零篇（零篇 ≠ 查無——entity-backlink 執行細節 4）；store 有
    /// quarantined 檔且查無時擲 undeterminable（同 person 的 #227 紀律）。
    /// `venue` 的 key 參數（trim 後不得為空白）——只看參數；CLI 的 `validate()` 呼叫同一個函式（#654）。
    public static func venueLookupKey(_ rawKey: String) throws -> String {
        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw ServiceError.invalid("key 不可為空白") }
        return key
    }

    public func venue(key rawKey: String) throws -> String {
        let key = try Self.venueLookupKey(rawKey)
        return try LibraryIndex(store: store).withVenue(key: key) { lookup in
            guard let record = lookup.record else {
                let count = lookup.quarantinedCount
                if count > 0 {
                    throw ServiceError.undeterminable(
                        "venue「\(displaySafeInvisible(key, max: 200))」——store 另有 "
                        + "\(count) 個檔 quarantined；見 akashic doctor")   // display-safe-exempt: count 是隔離檔數量（Int）
                }
                throw ServiceError.notFound("venue「\(displaySafeInvisible(key, max: 200))」")
            }
            let engine = try QueryEngine(lookup: lookup)
            let works = try engine.venueWorks(key: key)
            var d: [String: Any] = [
                // **`record.key` 而非查找用的 `key`**：輸出該反映**記錄**，不是使用者輸入的
                // 字串。今天兩者必然相同（查找是精確比對），但若查找哪天放寬（大小寫、
                // 正規化），回顯輸入會讓使用者以為庫裡存的是他打的那個寫法。
                "key": displaySafe(record.key, max: 200),
                "type": record.type.rawValue,
                // 沿革：時間軸各段（序列化順序；四個時間欄位全帶——#218 R2 的教訓）
                // #675 起多帶 `source`／`note`：`update-venue --edit-name-segment` 的 `match`／`set` 收這六個鍵，而在此之前讀取面看不到後兩個——
                // 同名的兩段只差 source 或 note 時（#565 起合併會拒絕的那種），呼叫端無從認出要改哪一段（能寫不能讀，#218／#219 的形狀）
                "names": record.names.inSerializationOrder.map { seg -> [String: Any] in
                    var n = Self.nameSegmentFieldsDict(seg, attestedCap: nil)   // 讀取面全列（`match` 要逐項相同）
                    n["value"] = displaySafe(seg.value, max: 200)
                    return n
                },
                // 編年（依年升冪；QueryEngine 排序）——空陣列也要出現（零篇是答案不是缺席）
                "works": works.map { w -> [String: Any] in
                    var e: [String: Any] = ["citekey": displaySafe(w.citekey, max: 200),
                                            "title": displaySafe(w.title, max: 500)]
                    if let y = w.year { e["year"] = y }   // display-safe-exempt: Int
                    return e
                },
                "workCount": works.count,   // display-safe-exempt: Int
            ]
            if !record.authorized.isEmpty {
                d["authorized"] = record.authorized.map { displaySafe($0, max: 200) }
            }
            // **異寫法**（#422）。與 `authorized` 並列的第二個分割——在此之前 `names` 的
            // 時間軸同時裝沿革與別名，而讀取面無從區分。空清單不輸出（同既有慣例）。
            if !record.variant.isEmpty {
                d["variant"] = record.variant.map { displaySafe($0, max: 200) }
            }
            // **本刊使用頁碼嗎**（#406）。三態：`true`／`false`／缺席（＝尚未判定）。
            // 缺席**不輸出這個鍵**——那與 `false` 是兩件事，而輸出 `null` 會讓消費端要多
            // 一層判斷才能區分「沒查」與「查了、答案是不用」。
            if let p = record.paginated { d["paginated"] = p }   // display-safe-exempt: Bool
            // **判定的理由與證據要看得到**（#406 R1 verify：33 句 statement＋37 個
            // digest 先前只能手開 YAML——verdicts 解析器對 `field: paginated` 靜默跳過，
            // 「判定錯了可以回溯」的回溯半邊在所有讀取面缺席）。逐筆帶 statement 與
            // rests-on；翻轉留史時多筆並存，序列化順序即判定順序。
            // compactMap 只留判斷型（R2 verify NEW BUG 2：初版 map 對非 judgement kind
            // 輸出空 dict——附著驗證雖擋 extraction 進 store，讀取面不該倚賴那個前提
            // 產出空白列）。
            let pagJudgements = record.references
                .filter { $0.field == "paginated" }
                .compactMap { r -> [String: Any]? in
                    guard case .judgement(let stmt, let ro) = r.kind else { return nil }
                    // display-safe-exempt: digest 由 isValidDigest 保證只含 sha256:+hex
                    return ["statement": displaySafe(stmt, max: 500), "restsOn": ro]
                }
            if !pagJudgements.isEmpty { d["paginatedJudgements"] = pagJudgements }
            if let note = record.note { d["note"] = displaySafe(note, max: 500) }
            // **通用 references**（#673）：不是 verdict、不是 `paginated` 判定的那些（`issn`／`names` 的來源記錄，手改或舊資料另可能有
            // `authorized`／`note`）。在此之前**寫得進去（#587）、讀不出來**——要定位一筆來移除（`update-venue --remove-reference`）得先開 YAML。
            // 鍵名同 `--references` 的輸入形；有界（`venueReferencesCap`），超過的以 `referencesTotal`／`referencesTruncated` 揭露；沒有就不輸出這些鍵。
            let genericReferences = record.references.filter(Self.isGenericVenueReference)
            if !genericReferences.isEmpty {
                d["references"] = genericReferences.prefix(Self.venueReferencesCap).map(Self.referenceDict)
                d["referencesTotal"] = genericReferences.count   // display-safe-exempt: Int
                if genericReferences.count > Self.venueReferencesCap { d["referencesTruncated"] = true }   // display-safe-exempt: Bool
            }
            // ISSN（#394 §5／verify）。**在此之前兩個讀取面都看不到它**——§8 的遷移把
            // 39 個 venue 的 ISSN 寫進磁碟，而 `akashic venue` 與 `--json` 都沒有這一格，
            // 於是「庫裡有這個號」與「查不到這個號」在使用者眼中完全一樣。
            //
            // 空清單**不輸出這個鍵**（同 `authorized`／`note` 的既有慣例）：venue 沒有
            // 登記 ISSN 是常態（會議、出版社、網站），輸出空陣列是雜訊不是訊號。

            // ISSN（#394 §5／verify）。**在此之前兩個讀取面都看不到它**——§8 的遷移把
            // 39 個 venue 的 ISSN 寫進磁碟，而 `akashic venue` 與 `--json` 都沒有這一格，
            // 於是「庫裡有這個號」與「查不到這個號」在使用者眼中完全一樣。
            //
            // 空清單**不輸出這個鍵**（同 `authorized`／`note` 的既有慣例）：venue 沒有
            // 登記 ISSN 是常態（會議、出版社、網站），輸出空陣列是雜訊不是訊號。
            if !record.issn.isEmpty {
                d["issn"] = record.issn.map { i -> [String: Any] in
                    var one: [String: Any] = ["value": displaySafe(i.normalized, max: 40)]
                    // `medium` 缺席 ＝ **還沒查**，是合法狀態不是缺陷；缺席就不寫這個鍵。
                    if let m = i.medium { one["medium"] = m.rawValue }   // display-safe-exempt: 封閉列舉 rawValue
                    return one
                }
            }
            // resolution verdict（`entity-backlink-completeness` 第 13 條邊）。**person 那面
            // 早就有這一格，venue 沒有**——而 `resolve-venues` 的判定同樣落在被判定的 venue
            // 記錄上，於是「這個 venue 收過哪些歸戶判定」在讀取面完全不可見。
            //
            // state 的判定與 person 那面共用 `verdictObservationState`，只是看的邊不同：person 看
            // `authors`，venue 看 `venues`。仍是 literal ⇒ observed（這條 verdict 描述的配對還在）；
            // confirmed 且已升格成這個 venue 的 key ⇒ applied（判定已落實，記錄留作 provenance，#761——
            // 先前這裡也算 stale，於是真正失效的那一類混在裡面看不出來）；其餘 ⇒ stale。
            let (verdicts, verdictMalformed) = ResolutionLedger.verdicts(references: record.references)
            let decidedKeys = Self.decidedPairingKeys(record.references)
            if !verdicts.isEmpty {
                let holders = Set(verdicts.lazy.filter { $0.holderKind == .work }.map(\.holder))
                let venues = try engine.workLiterals(for: holders, field: .venue)
                let ownWorks = Set(works.map(\.citekey))   // 以這個 venue 的 key 為載體的作品，就是上面的編年清單
                d["verdicts"] = verdicts.map { v -> [String: Any] in
                    let literalPresent = v.holderKind != .work || venues[v.holder]?.contains(v.literal) == true
                    let ownKeyPresent = v.holderKind == .work && ownWorks.contains(v.holder)
                    var vd: [String: Any] = ["kind": v.kind.rawValue,   // display-safe-exempt: VerdictKind 是封閉列舉 rawValue
                            "holder_kind": v.holderKind.rawValue,   // display-safe-exempt: 同上
                            "holder": displaySafe(v.holder, max: 200),
                            "literal": displaySafe(v.literal, max: 200),
                            "rule": displaySafe(v.rule, max: 200),
                            "state": Self.verdictObservationState(kind: v.kind, literalPresent: literalPresent,
                                                                  ownKeyPresent: ownKeyPresent)]
                    if v.kind == .undecided {   // #619：未決記錄逐筆印查了什麼（有界：前 5 個 digest ＋ 總數）
                        vd["statement"] = displaySafe(v.statement, max: 800)
                        vd["restsOn"] = v.restsOn.prefix(5).map { displaySafe($0, max: 80) }
                        if v.restsOn.count > 5 { vd["restsOnTotal"] = v.restsOn.count }
                        if decidedKeys.contains(ProvenanceReference.verdictPairingKey(value: ProvenanceReference.VerdictPairingValue(holderKind: v.holderKind, holder: v.holder, literal: v.literal).encoded) ?? "") { vd["state"] = "history" }   // 判定後保留的查證歷史——看實際的判定，不看觀測（R2 verify）
                    }
                    return vd
                }
            }
            if !verdictMalformed.isEmpty {
                d["verdictMalformed"] = verdictMalformed.map { displaySafe($0, max: 300) }
            }
            if !record.unknownFields.isEmpty {
                d["unknownFields"] = record.unknownFields.map { displaySafe($0.key, max: 200) }.sorted()
            }
            return try jsonString(d)
        }
    }

    /// venue 列舉（key／type／顯示名／文章數）。
    public func venues() throws -> String {
        let load = try store.load()
        let counts = try freshEngine().venueWorkCounts()
        let rows = load.venues.sorted { $0.key < $1.key }.map { v -> [String: Any] in
            ["key": displaySafe(v.key, max: 200),
             "type": v.type.rawValue,
             "name": displaySafe(v.displayName, max: 200),
             "workCount": counts[v.key] ?? 0]   // display-safe-exempt: counts[v.key] 是索引彙總的 Int，缺席為零
        }
        return try jsonString(["venues": rows, "count": rows.count])   // display-safe-exempt: Int
    }

    /// venue 單筆建檔（同 addPerson 形：寫入面封閉例外、key 已存在拒絕）。
    /// names 全部進時間軸（無時間段）；authorized 留空——指定是人的判斷。
    /// 建一筆 venue。`issn` 於 #394 加入——理由與 `updateVenue` 的 `addISSN` 同：
    /// 欄位、型別、正規化都已存在，只差一個參數。建檔時就知道 ISSN 是常見的，
    /// 少了它就得「先建再更新」，而那讓一次操作變成兩次、中間有一個 ISSN 不在的狀態。
    /// 名字寫入的共用入口（#554 D8）：canonical → 逐項驗（`NameIdentity.wellFormednessIssue`，
    /// 與 `Venue.validate()` 同一份謂詞）→ 去重保序。空白項是「沒說話」，跳過；任一項不合
    /// 即整批拒絕、零寫入、訊息帶參數名。回傳的每一項都是 canonical 形。
    private static func vetVenueNames(_ raw: [String]?, parameter: String) throws -> [String] {
        try vetVenueNamesReportingBlanks(raw, parameter: parameter).vetted
    }

    /// 同上，另回傳被略過的全空白項——`add_variant`／`authorize` 各自回報（R12 verify logic 第 25 列：判定型寫入面上的靜默 no-op；
    /// `add_names` 走 `namesReport` 已經報得出來）。
    /// 呼叫端陣列進拒絕訊息時的項數上限（R13 verify security 第 25 列；#562 家族在本面的收口）：列 10 項、其餘只說數量。
    /// 逃脫由呼叫端的 `render` 做（各站點的上限不同：原字串 400、名字 120）。
    static func listCapped(_ items: [String], render: (String) -> String) -> String {
        let cap = 10
        let shown = items.prefix(cap).map(render).joined(separator: "、")
        return items.count > cap ? shown + "…（共 \(items.count) 項）" : shown   // display-safe-exempt: Int；shown 由 render 逐項消毒
    }

    /// #557 起 organization 的 `authorize` 也走它（organization 沒有 `unauthorize`，#557 R1 verify 之後拿掉；入口的輸入檢查；organization 沒有 venue 那道 D8 的 store 不變式）。
    static func vetVenueNamesReportingBlanks(_ raw: [String]?, parameter: String) throws -> (vetted: [String], blanks: [String]) {
        var seen = Set<String>()
        var out: [String] = []
        var bad: [String] = []
        var blanks: [String] = []
        for (i, r) in (raw ?? []).enumerated() {
            // 單一名字的位元組上限（#557 R2 verify 第 19／27 列）：先前沒有上限，一個 9,000,000 字元的「名字」要先 canonical 才被 8 MiB 的寫入閘擋
            // （真 binary 62 秒），而 organization 沒有名字的移除面。數字不另立：取 edit_name_segment 對名字的同一個上限（`AddOnlyEnrichment.maxValueBytes`），
            // 在 canonical 之前擋——整批拒絕、不截斷
            guard r.utf8.count <= AddOnlyEnrichment.maxValueBytes else {
                throw ServiceError.invalid(
                    "\(parameter) 的第 \(i + 1) 項超過 \(AddOnlyEnrichment.maxValueBytes) 位元組（實得 \(r.utf8.count)）——那不是一個名字；整批拒絕、零寫入，不截斷")   // display-safe-exempt: parameter 是呼叫端參數名的編譯期常量；i、r.utf8.count 與 AddOnlyEnrichment.maxValueBytes 都是 Int
            }
            let c = NameIdentity.canonical(r)
            if c.isEmpty { blanks.append(r); continue }
            if let why = NameIdentity.wellFormednessIssue(c) {
                // 原字串自己截 120 字元（R6 verify 第 7／12 列：只對整項截 400 的話，貼錯一整段摘要時
                // 被截掉的正是操作者要看的理由）；整項在下面 throw 時經 displaySafe（一次——它不冪等）
                // 以 scalar 計，不是 Character（R7 verify 第 16 列：combining-mark 密集的輸入 120 個 Character 可以是
                // 596 個 scalar，而外層 displaySafe 以 scalar 截 400，理由又不見了）
                let shown = r.unicodeScalars.count > 120
                    ? String(String.UnicodeScalarView(r.unicodeScalars.prefix(120))) + "…" : r
                bad.append("「\(shown)」\(why)")   // display-safe-exempt: 整項在 throw 時經 displaySafe 消毒；why 是 NameIdentity 的固定訊息
                continue
            }
            if seen.insert(c).inserted { out.append(c) }
        }
        if !bad.isEmpty {
            // 每項 400（原字串截 120 ＋ 理由）、**項數截 10**（R13 verify security 第 25 列：三則入口拒絕訊息的項數由呼叫端陣列決定、
            // 回進 MCP tool result——與 `--rows`／`verdictsRetired` 設上限的同一個論證；`listCapped` 三處共用）
            // 逃脫以性質不以列舉（R13）：這則訊息在結構上帶著它剛拒掉的那個不可見字元（R12 verify security 第 14 列的同一形）
            throw ServiceError.invalid("\(parameter) 的 " + Self.listCapped(bad) { displaySafeInvisible($0, max: 400) })   // display-safe-exempt: parameter 是呼叫端參數名的編譯期常量
        }
        return (out, blanks)
    }

    /// `add_venue` 只看參數的檢查（#654）：type 值域、key 格式、名字（`vetVenueNames`——canonical、逐項驗、去重）、ISSN。
    /// 回傳型別化的值；「已存在」要讀 store，不在這裡。CLI 的 `validate()` 呼叫同一個函式。
    public static func addVenueArguments(key: String, names: [String], type rawType: String,
                                         issn: [String]?) throws -> (type: VenueType, names: [String], issn: [ISSN], issnDropped: [String]) {
        guard let vtype = VenueType(rawValue: rawType) else {
            throw ServiceError.invalid(
                "type「\(displaySafeInvisible(rawType, max: 60))」不在封閉列舉（\(VenueType.domainDescription)）")   // display-safe-exempt: domainDescription 由 VenueType.allCases 的 rawValue 組成，那些是 Swift 原始碼裡的識別字（編譯期常量），不含使用者資料
        }
        // key 格式先前只在寫入閘（`Venue.validate()`）擋——讀完整個 store 之後才判，而它只看參數
        guard StoreKey.isValid(key) else {
            throw ServiceError.invalid("venue key「\(displaySafeInvisible(key, max: 200))」不符合 \(StoreKey.pattern)，拒絕寫入")   // display-safe-exempt: StoreKey.pattern 是編譯期常量；key 已消毒
        }
        // 同一欄位的第四個寫入者走同一個入口（#554 R4 verify 第 1 列：`add-venue --names "X "`
        // 曾原樣存入、連空字串都收，種下的髒條目讓乾淨拼法永遠進不了）
        let vetted = try vetVenueNames(names, parameter: "names（--names）")
        guard !vetted.isEmpty else {
            // 空陣列與全空白分開說（R11 verify logic 第 26 列）：前者是忘了帶參數，後者是貼到了空白
            throw ServiceError.invalid(names.isEmpty ? "names 是空的——一筆 venue 至少要有一個名字"
                                                     : "names 全是空白——一筆 venue 至少要有一個名字")
        }
        // 不合法即整個拒絕、零寫入（同 `updateVenue`）；相等看正規形；可帶角色（#587，解析與 add_issn 同一個函式）
        let parsed = try parseISSNItems(issn, parameter: "issn（--issn）")
        return (vtype, vetted, parsed?.issns ?? [], parsed?.dropped ?? [])
    }

    public func addVenue(key: String, names: [String], type rawType: String,
                         note: String? = nil, issn: [String]? = nil) throws -> String {
        let (vtype, vetted, issns, issnDropped) = try Self.addVenueArguments(key: key, names: names, type: rawType, issn: issn)
        let load = try store.load()
        guard !load.venues.contains(where: { $0.key == key }) else {
            throw ServiceError.invalid("venue key「\(displaySafeInvisible(key, max: 200))」已存在")
        }
        var venue = Venue(key: key, type: vtype,
                          names: Timeline(vetted.map { TemporalValue(value: $0) }),
                          note: note)
        venue.issn = issns
        try store.writeVenue(venue)
        try LibraryIndex(store: store).rebuild()
        // 回報**存入**的名字（R9 verify logic 第 22 列）：R4 讓本函式走 `vetVenueNames`，payload 卻仍回呼叫端的原陣列——
        // 宣稱 store 沒有的字串，其中 `"Psychometrika "` 是不變式讓 store 不可能持有的。原拼法與 store 的對照見 `namesReport`。
        let report = Self.namesReport(requested: names, before: [], after: vetted)
        return try jsonString(["key": key, "type": vtype.rawValue,
                               "names": vetted.map { displaySafeInvisible($0, max: 200) },
                               "namesFolded": report.folded.map { displaySafeInvisible($0, max: 200) },
                               "namesDropped": report.dropped.map { displaySafeInvisible($0, max: 200) },
                               // display-safe-exempt: ISSN.normalized 由型別保證只含 [0-9X-]
                               "issn": venue.issn.map(\.normalized),
                               // #587：這次寫進去的角色（號 → print／electronic／linking）；空白項不寫、回報
                               "issnMediumRecorded": Self.mediumReport(venue.issn),   // display-safe-exempt: 鍵是 ISSN.normalized（[0-9X-]）、值是 ISSNMedium.rawValue
                               "issnDropped": issnDropped.map { displaySafeInvisible($0, max: 60) }])
    }

    /// 號 → 角色（#587）：有角色的才列。鍵是正規形（只含 [0-9X-]），值是封閉值域的 rawValue。
    static func mediumReport(_ issns: [ISSN]) -> [String: String] {
        issns.reduce(into: [String: String]()) { acc, i in
            if let m = i.medium { acc[i.normalized] = m.rawValue }
        }
    }

    /// 呼叫端送的拼法與 store 的對照（R10 verify logic 第 14 列、regression 第 20 列；R11 verify 第 15／19／21 列改成三桶）：
    /// `alreadyPresent`＝canonical 形在呼叫**之前**就在 store（不論位元組——「冪等，但要說」，與 `alreadyAuthorized` 同一立場）；
    /// `folded`＝canonical 形是這次存進去的、但送來的拼法與存入的位元組不同（尾隨空白、tab、NFD，或同批被去重）；`dropped`＝
    /// canonical 形不在 store（整項空白）。R10 用位元組相等算 `namesDropped`，NFD 輸入同時落在 `names` 與 `namesDropped`；R11 的
    /// `namesRewritten` 把「本來就在」與「這次折過才存」報成同一桶、鍵名宣稱了一次沒發生的改寫（`authorizedRewritten` 是嚴格的
    /// 「store 位元組被改寫」）。`addVenue`（before 為空）與 `updateVenue.add_names` 共用。
    static func namesReport(requested: [String], before: [String], after: [String])
        -> (folded: [String], alreadyPresent: [String], dropped: [String]) {
        let beforeCanon = Set(before.map { NameIdentity.canonical($0) })
        let afterBytes = Set(after.map { Array($0.utf8) })
        let afterCanon = Set(after.map { NameIdentity.canonical($0) })
        var folded: [String] = [], alreadyPresent: [String] = [], dropped: [String] = []
        var seenInBatch: Set<String> = []
        for r in requested {
            let c = NameIdentity.canonical(r)
            if beforeCanon.contains(c) { alreadyPresent.append(r); continue }
            // 先問「到底有沒有存進去」，再問「同批已見」（R29；R28 verify Codex 第 12 列、logic 第 30 列：全空白項的 canonical 都是空字串，
            // 第二個空白項曾被同批去重判成 folded——而它根本沒進 store）
            if !afterCanon.contains(c) { dropped.append(r); continue }
            // 同批的第二筆起一律 folded——`afterBytes` 是集合，分不出「第一筆實際存入」與「同批位元組相同、被去重」（R28；R27 verify Codex 第 7 列：
            // `["Journal", "Journal"]` 兩筆都命中 afterBytes、零回報，而兩面描述承諾回報同批去重）
            if !seenInBatch.insert(c).inserted { folded.append(r); continue }
            if afterBytes.contains(Array(r.utf8)) { continue }
            folded.append(r)
        }
        return (folded, alreadyPresent, dropped)
    }

    /// `update_venue` 只看參數的全部檢查與解析結果（#654）。
    struct UpdateVenueArguments {
        let removeISSN: [(issn: ISSN, reason: String)]
        let namesIn: [String]
        let variantsIn: [String]
        let variantBlanks: [String]
        let authorizeIn: [String]
        let authorizeBlanks: [String]
        /// #559：撤回的名字（canonical）與整項空白的原字串
        let unauthorizeIn: [String]
        let unauthorizeBlanks: [String]
        let type: VenueType?
        /// nil＝這次沒給 add_issn；空陣列＝給了但全是空白。可帶角色（#587）
        let addISSN: [ISSN]?
        /// add_issn 裡整項空白的原字串（#587：先前靜默略過）
        let issnDropped: [String]
        /// nil＝這次不動 paginated
        let paginatedReference: ProvenanceReference?
        /// nil＝這次沒給 references（#587）；形狀已過平面 init
        let references: [ProvenanceReference]?
        /// 空＝這次沒給 remove_reference（#673）；給了就是單獨呼叫，其餘腿都沒給
        let removeReferences: [RemoveReferenceSpec]
        /// 空＝這次沒給 edit_name_segment（#675）；給了就是單獨呼叫，其餘腿都沒給
        let nameSegmentEdits: [NameSegmentEditSpec]
        /// 名字分類腿（add_variant／authorize／unauthorize）的理由與證據（#564）；nil＝這次沒有非空白的名字要分類
        let nameJudgement: AuthorizedDesignation.Judgement?
    }

    /// CLI 的 `validate()` 用（#654）：`update-venue` 只看參數的全部檢查——與服務在讀 store 之前跑的是同一個函式。
    public static func checkUpdateVenueArguments(addNames: [String]?, type rawType: String?, addISSN: [String]?,
                                                 addVariant: [String]?, authorize: [String]?,
                                                 unauthorize: [String]? = nil,
                                                 paginated: Bool?, clearPaginated: Bool,
                                                 judgement: String?, restsOn: [String]?,
                                                 removeISSN: [String]?, references: [Any]? = nil,
                                                 note: String? = nil, removeReference: [Any]? = nil,
                                                 editNameSegment: [Any]? = nil) throws {
        _ = try updateVenueArguments(addNames: addNames, type: rawType, addISSN: addISSN, addVariant: addVariant,
                                     authorize: authorize, unauthorize: unauthorize,
                                     paginated: paginated, clearPaginated: clearPaginated,
                                     judgement: judgement, restsOn: restsOn, removeISSN: removeISSN,
                                     references: references, note: note, removeReference: removeReference,
                                     editNameSegment: editNameSegment)
    }

    /// `updateVenue` 裡只看參數的檢查（#654 原樣搬出；訊息逐字不變）：remove_issn 的形狀、理由、重複與 add_issn 矛盾；三組名字的
    /// canonical 與逐項驗；type 值域；add_issn 的形狀；paginated／clear_paginated 的互斥、理由必填、judgement／rests_on 單獨出現，
    /// 以及那筆 reference 本身（rests-on 的非空與 digest 形狀由 ProvenanceReference 平面 init 驗）；authorize 的兩種自相矛盾。
    /// 先前它們排在讀 store、確認 venue 存在之後，與 store 狀態的檢查交錯；現在全部在讀 store 之前。要讀 store 才判得出來的
    /// （venue 不存在、這本刊沒有要移除的號、舊指定被 reference 指著……）仍在 `updateVenue` 裡。
    /// #587 起多兩項、改一項：`add_issn` 的解析搬到 `parseISSNItems`（收角色；訊息改帶參數名與寫法，與 `add_venue.issn` 同一個函式）、
    /// `references` 的形狀（`parseVenueReferences`）、以及 references 指向 remove_issn 的號這個矛盾。附著要合進記錄才判得出來，仍在 `updateVenue`。
    static func updateVenueArguments(addNames: [String]?, type rawType: String?, addISSN: [String]?,
                                     addVariant: [String]?, authorize: [String]?,
                                     unauthorize: [String]? = nil,
                                     paginated: Bool?, clearPaginated: Bool,
                                     judgement: String?, restsOn: [String]?,
                                     removeISSN: [String]?, references: [Any]? = nil,
                                     note: String? = nil, removeReference: [Any]? = nil,
                                     editNameSegment: [Any]? = nil) throws -> UpdateVenueArguments {
        // remove_reference（#673）與 edit_name_segment（#675）各自單獨呼叫：它們是判定、其餘腿改記錄的值與名字分割，混在一次呼叫裡「移除／改的是哪一筆」與
        // 報告、git 閘的語意都交錯（例：remove_issn 會連帶刪掉指向該號的 reference，同一次再定位它就落空；add_names／add_variant／authorize 會增減
        // 同一份 names，「定位的是哪一段」取決於它們有沒有先跑）。形狀先驗，再驗有沒有其他腿——一次呼叫同時有兩種錯時先報這一種。
        let removeReferenceSpecs = try parseRemoveReferenceSpecs(removeReference)
        let nameSegmentEditSpecs = try parseNameSegmentEditSpecs(editNameSegment)
        /// 除了「這一條腿自己」之外，這次呼叫還給了哪些參數（字面參數名，依固定順序）。兩條單獨呼叫的腿彼此也是「其他腿」。
        func otherLegs(excluding own: String) -> [String] {
            var others: [String] = []
            if addNames != nil { others.append("add_names") }
            if note != nil { others.append("note") }
            if rawType != nil { others.append("type") }
            if addISSN != nil { others.append("add_issn") }
            if addVariant != nil { others.append("add_variant") }
            if authorize != nil { others.append("authorize") }
            if unauthorize != nil { others.append("unauthorize") }
            if paginated != nil { others.append("paginated") }
            if clearPaginated { others.append("clear_paginated") }
            if judgement != nil { others.append("judgement") }
            if restsOn != nil { others.append("rests_on") }
            if removeISSN != nil { others.append("remove_issn") }
            if references != nil { others.append("references") }
            if own != "remove_reference", removeReference != nil { others.append("remove_reference") }
            if own != "edit_name_segment", editNameSegment != nil { others.append("edit_name_segment") }
            return others
        }
        if !removeReferenceSpecs.isEmpty {
            let others = otherLegs(excluding: "remove_reference")
            guard others.isEmpty else {
                throw ServiceError.invalid(
                    "remove_reference（--remove-reference）單獨呼叫——不與 \(others.joined(separator: "、")) 組合（移除是判定，其餘腿改記錄的值與名字分割，"   // display-safe-exempt: others 是本函式的字面參數名
                    + "混在一次呼叫裡報告與 git 閘的語意會交錯）；整批拒絕、零寫入")
            }
        }
        if !nameSegmentEditSpecs.isEmpty {
            let others = otherLegs(excluding: "edit_name_segment")
            guard others.isEmpty else {
                throw ServiceError.invalid(
                    "edit_name_segment（--edit-name-segment）單獨呼叫——不與 \(others.joined(separator: "、")) 組合（改寫名字段是判定，其餘腿改記錄的值、名字分割與同一份 names，"   // display-safe-exempt: others 是本函式的字面參數名
                    + "「定位的是哪一段」與報告、git 閘的語意會交錯）；整批拒絕、零寫入")
            }
        }
        // add_issn 先解析：下面的 remove_issn 矛盾檢查要認得帶角色的寫法（#587——`ISSN("0035-9254 (print)")` 是 nil）
        let parsedISSN = try parseISSNItems(addISSN, parameter: "add_issn（--add-issn）")
        let parsedReferences = try parseVenueReferences(references)
        var removals: [(issn: ISSN, reason: String)] = []
        if let specs = removeISSN, !specs.isEmpty {
            var seen = Set<String>()
            for spec in specs {
                guard let eq = spec.firstIndex(of: "=") else {
                    throw ServiceError.invalid("remove_issn「\(displaySafeInvisible(spec, max: 80))」缺少 `=`——格式是 <issn>=理由；拒絕整個呼叫，零寫入")
                }
                let raw = String(spec[..<eq]), reason = String(spec[spec.index(after: eq)...])
                guard let one = ISSN(raw) else {
                    throw ServiceError.invalid("remove_issn「\(displaySafeInvisible(raw, max: 60))」不是合法的 ISSN——拒絕整個呼叫，零寫入")
                }
                guard !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw ServiceError.invalid("remove_issn「\(one.normalized)」的理由是空白——移除是判定的逆轉，要寫為什麼這個號不屬於這本刊")   // display-safe-exempt: one.normalized 只含 [0-9X-]
                }
                guard reason.utf8.count <= Self.maxStatementBytes else {
                    throw ServiceError.invalid("remove_issn「\(one.normalized)」的理由超過 \(Self.maxStatementBytes) 位元組——精簡它")   // display-safe-exempt: one.normalized 只含 [0-9X-]；Self.maxStatementBytes 是 Int 常數
                }
                guard seen.insert(one.normalized).inserted else {
                    throw ServiceError.invalid("remove_issn「\(one.normalized)」在一次呼叫裡重複")   // display-safe-exempt: one.normalized 只含 [0-9X-]
                }
                if let adds = parsedISSN?.issns, adds.contains(where: { $0.normalized == one.normalized }) {
                    throw ServiceError.invalid("ISSN「\(one.normalized)」同時在 add_issn 與 remove_issn——兩句矛盾的話，拒絕整個呼叫")   // display-safe-exempt: one.normalized 只含 [0-9X-]
                }
                // #587：這次要附的 reference 指向這個號——移除之後它是孤兒，兩句矛盾的話
                if let refs = parsedReferences,
                   refs.contains(where: { $0.field == "issn" && $0.value.flatMap(ISSN.init)?.normalized == one.normalized }) {
                    throw ServiceError.invalid("ISSN「\(one.normalized)」在 remove_issn，這次的 references 卻有一筆指向它——兩句矛盾的話，拒絕整個呼叫")   // display-safe-exempt: one.normalized 只含 [0-9X-]
                }
                removals.append((one, reason))
            }
        }
        // #564 第 4 點：名字分類腿一次至多 200 個名字（三條腿合計），在逐項 vetting 之前擋
        try Self.refuseTooManyClassifiedNames((addVariant?.count ?? 0) + (authorize?.count ?? 0) + (unauthorize?.count ?? 0),
                                              legs: "add_variant／authorize／unauthorize")
        // 參數名兩面各自正確（R6 verify 第 45 列：CLI 使用者看到 MCP 鍵名 `add_names`，不是自己打的 `--add-name`）
        let namesIn = try vetVenueNames(addNames, parameter: "add_names（--add-name）")
        let (variantsIn, variantBlanks) = try vetVenueNamesReportingBlanks(addVariant, parameter: "add_variant（--add-variant）")
        let (authorizeIn, authorizeBlanks) = try vetVenueNamesReportingBlanks(authorize, parameter: "authorize（--authorize）")
        let (unauthorizeIn, unauthorizeBlanks) = try vetVenueNamesReportingBlanks(unauthorize, parameter: "unauthorize（--unauthorize）")
        // #564：名字分類是判定、paginated 也是——兩個判定各要自己的理由，共用一句 judgement 會讓其中一筆記錄的理由說的是另一件事。
        // 排在名字的 vetting 之後（壞名字的既有訊息不變），paginated 的輸入檢查之前。
        let classifying = !variantsIn.isEmpty || !authorizeIn.isEmpty || !unauthorizeIn.isEmpty
        if classifying, paginated != nil || clearPaginated {
            throw ServiceError.invalid(
                "paginated／clear_paginated 與名字分類（add_variant／authorize／unauthorize）不同一次呼叫——兩個判定各要自己的理由"
                + "（#564）；分兩次送，整批拒絕、零寫入")
        }
        var vtype: VenueType?
        if let rawType {
            guard let t = VenueType(rawValue: rawType) else {
                throw ServiceError.invalid(
                    "type「\(displaySafeInvisible(rawType, max: 60))」不在封閉列舉（\(VenueType.domainDescription)）")   // display-safe-exempt: domainDescription 由 VenueType.allCases 的 rawValue 組成，那些是 Swift 原始碼裡的識別字（編譯期常量），不含使用者資料
            }
            vtype = t
        }
        // #406／#500 的判定輸入（理由見 `updateVenue` 裡那段的長註解）：撤回與設定互斥、兩者都必附理由；
        // 沒有判定就沒有判定的理由。
        var paginatedRef: ProvenanceReference?
        if clearPaginated {
            guard paginated == nil else {
                throw ServiceError.invalid(
                    "paginated 與 clear_paginated 不得同時給——一次呼叫只能說一件事")
            }
            let trimmed = judgement?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !trimmed.isEmpty else {
                throw ServiceError.invalid(
                    "撤回 paginated 判定必附 judgement——撤回本身是判定，"
                    + "沒有理由的撤回事後與「不知道為什麼撤回」無法區分")
            }
            paginatedRef = try ProvenanceReference(
                field: "paginated", value: "nil",
                url: nil, retrieved: nil, status: nil, mediaType: nil, content: nil,
                judgement: trimmed, restsOn: restsOn ?? [])
        } else if let paginated {
            // trim 一次、驗證與儲存用同一個值（R1 verify：先前驗 trimmed、存原文——
            // 兩個版本的 statement 會讓「同判定重打」的冪等比對失準）。
            let trimmedJudgement = judgement?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !trimmedJudgement.isEmpty else {
                throw ServiceError.invalid(
                    "設 paginated 必附 judgement——「本刊是否使用頁碼」是判定，"
                    + "沒有理由的判定事後與「不知道為什麼這樣」無法區分")
            }
            // #500：帶上判定值——資料層因此看得出哪句理由對應哪個值，而 (field, value,
            // kind) 的冪等比對也自然把「翻轉」與「重打同一個判定」分開。
            paginatedRef = try ProvenanceReference(
                field: "paginated", value: paginated ? "true" : "false",
                url: nil, retrieved: nil, status: nil, mediaType: nil, content: nil,
                judgement: trimmedJudgement, restsOn: restsOn ?? [])
        } else if !classifying, judgement != nil || restsOn != nil {
            throw ServiceError.invalid(
                "judgement／rests_on 只伴隨 paginated 或 clear_paginated，或名字分類（add_variant／authorize／unauthorize）使用"
                + "——沒有判定就沒有判定的理由")
        }
        // 同一次呼叫把同一個名字既送 add_variant 又送 authorize，是兩句矛盾的話——
        // 不能讓「哪段先跑」決定誰贏。這是**輸入**驗證（呼叫端的兩個參數互相矛盾），
        // 不是分割互斥的第二份副本（那仍由 `Venue.validate()` 擋）。整批拒絕、零寫入。
        do {
            let variantKeys = Set(variantsIn.map(NameIdentity.canonical))
            let both = authorizeIn.filter { variantKeys.contains(NameIdentity.canonical($0)) }
            if !both.isEmpty {
                throw ServiceError.invalid(
                    "「\(Self.listCapped(both) { displaySafeInvisible($0, max: 120) })」"
                    + "同時被送進 add_variant 與 authorize——那是兩句矛盾的話，請只說一句")
            }
        }
        // #559：同一個名字既指定又撤回，同樣是兩句矛盾的話（相等看 canonical，與兩條腿的定位同一條）。
        // `add_variant` ＋ `unauthorize` 同一個名字**不是**矛盾：那是「它不是對外形、它是異寫」，呼叫端明說了兩件事（`authorize` 那邊的
        // 「呼叫端可以在同一次呼叫裡明說降成 variant」同一個立場）。
        try Self.refuseAuthorizeUnauthorizeOverlap(authorizeIn: authorizeIn, unauthorizeIn: unauthorizeIn)
        // 同一次呼叫兩個同 `WritingSystem` 的名字也是兩句矛盾的話（R1 verify 第 1 列；檢查住在
        // `refuseSameScriptClash`，#557 起 organization 的入口共用）。
        try Self.refuseSameScriptClash(authorizeIn)
        // #564：理由必填、證據可空——排在兩句矛盾的檢查之後，那些拒絕的既有訊息不變
        let nameJudgement = try Self.nameClassificationJudgement(classifying: classifying, judgement: judgement, restsOn: restsOn)
        return UpdateVenueArguments(removeISSN: removals, namesIn: namesIn,
                                    variantsIn: variantsIn, variantBlanks: variantBlanks,
                                    authorizeIn: authorizeIn, authorizeBlanks: authorizeBlanks,
                                    unauthorizeIn: unauthorizeIn, unauthorizeBlanks: unauthorizeBlanks,
                                    type: vtype, addISSN: parsedISSN?.issns, issnDropped: parsedISSN?.dropped ?? [],
                                    paginatedReference: paginatedRef, references: parsedReferences,
                                    removeReferences: removeReferenceSpecs, nameSegmentEdits: nameSegmentEditSpecs,
                                    nameJudgement: nameJudgement)
    }

    /// venue 異名補寫（#306）——**append 語意**：`addNames` 只把不重複的名字附加進
    /// `names` 時間軸（不帶時間欄位、**不標 `variant` 也不標 `authorized`**——#422 之後
    /// `variant` 是正式欄位名，這裡先前寫的「附加 variant」是 #306 時代的散文用法，
    /// #422 verify R1 指出它已逐字為假；新名字落地即「未判定」，哪個分割是判定，
    /// 寫入面另案追蹤）（整組替換是 R3F-2 教訓的 footgun，本入口在設計上排除它）；
    /// `note`／`type` 為替換語意（可選）。沿革補全直接擴大 resolve-venues
    /// 的 exact 命中面（resolver 對沿革各段都配對）。
    /// venue 的部分更新（#306）。`addISSN` 於 #394 加入。
    ///
    /// ## 為什麼 ISSN 也是 append 而不是替換
    ///
    /// ISSN 本來就是清單——print 與 electronic 是**兩個真的號**。整組替換會讓「補一個」
    /// 變成「先讀再全寫」，而那正是 #306 對 `addNames` 已經裁決過不提供的形狀。
    ///
    /// ## 為什麼要有這條路
    ///
    /// #394 把識別碼升格為一等公民，但**只給了遷移路徑**（`migrate-identifiers` 從
    /// `fields` 殘留搬值）。查到一個**新的** ISSN 時沒有任何面寫得進去，唯一的路是
    /// 手改 YAML——而那沒有型別檢查、沒有 round-trip 驗證、沒有原子性。
    /// 該 issue 自己把這一格標為「最弱的一列」。
    public func updateVenue(key: String, addNames: [String]?,
                            note: String?, type rawType: String?,
                            addISSN: [String]? = nil,
                            addVariant: [String]? = nil,
                            authorize: [String]? = nil,
                            unauthorize: [String]? = nil,
                            paginated: Bool? = nil, clearPaginated: Bool = false,
                            judgement: String? = nil,
                            restsOn: [String]? = nil,
                            removeISSN: [String]? = nil,
                            references: [Any]? = nil,
                            removeReference: [Any]? = nil,
                            editNameSegment: [Any]? = nil,
                            removalDetailLimit: Int? = AkashicService.removalDetailCap) throws -> String {
        let args = try Self.updateVenueArguments(addNames: addNames, type: rawType, addISSN: addISSN, addVariant: addVariant,
                                                 authorize: authorize, unauthorize: unauthorize,
                                                 paginated: paginated, clearPaginated: clearPaginated,
                                                 judgement: judgement, restsOn: restsOn, removeISSN: removeISSN,
                                                 references: references, note: note, removeReference: removeReference,
                                                 editNameSegment: editNameSegment)
        // #675：名字段的編輯面——同 remove_reference，單獨呼叫（`updateVenueArguments` 已驗過沒有其他腿），自己載入、定位、驗、過 git 閘、寫入
        if !args.nameSegmentEdits.isEmpty {
            return try editVenueNameSegments(key: key, specs: args.nameSegmentEdits, detailLimit: removalDetailLimit)   // CLI 傳 nil 全列；MCP 面截（`removalDetailCap` 的 doc）
        }
        // #673：references 的移除面——單獨呼叫（`updateVenueArguments` 已驗過沒有其他腿），自己載入、定位、過 git 閘、寫入
        if !args.removeReferences.isEmpty {
            return try removeVenueReferences(key: key, specs: args.removeReferences, detailLimit: removalDetailLimit)   // CLI 傳 nil 全列；MCP 面截（`removalDetailCap` 的 doc）
        }
        let (load, store) = try self.store.loadForEditing(.venue, key: key)
        // #670：key 重複時寫進哪一筆是猜——整批拒絕、零寫入（同 #627 對 citekey）
        guard !load.venues.unlocatableVenueKeys.contains(key) else {
            throw ServiceError.invalid("venue「\(displaySafeInvisible(key, max: 200))」無法唯一定位（\(UnlocatableReason.venue)）——整批拒絕、零寫入；先改掉其中一筆的 key")
        }
        guard var venue = load.venues.first(where: { $0.key == key }) else {
            throw ServiceError.notFound("venue「\(displaySafeInvisible(key, max: 200))」")
        }
        let original = venue
        let displayNameBefore = venue.displayName   // #559：撤回若改變預設顯示名要說（`displayNameChanged`）
        // #588：ISSN 的移除面。形狀 `<issn>=理由`——移除是判定的逆轉（寫錯的號，常是姊妹刊的號），理由必填；
        // 使用者 2026-09-27 裁決：理由只進報告、不寫進 store；git 保存的是移除前的檔（號與它的 provenance），所以那個檔要已 commit。
        // 理由本身要留在 git，得由操作者寫進後續的 commit message——工具不代寫（#588 R1 verify：先前的註解說「理由進 git 歷史」是過度宣稱）。
        // 輸入錯與「這本刊沒有這個號」都整批拒絕、零寫入——只有一筆記錄，沒有「其餘照寫」可言。
        var issnRemoved: [(issn: String, reason: String)] = []
        var issnReferencesRemoved: [String: Int] = [:]
        if !args.removeISSN.isEmpty {
            for (one, reason) in args.removeISSN {   // 形狀、理由、重複、與 add_issn 矛盾已在讀 store 之前驗過（`updateVenueArguments`，#654）
                guard venue.issn.contains(where: { $0.normalized == one.normalized }) else {
                    throw ServiceError.invalid("venue「\(displaySafeInvisible(key, max: 200))」沒有 ISSN「\(one.normalized)」——拒絕整個呼叫，零寫入")   // display-safe-exempt: one.normalized 只含 [0-9X-]
                }
                issnRemoved.append((one.normalized, reason))
            }
            try assertRecordsRecoverable([(venue.id, "venue「\(displaySafeInvisible(key, max: 200))」")],
                                         action: "這次會從 venue「\(displaySafeInvisible(key, max: 200))」移除 \(issnRemoved.count) 個 ISSN",   // display-safe-exempt: issnRemoved.count 是 Int
                                         issue: "#588")
            let gone = Set(issnRemoved.map(\.issn))
            venue.issn.removeAll { gone.contains($0.normalized) }
            // 指向被移除號的 `field: issn` provenance 一併移除（#588 R1 verify 兩席）：留著它，寫入閘會以「值被改寫、provenance
            // 成了孤兒」拒絕整個呼叫，而當時沒有任何面刪得掉 venue 的 reference（#587；#673 起有 `--remove-reference`，但這裡的連帶刪除仍是對的：
            // 它讓「移除一個號」一次做完、不必再逐筆定位那些只為這個號而存在的 reference）——出路又回到手改 YAML。它們與被移除的號
            // 同一個命運：號不屬於這本刊，「這個號從哪裡查到的」也就不再是這本刊的記錄。git 閘已確認移除前的檔有副本，報告逐號回報筆數。
            venue.references.removeAll { r in
                guard r.field == "issn", let v = r.value, let n = ISSN(v)?.normalized, gone.contains(n) else { return false }
                issnReferencesRemoved[n, default: 0] += 1
                return true
            }
        }
        // ── 名字寫入的共用入口（#554 R4／R5，D6→D8）──
        //
        // R1→R4 四輪 verify 逼出同一件事：**相等沒有「局部正確」**，而閘的位置也沒有。
        // 名字內容的不變式（canonical 形、無控制／格式字元、至少一個字母或數字、names 無近重複對）
        // 住在 `Venue.validate()`（store 邊界，所有寫入者共用）；謂詞一份在
        // `NameIdentity.wellFormednessIssue`。這裡的 `vetVenueNames` 只是入口——把呼叫端的
        // 原字串先 canonical、對每一項驗、再去重，讓錯誤訊息帶參數名而不是 validate 的通用句。
        // **驗在去重之前、在 canonical 形上**：R4 曾先去重再驗，`["New Journal", "New\tJournal"]`
        // 兩種順序得到不同結果（Codex 席）。
        //
        // 相等：`resolveSpelling` 只做 canonical 查找、回傳 **store 條目**——在不變式下 names 至多
        // 一筆 canonical-相等，「先精確」這個概念在 Swift 裡不存在（`String ==` 是 canonical
        // equivalence，R4 曾讓 NFD 輸入經精確命中把 NFD 位元組寫進 authorized——DA 席）。
        func resolveSpelling(_ requested: String) -> String? {
            AuthorizedDesignation.storedSpelling(requested, in: venue.names.entries)   // 與 `authorize`／`unauthorize` 同一份查找（#559 R1 verify 第 30 列）
        }
        // 參數名兩面各自正確（R6 verify 第 45 列：CLI 使用者看到 MCP 鍵名 `add_names`，不是自己打的 `--add-name`）
        let namesIn = args.namesIn
        let namesBefore = venue.names.entries.map(\.value)
        let (variantsIn, variantBlanks) = (args.variantsIn, args.variantBlanks)
        let (authorizeIn, authorizeBlanks) = (args.authorizeIn, args.authorizeBlanks)

        var added: [String] = []
        for n in namesIn {
            guard resolveSpelling(n) == nil else { continue }          // 近重複不加（三個迴圈同一條相等）
            venue.names = Timeline(venue.names.entries + [TemporalValue(value: n)])   // vetted 已是 canonical
            added.append(n)
        }
        if let vtype = args.type { venue.type = vtype }
        // **識別碼：不合法就整個拒絕，零寫入**（#394）。
        //
        // 與上面 `type` 那條同型。識別碼尤其如此——它**終結指涉**
        // （`identity-is-judged-not-matched`），一個壞掉的號寫進去之後，用它做的每一次
        // 配對都建立在假的身分宣稱上。
        //
        // **相等看正規形**：`0003-066x` 與 `0003-066X` 是同一個號。這與
        // `IdentifierMigration.normalizedUnique` 的既有立場一致——兩個面若用不同的相等，
        // 對「這本刊有幾個 ISSN」會給出不同答案。
        //
        // **角色**（#587）：帶角色的號寫進去就帶著它；已在的號**沒有**角色而這次帶了，補上（填一個缺席的格——add-only，
        // 同 `mergePreferringQualified` 的既有立場），報在 `issnMediumRecorded`。已在的號**有**角色（含認不出的舊寫法，
        // 如遷移留下的 `Online`）而這次說的不同：兩句矛盾的話，整批拒絕——改寫既有角色不在本面。
        var issnAdded: [String] = []
        var issnAlreadyPresent: [String] = []
        var issnMediumRecorded: [String: String] = [:]
        if let parsed = args.addISSN {
            for one in parsed {
                if let idx = venue.issn.firstIndex(where: { $0.normalized == one.normalized }) {
                    let existing = venue.issn[idx]
                    guard let medium = one.medium else { issnAlreadyPresent.append(one.normalized); continue }
                    if let recorded = existing.qualifierRaw {
                        guard existing.medium == medium else {
                            throw ServiceError.invalid(
                                "venue「\(displaySafeInvisible(key, max: 200))」的 ISSN「\(one.normalized)」已記為「\(displaySafeInvisible(recorded, max: 40))」，"   // display-safe-exempt: one.normalized 只含 [0-9X-]
                                + "這次說 \(medium.rawValue)——兩句矛盾的話，拒絕整個呼叫，零寫入（改寫既有角色不在 add_issn）")   // display-safe-exempt: medium.rawValue：rawValue 是 enum 常數
                        }
                        issnAlreadyPresent.append(one.normalized)
                        continue
                    }
                    venue.issn[idx] = existing.withQualifier(medium.rawValue)
                    issnMediumRecorded[one.normalized] = medium.rawValue
                    continue
                }
                venue.issn.append(one)
                issnAdded.append(one.normalized)
                if let m = one.medium { issnMediumRecorded[one.normalized] = m.rawValue }
            }
        }
        if let note { venue.note = note }
        // #406：「本刊是否使用頁碼」的**判定**。判定要留 verdict 與證據
        // （`identity-is-judged-not-matched`；欄位契約明文「nil 不得折成任何預設值」）
        // ——設 paginated 必附 judgement 與 rests-on，缺任一即整個呼叫拒絕、零寫入。
        // rests-on 的非空與 digest 形狀由 ProvenanceReference 平面 init 驗（唯一的
        // 驗證入口，不在這裡重寫那套規則）；(field, value, kind) 冪等以 `Equatable`
        // 全比對（不用 appendIfAbsent——它只比 (field, value)，會吞掉翻轉判定）；
        // 翻轉判定則新 reference 並存為史。
        // #500：**撤回判定回到誠實的未判定狀態**。清除須顯式（同 #258 對 set-status 的
        // 既有裁決：省略拒絕、清除用專屬旗標）——`paginated` 省略時意思是「這次不動它」，
        // 若讓省略等於清除，一次只想改 note 的呼叫會把判定抹掉。
        //
        // 撤回**是一筆判定**不是刪除：它同樣要理由與證據，並在 references 留下
        // value=`nil` 的一筆。丟掉全部 reference 才是刪除，而那違反「翻轉留史」。
        // 撤回與設定的輸入檢查、以及那筆 reference 本身（理由與證據的形狀由 ProvenanceReference 平面 init 驗）在讀 store 之前做完
        // （`updateVenueArguments`，#654）；這裡只把它落到記錄上。
        if let ref = args.paginatedReference {
            venue.paginated = clearPaginated ? nil : paginated
            // 冪等以**完整** (field, value, kind) 的**位元組**相等判（`byteExactKey`，R25 D69；R24 verify regression 第 29 列：canonical `==`
            // 把只差 NFC／NFD 的 judgement 靜默吞掉、零回報；R25 verify 第 24／37 列：這句曾寫「`Equatable`」）——`ResolutionLedger.appendIfAbsent`
            // 的判準對 value 恆 nil 的純量欄位太粗，會把「翻轉判定」（statement 不同）誤當重複而吞掉史（實測抓到）。
            if !venue.references.contains(where: { $0.byteExactKey == ref.byteExactKey }) { venue.references.append(ref) }
        }
        // **variant 的寫入面**（#471）。在此之前 variant **兩面都沒有寫入面**，唯一的
        // 寫入者是 `migrate-venue-variants`（#567 退場刪除）——而它用的是「`authorized` 的補集」。
        // **一個不做判定的操作成了唯一的判定寫入者**，正面撞上
        // `identity-is-judged-not-matched`：「這個名字是那個名字的異寫」是判定，
        // 不是「不在對外清單裡」的推論。`two-kinds-of-edits` 同向：判定型的寫入要有
        // 自己的面，不能是決定論式遷移的副產品。
        //
        // **不在 `names` 的一併 append 進 `names`**（issue Expected 1）：兩個分割都是
        // **對 names 的標記**，標一個 names 裡沒有的字串會造出孤兒——而孤兒 variant
        // 自 #473 起是 error，寫不進去。與其讓呼叫端先 add_names 再 add_variant（兩步
        // 之間有一個不一致的狀態），不如在這裡一次做完。
        var variantAdded: [String] = []
        var variantAlready: [String] = []   // #564：已在 variant 的，寫一筆「確認」
        for v in variantsIn {
            let x: String
            if let existing = resolveSpelling(v) {
                x = existing
            } else {
                x = v                                                   // vetted 已是 canonical
                venue.names = Timeline(venue.names.entries + [TemporalValue(value: x)])
                added.append(x)
            }
            guard !venue.variant.contains(where: { NameIdentity.same($0, x) }) else { variantAlready.append(x); continue }
            venue.variant.append(x)
            variantAdded.append(x)
        }
        // #554：authorized 那一半——**但它不是 append**，這一點是端到端測出來的。
        // `AuthorizedNames.validate` 對 authorized 有「每書寫系統至多一個」的內容約束，
        // 而 live store 的 venue 幾乎都已有一個 latin authorized（`VenueBootstrap` 的
        // `[names[0]]`，機械值；#553 合併後 470/470；#563 起 bootstrap 不再寫、既有的不動）——對它們 append 第二個 latin 名必被擋。
        // 要換掉那個機械值需要**替換**：X 成為該 `WritingSystem` 的對外形，原本的 Y
        // **移出 authorized、留在 names、不標 variant**。
        //
        // 「不標 variant」是 R1 verify 的 D1 裁決（使用者 2026-09-12）：呼叫端只說了一句
        // 「X 是對外形」，程式若把 Y 放進 variant 就是替它多說一句「Y 是異寫」——
        // `venue-entity` spec 的未標才是「不作任何宣稱」的誠實狀態；而 Y 若是沿革前身
        // （names 帶時間欄位），標成 variant 會直接撞 variant 的時間不變式、整個呼叫被拒。
        // 這也是 #553 合併端那個「authorized → variant」降級在 A 這一個名字上的逆操作（#565 起合併不再標 variant，被併者的
        // authorized 併入後未標；live store 裡 #553 時降過去的仍在 variant）
        // ——不是「精確」逆操作（那邊改一個名字的分類，這裡改兩個），所以命名是
        // `authorize` 不是 `add_*`（叫 add 會說謊）。不同 `WritingSystem`（han／latn／other）
        // 之間仍是 append——注意 `.other` 是一個桶：西里爾與假名互相替換。
        //
        // 每個分類的改變都印在報告裡（`authorizedAdded`／`authorizedRemoved`／
        // `liftedFromVariant`／`alreadyAuthorized`）——`lossless-intake` 執行細節 3：
        // 分類的改變要可見。判定記錄（#564，2026-10-01 落地）：名字分類面全部（含撤回）都在 references 留一筆記錄，需要 store format ≥ 22；
        // 報告的各桶就是那筆記錄要記的內容（`AuthorizedDesignation` 的 doc）。
        //
        // 撤回（#559，`unauthorize`）：把現有的對外形移出 authorized、留在 names、不標 variant——`clear_paginated`（#500）與
        // `demote`（#418）的同一格。替換只能換成另一個名字，回不到「不作任何宣稱」；只有一個名字的 venue，authorized 一旦在就永遠在。
        //
        // 替換與撤回的邏輯住在 `AuthorizedDesignation`（#557 起 organization 共用同一份，原樣從這裡搬出）。兩句矛盾的話
        // （同一個名字既 add_variant 又 authorize、同一個書寫系統兩個名字、同一個名字既 authorize 又 unauthorize）在讀 store 之前擋
        // （`updateVenueArguments`，#654）。**撤回先跑**（#559）：成員資格以呼叫前的 authorized 為準，「撤回 A、指定 B」不因順序而變。
        var designation = AuthorizedDesignation(
            names: venue.names, authorized: venue.authorized, variant: venue.variant, references: venue.references,
            owner: .init(noun: "venue", referenceRemoval: "用 update-venue --remove-reference 刪掉它們（#673）"))
        let authorizedWithdrawn = try designation.unauthorize(args.unauthorizeIn)
        let authorizeReport = try designation.authorize(authorizeIn)
        venue.names = designation.names
        venue.authorized = designation.authorized
        venue.variant = designation.variant
        added.append(contentsOf: authorizeReport.namesAdded)
        // #564：名字分類的判定記錄——標異寫在前（variant 那一圈先跑），再撤回與指定（`AuthorizedDesignation.judgementRecords`）。
        // 位元組完全相同的不重寫；寫入閘對 format < 22 具名拒絕（`LibraryStore.assertNameClassificationRecordsWritable`）。
        var judgementsRecorded = 0
        if let judgement = args.nameJudgement {
            let variantField = NameClassificationRecord.variantField
            let records = variantAdded.map {
                NameClassificationRecord.make(field: variantField, name: $0, action: .designate, reason: judgement.reason, restsOn: judgement.restsOn)
            } + variantAlready.map {
                NameClassificationRecord.make(field: variantField, name: $0, action: .confirm, reason: judgement.reason, restsOn: judgement.restsOn)
            } + AuthorizedDesignation.judgementRecords(withdrawn: authorizedWithdrawn.map(\.name), authorize: authorizeReport, judgement: judgement)
            judgementsRecorded = NameClassificationRecord.append(records, to: &venue.references)
        }
        // **通用 references**（#587）：append-only、位元組相同的略過（同 `update_person`）。附在最後——同一次呼叫加的號與名字
        // 已經落到記錄上，reference 可以指向它們。形狀已在讀 store 之前過平面 init（`parseVenueReferences`）；附著（那個號、
        // 那個名字在不在記錄上）要合進記錄才判得出來，在這裡以 `validateReferenceAttachment`（載入的同一個驗證）驗——
        // 寫入時的 canary 也會擋，但那時錯誤說不出是哪個參數。
        var referencesAdded = 0
        var referencesAlreadyPresent = 0
        if let refs = args.references {
            // 去重鍵算一次、以 Set 查（#587 R1 verify security：先前在 closure 裡對每個既有元素重算 `ref.byteExactKey`——單筆最多
            // 3×64 KB 的位元組複製，K 筆 × N 筆既有 reference 是 K×N×size 的記憶體流量，寫入閘在那之後才以 8 MiB 拒絕）
            var presentBytes = Set(venue.references.map(\.byteExactKey))
            for given in refs {
                // 名字的定位值換成**記錄上的拼法**（同上方 `resolveSpelling` 的相等：canonical）——只差 NFC／NFD 或空白的兩筆
                // 否則是位元組不同的兩筆，#582 的重複 reference 掃描會報它們，而它們指的是同一個名字。找不到就原樣留著，
                // 由下面的附著驗證具名拒絕。
                var ref = given
                if ref.field == "names" || ref.field == "authorized", let v = ref.value {
                    let pool = ref.field == "names" ? venue.names.entries.map(\.value) : venue.authorized
                    if let hit = pool.first(where: { NameIdentity.canonical($0) == NameIdentity.canonical(v) }) { ref.value = hit }
                }
                if presentBytes.insert(ref.byteExactKey).inserted {
                    venue.references.append(ref)
                    referencesAdded += 1
                } else {
                    referencesAlreadyPresent += 1
                }
            }
            do { try venue.validateReferenceAttachment() } catch {
                throw ServiceError.invalid("references 附不上這筆 venue：\(displaySafeError(error, max: 600))——拒絕整個呼叫，零寫入")
            }
        }
        // 分割互斥與孤兒檢查由 `writeVenue` → `assertVenueWritable` → `Venue.validate()`
        // 擋——這裡不重造一份（同 ISSN 那段的立場）。
        var rebuildFailure: Error?
        let unchanged = try store.canKeepFile(original, venue)
        if unchanged {
            // 沒有變更時也不讓索引的錯誤蓋掉報告：呼叫端要知道那些名字本來就在
            do { try LibraryIndex(store: store).ensureFresh() } catch { rebuildFailure = error }
        } else {
            try store.writeVenue(venue)
            // 寫檔之後 index 重建失敗不讓呼叫失敗（#559 R2 verify 第 12／18／20／30 列）：撤回的報告（呼叫前的 index、displayNameChanged）是那兩件事
            // 唯一的一份——記錄只留名字與理由——而檔案已經落盤，同一個撤回重試會以「不是目前的 authorized」被拒。organization 面（#557 R1）早就這樣做
            rebuildFailure = rebuildIndexCapturingFailure()
        }
        let nameReport = Self.namesReport(requested: addNames ?? [], before: namesBefore, after: venue.names.entries.map(\.value))
        // 名字鍵性質式（R33；R32 verify 第 9 列：同一函式的錯誤路徑 R32 已改性質式、成功 payload 仍列舉式——私用區 Co 與合法 joiner 過得了
        // 名字驗證、列舉式不逃，操作者拿這份 payload 確認剛寫進去的是哪個名字）。#569 起 `displaySafe` 本身也是性質式，差別只剩 ZWJ／ZWNJ。
        var payload: [String: Any] = ["key": key,
                                      "namesAdded": added.map { displaySafeInvisible($0, max: 200) },
                                      "namesFolded": nameReport.folded.map { displaySafeInvisible($0, max: 200) },
                                      "namesAlreadyPresent": nameReport.alreadyPresent.map { displaySafeInvisible($0, max: 200) },
                                      "namesDropped": nameReport.dropped.map { displaySafeInvisible($0, max: 200) },
                                      "namesTotal": venue.names.entries.count,
                                      // display-safe-exempt: ISSN.normalized 由型別保證只含 [0-9X-]
                                      "issnAdded": issnAdded,
                                      // #587：本來就在（冪等，但要說）、這次寫下的角色、整項空白的
                                      "issnAlreadyPresent": issnAlreadyPresent,   // display-safe-exempt: ISSN.normalized 只含 [0-9X-]
                                      "issnMediumRecorded": issnMediumRecorded,   // display-safe-exempt: 鍵是 ISSN.normalized、值是 ISSNMedium.rawValue
                                      "issnDropped": args.issnDropped.map { displaySafeInvisible($0, max: 60) },
                                      "referencesAdded": referencesAdded,   // display-safe-exempt: Int
                                      "referencesAlreadyPresent": referencesAlreadyPresent,   // display-safe-exempt: Int
                                      // #588：理由只在這裡——store 不留，歷史在 git
                                      "issnRemoved": issnRemoved.map { r -> [String: Any] in
                                          // 理由不進 store，報告是它唯一的一份——不截在入口上限之下（R1 verify：曾截 600、入口收 4,096 位元組）
                                          ["issn": r.issn, "reason": displaySafe(r.reason, max: Self.maxStatementBytes),   // display-safe-exempt: issn 只含 [0-9X-]；reason 是呼叫端原文、在這裡消毒一次（未消毒的輸入）
                                           "referencesRemoved": issnReferencesRemoved[r.issn] ?? 0]   // display-safe-exempt: Int
                                      },
                                      "issnTotal": venue.issn.count,
                                      "variantAdded": variantAdded.map { displaySafeInvisible($0, max: 200) },
                                      // #564 R1 verify（b26 F2 第 18 列）：已是異寫、這次寫一筆「確認」的——先前只算進 judgementsRecorded，看不出是哪幾個
                                      "variantConfirmed": variantAlready.map { displaySafeInvisible($0, max: 200) },
                                      "variantDropped": variantBlanks.map { displaySafeInvisible($0, max: 200) },
                                      "authorizeDropped": authorizeBlanks.map { displaySafeInvisible($0, max: 200) },
                                      "authorizedAdded": authorizeReport.authorizedAdded.map { displaySafeInvisible($0, max: 200) },
                                      "authorizedRemoved": authorizeReport.authorizedRemoved.map { displaySafeInvisible($0, max: 200) },
                                      "liftedFromVariant": authorizeReport.liftedFromVariant.map { displaySafeInvisible($0, max: 200) },
                                      "alreadyAuthorized": authorizeReport.alreadyAuthorized.map { displaySafeInvisible($0, max: 200) },
                                      "authorizedRewritten": authorizeReport.authorizedRewritten.map { displaySafeInvisible($0, max: 200) },
                                      // #559：撤回的（store 拼法，與它在呼叫前 authorized 裡的位置）與整項空白的
                                      "authorizedWithdrawn": authorizedWithdrawn.map { w -> [String: Any] in
                                          ["name": displaySafeInvisible(w.name, max: 200), "index": w.index]   // display-safe-exempt: Int
                                      },
                                      "unauthorizeDropped": args.unauthorizeBlanks.map { displaySafeInvisible($0, max: 200) },
                                      "authorizedTotal": venue.authorized.count,
                                      "variantTotal": venue.variant.count,
                                      "judgementsRecorded": judgementsRecorded]   // display-safe-exempt: Int
        if let p = venue.paginated { payload["paginated"] = p }
        // 撤回改變了預設顯示名（多書寫系統的 venue 撤回 authorized 的第一個、或撤回最後一個而退到 names 的 fallback）：說出來。只在有撤回腿時算——
        // 其他腿的顯示名變化是呼叫端自己要的（`authorize` 就是在指定顯示名），這裡要防的是「撤回」被讀成「只是移出一個名單」。
        if !args.unauthorizeIn.isEmpty, venue.displayName != displayNameBefore {
            // 名字的逃脫與同一份 payload 的其餘名字鍵一致（#559 R2 verify 第 31 列：先前用 displaySafe、保留 ZWJ／ZWNJ，`authorizedWithdrawn[].name` 卻逃脫）
            payload["displayNameChanged"] = ["before": displaySafeInvisible(displayNameBefore, max: 200), "after": displaySafeInvisible(venue.displayName, max: 200)]
        }
        if let rebuildFailure {
            Self.noteIndexRebuildFailure(rebuildFailure, in: &payload,
                                         written: unchanged ? "這次 update-venue 沒有變更，沒有改寫檔案。"
                                             : "這次 update-venue 已經寫入磁碟——報告是改了什麼的唯一一份（撤回的原位置與顯示名的變化只在這裡），重試可能被拒或多寫一筆記錄，先把報告存下來。")
        }
        return try jsonString(payload)
    }

    /// --split-author（split_author）的一筆 id（只看參數的解析結果，#654）。
    struct SplitAuthorSpec {
        let judgement: String
        let citekey: String
        let sep: String
        let idx: Int
    }

    /// CLI 的 `validate()` 用（#654）：--split-author（split_author）只看參數的全部檢查——與服務在讀 store 之前跑的是同一個函式。
    public static func checkSplitArguments(_ specs: [String]) throws {
        _ = try parseSplitSpecs(specs)
    }

    /// `splitAuthors` 迴圈頭的解析與只看參數的檢查（#654 原樣搬出）。先前它們排在讀 store 之後、與 store 狀態的檢查交錯在同一個迴圈裡；
    /// 現在全部在讀 store 之前，一次呼叫同時有輸入錯與 store 狀態不符時先報輸入錯。
    static func parseSplitSpecs(_ specs: [String]) throws -> [SplitAuthorSpec] {
        var out: [SplitAuthorSpec] = []
        var seen = Set<String>()
        for spec in specs {
            guard let eq = spec.firstIndex(of: "=") else {
                throw ServiceError.invalid(
                    "「\(displaySafeInvisible(spec, max: 200))」缺少 `=`——格式是 "
                    + "citekey:authorIndex:分隔符=理由")
            }
            let idPart = String(spec[spec.startIndex..<eq])
            let judgement = String(spec[spec.index(after: eq)...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !judgement.isEmpty else {
                throw ServiceError.invalid(
                    "「\(displaySafeInvisible(idPart, max: 200))」的理由是空的——拆開是一個判斷，"
                    + "而沒有理由的判斷事後與「不知道為什麼這樣」無法區分")
            }
            // 分隔符本身可能含 `:`，所以只切前兩段
            let bits = idPart.split(separator: ":", maxSplits: 2,
                                    omittingEmptySubsequences: false)
            guard bits.count == 3, let idx = Int(bits[1]), !bits[2].isEmpty else {
                throw ServiceError.invalid(
                    "id「\(displaySafeInvisible(idPart, max: 200))」不是三段形 citekey:authorIndex:分隔符")
            }
            let citekey = String(bits[0]), sep = String(bits[2])
            // **以解析後的 (citekey, idx) 去重，不以字面 id**（R1 verify HIGH）：
            // `w:0:與` 與 `w:0:，`（或 `w:00:與`、`w:+0:與`）字面不同、語意是同一個
            // 作者位。字面去重讓兩筆都通過，而驗證對 pristine entry 求值、寫入對已
            // 改寫的陣列依序套用——結果是長度不對的靜默毀損。一個 slot 一次只能拆一次。
            guard seen.insert("\(citekey)#\(idx)").inserted else {   // display-safe-exempt: idx 是 Int
                throw ServiceError.invalid(
                    "「\(displaySafeInvisible(citekey, max: 200))」的作者位 \(idx) 被指定了兩次"   // display-safe-exempt: idx 是 Int
                    + "——同一個作者位一次只能拆一次")
            }
            out.append(SplitAuthorSpec(judgement: judgement, citekey: citekey, sep: sep, idx: idx))
        }
        return out
    }

    /// **把黏在一起的作者位拆開**（#443）。
    ///
    /// ## 問題
    ///
    /// 一個 literal 裝了兩個人時，沒有任何面拆得開。實測 4 筆「某人與雷庚玲」——同一個
    /// 指導教授的四篇合著，匯入時整個作者欄被當成一個 literal。`apply` 只能把它整個
    /// 升格成**一個** person，而那會建出一個不存在的人。
    ///
    /// ## 收分隔符，不收自由文字
    ///
    /// 收「拆成哪兩個名字」的自由文字，等於讓呼叫端**編造**——打錯一個字就寫進 store
    /// 而沒有任何東西擋得住。收**分隔符**則讓拆出的每一段必然是原文的子字串：零編造。
    ///
    /// 分隔符本身被丟棄，而那是可見的（報告逐筆印出用什麼切、切成什麼）——
    /// `lossless-intake` 執行細節 3 的「丟棄必須可見」。
    ///
    /// ## 拆分記錄進 work 側的 references（#450；取代 R1 verify 那條「不進 store」的誠實邊界）
    ///
    /// 拆分把黏著的原始 literal 改寫掉。#443 時 store 內**沒有**它的記錄（`original` 與 `judgement`
    /// 只進報告，un-split 所需資訊只在 store 的 git 歷史）——那是作者位變更家族裡唯一不可逆且沒有
    /// 記錄的一腿，而 `literal-first-then-key` 的整套論證建立在「誤可逆」上。#450 裁決：拆分沒有
    /// 「被判定的另一方」，唯一候選是 work 自己——在改寫 `authors` 的**同一次** `writeEntry` append
    /// `{field: authors, value: <原 literal 逐字>, judgement: SplitRecordValue.encoded, rests-on: []}`
    /// （第 15 條邊值域的顯式擴充；空 rests-on 經 `firstOrderRulingFields` 放行：原文逐字保存於 value
    /// 就是證據）。同一次寫入 ⇒ 拆分永遠不會沒有記錄、也不會記兩次。需要 store format ≥ 16——
    /// 閘在**任何寫入之前**對全部計畫求值，整批零寫入。報告裡的 `original`／`judgement` 仍是
    /// **消毒顯示形**（`displaySafe`，200／300 上限），完整原值在 store 的記錄裡。
    ///
    /// 另一個**語法上的既定事實**：分隔符無法含 `=`——第一個 `=` 之後一律是理由，
    /// 想用含 `=` 的分隔符會被解析成更短的那一段（`testSplitSeparatorCannotContainEquals`
    /// 釘住此行為）。報告的 `separator`／`judgement` 欄讓這種誤解析**看得出來**；
    /// 要根治需要結構化參數，屬 follow-up。
    ///
    /// ## 拆出來的仍是 `.literal`
    ///
    /// 拆是**形狀**修正，不是身分判定。拆完之後每一段各自走 `resolve-people` 的既有
    /// 消歧路徑——依 `literal-first-then-key`，進庫不猜、升格留 verdict。
    ///
    /// ## 失敗語意：整批拒絕、零寫入
    ///
    /// 與 `judge`／`repoint`／`attributeToOrganizations` 同。下面先全部解析驗證完才動手。
    public func splitAuthors(_ specs: [String]) throws -> String {
        let parsedSpecs = try Self.parseSplitSpecs(specs)   // 只看參數的檢查在讀 store 之前（#654）
        let load = try store.load()
        let byCitekey = Dictionary(load.entries.map { ($0.citekey, $0) },
                                   uniquingKeysWith: { _, last in last })
        let unlocatableCK = load.entries.unlocatableCitekeys   // #627

        struct Plan { let citekey: String; let idx: Int; let separator: String
                      let parts: [String]; let literal: String; let judgement: String
                      let record: SplitRecordValue }
        var plans: [Plan] = []

        for ps in parsedSpecs {   // 只看參數的檢查已在讀 store 之前做完（`parseSplitSpecs`，#654）
            let (judgement, citekey, sep, idx) = (ps.judgement, ps.citekey, ps.sep, ps.idx)
            if unlocatableCK.contains(citekey) {
                // #627：citekey 重複時以 citekey 定位會猜是哪一筆——整批拒絕、零寫入，不猜
                throw ServiceError.invalid(
                    "work「\(displaySafeInvisible(citekey, max: 200))」無法唯一定位（\(UnlocatableReason.work)）——"
                    + "整批拒絕、零寫入；先修好（#627／#641）")
            }
            guard let entry = byCitekey[citekey] else {
                throw ServiceError.notFound("work「\(displaySafeInvisible(citekey, max: 200))」")
            }
            guard entry.authors.indices.contains(idx) else {
                throw ServiceError.invalid(
                    "作者索引 \(idx) 超出範圍（0…\(entry.authors.count - 1)）")   // display-safe-exempt: idx 是 Int
            }
            // **只作用於 `.literal`**：已歸戶的位置拆開會讓那個 key 的身分不明。
            guard case .literal(let lit) = entry.authors[idx] else {
                throw ServiceError.invalid(
                    "「\(displaySafeInvisible(citekey, max: 200))」的作者位 \(idx) 已歸戶"   // display-safe-exempt: idx 是 Int
                    + "——拆開只作用於 .literal")
            }
            guard lit.contains(sep) else {
                throw ServiceError.invalid(
                    "分隔符「\(displaySafeInvisible(sep, max: 60))」不在"
                    + "「\(displaySafeInvisible(lit, max: 200))」裡——拒絕，而不是靜默不拆")
            }
            // **上界在 materialization 之前生效**（R2 verify）：`components` 會先把
            // 整個陣列建出來——病態 literal（未信任輸入、無長度上限）配高頻分隔符
            // 可在被拒絕之前放大出無界多個 component 與 trim。先數分隔符出現次數
            // （非重疊、與 `components` 同切法），過界即拒、不建陣列。
            // 段數上界 32 ⟺ 分隔符出現 ≤ 31。
            var sepCount = 0
            var searchFrom = lit.startIndex
            while let r = lit.range(of: sep, range: searchFrom..<lit.endIndex) {
                sepCount += 1
                if sepCount > 31 { break }
                searchFrom = r.upperBound
            }
            guard sepCount <= 31 else {
                throw ServiceError.invalid(
                    "分隔符「\(displaySafeInvisible(sep, max: 60))」在"
                    + "「\(displaySafeInvisible(lit, max: 200))」出現超過 31 次（> 32 段）"
                    + "——分隔符太常見，這不像是把幾個人拆開")
            }
            let parts = lit.components(separatedBy: sep)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            // **切出空段即拒絕**：那表示分隔符選錯了（例如「與雷庚玲」用 `與` 切）。
            // trim 含換行（R1 verify：`.whitespaces` 不含 `\n`，「甲與\n」會拆出一個
            // 名字是換行符的作者）。
            guard parts.count >= 2, !parts.contains(where: { $0.isEmpty }) else {
                throw ServiceError.invalid(
                    "用「\(displaySafeInvisible(sep, max: 60))」切"
                    + "「\(displaySafeInvisible(lit, max: 200))」會得到空的一段——分隔符選錯了")
            }
            // **上界**（R1 verify）：literal 來自 store YAML（未信任輸入，長度無上限），
            // 高頻分隔符可把一個作者位炸成無界多個 `.literal`——寫入不可逆、回傳無預算
            // （#236 R3/R4 的形狀）。一個 byline 不會有三十幾個人黏在同一格。
            guard parts.count <= 32 else {
                throw ServiceError.invalid(
                    "用「\(displaySafeInvisible(sep, max: 60))」切出 \(parts.count) 段（> 32）"   // display-safe-exempt: Int
                    + "——分隔符太常見，這不像是把幾個人拆開")
            }
            // **拆分記錄的 statement 文法有保留字元**（#450）：段含 `⟦`／`⟧` 就無法逐字記錄——
            // 拒絕，而不是靜默改寫段的內容（與 `=` 在分隔符文法的既有處置同形）。
            guard let record = SplitRecordValue(parts: parts, reason: judgement) else {
                throw ServiceError.invalid(
                    "用「\(displaySafeInvisible(sep, max: 60))」切「\(displaySafeInvisible(lit, max: 200))」得到的段含"
                    + "文法保留字元 ⟦／⟧——拆分記錄以 ⟦…⟧ 包各段，含它的段無法逐字記錄；拒絕，不改寫")
            }
            plans.append(Plan(citekey: citekey, idx: idx, separator: sep,
                              parts: parts, literal: lit, judgement: judgement, record: record))
        }

        // ── 全部驗證通過才寫 ──
        //
        // **同一筆 work 的多個位置一起拆時 index 會位移**：由**大到小**處理，於是先做的
        // 那個不影響還沒做的那些的索引。呼叫端給的是**原始**索引，不必自己算位移。
        var entries: [String: Entry] = [:]
        for p in plans where entries[p.citekey] == nil { entries[p.citekey] = byCitekey[p.citekey]! }
        var rows: [[String: Any]] = []
        for p in plans.sorted(by: { $0.citekey == $1.citekey ? $0.idx > $1.idx
                                                             : $0.citekey < $1.citekey }) {
            entries[p.citekey]!.authors.replaceSubrange(
                p.idx...p.idx, with: p.parts.map { Author.literal($0) })
            // 拆分記錄與作者位改寫在同一份 entry、同一次寫入（#450）
            entries[p.citekey]!.references.append(ProvenanceReference(
                field: "authors", value: p.literal,
                kind: .judgement(statement: p.record.encoded, restsOn: [])))
            rows.append(["citekey": displaySafe(p.citekey, max: 200),
                         "recorded": true,   // display-safe-exempt: Bool
                         // 呼叫端給的**原始**索引，不是寫入後位置——同一筆 work 拆了
                         // 多個位置時，第二筆之後的寫入後位置已位移（R1 verify DA-4）。
                         "authorIndex": p.idx,   // display-safe-exempt: Int
                         "separator": displaySafe(p.separator, max: 60),
                         // 原文與理由自 #450 起也在 store 的拆分記錄裡（逐字）；這裡是消毒顯示形。
                         "original": displaySafe(p.literal, max: 200),
                         "judgement": displaySafe(p.judgement, max: 300),
                         "into": p.parts.map { displaySafe($0, max: 200) }])
        }
        // **format 閘在任何寫入之前對全部計畫求值**（#450）：拆分記錄需要 format ≥ 16，而逐筆寫入
        // 遇閘會留下「一半套用」——先全部過閘，整批零寫入或整批寫。#648 起過的是 `writeEntry` 在寫入當下跑的
        // 每一道（含 #631 目的檔與寫出後的讀取上限）
        for e in entries.values { try store.preflightWrite(e) }
        for e in entries.values.sorted(by: { $0.citekey < $1.citekey }) { try store.writeEntry(e) }
        try LibraryIndex(store: store).rebuild()
        return try jsonString(["split": rows, "count": rows.count])   // display-safe-exempt: Int
    }

    /// --un-split（un_split）的一筆 id（只看參數的解析結果，#654）。
    struct UnsplitSpec {
        let citekey: String
        let retired: String
    }

    /// CLI 的 `validate()` 用（#654）：--un-split（un_split）只看參數的全部檢查——與服務在讀 store 之前跑的是同一個函式。
    public static func checkUnsplitArguments(_ specs: [String]) throws {
        _ = try parseUnsplitSpecs(specs)
    }

    /// `unsplitAuthors` 迴圈頭的解析與只看參數的檢查（#654 原樣搬出）。先前它們排在讀 store 之後、與 store 狀態的檢查交錯在同一個迴圈裡；
    /// 現在全部在讀 store 之前，一次呼叫同時有輸入錯與 store 狀態不符時先報輸入錯。
    static func parseUnsplitSpecs(_ specs: [String]) throws -> [UnsplitSpec] {
        var out: [UnsplitSpec] = []
        var seen = Set<String>()
        for spec in specs {
            // citekey 的值域是 `[a-z0-9][a-z0-9-]*`（`StoreKey`），不含 `:`——所以第一個
            // `:` 就是分隔，而 literal 可以含冒號。同 `split_author` 的 id 形狀。
            guard let colon = spec.firstIndex(of: ":") else {
                throw ServiceError.invalid(
                    "「\(displaySafeInvisible(spec, max: 200))」缺少 `:`——格式是 citekey:原literal")
            }
            let citekey = String(spec[spec.startIndex..<colon])
            let retired = String(spec[spec.index(after: colon)...])
            guard !citekey.isEmpty, !retired.isEmpty else {
                throw ServiceError.invalid(
                    "「\(displaySafeInvisible(spec, max: 200))」的 citekey 或原 literal 是空的")
            }
            guard seen.insert("\(citekey)\u{0}\(retired)").inserted else {
                throw ServiceError.invalid(
                    "同一筆「\(displaySafeInvisible(spec, max: 200))」在這批裡出現兩次")
            }
            out.append(UnsplitSpec(citekey: citekey, retired: retired))
        }
        return out
    }

    /// **把拆分合回去**（#513）——`splitAuthors` 的具名逆操作。
    ///
    /// ## 為什麼需要它
    ///
    /// #450 把拆分的判定持久化到 work 側，於是 **un-split 所需的全部資訊自此在 store 內**——
    /// 但沒有面把它合回去。今天要還原只能手改 YAML：把 N 個作者位合回原 literal、刪掉多出的
    /// 位置、刪掉那筆拆分記錄，三個動作要一致——而手改 YAML 是 `replace-endnote-and-zotero`
    /// 第 4 條要防的安靜失敗（2026-08-28 差點弄丟一筆 DOI）。
    ///
    /// `literal-first-then-key` 的整套論證建立在「誤可逆」上，而 split 這一腿在本面之前**不可逆**。
    ///
    /// ## 兩個值域裁決（#513 Expected 1／2）
    ///
    /// **① 定位用 (citekey, 原 literal)，同 value 多筆記錄即拒絕。** 以值定位是 `ProvenanceReference`
    /// 的既有立場（D2）。而同一筆 work 理論上可對同一 literal 拆兩次——那時兩筆記錄的 `parts` 可能
    /// 不同，而「哪幾個作者位屬於哪一筆」在 store 裡沒有任何東西說得出來。**拒絕不判定**，形狀取自
    /// `akashic_enrich` 對 DOI 命中 ≥2 筆的既有處置（`ambiguous`）：那裡的理由逐字適用——
    /// 判定屬於人，不屬於一個決定論式的操作面。
    ///
    /// **② 還原後刪掉那筆記錄，不改寫成「已還原」。** 三個理由，最後一個是決定性的：
    ///
    /// 1. 記錄的存在理由是「`authors` 已經沒有原 literal 了」。還原之後原 literal 回到作者位——
    ///    證據回到它的正典位置（第 15 條邊的 value 本來就是它的副本）。
    /// 2. 留著會**點亮 `staleSplitRecords`**：那個掃描問「各段是否仍是作者位」，而還原之後各段
    ///    正好都不在。一次合法的 un-split 會製造一條永久 warning。
    /// 3. **留著會讓 store 斷言一件假的事。** 記錄的 statement 是「拆為 ⟦a⟧ ⟦b⟧」——一個關於
    ///    當前狀態的宣稱。還原之後它為假，而 `entity-backlink-completeness` 的 3.325 立場是
    ///    讓那種矛盾**寫不出來**，不是靠檢查擋住。
    ///
    /// 「改寫成已還原」還要新的 statement 文法（`SplitRecordValue` 沒有那個狀態）＝值域擴充＋
    /// 可能的 format bump，而 #513 自己的 Expected 5 已經預設了「只刪記錄」（不需要 bump）。
    /// **歷史留在 git**——與 #443 那 4 筆「原文與理由只在 git 歷史」是同一個已接受的取捨。
    ///
    /// ## 前提檢查（任一不符即整批拒絕、零寫入）
    ///
    /// - 任一段已升格為 `.key`／`.organization`：那時 un-split 等於把一個**已歸戶的身分**塞回
    ///   一個黏著的 literal——那是判定的逆轉，屬 `resolve-people` 的 demote 一族，不屬本面。
    /// - 各段不連續或順序不同：合回去要知道「哪一段連續區間是它」，而不連續時那個區間不存在。
    /// - 該連續區間出現 ≥2 次：同 ① 的理由，拒絕不判定。
    ///
    /// ## 種類：程式編輯（`two-kinds-of-edits`）
    ///
    /// 同輸入必得同輸出，且它**就是** split 的具名逆操作——那條規則對程式編輯要求的正是
    /// 「冪等或有具名逆操作」。它不做任何判定：合回去的字串逐字取自記錄的 `value`。
    public func unsplitAuthors(_ specs: [String]) throws -> String {
        let parsedSpecs = try Self.parseUnsplitSpecs(specs)   // 只看參數的檢查在讀 store 之前（#654）
        let load = try store.load()
        let byCitekey = Dictionary(load.entries.map { ($0.citekey, $0) },
                                   uniquingKeysWith: { _, last in last })
        let unlocatableCK = load.entries.unlocatableCitekeys   // #627

        struct Plan { let citekey: String; let start: Int; let retired: String
                      let parts: [String]; let reason: String }
        var plans: [Plan] = []

        for ps in parsedSpecs {   // 只看參數的檢查已在讀 store 之前做完（`parseUnsplitSpecs`，#654）
            let (citekey, retired) = (ps.citekey, ps.retired)
            if unlocatableCK.contains(citekey) {
                // #627：citekey 重複時以 citekey 定位會猜是哪一筆——整批拒絕、零寫入，不猜
                throw ServiceError.invalid(
                    "work「\(displaySafeInvisible(citekey, max: 200))」無法唯一定位（\(UnlocatableReason.work)）——"
                    + "整批拒絕、零寫入；先修好（#627／#641）")
            }
            guard let entry = byCitekey[citekey] else {
                throw ServiceError.notFound("work「\(displaySafeInvisible(citekey, max: 200))」")
            }
            let matching = entry.splitRecords.filter { $0.retired == retired }
            guard !matching.isEmpty else {
                throw ServiceError.notFound(
                    "work「\(displaySafeInvisible(citekey, max: 200))」沒有原 literal 是"
                    + "「\(displaySafeInvisible(retired, max: 200))」的拆分記錄"
                    + "——本面以值定位（citekey:原literal）；用 akashic get-entry 看它有哪些")
            }
            guard matching.count == 1 else {
                // 拒絕不判定——同 `akashic_enrich` 對 DOI 命中 ≥2 筆的既有處置
                throw ServiceError.invalid(
                    "work「\(displaySafeInvisible(citekey, max: 200))」有 \(matching.count) 筆原 literal 都是"   // display-safe-exempt: Int
                    + "「\(displaySafeInvisible(retired, max: 200))」的拆分記錄——哪幾個作者位屬於哪一筆，"
                    + "store 裡沒有任何東西說得出來。拒絕不判定：先人工處理掉多餘的那些")
            }
            let record = matching[0].record

            // 各段必須是**連續、同序**的一段作者位，且每一段都仍是 `.literal`
            var starts: [Int] = []
            let n = record.parts.count
            if entry.authors.count >= n {
                for i in 0...(entry.authors.count - n) {
                    var ok = true
                    for (k, part) in record.parts.enumerated() {
                        guard case .literal(let s) = entry.authors[i + k], s == part else { ok = false; break }
                    }
                    if ok { starts.append(i) }
                }
            }
            guard !starts.isEmpty else {
                // 已升格的段要與「單純不在」分開講——處置完全不同（前者去 demote，後者去查
                // 作者位被誰改寫了）。判準是「這一段以任何形式出現在作者位」。
                let promoted = record.parts.filter { part in
                    entry.authors.contains { a in
                        switch a {
                        case .key, .organization: return true
                        case .literal(let s):     return s == part
                        }
                    } && !entry.authors.contains { if case .literal(let s) = $0 { return s == part }; return false }
                }
                if !promoted.isEmpty {
                    throw ServiceError.invalid(
                        "work「\(displaySafeInvisible(citekey, max: 200))」的拆分段已不全是未歸戶的 literal"
                        + "——un-split 會把已歸戶的身分塞回一個黏著的字串，那是判定的逆轉，"
                        + "屬 resolve-people 的 demote 一族，不屬本面。先把那些段退回 literal")
                }
                throw ServiceError.invalid(
                    "work「\(displaySafeInvisible(citekey, max: 200))」找不到「\(displaySafeInvisible(retired, max: 200))」"
                    + "的各段構成的連續同序作者位——作者位被改寫過（akashic validate 的"
                    + "「拆分記錄的各段都不在作者位」會報同一件事）。先人工處理")
            }
            guard starts.count == 1 else {
                throw ServiceError.invalid(
                    "work「\(displaySafeInvisible(citekey, max: 200))」的各段在作者位裡出現 \(starts.count) 次"   // display-safe-exempt: Int
                    + "——合回哪一處無從判定，拒絕不判定")
            }
            plans.append(Plan(citekey: citekey, start: starts[0], retired: retired,
                              parts: record.parts, reason: record.reason))
        }

        // ── 全部驗證通過才寫（同 splitAuthors）──
        //
        // 同一筆 work 合回多處時 index 會位移：由**大到小**處理，先做的不影響還沒做的。
        var entries: [String: Entry] = [:]
        for p in plans where entries[p.citekey] == nil { entries[p.citekey] = byCitekey[p.citekey]! }
        var rows: [[String: Any]] = []
        for p in plans.sorted(by: { $0.citekey == $1.citekey ? $0.start > $1.start
                                                             : $0.citekey < $1.citekey }) {
            entries[p.citekey]!.authors.replaceSubrange(
                p.start..<(p.start + p.parts.count), with: [Author.literal(p.retired)])
            // 刪掉那筆記錄——理由見上方裁決 ②。以 (field, value, statement) 全等比對，
            // 不用索引：索引在同一批的前一次還原之後會位移。
            entries[p.citekey]!.references.removeAll { r in
                guard r.field == "authors", r.value == p.retired,
                      case .judgement(let s, _) = r.kind,
                      let parsed = SplitRecordValue.parse(s) else { return false }
                return parsed.parts == p.parts
            }
            rows.append(["citekey": displaySafe(p.citekey, max: 200),
                         "authorIndex": p.start,   // display-safe-exempt: Int
                         "restored": displaySafe(p.retired, max: 200),
                         "from": p.parts.map { displaySafe($0, max: 200) },
                         // 被刪掉的那筆記錄的理由——丟棄必須可見（`lossless-intake` 執行細節 3）。
                         // 完整原值在 git 歷史裡。
                         "droppedReason": displaySafe(p.reason, max: 300),
                         "recordRemoved": true])   // display-safe-exempt: Bool
        }
        // #659：刪掉的拆分記錄（原 literal、拆法、理由）只剩 git 裡的副本——比照 #573，那些 work 檔要已 commit、乾淨。
        // 使用者 2026-09-27 對移除面一族的裁決（要求已 commit、不改 store format）套在這裡：不改成留一筆「已還原」記錄。
        try assertRecordsRecoverable(entries.values.sorted(by: { $0.citekey < $1.citekey })
                                        .map { ($0.id, "work「\(displaySafeInvisible($0.citekey, max: 200))」") },
                                     action: "這次會刪掉 \(plans.count) 筆拆分記錄",   // display-safe-exempt: plans.count 是 Int
                                     issue: "#659")
        // #648：`writeEntry` 在寫入當下跑的每一道（含 #631 目的檔與寫出後的讀取上限）先全部過，整批零寫入或整批寫
        for e in entries.values { try store.preflightWrite(e) }
        for e in entries.values.sorted(by: { $0.citekey < $1.citekey }) { try store.writeEntry(e) }
        try LibraryIndex(store: store).rebuild()
        return try jsonString(["unsplit": rows, "count": rows.count])   // display-safe-exempt: Int
    }

    /// --drop-author（drop_author）的一筆 id（只看參數的解析結果，#654）。
    struct DropAuthorSpec {
        let record: AuthorRemovalRecordValue
        let citekey: String
        let literal: String
    }

    /// CLI 的 `validate()` 用（#654）：--drop-author（drop_author）只看參數的全部檢查——與服務在讀 store 之前跑的是同一個函式。
    public static func checkDropAuthorArguments(_ specs: [String]) throws {
        _ = try parseDropAuthorSpecs(specs)
    }

    /// `dropAuthors` 迴圈頭的解析與只看參數的檢查（#654 原樣搬出）。先前它們排在讀 store 之後、與 store 狀態的檢查交錯在同一個迴圈裡；
    /// 現在全部在讀 store 之前，一次呼叫同時有輸入錯與 store 狀態不符時先報輸入錯。
    static func parseDropAuthorSpecs(_ specs: [String]) throws -> [DropAuthorSpec] {
        var out: [DropAuthorSpec] = []
        var seen = Set<String>()
        for spec in specs {
            // `=` 之後一律是理由（同 `judge`／`attribute_org` 的既有形）。literal 可以含 `:`，
            // 所以第一個 `:` 是 citekey 的分隔——citekey 的值域（`StoreKey`）不含 `:`。
            guard let eq = spec.firstIndex(of: "=") else {
                throw ServiceError.invalid(
                    "「\(displaySafeInvisible(spec, max: 200))」缺少 `=`——格式是 citekey:literal=理由")
            }
            let idPart = String(spec[spec.startIndex..<eq])
            let judgement = String(spec[spec.index(after: eq)...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard let record = AuthorRemovalRecordValue(reason: judgement) else {
                throw ServiceError.invalid(
                    "「\(displaySafeInvisible(idPart, max: 200))」的判定理由是空的——移除是判定，"
                    + "而沒有理由的判定事後與「不知道為什麼這樣」無法區分")
            }
            guard let colon = idPart.firstIndex(of: ":") else {
                throw ServiceError.invalid(
                    "「\(displaySafeInvisible(idPart, max: 200))」缺少 `:`——格式是 citekey:literal=理由")
            }
            let citekey = String(idPart[idPart.startIndex..<colon])
            let literal = String(idPart[idPart.index(after: colon)...])
            guard !citekey.isEmpty, !literal.isEmpty else {
                throw ServiceError.invalid(
                    "「\(displaySafeInvisible(idPart, max: 200))」的 citekey 或 literal 是空的")
            }
            guard seen.insert("\(citekey)\u{0}\(literal)").inserted else {
                throw ServiceError.invalid(
                    "同一筆「\(displaySafeInvisible(idPart, max: 200))」在這批裡出現兩次")
            }
            out.append(DropAuthorSpec(record: record, citekey: citekey, literal: literal))
        }
        return out
    }

    /// **把一個作者位移除**（#457）——`Author` 三態之外的第四種處置：**沒有作者**。
    ///
    /// ## 為什麼需要它
    ///
    /// 三態（`.key`／`.organization`／`.literal`，#323）都假設那一格背後有一個作者。實測
    /// （2026-09-09，全庫 3,885 個 distinct literal 逐一掃過）有一個不是：PsycInfo 的佔位字串
    /// **`No authorship indicated`**，21 筆，每筆都只有那一個作者位。
    ///
    /// 它今天的代價不是「還沒歸戶」——是 `.bib` 裡有一個被**捏造**出來的人：
    /// `AUTHOR = {indicated, No authorship}`，citekey 也照它生（`indicated2002bpsychological`）。
    /// APA7 §9.12 對無署名作品的處置是以標題起首，那要求作者位是**空的**。
    ///
    /// 在此之前沒有任何面到得了 0 個作者位：`apply` 升格、`attribute_org` 改歸屬、
    /// `split_author` 增加數量、`un_split` 減到 1。唯一的路是手改 YAML。
    ///
    /// ## 為什麼是 AI 編輯（`two-kinds-of-edits`）
    ///
    /// 「這個字串不是作者」是**判定**——要知道 PsycInfo 用它當佔位符，字串謂詞單獨做不出來
    /// （`identity-is-judged-not-matched`）。所以理由必填、記錄必留：`Entry.references` 收一筆
    /// `{field: authors, value: <被移除的 literal 逐字>, judgement: "移除：理由", rests-on: []}`，
    /// 與作者位改寫在**同一次**寫入。
    ///
    /// ## 以值定位，不以索引
    ///
    /// id 是 `citekey:literal=理由`，同 `un_split`（#513）。索引在同一批的前一次移除之後會位移，
    /// 而「這個字串不是人」本來就是關於**字串**的宣稱。同一筆 work 的作者位裡出現多次 → 拒絕
    /// 不判定（形狀取自 `akashic_enrich` 對 DOI 命中 ≥2 筆的既有處置）。
    ///
    /// ## 失敗語意：整批拒絕、零寫入
    ///
    /// 同 `judge`／`repoint`／`split_author`。format 閘（≥ 17）在任何寫入之前對全部計畫求值。
    public func dropAuthors(_ specs: [String]) throws -> String {
        let parsedSpecs = try Self.parseDropAuthorSpecs(specs)   // 只看參數的檢查在讀 store 之前（#654）
        let load = try store.load()
        let byCitekey = Dictionary(load.entries.map { ($0.citekey, $0) },
                                   uniquingKeysWith: { _, last in last })
        let unlocatableCK = load.entries.unlocatableCitekeys   // #627

        struct Plan { let citekey: String; let idx: Int; let literal: String
                      let record: AuthorRemovalRecordValue }
        var plans: [Plan] = []

        for ps in parsedSpecs {   // 只看參數的檢查已在讀 store 之前做完（`parseDropAuthorSpecs`，#654）
            let (record, citekey, literal) = (ps.record, ps.citekey, ps.literal)
            if unlocatableCK.contains(citekey) {
                // #627：citekey 重複時以 citekey 定位會猜是哪一筆——整批拒絕、零寫入，不猜
                throw ServiceError.invalid(
                    "work「\(displaySafeInvisible(citekey, max: 200))」無法唯一定位（\(UnlocatableReason.work)）——"
                    + "整批拒絕、零寫入；先修好（#627／#641）")
            }
            guard let entry = byCitekey[citekey] else {
                throw ServiceError.notFound("work「\(displaySafeInvisible(citekey, max: 200))」")
            }
            let hits = entry.authors.indices.filter {
                if case .literal(let s) = entry.authors[$0] { return s == literal }
                return false
            }
            guard !hits.isEmpty else {
                // 已升格的位置要與「單純不在」分開講——處置完全不同（同 `unsplitAuthors` 的既有分法）。
                let promoted = entry.authors.contains { a in
                    switch a {
                    case .key, .organization: return true
                    case .literal: return false
                    }
                }
                throw ServiceError.notFound(
                    "work「\(displaySafeInvisible(citekey, max: 200))」沒有未歸戶的作者位是"
                    + "「\(displaySafeInvisible(literal, max: 200))」"
                    + (promoted ? "——該 work 有已歸戶的作者位；移除只作用於 .literal，"
                                + "移除一個已歸戶的身分是判定的逆轉，屬 resolve-divergence 一族"
                                : "——用 akashic get-entry 看它有哪些作者位"))
            }
            guard hits.count == 1 else {
                throw ServiceError.invalid(
                    "work「\(displaySafeInvisible(citekey, max: 200))」有 \(hits.count) 個作者位都是"   // display-safe-exempt: Int
                    + "「\(displaySafeInvisible(literal, max: 200))」——移除哪一個無從判定，拒絕不判定")
            }
            plans.append(Plan(citekey: citekey, idx: hits[0], literal: literal, record: record))
        }

        // ── 全部驗證通過才寫 ──
        //
        // 同一筆 work 移除多個作者位時 index 會位移：由**大到小**處理，先做的不影響還沒做的。
        var entries: [String: Entry] = [:]
        for p in plans where entries[p.citekey] == nil { entries[p.citekey] = byCitekey[p.citekey]! }
        var rows: [[String: Any]] = []
        for p in plans.sorted(by: { $0.citekey == $1.citekey ? $0.idx > $1.idx
                                                             : $0.citekey < $1.citekey }) {
            entries[p.citekey]!.authors.remove(at: p.idx)
            entries[p.citekey]!.references.append(ProvenanceReference(
                field: "authors", value: p.literal,
                kind: .judgement(statement: p.record.encoded, restsOn: [])))
            rows.append(["citekey": displaySafe(p.citekey, max: 200),
                         // 呼叫端給的字串定位到的**原始**索引，不是寫入後位置。
                         "authorIndex": p.idx,   // display-safe-exempt: Int
                         "removed": displaySafe(p.literal, max: 400),
                         "judgement": displaySafe(p.record.reason, max: 300),
                         "recorded": true,   // display-safe-exempt: Bool
                         // 移除之後還剩幾個作者位——0 代表這筆 work 自此無署名（APA7 §9.12
                         // 以標題起首）。呼叫端看得到，不必自己再查一次。
                         "authorsLeft": entries[p.citekey]!.authors.count])   // display-safe-exempt: Int
        }
        // format 閘（≥ 17）在任何寫入之前對全部計畫求值——逐筆寫入遇閘會留下「一半套用」。
        // #648 起過的是 `writeEntry` 在寫入當下跑的每一道（含 #631 目的檔與寫出後的讀取上限）
        for e in entries.values { try store.preflightWrite(e) }
        for e in entries.values.sorted(by: { $0.citekey < $1.citekey }) { try store.writeEntry(e) }
        try LibraryIndex(store: store).rebuild()
        return try jsonString(["dropped": rows, "count": rows.count])   // display-safe-exempt: Int
    }

    /// --attribute-org（attribute_org）的一筆 id（只看參數的解析結果，#654）。
    struct AttributeOrgSpec {
        let judgement: String
        let idx: Int
        let citekey: String
        let orgKey: String
    }

    /// CLI 的 `validate()` 用（#654）：--attribute-org（attribute_org）只看參數的全部檢查——與服務在讀 store 之前跑的是同一個函式。
    public static func checkAttributeOrgArguments(_ specs: [String]) throws {
        _ = try parseAttributeOrgSpecs(specs)
    }

    /// `attributeToOrganizations` 迴圈頭的解析與只看參數的檢查（#654 原樣搬出）。先前它們排在讀 store 之後、與 store 狀態的檢查交錯在同一個迴圈裡；
    /// 現在全部在讀 store 之前，一次呼叫同時有輸入錯與 store 狀態不符時先報輸入錯。
    static func parseAttributeOrgSpecs(_ specs: [String]) throws -> [AttributeOrgSpec] {
        var out: [AttributeOrgSpec] = []
        var seen = Set<String>()
        for spec in specs {
            guard let eq = spec.firstIndex(of: "=") else {
                throw ServiceError.invalid(
                    "「\(displaySafeInvisible(spec, max: 200))」缺少 `=`——格式是 "
                    + "citekey:authorIndex:orgKey=判定理由")
            }
            let idPart = String(spec[spec.startIndex..<eq])
            let judgement = String(spec[spec.index(after: eq)...])
                .trimmingCharacters(in: .whitespaces)
            guard !judgement.isEmpty else {
                throw ServiceError.invalid(
                    "「\(displaySafeInvisible(idPart, max: 200))」的判定理由是空的——判定會錯，"
                    + "而沒有理由的判定事後與「不知道為什麼這樣」無法區分")
            }
            let parts = idPart.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 3, let idx = Int(parts[1]) else {
                throw ServiceError.invalid(
                    "id「\(displaySafeInvisible(idPart, max: 200))」不是三段形 citekey:authorIndex:orgKey")
            }
            let citekey = String(parts[0]), orgKey = String(parts[2])
            guard seen.insert(idPart).inserted else {
                throw ServiceError.invalid("id「\(displaySafeInvisible(idPart, max: 200))」重複")
            }
            out.append(AttributeOrgSpec(judgement: judgement, idx: idx, citekey: citekey, orgKey: orgKey))
        }
        return out
    }

    /// **`.literal` → `.organization` 的升格**（#443）。
    ///
    /// ## 為什麼要有這條路
    ///
    /// `Author` 有三態（`.key`／`.organization`／`.literal`，#323），而在此之前只有
    /// 兩態接得起來：`resolve-people` 的 apply 把 `.literal` 升格成 `.key`，而團體作者
    /// **只能在建檔時指定**。既有記錄改不了，唯一出路是手改 YAML——那是 #394 差點弄丟
    /// 一筆 DOI 的那條路。
    ///
    /// 實測（#443）：`Center for History and New Media` 與 `教育部` 兩筆機構被記成
    /// `.literal` 作者，在此之前修不了。
    ///
    /// ## 為什麼不是消歧
    ///
    /// org key 由呼叫端**顯式給**，不是提名出來的——所以沒有 tier、沒有候選清單。
    /// 與 #386 的 `judge` 同型：per-id 顯式指名 ＋ judgement 必填。
    ///
    /// **judgement 必填**是因為判定會錯，而錯了要能回溯。一個沒有理由的判定在事後與
    /// 「不知道為什麼這樣」無法區分。
    ///
    /// ## 失敗語意：整批拒絕、零寫入
    ///
    /// 與 `judge`／`repoint` 同（#386／#418）。下面**先全部解析驗證完才動手**——逐筆
    /// 寫入會留下「一半套用」的狀態，比整批失敗難修得多。
    public func attributeToOrganizations(_ specs: [String]) throws -> String {
        let parsedSpecs = try Self.parseAttributeOrgSpecs(specs)   // 只看參數的檢查在讀 store 之前（#654）
        let load = try store.load()
        let byCitekey = Dictionary(load.entries.map { ($0.citekey, $0) },
                                   uniquingKeysWith: { _, last in last })
        let unlocatableCK = load.entries.unlocatableCitekeys   // #627
        let orgKeys = Set(load.organizations.map(\.key))
        // #669：key 重複的 organization 以 key 定位會猜是哪一筆（verdict 要寫進它）——同 #627 對 citekey 的處置，整批拒絕
        var seenOrgKeys = Set<String>(), duplicateOrgKeys = Set<String>()
        for o in load.organizations where !seenOrgKeys.insert(o.key).inserted { duplicateOrgKeys.insert(o.key) }

        struct Plan { let citekey: String; let idx: Int; let orgKey: String
                      let literal: String; let judgement: String }
        var plans: [Plan] = []

        for ps in parsedSpecs {   // 只看參數的檢查已在讀 store 之前做完（`parseAttributeOrgSpecs`，#654）
            let (judgement, idx, citekey, orgKey) = (ps.judgement, ps.idx, ps.citekey, ps.orgKey)
            if unlocatableCK.contains(citekey) {
                // #627：citekey 重複時以 citekey 定位會猜是哪一筆——整批拒絕、零寫入，不猜
                throw ServiceError.invalid(
                    "work「\(displaySafeInvisible(citekey, max: 200))」無法唯一定位（\(UnlocatableReason.work)）——"
                    + "整批拒絕、零寫入；先修好（#627／#641）")
            }
            guard let entry = byCitekey[citekey] else {
                throw ServiceError.notFound("work「\(displaySafeInvisible(citekey, max: 200))」")
            }
            guard entry.authors.indices.contains(idx) else {
                throw ServiceError.invalid(
                    "作者索引 \(idx) 超出範圍（0…\(entry.authors.count - 1)）")   // display-safe-exempt: idx 是 Int
            }
            guard orgKeys.contains(orgKey) else {
                throw ServiceError.notFound(
                    "organization「\(displaySafeInvisible(orgKey, max: 200))」"
                    + "——先用 add_organization 建檔（絕不自動建）")
            }
            guard !duplicateOrgKeys.contains(orgKey) else {
                throw ServiceError.invalid(
                    "organization「\(displaySafeInvisible(orgKey, max: 200))」的 key 有不只一筆記錄——無法唯一定位，"
                    + "整批拒絕、零寫入；先改掉其中一筆的 key（validate 會報，#669）")
            }
            // **已歸戶的位置不得被覆寫**：`.key`（人）與 `.organization` 都是。
            // 改一個已歸戶的邊是**修正**不是升格，而那需要自己的出口（同 venue 的
            // `repoint`／`demote` 與 apply 分開的理由，#418）。
            guard case .literal(let lit) = entry.authors[idx] else {
                throw ServiceError.invalid(
                    "「\(displaySafeInvisible(citekey, max: 200))」的作者位 \(idx) 已歸戶"   // display-safe-exempt: idx 是 Int
                    + "——升格只作用於 .literal；改已歸戶的邊是修正，需要自己的出口")
            }
            plans.append(Plan(citekey: citekey, idx: idx, orgKey: orgKey,
                              literal: lit, judgement: judgement))
        }

        // ── 全部驗證通過才寫 ──
        // **同一筆 work 的多個作者位是常態，不是邊界**——《Standards for Educational
        // and Psychological Testing》有三個共同出版者。`uniqueKeysWithValues` 對重複
        // 的 citekey 會 **crash**（實測 #443：`Fatal error: Duplicate values for key`），
        // 而三個既有的負向測試都沒抓到它：每個只用一筆 plan，或用不同的 citekey。
        //
        // 測了「第二筆壞掉」卻沒測「兩筆都好而且在同一筆 work 上」——後者才是這個功能
        // 最自然的用法。
        var entries: [String: Entry] = [:]
        for p in plans where entries[p.citekey] == nil { entries[p.citekey] = byCitekey[p.citekey]! }
        // plan 的 orgKey 都已驗過不重複（#669），這裡的 key 唯一；仍用 uniquingKeysWith——`uniqueKeysWithValues` 對重複鍵是 trap
        var orgs = Dictionary(load.organizations.filter { o in plans.contains { $0.orgKey == o.key } }.map { ($0.key, $0) },
                              uniquingKeysWith: { first, _ in first })
        var rows: [[String: Any]] = []
        let orgFormat = (try? StoreVersion.read(root: store.root)) ?? 1
        for p in plans {
            entries[p.citekey]!.authors[p.idx] = .organization(p.orgKey)
            // verdict 落在**被判定的記錄**（封閉列舉第 13 條）——holder 是 work，
            // 因為那個判定是關於「這個作者位是誰」。
            let ref = ResolutionLedger.record(
                .confirmed, holderKind: .work, holder: p.citekey, literal: p.literal,
                rule: ProvenanceReference.RuleName.orgJudged, statement: p.judgement)
            var row: [String: Any] = ["citekey": displaySafe(p.citekey, max: 200),
                                      "authorIndex": p.idx,   // display-safe-exempt: Int
                                      "organization": displaySafe(p.orgKey, max: 200),
                                      "literal": displaySafe(p.literal, max: 400)]
            // R2 verify 第 7／12 列：judgement 必填，沒寫進去就要說——format < 19 已有提名層判定時不寫第二個層級，
            // 已有理由不同的同層級判定時以配對去重（同一句理由不算沒寫）
            if !ResolutionLedger.appendIfAbsent(ref, to: &orgs[p.orgKey]!.references, allowCoexistence: orgFormat >= 19),
               !orgs[p.orgKey]!.references.contains(where: {
                   $0.verdictRecordKey == ref.verdictRecordKey && $0.kindByteKey == ref.kindByteKey
               }) {
                // 原因看實際碰撞的是哪一筆（R3 verify：format < 19 時也可能是同層級、理由不同的逐篇判定）
                let sameClass = orgs[p.orgKey]!.references.contains { $0.verdictRecordKey == ref.verdictRecordKey }
                row["verdictNotRecorded"] = sameClass
                    ? "作者位已歸戶；這個配對已有一筆理由不同的逐篇判定——同一層級的判定以配對去重，這次的理由沒有寫入（#636）"
                    : "作者位已歸戶；這個配對已有提名層的判定，逐篇判定與它並存需要 store format ≥ 19"
                        + "（本 store 是 \(orgFormat)），這次的理由沒有寫入"   // display-safe-exempt: Int
            }
            rows.append(row)
        }
        // #648：寫入集合先逐筆過 writeX 在寫入當下跑的每一道（內容閘、#631 目的檔、寫出後的讀取上限）——
        // 「整批驗證通過才寫」在此之前只驗了輸入，org 那一筆若在寫入當下被拒，entry 已經落盤（撕裂）
        for e in entries.values.sorted(by: { $0.citekey < $1.citekey }) { try store.preflightWrite(e) }
        for o in orgs.values.sorted(by: { $0.key < $1.key }) { try store.preflightWrite(o) }
        for e in entries.values.sorted(by: { $0.citekey < $1.citekey }) { try store.writeEntry(e) }
        for o in orgs.values.sorted(by: { $0.key < $1.key }) { try store.writeOrganization(o) }
        try LibraryIndex(store: store).rebuild()
        return try jsonString(["attributed": rows, "count": rows.count])   // display-safe-exempt: Int
    }

    /// venue 消歧（resolve-people 契約形，#304）：無參數＝列候選與歧義；
    /// apply＝literal 升格 key＋confirmed verdict；reject＝rejected verdict；
    /// apply+reject 同呼叫＝兩段式（reject 先完整提交，apply 以新快照重解析）。
    /// `retiredLimit`：`verdictsRetired` 列幾筆（#573）。MCP 面傳 `retiredItemsCap`（輸出進 LLM context）；CLI 面傳 nil＝全列——
    /// 操作者要能列舉每一筆被刪掉的判定，截斷的理由對終端機不成立（同 `validate` 對 MCP 截斷、CLI 全列的既有分工）。
    /// `suppressedLimit`：列表模式的 `suppressed`（被正規化配對的否決壓掉的候選，#712）列幾列——同一個分工：MCP 面傳
    /// `suppressedItemsCap` 並另受 `candidateByteBudget` 約束，CLI 面傳 nil＝全列（沒有位元組預算）。
    public func resolveVenues(apply: [String]?, reject: [String]? = nil,
                              repoint: [String]? = nil, demote: [String]? = nil,
                              undecided: [String]? = nil, restsOn: [String]? = nil,
                              drop: [String]? = nil,
                              retiredLimit: Int? = AkashicService.retiredItemsCap,
                              suppressedLimit: Int? = AkashicService.suppressedItemsCap) throws -> String {
        // 負數上限要在任何寫入之前拒絕：`prefix` 對負數是 precondition failure，而 retiredPayload 在寫完之後才組（#573 R1）
        if (retiredLimit ?? 0) < 0 {
            throw ServiceError.invalid("retiredLimit 不得為負（nil 是全列、0 以上是上限）")
        }
        if (suppressedLimit ?? 0) < 0 {
            throw ServiceError.invalid("suppressedLimit 不得為負（nil 是全列、0 以上是上限）")
        }
        // change `resolution-verdict-states`（#619）：未決腿單獨呼叫；rests_on 只伴隨它
        let present = { (x: [String]?) in !(x ?? []).isEmpty }
        if present(restsOn) && !present(undecided) {
            throw ServiceError.invalid("rests_on 只伴隨 undecided 使用（它是未決記錄查了什麼的證據，#619）")
        }
        // #572：移除腿單獨呼叫——它改的是邊的數量，混在一批裡會讓其他腿的 index 意義改變（同 split_author 的既有契約）
        if present(drop) {
            guard ![present(apply), present(reject), present(repoint), present(demote), present(undecided)].contains(true) else {
                throw ServiceError.invalid("drop 單獨呼叫，不得與 apply／reject／repoint／demote／undecided 組合——分次呼叫（#572）")
            }
            return try dropVenueEdges(drop ?? [])
        }
        if present(undecided) {
            guard ![present(apply), present(reject), present(repoint), present(demote)].contains(true) else {
                throw ServiceError.invalid("undecided 單獨呼叫，不得與 apply／reject／repoint／demote 組合——分次呼叫")
            }
            return try recordUndecidedVenues(undecided ?? [], restsOn: restsOn ?? [])
        }
        // **降格：把誤升的 key 邊變回 literal**（#418 的第二半）。
        //
        // `repoint` 只改得到**既有**的 venue。若正確答案是「現有的都不對」——那個刊名
        // 根本還沒建檔——就回不去了。而 `literal-first-then-key` 說 literal 是**誠實
        // 狀態**不是壞掉的 key，所以「退回誠實狀態」必須是可能的，否則「誤可逆」
        // 這個承諾只兌現了一半。
        if let dm = demote, !dm.isEmpty {
            return try demoteVenues(dm, retiredLimit: retiredLimit)
        }
        // **改指：歸錯戶的退路**（#418）。`apply` 只做 literal → key 的升格，所以一條
        // 已經是 key 的邊在此之前**改不回來**——person 域有 `resolve-divergence`，
        // venue 域沒有，而 `literal-first-then-key` 的整套論證建立在「誤可逆」上。
        //
        // 三段式 id `citekey:venueIndex:newKey`，與 `resolve-people` 的
        // `citekey:authorIndex:personKey` 同形（#303）。
        //
        // **失敗語意分兩類，與 `judge` 同**（#386）：輸入語法錯或前提不符 → **整批拒絕、
        // 零寫入**（下面先全部解析完才動手）；成功則兩側都留 verdict。
        if let rp = repoint, !rp.isEmpty {
            return try repointVenues(rp, retiredLimit: retiredLimit)
        }
        if let ap = apply, !ap.isEmpty, let rj = reject, !rj.isEmpty {
            func parsed(_ s: String) throws -> [String: Any] {
                (try JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any]) ?? [:]
            }
            // **以正規化配對算「被這次 reject 腿壓掉的 apply id」**（R12 verify DA 第 20 列）：否決抑制自 R12 起比 `matchingKey`，
            // 只比 id 字面會讓同一 work 的兄弟拼法各給一腿時 reject 已提交、apply 走到一句指錯路的 notFound。
            let before = try store.load()
            let listing = VenueResolver.resolve(entries: before.entries, venues: before.venues,
                                                rejected: ResolutionLedger.rejectedPairings(venues: before.venues),
                                                reportingSuppressed: false)   // 只用 candidates（#712 R1）
            let byRow = Dictionary(listing.candidates.map { ($0.rowID, $0) }, uniquingKeysWith: { a, _ in a })
            // struct 鍵、無分隔符（R26；R25 verify security 第 28 列：R25 只把 resolver 的否決鍵改成 struct，這一條同型的 U+0000 拼接沒改）
            func pairingKey(_ c: VenueResolutionCandidate) -> RejectedPairKey {
                RejectedPairKey(holder: c.citekey, literal: NameNormalization.matchingKey(c.literal), judged: c.venueKey)
            }
            let rejectDict = try parsed(try resolveVenues(apply: nil, reject: rj))
            let justRejected = Set(rejectDict["rejected"] as? [String] ?? [])
            let rejectedPairings = Set(justRejected.compactMap { byRow[$0] }.map(pairingKey))
            func suppressed(_ id: String) -> Bool {
                justRejected.contains(id) || (byRow[id].map { rejectedPairings.contains(pairingKey($0)) } ?? false)
            }
            let applyIDs = ap.filter { !suppressed($0) }
            let skipped = ap.filter { suppressed($0) }
            var applyDict: [String: Any]
            if applyIDs.isEmpty {
                applyDict = ["applied": [String]()]
            } else {
                do { applyDict = try parsed(try resolveVenues(apply: applyIDs, reject: nil)) }
                catch {
                    applyDict = ["error": displaySafeError(error, max: 512),
                                 "note": "reject 腿已提交——本錯誤只屬 apply 腿"]
                }
            }
            if !skipped.isEmpty {
                applyDict["skippedBecauseRejected"] = skipped.map { displaySafe($0, max: 200) }
            }
            return try jsonString(["legs": ["reject": rejectDict, "apply": applyDict]])
        }
        let load = try store.load()
        let rejectedPairings = ResolutionLedger.rejectedPairings(venues: load.venues)
        // #712 R1：`suppressed` 只有列表腿讀；apply／reject 腿不組它（R1 verify 第 0 列）
        let report = VenueResolver.resolve(entries: load.entries, venues: load.venues,
                                           rejected: rejectedPairings,
                                           reportingSuppressed: (apply ?? []).isEmpty && (reject ?? []).isEmpty)
        let byID = Dictionary(report.candidates.map { ($0.rowID, $0) },
                              uniquingKeysWith: { first, _ in first })
        let byKey = Dictionary(load.venues.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        func dedupe(_ ids: [String]) -> [String] {
            var seen = Set<String>()
            return ids.filter { seen.insert($0).inserted }
        }
        // #628：顯式 id 所在的 work 無法唯一定位（citekey 重複或與另一筆共用 id）→ 整批拒絕並具名（同 resolve-people，#627）
        let unlocatableCK = load.entries.unlocatableCitekeys
        let unlocatableVK = load.venues.unlocatableVenueKeys   // #670：verdict 要寫進那個 venue
        func refuseUnlocatable(_ c: VenueResolutionCandidate, id: String) throws {
            if unlocatableCK.contains(c.citekey) {
                throw ServiceError.invalid(
                    "候選 id「\(displaySafeInvisible(id, max: 200))」無法唯一定位（\(UnlocatableReason.work)）——"
                    + "整批拒絕、零寫入；先修好（#628／#641）")
            }
            if unlocatableVK.contains(c.venueKey) {
                throw ServiceError.invalid(
                    "候選 id「\(displaySafeInvisible(id, max: 200))」的 venue 無法唯一定位（\(UnlocatableReason.venue)）——"
                    + "整批拒絕、零寫入；先改掉其中一筆的 key（#670）")
            }
        }
        let storeFormat = (try? StoreVersion.read(root: store.root)) ?? 1
        if let rejectIDs = reject, !rejectIDs.isEmpty {
            guard storeFormat >= 11 else {
                throw ServiceError.invalid(
                    "venue verdict 需要 store format ≥ 11（本 store 是 \(storeFormat)）")   // display-safe-exempt: storeFormat 是 Int
            }
            let chosen = try dedupe(rejectIDs).map { id -> VenueResolutionCandidate in
                guard let c = byID[id] else {
                    throw ServiceError.notFound("候選 id「\(displaySafeInvisible(id, max: 200))」（先不帶 apply 列出候選）")
                }
                try refuseUnlocatable(c, id: id)
                return c
            }
            var grouped: [String: Venue] = [:]
            for c in chosen {
                guard var v = grouped[c.venueKey] ?? byKey[c.venueKey] else {
                    throw ServiceError.notFound("venue「\(displaySafeInvisible(c.venueKey, max: 200))」")
                }
                ResolutionLedger.appendIfAbsent(ResolutionLedger.record(
                    .rejected, holderKind: .work, holder: c.citekey, literal: c.literal,
                    rule: ResolutionLedger.venueRule,
                    statement: "resolve reject：使用者否決此配對"), to: &v.references)
                grouped[c.venueKey] = v
            }
            var writeFailed: [String: String] = [:]
            for key in grouped.keys.sorted() {
                do { try store.writeVenue(grouped[key]!) } catch {
                    writeFailed[displaySafeInvisible(key, max: 200)] =
                        displaySafeError(error, max: 512)
                }
            }
            var result: [String: Any] = [
                "rejected": chosen.filter { writeFailed[displaySafe($0.venueKey, max: 200)] == nil }
                    .map { $0.rowID },
                "venuesRewritten": grouped.count - writeFailed.count,   // display-safe-exempt: Int
            ]
            if !writeFailed.isEmpty { result["rejectWriteFailed"] = writeFailed }
            try LibraryIndex(store: store).rebuild()
            return try jsonString(result)
        }
        guard let selected = apply, !selected.isEmpty else {
            // change `resolution-verdict-states`（#619）：查過未決的配對揭露次數。venue 兩面都沒有篩選式批次 apply，只有揭露
            let venueUndecided = ResolutionLedger.undecidedChecks(holders: load.venues.map { ($0.key, $0.references) })
            return try jsonString(([
                "candidates": report.candidates.map { c -> [String: Any] in
                    var row: [String: Any] = ["id": c.rowID,
                     "citekey": displaySafe(c.citekey, max: 200),
                     "literal": displaySafe(c.literal, max: 200),
                     "venueKey": displaySafe(c.venueKey, max: 200),
                     "reason": displaySafe(c.reason, max: 400)]
                    // #628：apply／reject 這個 id 會整批拒絕——列表先標出來（同 resolve-people 的標記）
                    if unlocatableCK.contains(c.citekey) { row["unlocatableCitekey"] = true }
                    if unlocatableVK.contains(c.venueKey) { row["unlocatableVenueKey"] = true }   // #670：apply 略過、reject 整批拒絕
                    let n = ResolutionLedger.undecidedChecks(in: venueUndecided, holder: c.citekey, literal: c.literal, judgedKey: c.venueKey)
                    if n > 0 {
                        row["undecidedChecks"] = n
                    }
                    return row
                },
                "ambiguities": report.ambiguities.map { m -> [String: Any] in
                    var row: [String: Any] = ["id": m.rowID,
                     "citekey": displaySafe(m.citekey, max: 200),
                     "literal": displaySafe(m.literal, max: 200),
                     "venueKeys": m.venueKeys.map { displaySafe($0, max: 200) }]
                    let checks = m.venueKeys.reduce(0) {
                        $0 + ResolutionLedger.undecidedChecks(in: venueUndecided, holder: m.citekey, literal: m.literal, judgedKey: $1)
                    }
                    if checks > 0 { row["undecidedChecks"] = checks }
                    return row
                },
                "note": "apply 帶候選 id 升格；reject 帶候選 id 否決（verdict 落 venue 記錄）",
            ] as [String: Any]).merging(Self.suppressedPayload(report.suppressed, limit: suppressedLimit)) { a, _ in a })   // #712
        }
        guard storeFormat >= 11 else {
            throw ServiceError.invalid(
                "venue 歸戶需要 store format ≥ 11（本 store 是 \(storeFormat)）")   // display-safe-exempt: storeFormat 是 Int
        }
        let requested = try dedupe(selected).map { id -> VenueResolutionCandidate in
            guard let c = byID[id] else {
                throw ServiceError.notFound("候選 id「\(displaySafeInvisible(id, max: 200))」（先不帶 apply 列出候選）")
            }
            return c
        }
        // **生產端的閘，逐筆略過**（D28 → D33）：同一 work 不得因這次 apply 出現兩條 key 邊指同一 venue——D25 只擋消費端，而造出
        // 那個死局的正是這裡（R10 verify 第 5／10 列）。R11 整批拒絕，R11 verify 四席指出：一筆毒候選讓同批無關的候選全部零寫入、
        // 提名面不變所以每次重列都再提（campaign 是照 listing 全量 apply）；既有的重複邊（手改／舊 binary／合併後的 literal 邊）會把
        // 同一 work 上不相干的歸戶鎖死，訊息還把因果歸給這次 apply（第 4／9／12／14 列）。store 狀態不符是「該筆略過並具名」
        // 那一類（`judge` 的先例：語法錯整批拒、store 狀態不符逐筆略過），只有**這次會製造**的重複才擋，既有的重複交給
        // `Entry.validate()` 的 warning。略過的候選會一直被提名（提名面不看 key 邊）——出路是 --drop-venue 刪掉多餘的邊（#572）。
        // **勝者由呼叫端的順序決定**（先到先寫；`dedupe` 保序不排序，MCP 收的是呼叫端任意順序的陣列——兩面描述都寫明）。
        // 兩種來源分開措辭（R12 verify 第 19／21／23 列）：既有的 key 邊 vs 同一批稍早的候選（那條邊此刻還是 literal）。
        let requestedWorks = Set(requested.map(\.citekey))   // O(entries)（R12 verify regression 第 33 列：contains(where:) 是平方）
        var keyed: [String: [String: (indices: [Int], fromBatch: Bool)]] = [:]   // citekey → venueKey → 已指向它的邊（全部索引——既有的重複邊要一起印，R13 verify logic 第 30 列）
        for e in load.entries where requestedWorks.contains(e.citekey) {
            for (i, ref) in e.venues.enumerated() {
                if case .key(let k) = ref { keyed[e.citekey, default: [:]][k, default: ([], false)].indices.append(i) }
            }
        }
        var chosen: [VenueResolutionCandidate] = []
        var skipped: [[String: Any]] = []
        var skippedConflict: [[String: Any]] = []
        var ledgerCache: [String: [ResolutionLedger.Verdict]] = [:]   // venue key → 解析一次（R15 verify 第 17 列：每個候選重剖一遍 ledger）
        var skippedUnlocatable: [[String: Any]] = []
        for c in requested {
            // #628：所在 work 無法唯一定位（citekey 重複或與另一筆共用 id）——store 狀態不符，**逐筆略過並具名**
            // （apply 的既有契約是 D33：整批拒絕讓一筆毒候選殺掉同批無關的候選；R1 verify DA 指出整批拒絕違反它）
            if unlocatableCK.contains(c.citekey) {
                skippedUnlocatable.append(["id": c.rowID,
                                           "reason": "無法唯一定位（\(UnlocatableReason.work)）——略過不寫；先修好（#628／#641）"])   // display-safe-exempt: reason 是常數字面
                continue
            }
            if unlocatableVK.contains(c.venueKey) {   // #670：verdict 要寫進那個 venue，key 重複時寫進哪一筆是猜——同一格略過並具名
                skippedUnlocatable.append(["id": c.rowID,
                                           "reason": "venue 無法唯一定位（\(UnlocatableReason.venue)）——略過不寫；先改掉其中一筆的 key（#670）"])   // display-safe-exempt: reason 是常數字面
                continue
            }
            if let hit = keyed[c.citekey]?[c.venueKey] {
                let head = hit.fromBatch
                    ? "同一批稍早的候選 \(displaySafe(c.citekey, max: 200)):\(hit.indices[0]) 先佔了這個 venue（先到先寫，順序由呼叫端決定）"   // display-safe-exempt: Int
                    : hit.indices.count == 1
                        ? "work 已有一條邊（index \(hit.indices[0])）指向這個 venue"   // display-safe-exempt: Int
                        : "work 已有 \(hit.indices.count) 條邊（\(IndexList.render(hit.indices))）指向這個 venue——它們本來就重複了，出路是留一條"   // display-safe-exempt: Int；IndexList 只印整數
                skipped.append(["id": c.rowID,
                                "venueKey": displaySafe(c.venueKey, max: 200),
                                "reason": head + "——配對只能由一條邊實例化（verdict 不帶 index，D25），"
                                    + "這條 literal 邊是同一本刊的重複來源欄位（journaltitle／booktitle／publisher）；略過不寫，"
                                    + "它會一直被提名——出路是以 resolve-venues --drop-venue（MCP drop_venue）刪掉這條 literal 邊：\(displaySafe(c.rowID, max: 200))=理由（#572）"])
                continue
            }
            // **目的 venue 已對這筆 work 持有另一個 confirmed literal 的候選逐筆略過**（R15，Claude 代裁 D38；R14 verify Codex 第 1 列
            // HIGH：D34 只裝在合併路徑——那筆 confirmed 沒有對應的邊（手改、舊 binary、R14 之前的 work 合併），apply 寫下第二個，
            // 這條邊隨即被 D23 鎖住而 D36 事後才 warning）。store 狀態不符是「該筆略過並具名」那一類（D33）。
            // **放在 D28／D33 的重複邊檢查之後**（R16，D44；R15 verify 第 2 列 HIGH、第 6 列：R15 放在前面，reason 逐字宣稱「沒有對應的邊」
            // 而從未檢查——重複來源欄位（journaltitle／publisher 各帶同一本刊的一個寫法）這個最常見的情境被分進本桶、出路叫人刪掉**有邊的**
            // confirmed，照做之後那條 key 邊在 demote／repoint 上永遠救不回）。走到這裡代表這筆 work 沒有任何 key 邊指向這個 venue
            // （既有的與同批稍早的都被上面擋掉），所以那筆 confirmed 確實沒有對應的邊。
            // **相等比位元組**（R16，D43；R15 verify 第 3 列 HIGH、第 5 列：R15 以 matchingKey 比、放行同鍵異拼法——`appendIfAbsent` 以正規化鍵
            // 去重、新拼法沒寫入，之後 `--demote` 還回目的 venue 的舊拼法而不是這條邊的原字串；D23 比位元組，閘要同一把才叫 fail-closed）。
            if let venue = byKey[c.venueKey] {
                if ledgerCache[c.venueKey] == nil { ledgerCache[c.venueKey] = ResolutionLedger.verdicts(references: venue.references).verdicts }
                let conflict = Self.otherConfirmedLiterals(in: ledgerCache[c.venueKey]!, for: c.citekey, besides: c.literal)
                if !conflict.isEmpty {
                    skippedConflict.append(["id": c.rowID,
                                            "venueKey": displaySafe(c.venueKey, max: 200),
                                            "reason": conflict.describe(candidate: c.literal, operation: "略過不寫")])   // display-safe-exempt: conflict.describe、c.literal：describe 內部逐項 displaySafeInvisible（含它收到的 candidate）
                    continue
                }
            }
            keyed[c.citekey, default: [:]][c.venueKey] = ([c.venueIndex], true)
            chosen.append(c)
        }
        let updatedEntries = VenueResolver.apply(chosen, to: load.entries)
        let changed = zip(load.entries, updatedEntries).filter { $0.0 != $0.1 }.map(\.1)
        // confirmed verdict 落被判定的 venue 記錄（第 13 條邊的 venue 面）
        var grouped: [String: Venue] = [:]
        for c in chosen {
            guard var v = grouped[c.venueKey] ?? byKey[c.venueKey] else { continue }
            ResolutionLedger.appendIfAbsent(ResolutionLedger.record(
                .confirmed, holderKind: .work, holder: c.citekey, literal: c.literal,
                rule: ResolutionLedger.venueRule,
                statement: "resolve apply：alias 完全命中，使用者確認"), to: &v.references)
            grouped[c.venueKey] = v
        }
        // **venue 先過閘、再寫 entry**（#554 R5 verify 第 3 列，Claude 代裁 D11）：上一版
        // entry 先落盤、之後 `writeVenue` 才 throw——手改一筆尾隨空白的 venue 後 apply，
        // entry 已升格成 `.key`、verdict 沒落、錯誤訊息像「什麼都沒寫」。`rename` 那條
        // （`LibraryStore.assertVenueWritable` 的 preflight）已是這個形狀；D8 把 venue 的
        // 拒絕條件從三個罕見形狀擴到最常見的手改痕跡，撕裂不再是理論。repoint／demote 同序。
        // #648 起過的是 writeX 在寫入當下跑的每一道（內容閘、#631 目的檔、寫出後的讀取上限）——
        // venue 是 O(catalog) 的 verdict 持有者（#499），長過讀取上限的就是它
        for key in grouped.keys.sorted() { try store.preflightWrite(grouped[key]!) }
        for entry in changed { try store.preflightWrite(entry) }   // #631：寫到一半才撞上拒絕會撕裂（D11 同理）
        for entry in changed { try store.writeEntry(entry) }
        for key in grouped.keys.sorted() { try store.writeVenue(grouped[key]!) }
        try LibraryIndex(store: store).rebuild()
        return try jsonString([
            "applied": chosen.map { $0.rowID },
            "skippedDuplicateVenueEdge": skipped,   // display-safe-exempt: 逐項已消毒（id 是回程把手，逐字）
            "skippedUnlocatable": skippedUnlocatable,   // display-safe-exempt: id 是回程把手（逐字）、reason 是常數
            "skippedConflictingConfirmedLiteral": skippedConflict,   // display-safe-exempt: 逐項已消毒（id 是回程把手，逐字）
            "entriesRewritten": changed.count,   // display-safe-exempt: Int
            "venuesRewritten": grouped.count,    // display-safe-exempt: Int
        ] as [String: Any])
    }

    /// --repoint（repoint）的一筆 id（只看參數的解析結果，#654）。
    struct RepointSpec {
        let idx: Int
        let citekey: String
        let newKey: String
    }

    /// CLI 的 `validate()` 用（#654）：--repoint（repoint）只看參數的全部檢查——與服務在讀 store 之前跑的是同一個函式。
    public static func checkRepointArguments(_ ids: [String]) throws {
        _ = try parseRepointSpecs(ids)
    }

    /// 迴圈頭的解析與只看參數的檢查（#654 原樣搬出）。先前排在讀 store 與 format 閘之後；現在全部在讀 store 之前，
    /// 一次呼叫同時有輸入錯與 store 狀態不符時先報輸入錯。
    static func parseRepointSpecs(_ ids: [String]) throws -> [RepointSpec] {
        var out: [RepointSpec] = []
        var seen = Set<String>()
        var targetByEdge: [String: String] = [:]   // "citekey\u{0}index" → newKey（R16；R15 verify 第 14 列）
        for raw in ids where seen.insert(raw).inserted {
            let parts = raw.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 3, let idx = Int(parts[1]), idx >= 0 else {
                throw ServiceError.invalid(
                    "改指 id「\(displaySafeInvisible(raw, max: 200))」不是 citekey:venueIndex:newKey 形")
            }
            let (citekey, newKey) = (parts[0], parts[2])
            // **同一條邊在同一批被指定兩次自成一句**（R16；R15 verify 第 14 列：id 去重只比字面，`W:0:V1` ＋ `W:0:V2` 兩個都成 Move、後者
            // 覆蓋前者而 supersede 對兩個 venue 各寫一筆 confirmed——雖被同 literal 相交的檢查擋下，訊息卻說「兩條邊」、出路叫人刪一條邊）
            if let earlier = targetByEdge["\(citekey)\u{0}\(idx)"] {
                throw ServiceError.invalid(
                    "同一批裡 work「\(displaySafeInvisible(citekey, max: 200))」的 index \(idx) 這同一條邊被指定了兩次"   // display-safe-exempt: idx 是 Int
                    + "（改指到「\(displaySafeInvisible(earlier, max: 200))」與「\(displaySafeInvisible(newKey, max: 200))」）——一條邊一次只能改指到一個 venue；出路：只留一個")
            }
            targetByEdge["\(citekey)\u{0}\(idx)"] = newKey
            out.append(RepointSpec(idx: idx, citekey: citekey, newKey: newKey))
        }
        return out
    }

    /// `resolve-venues --repoint` 的實作（#418）。
    ///
    /// **先全部解析、再一次寫入**：任何一筆前提不符就整批拒絕、零寫入。部分寫入會讓
    /// 使用者面對一個「有些改了有些沒改」的中間態，而那正是改指這種操作最不該有的
    /// ——它本來就是在修一個錯誤歸戶。
    private func repointVenues(_ ids: [String], retiredLimit: Int?) throws -> String {
        let parsedSpecs = try Self.parseRepointSpecs(ids)   // 只看參數的檢查在讀 store 之前（#654）
        let load = try store.load()
        let storeFormat = (try? StoreVersion.read(root: store.root)) ?? 1
        guard storeFormat >= 11 else {
            throw ServiceError.invalid(
                "venue 改指需要 store format ≥ 11（本 store 是 \(storeFormat)）")   // display-safe-exempt: storeFormat 是 Int
        }
        let venueKeys = Set(load.venues.map(\.key))
        var byCitekey = Dictionary(load.entries.map { ($0.citekey, $0) }, uniquingKeysWith: { a, _ in a })
        let unlocatableForRepointDemote = load.entries.unlocatableCitekeys   // #628：迴圈外算一次（R1 verify：逐 id 重算是 O(M×N)）

        struct Move { let citekey: String; let index: Int; let from: String; let to: String; let literal: String }
        var moves: [Move] = []
        for ps in parsedSpecs {   // 只看參數的檢查已在讀 store 之前做完（`parseRepointSpecs`，#654）
            let (idx, citekey, newKey) = (ps.idx, ps.citekey, ps.newKey)
            // #628：byCitekey 前者勝——citekey 重複或與另一筆共用 id 時會猜是哪一筆。整批拒絕（同本函式的前提不符語意）
            if unlocatableForRepointDemote.contains(citekey) {
                throw ServiceError.invalid(
                    "work「\(displaySafeInvisible(citekey, max: 200))」無法唯一定位（\(UnlocatableReason.work)）——"
                    + "整批拒絕、零寫入；先修好（#628／#641）")
            }
            guard let entry = byCitekey[citekey] else {
                throw ServiceError.notFound("work「\(displaySafeInvisible(citekey, max: 200))」")
            }
            guard idx < entry.venues.count else {
                throw ServiceError.invalid(
                    "work「\(displaySafeInvisible(citekey, max: 200))」只有 \(entry.venues.count) 個 venue 邊，"   // display-safe-exempt: Int
                    + "index \(idx) 越界")   // display-safe-exempt: idx 是 Int
            }
            guard case let .key(oldKey) = entry.venues[idx] else {
                throw ServiceError.invalid(
                    "work「\(displaySafeInvisible(citekey, max: 200))」的第 \(idx) 個 venue 邊還是 literal"   // display-safe-exempt: idx 是 Int
                    + "——那要用 --apply 升格，不是改指")
            }
            guard venueKeys.contains(newKey) else {
                throw ServiceError.notFound("venue「\(displaySafeInvisible(newKey, max: 200))」")
            }
            // #670：兩端都會被寫 verdict（新的 confirmed、舊的 rejected）——任一端的 key 重複，寫進哪一筆是猜
            for k in [oldKey, newKey] where load.venues.unlocatableVenueKeys.contains(k) {
                throw ServiceError.invalid(
                    "venue「\(displaySafeInvisible(k, max: 200))」無法唯一定位（\(UnlocatableReason.venue)）——"
                    + "整批拒絕、零寫入；先改掉其中一筆的 key（#670）")
            }
            // entry 目前指著的 venue 也要在（#554 R6 verify 第 4／27 列：檔被手刪或 quarantine 後，
            // 下方 `venuesByKey[k]!` 對 `from` 是 crash 不是拒絕——MCP 面上是以合法參數殺死 server 的路徑）
            guard let fromVenue = load.venues.first(where: { $0.key == oldKey }) else {
                // `--demote` 對同一個懸空狀態也是 notFound（它要從那筆 venue 的 verdict 取回 literal），
                // 指路要指得到（R7 verify 第 4 列）：唯一的出路是救回檔案，或手改 work 的 YAML 把這條邊改回 literal
                throw ServiceError.notFound(
                    "work「\(displaySafeInvisible(citekey, max: 200))」的第 \(idx) 個 venue 邊指著 venue「\(displaySafeInvisible(oldKey, max: 200))」，"   // display-safe-exempt: idx 是 Int
                    + "但那筆記錄不在 store 裡（檔被刪或被 quarantine）——把檔案救回來，"
                    + "或手改這筆 work 的 YAML 把這條邊改回 `- literal: <原刊名>`")
            }
            // 改指到自己＝no-op（冪等；重跑同一個 id 不累積 verdict）
            guard oldKey != newKey else { continue }
            // **原 literal 從 from-venue 的 confirmed verdict 逐字取回**，走唯一解析器——與 demote 同一個立場
            // （R7 verify 第 6 列，#418 既有缺陷：用 work 的 `title` 當 literal，之後 `--demote` 把 venue 邊改寫成
            // 論文標題；rejected 那一側也帶著標題，`rejectedPairings` 對真正的刊名 literal 不會抑制）。取不到就拒絕。
            let literal = try Self.confirmedLiteral(on: fromVenue, for: citekey, operation: "改指")
            try Self.assertPairingHasOneEdge(entry, index: idx, venueKey: oldKey, literal: literal,
                                             countLiteralEdges: true, operation: "改指")
            moves.append(Move(citekey: citekey, index: idx, from: oldKey, to: newKey, literal: literal))
        }
        guard !moves.isEmpty else {
            // no-op 也帶 D30 的三個鍵（R11 verify logic 第 16 列）：同一個 tool 的 payload 形狀要一致，nil 與 0 語意本來就要分開
            return try jsonString((["repointed": [String](), "entriesRewritten": 0,
                                    "venuesRewritten": 0,
                                    "note": "沒有實際變更（改指到自己是 no-op）"] as [String: Any])
                                  .merging(Self.retiredPayload([], limit: retiredLimit)) { a, _ in a })
        }

        // **D27：配對的唯一性對改指之後的邊集合驗，且同一批裡同一 work 的兩個 move 不得帶同一個 literal**（R10 verify logic 第 2 列
        // 真 binary 重現、Codex 第 1 列）。R10 的 D25 只看原始 entry 裡的 from：`[key A, key B]` 改指 1→A 走成 `[A, A]`——A 上兩筆
        // confirmed、B 的 confirmed 被退役、validate 全綠，之後兩條邊都動不了；而它正是 D25 宣告不得存在的形，造它的是 D25 自己所在
        // 的函式。第二格：verdict 以 (work, literal) 為鍵、不帶 index，兩條同 literal 的邊在同一批裡互換時逐 move 的退役互相覆蓋
        // （第二個 move 在 B 寫 rejected 時退役掉 B 的 confirmed，而那筆正是第一個 move 讓邊 0 落腳的證據），留下哪一側取決於輸入
        // 順序。literal 不同時逐 move 是對的：每一側的 confirmed／rejected 各帶自己的 literal（測試釘住交換與其後的 demote）。
        var planned = byCitekey
        for m in moves {
            var e = planned[m.citekey]!
            e.venues[m.index] = .key(m.to)
            planned[m.citekey] = e
        }
        let touched = Set(moves.map(\.citekey))
        for ck in touched.sorted() {
            let movesHere = moves.filter { $0.citekey == ck }
            // 只看**被動到的邊**造出的重複（R11 verify requirements 第 4 列、logic 第 9 列）：既有的重複邊（手改／舊 binary）
            // 由 `Entry.validate()` 的 warning 負責，不擋同一 work 上不相干的改指
            try Self.assertKeyEdgesAreUnique(planned[ck]!, moved: Set(movesHere.map(\.index)), operation: "改指")
            // 同 literal 的兩個 move 只在 venue 集合相交時才互相覆蓋（R11 verify requirements 第 5 列、logic 第 17 列）：
            // `supersede` 的作用域是單一 venue 的 references，{from, to} 不相交的兩個 move 各在自己的檔裡退役、與順序無關
            var byLiteral: [String: [Move]] = [:]
            for m in movesHere { byLiteral[NameNormalization.matchingKey(m.literal), default: []].append(m) }
            for (_, group) in byLiteral where group.count > 1 {
                // 全部配對，不只相鄰兩筆（R12 verify Codex 第 2 列、logic 第 12 列：`[A, C, B]` 三個 move 的第 1 與第 3 個相交）
                for (ia, a) in group.enumerated() {
                    for b in group[(ia + 1)...] where !Set([a.from, a.to]).isDisjoint(with: [b.from, b.to]) {
                    // 同組只保證正規化後相等，位元組可以不同——兩個拼法都印（R13 verify logic 第 29 列）；「同一拼法」比**位元組**
                    // （Swift `==` 是 canonical equivalence，NFC／NFD 只會印一個——R16 verify logic 第 15 列），且以性質逃脫：這一列存在的理由
                    // 就是讓人分辨只差一個 Cf 的兩個字串，而列舉式 `displaySafe` 對 ZWSP／ZWJ／SHY 逃不出來（security 第 7 列）
                    let spelled = Array(a.literal.utf8) == Array(b.literal.utf8) ? "「\(displaySafeInvisible(b.literal, max: 120))」"
                        : "「\(displaySafeInvisible(a.literal, max: 120))」／「\(displaySafeInvisible(b.literal, max: 120))」（正規化後相等）"
                    throw ServiceError.invalid(
                        "同一批裡 work「\(displaySafeInvisible(ck, max: 200))」的 index \(a.index) 與 index \(b.index) 兩條邊帶同一個 literal"   // display-safe-exempt: a.index、b.index 是 Int
                        + "\(spelled)且觸及同一個 venue——verdict 以 (work, literal) 為鍵、不帶 index，"   // display-safe-exempt: spelled 由上一行逐項 displaySafeInvisible 組成
                        + "兩個 move 對同一配對的退役會互相覆蓋，留下哪一側的證據取決於輸入順序。出路：先以 resolve-venues --drop-venue（MCP drop_venue）刪掉重複的邊（#572）")
                    }
                }
            }
        }
        byCitekey = planned

        // **兩側都留 verdict**：新的 confirmed、舊的 rejected。少了 rejected，
        // 下次提名會把同一個配對再提出來（`ResolutionLedger.rejectedPairings` 讀的正是它）。
        // **每一側同時退役相反的判定**（D20，R8 verify 第 9／12 列）：from 上這個配對的 confirmed 是剛被裁定為誤的那筆，
        // 留著就是 #486 的矛盾對；to 上若有舊的 rejected（一次 undo repoint）同理。`supersede` 在 ledger 做這件事。
        // venue 的變更先算、先過閘，entry 之後才落盤（D11，理由見 apply 那段）。
        var venuesByKey = Dictionary(load.venues.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        var retired: [String] = []
        var retiredOn: Set<String> = []   // #573：哪些 venue 檔會刪掉判定記錄
        for m in moves {
            let literal = m.literal
            if var to = venuesByKey[m.to] {
                let gone = ResolutionLedger.supersede(ResolutionLedger.record(
                    .confirmed, holderKind: .work, holder: m.citekey, literal: literal,
                    rule: ResolutionLedger.venueRule,
                    statement: "resolve repoint：由「\(displaySafe(m.from, max: 120))」改指而來，使用者裁定"),
                    in: &to.references).retired
                if !gone.isEmpty { retiredOn.insert(m.to) }
                retired += gone.map { Self.describeRetired($0, on: m.to) }
                venuesByKey[m.to] = to
            }
            if var from = venuesByKey[m.from] {
                let gone = ResolutionLedger.supersede(ResolutionLedger.record(
                    .rejected, holderKind: .work, holder: m.citekey, literal: literal,
                    rule: ResolutionLedger.venueRule,
                    statement: "resolve repoint：改指到「\(displaySafe(m.to, max: 120))」，此配對經裁定為誤"),
                    in: &from.references).retired
                if !gone.isEmpty { retiredOn.insert(m.from) }
                retired += gone.map { Self.describeRetired($0, on: m.from) }
                venuesByKey[m.from] = from
            }
        }
        // **改指後的目的 venue 不得對該 work 持有第二個 confirmed literal**（R15，D38；R14 verify Codex 第 1 列 HIGH）：對**預測後**的
        // verdict 集合驗——同一批交換兩條 literal 不同的邊時，to 上原本那筆 confirmed 已被另一個 move 的 rejected 退役（`supersede`），
        // 逐 move 檢查會誤擋合法的中間態。整批拒絕零寫入（repoint 的既有契約）；出路是刪掉那筆沒有對應邊的 confirmed。
        // 相等比位元組（R16，D43）：同鍵異拼法也拒——理由與 apply 那一格相同（改指後 demote 會還回舊拼法）。
        for m in moves {
            guard let to = venuesByKey[m.to] else { continue }
            let conflict = Self.otherConfirmedLiterals(on: to, for: m.citekey, besides: m.literal)
            guard conflict.isEmpty else {
                throw ServiceError.invalid(
                    "改指後 venue「\(displaySafeInvisible(m.to, max: 200))」對 work「\(displaySafeInvisible(m.citekey, max: 200))」："
                    + conflict.describe(candidate: m.literal, operation: "整批拒絕、零寫入"))   // display-safe-exempt: describe 內部逐項 displaySafeInvisible
            }
        }
        let changedVenues = Set(moves.flatMap { [$0.from, $0.to] })
        try assertRetiredVerdictsRecoverable(retiredOn.sorted().compactMap { k in load.venues.first { $0.key == k } }, count: retired.count)
        // #648：寫入集合逐筆過 writeX 在寫入當下跑的每一道（內容閘、#631 目的檔、寫出後的讀取上限），全部通過才寫
        for k in changedVenues.sorted() { try store.preflightWrite(venuesByKey[k]!) }
        for ck in touched.sorted() { try store.preflightWrite(byCitekey[ck]!) }
        for ck in touched.sorted() { try store.writeEntry(byCitekey[ck]!) }
        for k in changedVenues.sorted() { try store.writeVenue(venuesByKey[k]!) }
        try LibraryIndex(store: store).rebuild()
        return try jsonString(([
            "repointed": moves.map { "\(displaySafe($0.citekey, max: 200)):\($0.index):\(displaySafe($0.to, max: 200))" },
            "entriesRewritten": touched.count,        // display-safe-exempt: Int
            "venuesRewritten": changedVenues.count,   // display-safe-exempt: Int
        ] as [String: Any]).merging(Self.retiredPayload(retired, limit: retiredLimit)) { a, _ in a })
    }

    /// **判定記錄被刪之前，那個檔要在 git 裡有副本**（#573，使用者 2026-09-27 裁決）。`supersede` 退役的是人的判斷，doc 與兩面描述
    /// 都說「歷史留在 git」——但先前沒有任何東西確認 git 在：campaign 的常態節奏（apply 很多筆再一次 commit）正是最常沒 commit 的
    /// 時候。與 `resolve-divergence` 同一支檢查（`LibraryStore.filesNotSafelyRecoverable`：tracked、clean、HEAD 可解析、無 index 位元）。
    /// 只在**真的會退役判定**時跑——沒有相反判定可刪的 repoint／demote 不受影響。整批拒絕、零寫入。
    private func assertRetiredVerdictsRecoverable(_ venues: [Venue], count: Int) throws {
        try assertRecordsRecoverable(venues.map { ($0.id, "venue「\(displaySafeInvisible($0.key, max: 200))」") },
                                     action: "這次會刪掉 \(count) 筆判定記錄（相反的 confirmed／rejected）",   // display-safe-exempt: Int
                                     issue: "#573")
    }

    /// **會刪掉資料的寫入，之前那些記錄檔要在 git 裡有副本**——#573 的閘，一般化給移除面（#588 的 ISSN、#572 的 venue 邊、
    /// #586 的 divergence 記錄；使用者 2026-09-27 裁決：移除面的理由只進報告與 git 歷史，所以 git 裡必須真的有副本）。
    /// 與 `resolve-divergence` 同一支檢查（`LibraryStore.filesNotSafelyRecoverable`：tracked、clean、HEAD 可解析、無 index 位元）。
    /// `items` 是（記錄 id, 人讀的標籤——已消毒）；`action` 是「這次會刪掉什麼」的一句（已消毒）。整批拒絕、零寫入。
    ///
    /// **`libraries`（#642 R1 verify）**：registry 檔（`libraries/<key>.yaml`）不在 `entities/`、沒有 UUID——`set-kind` 整值替換一條規則、
    /// 改名把規則裡的 citekey 換掉，舊值同樣只剩 git 那一份。它們走**同一支**判斷（`LibraryStore.recoverabilityRefusal`），
    /// 不另寫一份；找不到 registry 檔一律拒絕（同實體記錄）。
    ///
    /// 回傳驗過的 id → 相對路徑（同一次列舉的結果）：要刪檔的呼叫端用它，不再列舉一次（#586 R1 verify——兩次列舉之間
    /// 檔案可以被換掉，而刪的就不是驗過 git 狀態的那一個）。
    @discardableResult
    func assertRecordsRecoverable(_ items: [(id: UUID, label: String)],
                                  libraries: [(key: String, label: String)] = [],
                                  action: String, issue: String) throws -> [UUID: String] {
        // 解析（路徑取自磁碟上的實際檔名、找不到檔就拒絕）與拒絕的整句都在 StoreIO 那一份（#683）——App 的裁決台呼叫同一支；
        // 這裡只把整句包成 service 這一層的錯誤型別。
        let check = LibraryStore.recordRecoverability(root: store.root, items: items, libraries: libraries, action: action, issue: issue)
        if let refusal = check.refusal {
            throw ServiceError.invalid(refusal)   // display-safe-exempt: refusal 由 recoverabilityRefusal 組裝——action 與標籤由呼叫端消毒、why 是 filesNotSafelyRecoverable 的固定句
        }
        return check.paths
    }

    /// `entities/` 裡每個以 UUID 為名的記錄檔的相對路徑——實作在 `LibraryStore.entityRelativePaths(root:)`（#609 起 App 也用，搬到 StoreIO）。
    static func entityRelativePaths(root: URL) -> [UUID: String] { LibraryStore.entityRelativePaths(root: root) }

    /// `verdictsRetired` 的上限與揭露（R10 verify security 第 16 列、regression 第 19 列；Claude 代裁 D30）：它是 repoint／demote
    /// payload 裡唯一由 **store 內容**而非呼叫端輸入決定體積的欄位——`supersede` 退役 holder 上**每一筆**同鍵的相反判定，手改或
    /// #553 合併吸收的 store 可以有很多筆（每項 ~520 字元），而 MCP 的輸出進 LLM context、呼叫端無法在收到後丟棄已付的代價
    /// （`mcp-cli-parity` 對 `--rows` 的論證）。`akashic_enrich` 的既有形：截 20 筆、總數與 `truncated` 揭露。**只有 MCP 面截**：
    /// CLI 面傳 `retiredLimit: nil` 全列（#573，使用者 2026-09-27 裁決——輸出進人的終端機）。**它迴送 store 字串**（verdict 的 value 是原始匯入的刊名、statement 是判定文字）而輸出閘
    /// `displaySafe` #569 起以性質逃脫（與 `escapingInvisibleScalars` 同一份定義，只差人可讀輸出保留 ZWJ／ZWNJ）。
    public static let retiredItemsCap = 20
    static func retiredPayload(_ retired: [String], limit: Int?) -> [String: Any] {
        let shown = limit.map { Array(retired.prefix($0)) } ?? retired
        return ["verdictsRetired": shown,                            // display-safe-exempt: describeRetired 已逐項過 displaySafe
                "verdictsRetiredTotal": retired.count,               // display-safe-exempt: Int
                "truncated": shown.count < retired.count]            // display-safe-exempt: Bool
    }

    /// 列表模式 `suppressed` 的列數上限（#712）。與 `retiredItemsCap` 同值、同理由（輸出進 LLM context、體積由 store 內容決定）；
    /// 另受 `candidateByteBudget` 約束：吃不下的整列不印，`suppressedTotal` 與 `truncated` 揭露。只有 MCP 面套用，CLI 傳 nil 全列。
    public static let suppressedItemsCap = 20
    /// 一列 `suppressed` 最多回幾個壓住它的 rejected literal：`VenueResolver.suppressedLiteralsPerRow`（#712 R1 起由 resolver 截，
    /// 不在這裡截——截在輸出端擋不住建表時的 N×K）。每個都是 store 字串，而 `displaySafe` 逃脫後每個 scalar 最多 9 bytes，
    /// 所以位元組預算前先限個數；超過時該列帶 `rejectedLiteralsTotal`。

    /// 列表模式的 `suppressed` 段（#712）：被**正規化配對**的否決壓掉的候選，沉底而非隱藏。resolve-people 的 `rejected` 段只列逐字等於
    /// 被否決拼法的作者位、不涵蓋這一類，people／organization 的列表對它仍然沉默（#721）。
    /// **永遠回這三個鍵**，沒有候選被壓時 `suppressed` 是空陣列、`suppressedTotal` 是 0——「沒有」與「沒給你看」要分得開。
    /// `truncated` 只說 `suppressed` 這一段被截（venue 列表的 candidates／ambiguities 沒有列數上限）；與 `retiredPayload` 的
    /// `truncated` 同名，但兩者不會出現在同一次回應裡（列表腿沒有 `verdictsRetired`）。
    /// `limit == nil`（CLI）全列、沒有位元組預算；MCP 面依 `limit` 與 `candidateByteBudget` 截，吃不下的整列不印（同 resolve-people 的候選列）。
    static func suppressedPayload(_ suppressed: [VenueSuppressedCandidate], limit: Int?) -> [String: Any] {
        var rows: [[String: Any]] = []
        var bytes = 0
        for s in suppressed {
            if let limit, rows.count >= limit { break }
            var row: [String: Any] = [
                "citekey": displaySafe(s.citekey, max: 200),
                "venueIndex": s.venueIndex,
                "literal": displaySafe(s.literal, max: 200),
                "venueKey": displaySafe(s.venueKey, max: 200),
                "rejectedLiterals": s.rejectedLiterals.map { displaySafe($0, max: 200) },   // resolver 已截到 suppressedLiteralsPerRow
            ]
            if s.rejectedLiteralsTotal > s.rejectedLiterals.count { row["rejectedLiteralsTotal"] = s.rejectedLiteralsTotal }
            if limit != nil {
                let cost = jsonBytes(row)
                guard bytes + cost <= candidateByteBudget else { continue }
                bytes += cost
            }
            rows.append(row)
        }
        return ["suppressed": rows,
                "suppressedTotal": suppressed.count,               // display-safe-exempt: Int
                "truncated": rows.count < suppressed.count]        // display-safe-exempt: Bool
    }

    /// **`repoint` 不得讓被動到的邊與本 work 另一條邊指同一 venue**（D27；R10 verify logic 第 2 列）——對**寫入後**的邊集合驗、
    /// 只看含被動到的 index 的重複組（R12：既有的重複由 `Entry.validate()` 報），具名拒絕零寫入。`apply` 自 R12 起**不走這裡**：
    /// 它對會造出重複的候選逐筆略過並具名（D33，`resolveVenues` 的 `skippedDuplicateVenueEdge`）。D25 擋的是消費端（repoint／demote
    /// 遇到這個形拒絕）；兩條同刊名的 literal 邊不是手改產物——`VenueDerivation.literals` 從 journaltitle／booktitle／publisher 取值、
    /// 只用精確 `==` 去重；刪掉多餘的邊用 `resolve-venues --drop-venue`（#572）。
    static func assertKeyEdgesAreUnique(_ entry: Entry, moved: Set<Int>, operation: String) throws {
        var seen: [String: [Int]] = [:]
        for (i, ref) in entry.venues.enumerated() { if case .key(let k) = ref { seen[k, default: []].append(i) } }
        // 只有含被動到的邊的重複才是這次操作造出來的（R12）；既有的重複由 `Entry.validate()` 報
        for (k, idx) in seen.sorted(by: { $0.key < $1.key }) where idx.count > 1 && !moved.isDisjoint(with: idx) {
            throw ServiceError.invalid(
                "\(operation)後 work「\(displaySafeInvisible(entry.citekey, max: 200))」會有 \(idx.count) 條邊指向同一 venue"   // display-safe-exempt: operation 是固定字串（改指）；Int
                + "「\(displaySafeInvisible(k, max: 200))」（\(IndexList.render(idx))）"   // display-safe-exempt: IndexList.render、idx：Int 序列（IndexList 有上限）
                + "——配對只能由一條邊實例化（verdict 不帶 index，D25），之後這兩條邊在 repoint／demote 上都會被拒。"
                + "出路：那是同一本刊的重複來源欄位（journaltitle／booktitle／publisher），先以 resolve-venues --drop-venue（MCP drop_venue）"
                + "刪掉多餘的邊（#572），再重跑")
        }
    }

    /// 被退役的 verdict 的具名形（`verdictsRetired` 的每一項）：哪個 venue、哪個欄位、原 value、原 statement——
    /// 讓「從未判定」與「判過、被這次刪了」分得開（R9 verify security 第 4 列）。
    static func describeRetired(_ r: ProvenanceReference, on venueKey: String) -> String {
        var s = "venue:\(displaySafe(venueKey, max: 120)) \(r.field) \(displaySafe(r.value ?? "", max: 200))"   // display-safe-exempt: field 是封閉列舉的欄位名
        if case .judgement(let statement, let restsOn) = r.kind {
            // rests-on 也印（R25；R24 verify Codex 第 2 列：只差證據 digest 的兩筆退役判定曾不可區分——`describeCollapsedVerdict`／
            // `describeDedupedVerdict` 早就印，這是同一族的第三個生產者）
            s += "（\(displaySafe(statement, max: 200))\(LibraryStore.restsOnNote(restsOn))）"
        }
        // `verdictsRetired` 迴送的是 store 字串（verdict 的 value 是原始匯入的刊名、statement 是判定文字）——這條路徑上第一個帶
        // store 字串的**成功** payload（R11 verify security 第 10 列）；性質式逃脫住在 AkashicCore（`escapingInvisibleScalars`，
        // R13：與名字不變式的訊息、合併的拒絕訊息共用，R12 verify 第 14 列）。#569 起 `displaySafe` 已逃脫同一個集合，這裡多逃的只剩 ZWJ／ZWNJ。
        return escapingInvisibleScalars(s)
    }

    /// **配對只能由一條邊實例化**（D25，R9 verify 六路命中）：verdict 不帶 venue index。同一 work 兩條 key 邊指同一
    /// venue 時只有一筆 confirmed（`appendIfAbsent`）——D20 退役它會讓另一條邊在任何工具面上都救不回來（demote／repoint
    /// 都撞「找不到 confirmed verdict」），而 R9 之前這個狀態會留一條 #486 warning、R9 之後 `validate` 全綠（DA 真 binary
    /// 重現）。另一條 **literal** 邊同一個配對（`matchingKey` 相等）同理：to-venue 上該配對的 rejected 可能是它的。
    /// D23 的謂詞問的是 literal 個數不是邊的個數，剛好漏掉這格。**具名拒絕、零寫入**，出路是先以 `resolve-venues --drop-venue`（MCP `drop_venue`，#572）刪掉重複的邊。
    /// live store 2026-09-14 實測：2,411 筆 work、3 筆有 >1 條 venue 邊、同 venue 兩條 key 邊 0、兩條 literal 邊同配對 0。
    /// **literal 邊那一支只對 repoint 算**（`countLiteralEdges`，R10 verify logic 第 7 列）：那條危害只在 repoint——to-venue 上該配對
    /// 的 rejected 可能是它的；demote 沒有 to-venue，而一條 literal 邊在該 venue 上不可能持有 confirmed（confirmed 只由 apply 對 key 邊寫），
    /// 退役不會刪掉任何別人的證據。R10 對 demote 也拒，而它給的出路「把多餘的 key 邊改回 `- literal:`」正是 demote 要做的事——照做等於
    /// 手工完成這次 demote 卻跳過 rejected verdict。生產端自 R11 起有閘（D28，`assertKeyEdgesAreUnique`）；這裡守的是手改或舊 binary 寫的。
    static func assertPairingHasOneEdge(_ entry: Entry, index: Int, venueKey: String, literal: String,
                                        countLiteralEdges: Bool, operation: String) throws {
        let pk = NameNormalization.matchingKey(literal)
        var others: [Int] = []
        for (i, ref) in entry.venues.enumerated() where i != index {
            switch ref {
            case .key(let k) where k == venueKey: others.append(i)
            case .literal(let l) where countLiteralEdges && NameNormalization.matchingKey(l) == pk: others.append(i)
            default: break
            }
        }
        guard others.isEmpty else {
            throw ServiceError.invalid(
                "work「\(displaySafeInvisible(entry.citekey, max: 200))」的配對（literal「\(displaySafeInvisible(literal, max: 120))」）由 "
                + "\(others.count + 1) 條邊實例化（\(IndexList.render(([index] + others).sorted()))）"   // display-safe-exempt: IndexList.render、index、others：Int 序列（IndexList 有上限）
                + "——verdict 不帶 index，\(operation)退役那筆 verdict 會把另一條邊的證據一起刪、之後那條邊在任何工具面上都救不回來。"   // display-safe-exempt: operation：固定字串（改指／降格）
                + "出路：以 resolve-venues --drop-venue（MCP drop_venue）刪掉重複的邊（#572），再重跑")
        }
    }

    /// venue 對這筆 work 已持有、且與 `literal` **位元組不同**的 confirmed literal（首見序、位元組去重）——apply／repoint 的生產端閘用
    /// （D38 → R16 D43）。分兩桶：`distinct`＝正規化後不同（§3.5 的不變式違反，寫下去就是第二個 literal）；`spellings`＝正規化後相等、
    /// 只差位元組（R15 放行它，理由是「`appendIfAbsent` 對它去重、不會多一筆」——那句為真，但漏了下游：新拼法沒寫入，之後 `--demote`
    /// 從唯一的 confirmed 取回**舊拼法**，邊被改寫成不是這筆記錄原本寫的字——`confirmedLiteral` 的拒絕訊息自己承諾不做的事；
    /// R15 verify 第 5 列）。D23 比位元組，閘要同一把才是 fail-closed。
    struct ConfirmedLiteralConflict {
        var distinct: [String] = []
        var spellings: [String] = []
        var isEmpty: Bool { distinct.isEmpty && spellings.isEmpty }
        /// 兩面同一段話（apply 的 reason／repoint 的拒絕）；`operation` 說這一面的處置（略過不寫／整批拒絕）。
        /// 兩桶同時非空時**兩桶都說**（R17，D50；R16 verify DA 第 9 列：只印第一桶、用單數「那筆」，照著刪掉一筆之後 validate 全綠、
        /// 再跑才撞第二桶——兩趟的出路方向相反，盲刪第二筆會把唯一的 confirmed 也刪掉）。
        func describe(candidate: String, operation: String) -> String {
            func list(_ xs: [String]) -> String {
                xs.prefix(5).map { "「\(displaySafeInvisible($0, max: 120))」" }.joined(separator: "、") + (xs.count > 5 ? "…" : "")   // display-safe-exempt: 逐項 displaySafeInvisible
            }
            let cand = displaySafeInvisible(candidate, max: 120)
            var facts: [String] = [], exits: [String] = []
            if !distinct.isEmpty {
                facts.append("venue 已對這筆 work 持有另一個 confirmed literal（\(list(distinct))）而沒有對應的邊——再寫一筆"   // display-safe-exempt: list 逐項 displaySafeInvisible
                    + "「\(cand)」會讓這條邊在 demote／repoint 上被拒（D23）")   // display-safe-exempt: cand 已 displaySafeInvisible
                exits.append("把不屬於任何邊的 confirmed verdict（共 \(distinct.count) 筆）從 venue 的 YAML 刪掉")   // display-safe-exempt: Int
            }
            if !spellings.isEmpty {
                facts.append((distinct.isEmpty ? "venue 已對這筆 work 持有" : "同時持有") + "同一 literal 的另一個拼法（\(list(spellings))；正規化後相等、位元組不同）"   // display-safe-exempt: list 逐項 displaySafeInvisible
                    + "而沒有對應的邊——寫下去不會多一筆（以正規化鍵去重），但之後 demote 會還回那個舊拼法而不是這條邊的「\(cand)」（D23 比位元組）")   // display-safe-exempt: cand 已 displaySafeInvisible
                exits.append("把另一個拼法的 confirmed（共 \(spellings.count) 筆）的 literal 改成這條邊的字串（或刪掉）")   // display-safe-exempt: Int
            }
            return facts.joined(separator: "；") + "；\(operation)。出路：" + exits.joined(separator: "；") + "，再重跑"   // display-safe-exempt: operation 是固定字串；facts／exits 見上
        }
    }
    static func otherConfirmedLiterals(on venue: Venue, for citekey: String, besides literal: String) -> ConfirmedLiteralConflict {
        otherConfirmedLiterals(in: ResolutionLedger.verdicts(references: venue.references).verdicts, for: citekey, besides: literal)
    }
    static func otherConfirmedLiterals(in verdicts: [ResolutionLedger.Verdict], for citekey: String, besides literal: String) -> ConfirmedLiteralConflict {
        let mine = NameNormalization.matchingKey(literal)
        let mineBytes = Array(literal.utf8)
        var out = ConfirmedLiteralConflict()
        var seen = Set<[UInt8]>()
        for v in verdicts where v.kind == .confirmed && v.holderKind == .work && v.holder == citekey {
            let bytes = Array(v.literal.utf8)
            guard bytes != mineBytes, seen.insert(bytes).inserted else { continue }
            if NameNormalization.matchingKey(v.literal) != mine { out.distinct.append(v.literal) } else { out.spellings.append(v.literal) }
        }
        return out
    }

    /// `repoint`／`demote` 共用：從 venue 的 confirmed verdict 取回這筆 work 的**唯一**原 literal（R8：走唯一解析器，
    /// 不拿 title 或顯示名頂替；D23：≥2 個不同 literal 時拒絕）。
    ///
    /// **為什麼 ≥2 是拒絕不是取第一筆**（R8 verify 第 7／36 列，Codex）：同一 work 的兩條邊以不同 literal
    /// （`Psychometrika`／`PSYCHOMETRIKA`）歸到同一 venue——兩次 apply、或 #553 合併把兩個攣生的 verdict 遷進同一
    /// keeper——時，verdict 不帶 index，store 裡沒有東西說得出哪筆屬於哪條邊；取第一筆會把錯的 literal 寫進 to 的
    /// confirmed 與 from 的 rejected，之後 demote 把邊退回另一個刊名。`enrich` 對 DOI 命中 ≥2 筆的 `ambiguous` 形：
    /// 具名、零寫入。live store 2026-09-12 實測兩個數字都是 0（同 work 對同 venue 兩條 key 邊／同 venue 對同 work
    /// 兩個 confirmed literal）。**0 筆時的出路要寫在訊息裡**（R8 verify 第 33 列）：與懸空 from-key 那句同一條路。
    static func confirmedLiteral(on venue: Venue, for citekey: String, operation: String) throws -> String {
        let (verdicts, _) = ResolutionLedger.verdicts(references: venue.references)
        // 「不同」是**位元組**相等，不是 ledger 的 `matchingKey`（R9 verify DA 第 9 列）：R9 用 matchingKey 去重並回第一筆
        // ——`PSYCHOMETRIKA`／`Psychometrika` 兩條邊 apply 到同一 venue 後只剩一筆 verdict，`--demote` 邊 1 還回去的是邊 0 的字，
        // 正是下面那句訊息承諾不做的「安靜改寫書目資料」。工具路徑寫不出兩筆同鍵異位元組（`appendIfAbsent`），手改出來的
        // 落進 `default:`：不猜哪一筆是這條邊的。兩條邊共用一筆 verdict 的形由 `assertPairingHasOneEdge`（D25）擋。
        var literals: [String] = []
        var seen = Set<[UInt8]>()
        for v in verdicts where v.kind == .confirmed && v.holderKind == .work && v.holder == citekey
                                && seen.insert(Array(v.literal.utf8)).inserted {
            literals.append(v.literal)
        }
        switch literals.count {
        case 1:
            return literals[0]
        case 0:
            throw ServiceError.invalid(
                "venue「\(displaySafeInvisible(venue.key, max: 200))」上找不到 work「\(displaySafeInvisible(citekey, max: 200))」"
                + "的 confirmed verdict——原 literal 無從取回，\(operation)會寫出一筆不知道原文是什麼的 verdict。"   // display-safe-exempt: operation：固定字串（改指／降格）
                + "不拿 work 的 title 或 venue 的顯示名頂替：那不是這筆記錄原本寫的字，用它會安靜改寫書目資料。"
                + "出路：手改這筆 work 的 YAML 把這條邊改回 `- literal: <原刊名>`，再用 `resolve-venues --apply` 重新歸戶"
                + "（那一步會寫下 verdict）")
        default:
            throw ServiceError.invalid(
                "venue「\(displaySafeInvisible(venue.key, max: 200))」上 work「\(displaySafeInvisible(citekey, max: 200))」有 "
                + "\(literals.count) 個不同的 confirmed literal（"   // display-safe-exempt: Int
                + literals.prefix(5).map { "「\(displaySafeInvisible($0, max: 120))」" }.joined(separator: "、")
                + (literals.count > 5 ? "…" : "")   // 列舉有上限（#562 那一族，R11 verify security 第 20 列）；literal 以性質逃脫（R12 verify 第 14 列）
                + "）——verdict 不帶 index，分不出這條邊原本寫的是哪一個，\(operation)會把錯的 literal 寫進 verdict。"   // display-safe-exempt: operation：固定字串（改指／降格）
                + "出路：把不屬於這條邊的那筆 confirmed verdict 從 venue 的 YAML 刪掉（或先改指另一條邊），再重跑")
        }
    }

    /// --demote（demote）的一筆 id（只看參數的解析結果，#654）。
    struct DemoteSpec {
        let idx: Int
        let citekey: String
    }

    /// CLI 的 `validate()` 用（#654）：--demote（demote）只看參數的全部檢查——與服務在讀 store 之前跑的是同一個函式。
    public static func checkDemoteArguments(_ ids: [String]) throws {
        _ = try parseDemoteSpecs(ids)
    }

    /// 迴圈頭的解析與只看參數的檢查（#654 原樣搬出）。先前排在讀 store 與 format 閘之後；現在全部在讀 store 之前，
    /// 一次呼叫同時有輸入錯與 store 狀態不符時先報輸入錯。
    static func parseDemoteSpecs(_ ids: [String]) throws -> [DemoteSpec] {
        var out: [DemoteSpec] = []
        var seen = Set<String>()
        for raw in ids where seen.insert(raw).inserted {
            let parts = raw.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 2, let idx = Int(parts[1]), idx >= 0 else {
                throw ServiceError.invalid(
                    "降格 id「\(displaySafeInvisible(raw, max: 200))」不是 citekey:venueIndex 形")
            }
            let citekey = parts[0]
            out.append(DemoteSpec(idx: idx, citekey: citekey))
        }
        return out
    }

    /// `resolve-venues --demote` 的實作（#418）。
    ///
    /// **literal 從 verdict 取回，不從 venue 的名字猜**：`--apply` 寫的
    /// `resolution-confirmed` 的 value 逐字帶著原本的 literal（`<kind>:<key> :: <literal>`
    /// 文法，`entity-backlink-completeness` 第 13 條邊）。所以降格是**無損**的。
    ///
    /// 解析走 `ResolutionLedger.verdicts`——那是**唯一**的讀端解析器，自己再寫一個
    /// 就是第二份會分岔的規格。
    ///
    /// **沒有 verdict 可依據時拒絕，不得拿顯示名頂替**：顯示名不是那筆記錄原本寫的字
    /// （實例：WoS 的 `PSYCHOMETRIKA` vs 正式刊名 `Psychometrika`），用它會安靜改寫
    /// 書目資料——那正是 `lossless-intake` 在防的。
    private func demoteVenues(_ ids: [String], retiredLimit: Int?) throws -> String {
        let parsedSpecs = try Self.parseDemoteSpecs(ids)   // 只看參數的檢查在讀 store 之前（#654）
        let load = try store.load()
        let storeFormat = (try? StoreVersion.read(root: store.root)) ?? 1
        guard storeFormat >= 11 else {
            throw ServiceError.invalid(
                "venue 降格需要 store format ≥ 11（本 store 是 \(storeFormat)）")   // display-safe-exempt: storeFormat 是 Int
        }
        var byCitekey = Dictionary(load.entries.map { ($0.citekey, $0) }, uniquingKeysWith: { a, _ in a })
        let unlocatableForRepointDemote = load.entries.unlocatableCitekeys   // #628：迴圈外算一次（R1 verify：逐 id 重算是 O(M×N)）
        var venuesByKey = Dictionary(load.venues.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })

        struct Demotion { let citekey: String; let index: Int; let venueKey: String; let literal: String }
        var plan: [Demotion] = []
        for ps in parsedSpecs {   // 只看參數的檢查已在讀 store 之前做完（`parseDemoteSpecs`，#654）
            let (idx, citekey) = (ps.idx, ps.citekey)
            // #628：byCitekey 前者勝——citekey 重複或與另一筆共用 id 時會猜是哪一筆。整批拒絕（同本函式的前提不符語意）
            if unlocatableForRepointDemote.contains(citekey) {
                throw ServiceError.invalid(
                    "work「\(displaySafeInvisible(citekey, max: 200))」無法唯一定位（\(UnlocatableReason.work)）——"
                    + "整批拒絕、零寫入；先修好（#628／#641）")
            }
            guard let entry = byCitekey[citekey] else {
                throw ServiceError.notFound("work「\(displaySafeInvisible(citekey, max: 200))」")
            }
            guard idx < entry.venues.count else {
                throw ServiceError.invalid(
                    "work「\(displaySafeInvisible(citekey, max: 200))」只有 \(entry.venues.count) 個 venue 邊，"   // display-safe-exempt: Int
                    + "index \(idx) 越界")   // display-safe-exempt: idx 是 Int
            }
            guard case let .key(vkey) = entry.venues[idx] else {
                throw ServiceError.invalid(
                    "work「\(displaySafeInvisible(citekey, max: 200))」的第 \(idx) 個 venue 邊已經是 literal")   // display-safe-exempt: idx 是 Int
            }
            // #670：原 literal 要從那個 venue 的 verdict 取回、rejected 也寫進它——key 重複時取哪一筆是猜
            guard !load.venues.unlocatableVenueKeys.contains(vkey) else {
                throw ServiceError.invalid(
                    "venue「\(displaySafeInvisible(vkey, max: 200))」無法唯一定位（\(UnlocatableReason.venue)）——"
                    + "整批拒絕、零寫入；先改掉其中一筆的 key（#670）")
            }
            guard let venue = venuesByKey[vkey] else {
                throw ServiceError.notFound("venue「\(displaySafeInvisible(vkey, max: 200))」")
            }
            // **原 literal 從 confirmed verdict 取回**——走唯一解析器；≥2 個不同 literal 拒絕（D23）。
            let literal = try Self.confirmedLiteral(on: venue, for: citekey, operation: "降格")
            try Self.assertPairingHasOneEdge(entry, index: idx, venueKey: vkey, literal: literal,
                                             countLiteralEdges: false, operation: "降格")
            plan.append(Demotion(citekey: citekey, index: idx, venueKey: vkey, literal: literal))
        }

        for d in plan {
            var e = byCitekey[d.citekey]!
            e.venues[d.index] = .literal(d.literal)
            byCitekey[d.citekey] = e
        }
        let touched = Set(plan.map(\.citekey))

        // **留 rejected**：少了它，下一輪 `--apply` 會把同一個配對再提名一次，
        // 而使用者剛剛才說它是錯的（`ResolutionLedger.rejectedPairings` 讀的正是它）。
        // **同時退役那個配對的 confirmed**（D20）：它正是剛被裁定為誤的那筆，留著是 #486 的矛盾對。
        // venue 的變更先算、先過閘，entry 之後才落盤（D11，理由見 apply 那段）。
        var retired: [String] = []
        var retiredOn: Set<String> = []   // #573
        for d in plan {
            guard var v = venuesByKey[d.venueKey] else { continue }
            let gone = ResolutionLedger.supersede(ResolutionLedger.record(
                .rejected, holderKind: .work, holder: d.citekey, literal: d.literal,
                rule: ResolutionLedger.venueRule,
                statement: "resolve demote：退回 literal，此配對經裁定為誤"), in: &v.references).retired
            if !gone.isEmpty { retiredOn.insert(d.venueKey) }
            retired += gone.map { Self.describeRetired($0, on: d.venueKey) }
            venuesByKey[d.venueKey] = v
        }
        let changedVenues = Set(plan.map(\.venueKey))
        try assertRetiredVerdictsRecoverable(retiredOn.sorted().compactMap { k in load.venues.first { $0.key == k } }, count: retired.count)
        // #648：寫入集合逐筆過 writeX 在寫入當下跑的每一道（內容閘、#631 目的檔、寫出後的讀取上限），全部通過才寫
        for k in changedVenues.sorted() { try store.preflightWrite(venuesByKey[k]!) }
        for ck in touched.sorted() { try store.preflightWrite(byCitekey[ck]!) }
        for ck in touched.sorted() { try store.writeEntry(byCitekey[ck]!) }
        for k in changedVenues.sorted() { try store.writeVenue(venuesByKey[k]!) }
        try LibraryIndex(store: store).rebuild()
        return try jsonString(([
            "demoted": plan.map { "\(displaySafe($0.citekey, max: 200)):\($0.index)" },
            "entriesRewritten": touched.count,        // display-safe-exempt: Int
            "venuesRewritten": changedVenues.count,   // display-safe-exempt: Int
        ] as [String: Any]).merging(Self.retiredPayload(retired, limit: retiredLimit)) { a, _ in a })
    }

    // MARK: - Organization MCP 面（#304 parity 移轉）

    /// org 單筆建檔（addPerson 形；parent 選填、以 key 指涉——literal parent 由
    /// bootstrap 面處理，單筆面收窄為已知 parent）。
    /// 建一筆 organization。`ror` 於 #394 加入。
    ///
    /// **ROR 是純量不是清單**（與 venue 的 ISSN 不同）——一個機構只有一個 ROR ID，
    /// 而 ISSN 的多值是真的（print 與 electronic）。`zero-instance-guards` 第 9 列
    /// 裁決加這個欄位時的理由是「缺席本身在說話」：person 有 `orcid`、venue 有 `issn`，
    /// organization 什麼都沒有會讓讀者推論「機構沒有識別碼可記」，而那是假的。
    /// 那一列補了欄位，本次補上寫得進去的路。
    public func addOrganization(key: String, names: [String],
                                parentKey: String? = nil, note: String? = nil,
                                ror: String? = nil) throws -> String {
        let load = try store.load()
        guard !load.organizations.contains(where: { $0.key == key }) else {
            throw ServiceError.invalid("organization key「\(displaySafeInvisible(key, max: 200))」已存在")
        }
        if let pk = parentKey, !load.organizations.contains(where: { $0.key == pk }) {
            throw ServiceError.notFound("parent organization「\(displaySafeInvisible(pk, max: 200))」")
        }
        var org = Organization(key: key,
                               names: Timeline(names.map { TemporalValue(value: $0) }),
                               id: UUID())
        if let pk = parentKey {
            org.parents = TimelineOf([TemporalValue(value: .key(pk))])
        }
        org.note = note
        if let raw = ror, !raw.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let one = ROR(raw) else {
                throw ServiceError.invalid(
                    "ror「\(displaySafeInvisible(raw, max: 60))」不是合法的 ROR ID——拒絕整個呼叫，零寫入")
            }
            org.ror = one
        }
        try store.writeOrganization(org)
        try LibraryIndex(store: store).rebuild()
        var payload: [String: Any] = ["key": key,
                                      "names": names.map { displaySafe($0, max: 200) }]
        // display-safe-exempt: ROR.normalized 由型別保證是 ROR 語法
        if let r = org.ror { payload["ror"] = r.normalized }
        return try jsonString(payload)
    }

    /// org 消歧（OrgResolver 包裝；apply/reject 與 verdict 紀律同 venue 面）。
    /// 候選 id 格式 `<holderKey>:<literal 前 40 字>` 不穩定，故用 rowID 慣例：
    /// holder key + literal 的複合（OrgResolver 未定義 rowID——這裡以
    /// `<holderKey>::<literal>` 為 id，冒號雙分隔避開 key 內容）。
    public func resolveOrganizations(apply: [String]?, reject: [String]? = nil,
                                     undecided: [String]? = nil, restsOn: [String]? = nil,
                                     judge: [String]? = nil) throws -> String {
        // change `org-undecided-leg`（#643）：未決腿單獨呼叫；rests_on 只伴隨它（同 people／venues）
        let present = { (x: [String]?) in !(x ?? []).isEmpty }
        // #647：逐篇判定腿同樣單獨呼叫（同 resolve-people 的 judge／refute，#635）
        if present(judge) {
            guard !present(apply) && !present(reject) && !present(undecided) && !present(restsOn) else {
                throw ServiceError.invalid("judge 單獨呼叫，不得與 apply／reject／undecided／rests_on 組合——分次呼叫")
            }
            return try judgeOrganizations(judge ?? [])
        }
        if present(restsOn) && !present(undecided) {
            throw ServiceError.invalid("rests_on 只伴隨 undecided 使用（它是未決記錄查了什麼的證據，#643）")
        }
        if present(undecided) {
            guard !present(apply) && !present(reject) else {
                throw ServiceError.invalid("undecided 單獨呼叫，不得與 apply／reject 組合——分次呼叫")
            }
            return try recordUndecidedOrganizations(undecided ?? [], restsOn: restsOn ?? [])
        }
        let load = try store.load()
        let rejected = ResolutionLedger.rejectedPairings(organizations: load.organizations)
        let report = OrgResolver.resolve(people: load.people,
                                         organizations: load.organizations,
                                         rejected: rejected, entries: load.entries)
        // #378：`.work` 的 key 是 citekey，而同一筆可以有多個團體作者位——
        // 少了索引，兩個位置會共用同一個 id 而無法分別 apply。
        // 這兩行**刻意不消毒**：rowID 產的是 apply 的回程把手，呼叫端要逐字送回來，
        // 消毒會讓它對不上（且 `displaySafe` 不冪等——二次呼叫會逃脫自己的反斜線）。
        // 控制字元由 JSON 編碼處理；CLI 面的人可讀輸出走 `label(…)`，那裡有消毒。
        func rowID(_ c: OrgResolutionCandidate) -> String { Self.orgRowID(c.holder, literal: c.literal) }
        let byID = Dictionary(report.candidates.map { (rowID($0), $0) },
                              uniquingKeysWith: { first, _ in first })
        let byKey = Dictionary(load.organizations.map { ($0.key, $0) },
                               uniquingKeysWith: { a, _ in a })
        let storeFormat = (try? StoreVersion.read(root: store.root)) ?? 1
        func dedupe(_ ids: [String]) -> [String] {
            var seen = Set<String>()
            return ids.filter { seen.insert($0).inserted }
        }
        // #628：作者位（.work holder）的候選所在的 work 無法唯一定位 → 顯式 id 整批拒絕並具名（同 resolve-people，#627）
        let unlocatableCK = load.entries.unlocatableCitekeys
        // #641：以 person 為 holder 的候選（隸屬）同一個語意——apply 依序寫 people、orgs、entries、verdict，person 檔在寫入
        // 當下被 #631 拒絕時前面寫下的就留著（R2 verify 真 binary 重現）；key 重複時 `OrgResolver.apply` 以 key 對應也會猜
        let unlocatablePK = load.people.unlocatablePersonKeys
        // #670：organization 的 key 重複時，以它為 holder（上級機構）或為目標（verdict 寫進它）的候選同樣不猜
        let unlocatableOK = load.organizations.unlocatableOrganizationKeys
        /// 這個候選哪一格無法唯一定位（列表旗標、理由）；nil＝可以寫。holder 與目標 org 都會被寫
        func unlocatable(_ c: OrgResolutionCandidate) -> (flag: String, why: String)? {
            switch c.holder {   // #483：窮盡 switch
            case let .work(citekey, _):
                if unlocatableCK.contains(citekey) { return ("unlocatableCitekey", UnlocatableReason.work) }
            case let .person(k):
                if unlocatablePK.contains(k) { return ("unlocatablePersonKey", UnlocatableReason.person) }
            case let .organization(k):
                if unlocatableOK.contains(k) { return ("unlocatableOrganizationKey", UnlocatableReason.organization) }
            }
            return unlocatableOK.contains(c.orgKey) ? ("unlocatableOrganizationKey", UnlocatableReason.organization) : nil
        }
        func isUnlocatable(_ c: OrgResolutionCandidate) -> Bool { unlocatable(c) != nil }
        func refuseUnlocatable(_ c: OrgResolutionCandidate, id: String) throws {
            if let u = unlocatable(c) {
                throw ServiceError.invalid(
                    "候選 id「\(displaySafeInvisible(id, max: 200))」所在的記錄無法唯一定位（\(u.why)）——"   // display-safe-exempt: u.why 是 UnlocatableReason 的常數字面
                    + "整批拒絕、零寫入；先修好（#628／#641／#670）")
            }
        }
        if let rejectIDs = reject, !rejectIDs.isEmpty {
            guard storeFormat >= 8 else {
                throw ServiceError.invalid(
                    "resolution verdict 需要 store format ≥ 8（本 store 是 \(storeFormat)）")   // display-safe-exempt: storeFormat 是 Int
            }
            let chosen = try dedupe(rejectIDs).map { id -> OrgResolutionCandidate in
                guard let c = byID[id] else {
                    throw ServiceError.notFound("候選 id「\(displaySafeInvisible(id, max: 200))」（先不帶 apply 列出候選）")
                }
                try refuseUnlocatable(c, id: id)
                return c
            }
            var grouped: [String: Organization] = [:]
            var rejectedIDs: [String] = []
            var skippedConfirmed: [[String: String]] = []
            for c in chosen {
                guard var o = grouped[c.orgKey] ?? byKey[c.orgKey] else {
                    throw ServiceError.notFound("organization「\(displaySafeInvisible(c.orgKey, max: 200))」")
                }
                // 那個 org 已確認同一配對（正規化鍵）→ 略過並具名，不寫出矛盾對（#647 R4 verify）
                if OrgResolver.confirmedPairingsNormalized(o).contains(OrgResolver.normalizedRejection(ResolutionPairing(
                    holderKind: c.holder.verdictHolderKind, holder: c.holder.key, literal: c.literal, judgedKey: c.orgKey))) {
                    skippedConfirmed.append(["id": rowID(c),
                                             "why": "organization 已確認過這個配對（含大小寫、空白、連字號變體）——否決另一個拼法會留下矛盾對，略過"])   // display-safe-exempt: id 是回程把手（逐字）、why 是常數
                    continue
                }
                ResolutionLedger.appendIfAbsent(ResolutionLedger.record(
                    .rejected, holderKind: c.holder.verdictHolderKind,   // #483
                    holder: c.holder.key, literal: c.literal,
                    rule: ResolutionLedger.orgRule,
                    statement: "resolve reject：使用者否決此配對"), to: &o.references, allowCoexistence: storeFormat >= 19)
                grouped[c.orgKey] = o
                rejectedIDs.append(rowID(c))
            }
            // #648：寫入集合先逐筆過 writeOrganization 在寫入當下跑的每一道（含寫出後的讀取上限），全部通過才寫
            for key in grouped.keys.sorted() { try store.preflightWrite(grouped[key]!) }
            for key in grouped.keys.sorted() { try store.writeOrganization(grouped[key]!) }
            if !grouped.isEmpty { try LibraryIndex(store: store).rebuild() }
            return try jsonString(["rejected": rejectedIDs,
                                   "skippedConfirmed": skippedConfirmed,
                                   "organizationsRewritten": grouped.count] as [String: Any])   // display-safe-exempt: Int
        }
        guard let selected = apply, !selected.isEmpty else {
            // change `org-undecided-leg`（#643）：查過未決的次數以正規化配對查，holder 是被判的 org
            let checks = ResolutionLedger.undecidedChecks(holders: load.organizations.map { ($0.key, $0.references) })
            func undecidedCount(_ holder: OrgResolutionCandidate.Holder, _ literal: String, _ orgKey: String) -> Int {
                ResolutionLedger.undecidedChecks(in: checks, holderKind: holder.verdictHolderKind,
                                                 holder: holder.key, literal: literal, judgedKey: orgKey)
            }
            // undecidedTotal 與 CLI 的四態計數行、resolve-people 的同名欄位同一個定義：**候選配對**中查過未決、尚未判定的
            // 配對數（#643 R1 verify——先前是全庫所有未決狀態的配對，同一個 store 兩面報不同的數）。歧義條目裡的另給
            // ambiguityUndecidedTotal：org × 位置逐個數，同一配對出現在多個歧義條目只算一次。
            let undecidedTotal = (ResolutionLedger.counts(
                organizations: load.organizations,
                candidatePairings: report.candidates.map {
                    ResolutionPairing(holderKind: $0.holder.verdictHolderKind, holder: $0.holder.key,
                                      literal: $0.literal, judgedKey: $0.orgKey)
                })[ResolutionLedger.orgRule] ?? (0, 0, 0, 0)).undecided
            var ambiguityChecked = Set<ResolutionPairing>()
            for m in report.ambiguities {
                for k in m.orgKeys where undecidedCount(m.holder, m.literal, k) > 0 {
                    ambiguityChecked.insert(ResolutionLedger.statePairing(ResolutionPairing(
                        holderKind: m.holder.verdictHolderKind, holder: m.holder.key, literal: m.literal, judgedKey: k)))
                }
            }
            return try jsonString([
                "candidates": report.candidates.map { c -> [String: Any] in
                    var row: [String: Any] = ["id": rowID(c),
                     "holder": displaySafe(c.holder.key, max: 200),
                     "literal": displaySafe(c.literal, max: 200),
                     "orgKey": displaySafe(c.orgKey, max: 200),
                     "undecidedChecks": undecidedCount(c.holder, c.literal, c.orgKey)]   // display-safe-exempt: undecidedCount、c：undecidedCount 回傳 Int；c 的三個欄位只是查找引數，不進結果
                    if let u = unlocatable(c) { row[u.flag] = true }   // #628／#641／#670：旗標的名字說出是哪一格
                    return row
                },
                "ambiguities": report.ambiguities.map { m -> [String: Any] in
                    // 歧義有 2+ 個 org：一個整數說不出查的是哪一個，所以是 org → 次數（只列非零）
                    var perOrg: [String: Int] = [:]
                    for k in m.orgKeys {
                        let n = undecidedCount(m.holder, m.literal, k)
                        if n > 0 { perOrg[displaySafe(k, max: 200)] = n }
                    }
                    return ["id": Self.orgRowID(m.holder, literal: m.literal),   // display-safe-exempt: Self.orgRowID、m：回程把手須逐字（m.holder／m.literal 是把手的組成；同候選列的 rowID，#378）；控制字元由 JSON 編碼處理
                            "holder": displaySafe(m.holder.key, max: 200),
                            "literal": displaySafe(m.literal, max: 200),
                            "orgKeys": m.orgKeys.map { displaySafe($0, max: 200) },
                            "undecidedChecks": perOrg]
                },
                "undecidedTotal": undecidedTotal,   // display-safe-exempt: Int
                "ambiguityUndecidedTotal": ambiguityChecked.count,   // display-safe-exempt: Int
                "note": "apply 帶候選 id 歸戶；reject 帶候選 id 否決；歧義條目的 id 只用於 undecided（<id>@<orgKey>=說明），apply／reject 不收",
            ] as [String: Any])
        }
        let chosen = try dedupe(selected).map { id -> OrgResolutionCandidate in
            guard let c = byID[id] else {
                throw ServiceError.notFound("候選 id「\(displaySafeInvisible(id, max: 200))」（先不帶 apply 列出候選）")
            }
            try refuseUnlocatable(c, id: id)
            return c
        }
        let applied = OrgResolver.apply(chosen, to: load.people,
                                        organizations: load.organizations,
                                        entries: load.entries)
        // #641：只寫**真的改到的**記錄，並在第一次寫入之前驗整個寫入集合。先前每一筆 person 與 organization 都重寫——
        // store 裡任何一筆寫入時會被 #631 拒絕的 person（與這次的候選毫無關係）都會在迴圈中途撞上拒絕，前面已寫的
        // 隸屬歸戶留著、verdict 卻沒寫（R2 verify 真 binary 重現）。`OrgResolver.apply` 保序，逐位置比對即可。
        let changedPeople = zip(load.people, applied.people).compactMap { $0 != $1 ? $1 : nil }
        let changedOrgs = zip(load.organizations, applied.organizations).compactMap { $0 != $1 ? $1 : nil }
        let changedEntries = zip(load.entries, applied.entries).compactMap { $0 != $1 ? $1 : nil }   // #378：作者位歸戶
        // confirmed verdicts（#648：先算好、與上面三組一起 preflight 之後才寫——先前 person／org／entry 已落盤，
        // verdict 那一筆才在寫入當下被拒）
        var grouped: [String: Organization] = [:]
        let byKeyAfter = Dictionary((applied.organizations.isEmpty ? load.organizations : applied.organizations)
            .map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        for c in chosen {
            guard var o = grouped[c.orgKey] ?? byKeyAfter[c.orgKey] ?? byKey[c.orgKey] else { continue }
            // **窮盡 switch，不是兩路判斷**（#378）：原本是
            // `if case .person … else return .org`，而 `.work` 會被靜默算成 `.org`
            // ——verdict 的 kind 屬配對身分（person／org key 可合法同名，見
            // `ResolutionPairing` 的 doc），算錯會讓否決比對永遠對不上。
            ResolutionLedger.appendIfAbsent(ResolutionLedger.record(
                .confirmed, holderKind: c.holder.verdictHolderKind,   // #483：與 reject 路徑同一份定義
                holder: c.holder.key, literal: c.literal,
                rule: ResolutionLedger.orgRule,
                statement: "resolve apply：org name 完全命中，使用者確認"), to: &o.references, allowCoexistence: storeFormat >= 19)
            grouped[c.orgKey] = o
        }
        // 上級機構改寫過的 org 與收到 verdict 的 org 合成一份寫入集合（後者由 `byKeyAfter` 建、已含前者的改寫）
        var orgsToWrite = Dictionary(changedOrgs.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        for (k, o) in grouped { orgsToWrite[k] = o }
        // 寫入前先驗**整個寫入集合**（#641：只含真的改到的記錄；#648：`preflightWrite` 與 write* 共用同一個函式——
        // 內容閘、#631 的目的檔檢查、寫出後的讀取上限都在裡面），全部通過才寫。漏掉任何一道，都是同一種撕裂換一類拒絕
        for p in changedPeople { try store.preflightWrite(p) }
        for key in orgsToWrite.keys.sorted() { try store.preflightWrite(orgsToWrite[key]!) }
        for e in changedEntries { try store.preflightWrite(e) }
        for p in changedPeople { try store.writePerson(p) }
        for key in orgsToWrite.keys.sorted() { try store.writeOrganization(orgsToWrite[key]!) }
        for e in changedEntries { try store.writeEntry(e) }
        try LibraryIndex(store: store).rebuild()
        return try jsonString(["applied": chosen.map { rowID($0) },
                               // #641：只數真的改寫的——先前 person 報的是全庫筆數（每一筆都重寫）、organization 只數收到 verdict 的
                               // （上級機構被改寫的 holder org 也寫了卻沒算）；與 `judgeOrganizations` 的計法一致
                               "peopleRewritten": changedPeople.count,        // display-safe-exempt: Int
                               "organizationsRewritten": orgsToWrite.count] as [String: Any])   // display-safe-exempt: Int
    }

    /// CLI `--json` 與 MCP 回應共用的序列化點。序列化**之後**以 `escapingUnsafeScalars` 改寫字串字面值裡的危險 scalar（#569）：
    /// 值多半已經過 `displaySafe`（人可讀的形），而人可讀輸出刻意保留 ZWJ／ZWNJ——JSON 出口逃脫它們，`\u200C` 是 JSON 自己的
    /// 逃脫語法，解回來逐字相同，無損。其餘沒經過 `displaySafe` 的逐字值（餵回寫入面的 literal）同樣只在位元組層改寫。
    func jsonString(_ obj: Any) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys])
        return UnsafeToEmitScalar.escapingUnsafeScalars(inSerializedJSON: String(decoding: data, as: UTF8.self))
    }
}
