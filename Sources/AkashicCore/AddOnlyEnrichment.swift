import Foundation

/// **只補不存在的鍵**的補值——一份政策，所有補值面都委派到這裡（#458）。
///
/// ## 為什麼只有一份
///
/// `enrich-from-zotero`（#340）把 add-only 紀律做進了 `ZoteroEnrichment.plan`，但它只吃
/// Zotero item。#423／#455 之後 store 裡有以 DOI 為鍵的摘要存檔與其他非 Zotero 來源
/// （Crossref／OpenAlex／人工查證），要補進 work 的 `fields` 沒有任何面收得下——唯一的路
/// 是手改 YAML，而那正是 `replace-endnote-and-zotero` 第 4 條要防的安靜失敗。兩份政策就是
/// 兩條會分岔的路徑（`entity-backlink-completeness` 執行細節 2），所以欄位政策**逐字**自
/// `ZoteroEnrichment.plan` 搬入、Zotero 版降為 adapter：
///
/// - **只加原本不存在的鍵**。既有值一個都不動——人工修改過的值不得被洗掉。
/// - **`issn` 一律拒**：ISSN 識別的是期刊不是文章（spec entity-identifier 明文的 misplacement）。
/// - **`doi`／`pmid`／`isbn` 走結構化欄位**，三態解析（`IdentifierTokenizer.parse`）：全解 → 不留
///   殘留；部分解 → 值進結構化欄位**且**原字串保留在 `fields` 供人裁；不解 → 拒、不猜。
/// - **`date` 空才補；`authors` 完全為空且旗標開才補 `.literal`**（`literal-first-then-key`：
///   進庫不猜 key）。非空一律不動——已歸戶的 `.key` 更不可能被碰到。
/// - **不動 `type`／`title`／`venues`／`attachments`**。它們各自有自己的裁決路徑。
///
/// ## 定位：citekey 或 DOI，恰一個
///
/// DOI 相等是 `identity-is-judged-not-matched` 明列的識別碼例外，所以「DOI → citekey」可以由
/// 程式做（`two-kinds-of-edits`：程式編輯）。但 store 實測 37 組同題同年不同 DOI 的攣生、且一筆
/// work 可有多個 DOI（#394）——反向命中 ≥2 筆時**拒絕並具名全部命中的 citekey**（`ambiguous`），
/// 零寫入；哪一筆才對是 divergence 管線的事（#459），本型別不判定。比對走 `Entry.canonicalDOIs`
/// （`Models.swift` 的既有立場：「讀取請走 `canonicalDOIs`，不要自己比較」）。
///
/// ## 雙摘要分鍵，本型別不猜鍵名
///
/// 一篇文章有兩個摘要時：第一個用 `abstract`，第二個由呼叫端具名——知道語言用 `abstract-<lang>`、
/// 不知道用 `abstract-2`；經 `FieldKey.normalized` 落地為 `abstract_es`／`abstract_2`。這是
/// `lossless-intake`（來源給兩個就收兩個）與 add-only（既有值一個都不動）唯一同時成立的形：
/// 接在同一個鍵裡結構不可還原；只收第一個是有損。不拼接、不自動編號、不猜語言。
///
/// ## 失敗語意分兩類（#386 的形）
///
/// - **輸入語法錯 → 整批拒絕零寫入**，錯誤指名第 N 筆：兩鍵同給、兩鍵皆無、`fields` 空且無
///   `date`／`authors`、`FieldKey.normalized` 回 nil 或正規化後撞鍵、來源欄位的形狀不合（#695：與 person／venue 的
///   references 同一個 `RetrievalWriteShape`——url、retrieved、status 範圍，給了 url／retrieved／media type 卻沒給 status）。
/// - **狀態不符 → 該筆略過並具名**，其餘照常：`ambiguous`／`notFound`／`rejected`。
///
/// 沉默的只有一種：`skipped`（全部鍵已存在）——它在報告裡有分類，不是靜默。
///
/// ## 誠實邊界
///
/// **#517 起 `sourceDigest` 寫得進 store**——第 15 條邊的值域擴到 `fields.<鍵>`（見
/// `ProvenanceReference.workFieldPrefix`），每個補進去的欄位一筆 `retrieval` reference，
/// 與被補的值**同一次寫入**。
///
/// 仍然只回顯的一種：**只給 digest、沒給 `sourceURL`／`sourceRetrieved`**。一次取得的 url
/// 與日期沒有別的地方記（`sources/index.jsonl` 記 origin／retrieved／media-type，**不記 url**），
/// 所以 digest 單獨湊不出一筆誠實的 retrieval。那時理由具名進 `Outcome.provenanceSkipped`
/// ——不靜默。
///
/// ## `date` 與 `authors` 的來源（#655，使用者 2026-09-28 裁決）
///
/// #517 只替 `fields` 的鍵與三個識別碼寫 reference，補進去的 `date`／`authors` 沒有——store 記得值、
/// 不記得它出自哪裡。兩者的處置**相反**，理由各自獨立：
///
/// - **`date` 寫**：第 15 條邊開新的一格 `date`（`ProvenanceReference.workDateField`，不借 `fields.date`——
///   那是 `fields["date"]`，另一個格子）。語意逐條比照 `fields.<鍵>`：不收 value、`date` 在場＝值出自
///   這份來源。這一格是 store format 20 的 vocabulary，所以 `plan` 收一個 `dateReference`：呼叫端讀過
///   marker 之後告訴它寫不寫得進去；寫不進去時**值照補、reference 不寫**，理由進 `Outcome.provenanceOmitted`。
/// - **`authors` 不寫**：`field: authors` 那一格已經有主人——作者位記錄（拆分 `拆為 …`／移除 `移除：…`，
///   #450／#457）。那一格的 value 是**已退役**的 literal、kind 必須是 judgement；補進去的作者是**在場**的值、
///   來源是一次取得（retrieval）。同一個欄位名承載兩種相反的語意，讀它的每個地方（附著驗證、
///   `staleSplitRecords`、`contradictedRemovalRecords`、un-split）都得先猜是哪一種——那正是
///   `workFieldPrefix` 用前綴消掉的那種歧義。另開一格（例如 `authors.<n>`）要替「作者位的來源」設計形狀，
///   而作者位會被拆、被移除、被升格，索引不穩——不在本輪。理由進 `Outcome.provenanceOmitted["authors"]`
///   （`authorsProvenanceOmittedReason`）。
public enum AddOnlyEnrichment {

    /// `authors` 為什麼不寫來源 reference（#655）。**報告面逐字用這一句**——兩面同一個 payload。
    public static let authorsProvenanceOmittedReason =
        "作者不寫來源 reference：field: authors 已是作者位記錄（拆分／移除）的格子——那裡的 value 是已退役的 literal、"
        + "kind 必須是 judgement，而補進去的作者是在場的值、來源是一次取得（#655）"

    /// 目標 store 收不收得下 `date` 的來源 reference（#655）。
    ///
    /// `plan` 是純函式、不讀 store；而 `date` 那一格是 store format 20 的 vocabulary（format-19 binary 讀到會整檔
    /// quarantine）。所以呼叫端先讀 marker，再把結論傳進來——core 不知道 format 的數字，只收「寫得進去」或
    /// 「寫不進去，理由是這句」。
    ///
    /// **預設 `.writable` 是本 binary 的能力**，不是對目標 store 的猜測：漏傳的呼叫端寫進舊 store 時，寫入閘
    /// （`LibraryStore.assertEntryWritable`）會具名擋下那一筆（writeFailed），不會安靜地造出舊 binary 讀不了的檔。
    /// 提案帶得了來源欄位的 production 呼叫端（`AkashicService.enrich`）一律顯式傳入；Zotero adapter 的提案
    /// 沒有來源欄位、產生不了任何 reference，這個參數對它不起作用。
    ///
    /// **同一個型別管兩格**（#668）：`fields.<鍵>` 那一格是 store format 17 的 vocabulary，形狀與 `date` 相同——
    /// 呼叫端讀過 marker 再告訴 `plan` 寫不寫得進去。原名 `DateReferenceCell`，#668 起兩格共用，改名 `ReferenceCell`。
    public enum ReferenceCell: Equatable {
        case writable
        /// 值照補、reference 不寫；`reason` 原樣進 `Outcome.provenanceOmitted`（鍵是那一格的 field 名：
        /// `date`，或每一個補進去的 `fields.<鍵>`）。
        case unavailable(reason: String)
    }

    /// 單一字串的上限，**以 UTF-8 位元組計**（#519 Expected 2 裁決）。
    ///
    /// **語意是拒絕，不是截斷。** 超限時 `validate` 拋 `invalidProposal`，而 `plan` 在做任何
    /// 規劃之前先把全部提案 `map(validate)`，所以結果是**整批零寫入 ＋ 一條具名的訊息**。
    /// 截斷會讓一個**不是來源給的**值進 store，而且不出聲——`lossless-intake` 執行細節 3
    /// 說「靜默是最糟的形式」，那條規則的封閉列舉已在同一輪為此顯式加了第三類。
    ///
    /// **值的兩個錨點，都是量出來的**（2026-09-08，`~/.akashic`，以 PyYAML 解析、**含折行**
    /// 的長 value——用行為單位的 grep 會漏掉它們，本 repo 記過那個坑）：
    ///
    /// - **下界**：1,517 筆 abstract，最長 **4,220 bytes**、p99 2,185、中位 1,137。
    ///   65,536 是實測最長值的 **15.5 倍**，不會誤傷任何真實資料。
    /// - **上界**：`AliasEventBudget.maxBytes`（**輸入檔**的既有位元組預算，8 MiB）的 1/128
    ///   ——但那是**未跳脫**的比值。YAML 序列化會放大 value，實測（2026-09-08，真的走
    ///   `create-entry` 寫檔再量檔案大小）：ASCII／反斜線／引號／CJK／換行皆 **1.00×**，
    ///   `\t` **2.00×**，控制字元（`\x01`／`\x7f` → `\xNN` 跳脫）**4.00×**。所以一個
    ///   65,536 bytes 的 value 落到磁碟上最壞約 262 KB ＝ 輸入預算的 **1/32**。
    ///   結論不變（單一欄位不會主導整筆記錄的預算），但那個數字是 1/32 不是 1/128。
    ///
    /// **單位是位元組不是字元**：#519 的裁決文字寫「64 KiB（65,536 字元）」，那是單位混用
    /// ——錨點是位元組預算，而 CJK 摘要下兩者差三倍。同一段裁決引的 p99／中位（2,185／1,136）
    /// 逐一吻合位元組量測，可見它本來量的就是位元組；只有 max 那個數字（3,884）與重量結果
    /// （4,220）對不上，以重量為準。
    public static let maxValueBytes = 65_536

    /// `enrich` 的來源欄位怎麼稱呼一筆擷取型記錄與它的三個鍵（`RetrievalWriteShape.Names`，#695）。蛇形別名（`source_url` 等）解碼後
    /// 落到同一個欄位，訊息用駝峰名。離線來源沒有 HTTP 狀態、url 也不是 http／https：只給 `sourceDigest`（回顯、不寫 reference，#517）。
    static let sourceRetrievalNames = RetrievalWriteShape.Names(
        record: "來源欄位", url: "sourceURL", retrieved: "sourceRetrieved", status: "sourceStatus", mediaType: "sourceMediaType",
        offlineRemedy: "離線來源（本機檔案、掃描檔）不給 sourceURL／sourceRetrieved／sourceMediaType／sourceStatus，只給 sourceDigest（回顯、不寫 reference）")

    // MARK: - 輸入

    /// 一筆補值提案。`citekey` 與 `doi` **恰給一個**。
    public struct Proposal: Equatable, Codable {
        public var citekey: String?
        public var doi: String?
        /// 要補的 biblatex 欄位（原始鍵名；落地前經 `FieldKey.normalized`）。
        /// 識別碼鍵 `doi`／`pmid`／`isbn` 走結構化欄位；`issn` 一律拒。
        public var fields: [String: String]
        public var date: String?
        /// literal 作者名（只在 entry 的 `authors` 完全為空且 `includeAbsentAuthors` 時補）。
        public var authors: [String]
        /// 來源存檔的 digest（`sha256:…`）。**#517 起：與 `sourceURL`／`sourceRetrieved`
        /// 三者齊備時寫進 store**（每個補進去的欄位一筆 `retrieval` reference）；只給 digest
        /// 仍只回顯，理由具名在報告的 `provenanceSkipped`。
        public var sourceDigest: String?
        /// 那次取得的 URL。**沒有別的地方記它**——`sources/index.jsonl` 記 origin／retrieved／
        /// media-type，不記 url，所以 reference 必須自己帶。只收 http／https、不含帳密（#695，`RetrievalWriteShape`）。
        public var sourceURL: String?
        /// 取得日期或時刻，ISO 8601（`YYYY-MM-DD`，或再接時間與時區；#695 起寫入面驗形狀）。
        public var sourceRetrieved: String?
        public var sourceMediaType: String?
        /// HTTP 狀態碼（100–599）。「死」本身也是內容（D3），所以它要記得下來。**不預設 200**（#542 R2）；給了 url／retrieved／
        /// media type 就必填，沒給整批拒絕（#695——先前省略 status 是「不寫 reference」的出口，現在那個出口是只給 digest）。
        public var sourceStatus: Int?

        public init(citekey: String? = nil, doi: String? = nil, fields: [String: String] = [:],
                    date: String? = nil, authors: [String] = [], sourceDigest: String? = nil,
                    sourceURL: String? = nil, sourceRetrieved: String? = nil,
                    sourceMediaType: String? = nil, sourceStatus: Int? = nil) {
            self.citekey = citekey; self.doi = doi; self.fields = fields
            self.date = date; self.authors = authors; self.sourceDigest = sourceDigest
            self.sourceURL = sourceURL; self.sourceRetrieved = sourceRetrieved
            self.sourceMediaType = sourceMediaType; self.sourceStatus = sourceStatus
        }

        /// 四欄（digest／URL／retrieved／status）齊備時的 `retrieval` kind；否則 nil（呼叫端具名回報，不靜默）。
        ///
        /// **status 不補預設值**（#542 R2 verify DA）：先前是 `sourceStatus ?? 200`，一份離線掃描檔（`file:///…`）
        /// 因此被記成 HTTP 200——store 斷言了一個來源沒說過的事實。store 格式本來就把 status 列為 retrieval 的必要欄位。
        public var retrievalKind: ProvenanceReference.Kind? {
            guard let d = sourceDigest, let u = sourceURL, let r = sourceRetrieved, let s = sourceStatus,
                  !d.isEmpty, !u.isEmpty, !r.isEmpty else { return nil }
            // 空的 media type 視同沒給（#695 R2 verify 第 8 列：先前原樣寫進 reference，store 裡是 `media-type: ''`）
            return .retrieval(url: u, retrieved: r, status: s,
                              mediaType: (sourceMediaType ?? "").isEmpty ? nil : sourceMediaType, content: d)
        }

        /// 給了任何一個來源欄位、卻湊不成 reference 時缺的那些（空陣列＝要嘛齊了、要嘛一個都沒給）。
        public var missingSourceFields: [String] {
            let given = [sourceDigest, sourceURL, sourceRetrieved, sourceMediaType].contains { !($0 ?? "").isEmpty }
                || sourceStatus != nil
            guard given, retrievalKind == nil else { return [] }
            var missing: [String] = []
            if (sourceDigest ?? "").isEmpty { missing.append("sourceDigest") }
            if (sourceURL ?? "").isEmpty { missing.append("sourceURL") }
            if (sourceRetrieved ?? "").isEmpty { missing.append("sourceRetrieved") }
            if sourceStatus == nil { missing.append("sourceStatus") }
            return missing
        }

        /// JSON 形：`{ "citekey" | "doi", "fields": {…}, "date", "authors": […], "sourceDigest", "sourceURL",
        /// "sourceRetrieved", "sourceMediaType", "sourceStatus" }`。來源鍵也收蛇形（`source_digest` 等）——CLI 的提案檔用得到；
        /// MCP 的 item schema 宣告 `additionalProperties: false` 只列駝峰形，照 schema 的 client 送駝峰形即可。**未知的頂層鍵拒絕**——
        /// 把 `abstract` 寫在頂層而不是 `fields` 裡是最容易犯的錯，靜默略過會讓那筆看起來
        /// 「補了」而其實什麼都沒補。
        private struct AnyKey: CodingKey {
            var stringValue: String; var intValue: Int? { nil }
            init?(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { nil }
        }
        private static let knownKeys: Set<String> = [
            "citekey", "doi", "fields", "date", "authors", "sourceDigest", "source_digest",
            "sourceURL", "source_url", "sourceRetrieved", "source_retrieved",
            "sourceMediaType", "source_media_type", "sourceStatus", "source_status",
        ]

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: AnyKey.self)
            let unknown = c.allKeys.map(\.stringValue).filter { !Self.knownKeys.contains($0) }.sorted()
            guard unknown.isEmpty else {
                throw DecodingError.dataCorrupted(.init(
                    codingPath: c.codingPath,
                    debugDescription: "未知的鍵 \(unknown.map { "「\($0)」" }.joined(separator: "、"))"
                        + "——要補的欄位要放在 fields 裡；可用的頂層鍵：citekey、doi、fields、date、authors、"
                        + "sourceDigest、sourceURL、sourceRetrieved、sourceMediaType、sourceStatus（後五個也收蛇形）"))
            }
            func key(_ s: String) -> AnyKey { AnyKey(stringValue: s)! }
            citekey = try c.decodeIfPresent(String.self, forKey: key("citekey"))
            doi = try c.decodeIfPresent(String.self, forKey: key("doi"))
            fields = try c.decodeIfPresent([String: String].self, forKey: key("fields")) ?? [:]
            date = try c.decodeIfPresent(String.self, forKey: key("date"))
            authors = try c.decodeIfPresent([String].self, forKey: key("authors")) ?? []
            sourceDigest = try c.decodeIfPresent(String.self, forKey: key("sourceDigest"))
                ?? c.decodeIfPresent(String.self, forKey: key("source_digest"))
            sourceURL = try c.decodeIfPresent(String.self, forKey: key("sourceURL"))
                ?? c.decodeIfPresent(String.self, forKey: key("source_url"))
            sourceRetrieved = try c.decodeIfPresent(String.self, forKey: key("sourceRetrieved"))
                ?? c.decodeIfPresent(String.self, forKey: key("source_retrieved"))
            sourceMediaType = try c.decodeIfPresent(String.self, forKey: key("sourceMediaType"))
                ?? c.decodeIfPresent(String.self, forKey: key("source_media_type"))
            sourceStatus = try c.decodeIfPresent(Int.self, forKey: key("sourceStatus"))
                ?? c.decodeIfPresent(Int.self, forKey: key("source_status"))
        }

        private enum CodingKeys: String, CodingKey {
            case citekey, doi, fields, date, authors, sourceDigest
            case sourceURL, sourceRetrieved, sourceMediaType, sourceStatus
        }
        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encodeIfPresent(citekey, forKey: .citekey)
            try c.encodeIfPresent(doi, forKey: .doi)
            try c.encode(fields, forKey: .fields)
            try c.encodeIfPresent(date, forKey: .date)
            try c.encode(authors, forKey: .authors)
            try c.encodeIfPresent(sourceDigest, forKey: .sourceDigest)
            try c.encodeIfPresent(sourceURL, forKey: .sourceURL)
            try c.encodeIfPresent(sourceRetrieved, forKey: .sourceRetrieved)
            try c.encodeIfPresent(sourceMediaType, forKey: .sourceMediaType)
            try c.encodeIfPresent(sourceStatus, forKey: .sourceStatus)
        }
    }

    /// 輸入語法錯——**整批拒絕、零寫入**，指名第 N 筆（1 起算，給人讀）。
    public enum InputError: Error, LocalizedError, Equatable, CustomStringConvertible {
        case invalidProposal(index: Int, reason: String)
        /// 提案 JSON 本身解不開（形狀錯、頂層未知鍵、型別不符）。
        case malformedJSON(String)
        public var errorDescription: String? { description }
        /// 字串內插（`"\(error)"`）也要拿到人讀得懂的那句，不是 enum 的預設印法。
        ///
        /// **消毒在消費端**：`reason`／`why` 含呼叫端給的欄位名（未信任字串），而本型別住 Core、
        /// 不是輸出面——三個消費端（`AkashicService.enrich`、`EnrichCmd`、MCP handler）各自在
        /// throw 站點 `displaySafe(e.description)`。在這裡先消毒會讓那三處二次消毒
        /// （`displaySafe` 不冪等——它跳脫反斜線自身）。
        public var description: String {
            switch self {
            case .invalidProposal(let i, let reason):
                return "第 \(i) 筆：\(reason)——整批拒絕，零寫入"   // display-safe-exempt: i 是 Int；reason 由消費端（service／CLI／MCP）在 throw 站點消毒，見上方註解
            case .malformedJSON(let why):
                return "提案 JSON 解析失敗：\(why)——整批拒絕，零寫入"   // display-safe-exempt: why 由消費端在 throw 站點消毒，見上方註解
            }
        }
    }

    /// 兩面共用的 JSON 解析（CLI `--from` 讀檔、MCP `proposals` 陣列）——**一個解析器、一種錯誤訊息**，
    /// 兩面對「什麼是合法的提案」不會分岔。`DecodingError` 的預設 `localizedDescription` 是
    /// 「The data couldn't be read」，對呼叫端等於沒說；`Proposal.init(from:)` 把理由放在 `debugDescription`。
    public static func decodeProposals(from data: Data) throws -> [Proposal] {
        do {
            return try JSONDecoder().decode([Proposal].self, from: data)
        } catch let e as DecodingError {
            let why: String
            switch e {
            case .dataCorrupted(let ctx): why = ctx.debugDescription
            case .keyNotFound(let k, let ctx): why = "缺鍵「\(k.stringValue)」：\(ctx.debugDescription)"
            case .typeMismatch(_, let ctx): why = "型別不符：\(ctx.debugDescription)"
            case .valueNotFound(_, let ctx): why = "值缺席：\(ctx.debugDescription)"
            @unknown default: why = String(describing: e)   // display-safe-exempt: DecodingError 的未知 case；why 進 InputError.malformedJSON，MCP／CLI 的錯誤出口對它逃一次（R29 D81）
            }
            throw InputError.malformedJSON(why)
        }
    }

    // MARK: - 輸出

    /// 逐筆的封閉分類。**每一筆提案恰落一類。**
    public enum Category: String, Equatable, CaseIterable {
        /// 有東西可補（可能同時帶 `refused`／`partial`）。
        case added
        /// 找到了記錄，但提案的每個鍵都已存在（或只有旗標未開的 authors）。
        case skipped
        /// DOI 反向命中 ≥2 筆——`matches` 列全部 citekey，零寫入。
        case ambiguous
        /// citekey 不在 store／DOI 沒有記錄帶／DOI 不是合法形狀。
        case notFound
        /// 提案只含被拒絕的東西（`issn`、解析不出的識別碼），沒有任何可補值。
        case rejected
    }

    /// 一個會補進去的東西——給報告用（`valueSummary` 是原值，呈現面自己 `displaySafe`）。
    public struct Addition: Equatable {
        public enum Kind: String, Equatable, CaseIterable {
            /// `fields` 的一個鍵。
            case field
            /// `doi`／`pmid`／`isbn` 走結構化欄位。
            case identifier
            case date
            case authors
        }
        public let key: String
        public let valueSummary: String
        public let kind: Kind
        public init(key: String, valueSummary: String, kind: Kind) {
            self.key = key; self.valueSummary = valueSummary; self.kind = kind
        }
    }

    /// 一筆記錄的**寫入計畫**——`applied(_:to:)` 消費的東西。與 `ZoteroEnrichment.Addition`
    /// 的欄位一一對應（那個型別現在是這個的 adapter 形）。
    public struct Outcome: Equatable {
        /// 只含**原本不存在**的鍵（含部分解析識別碼的殘留原字串）。
        public var addedFields: [String: String]
        public var addedDate: String?
        /// 一律 `.literal`；空陣列＝沒有補。
        public var addedAuthors: [Author]
        public var addedDOIs: [DOI]
        public var addedPMIDs: [PMID]
        public var addedISBNs: [ISBN]
        /// 給了識別碼但**刻意不採用**的理由（逐條具名）。`lossless-intake` 執行細節 3：丟棄必須可見。
        public var refused: [String]
        /// **部分成功**：一部分 token 解得出並已採用，其餘形狀不認得（#394 verify R9）。
        /// 刻意不併進 `refused`——那個欄位的契約是「刻意不採用」，而部分成功既不是刻意也不是不採用。
        public var partial: [String]
        /// #517：每個補進去的欄位一筆 `retrieval` reference（`fields.<鍵>`／識別碼帶 value；#655 起加 `date`，
        /// 目標 store 收得下時）。`authors` 永遠沒有，理由在 `provenanceOmitted`。
        /// 三欄來源不齊時是空的，理由進 `provenanceSkipped`——不靜默。
        public var addedReferences: [ProvenanceReference]
        /// 有 digest 卻寫不成 reference 的理由（`lossless-intake` 執行細節 3：丟棄必須可見）。
        public var provenanceSkipped: String?
        /// **來源齊備、值也補進去了，卻刻意不寫 reference 的欄位 → 理由**（#655）。封閉三類鍵：
        /// `authors`（一律——那一格是作者位記錄的，`authorsProvenanceOmittedReason`）、`date`（目標 store 低於
        /// format 20 時）、每一個補進去的 `fields.<鍵>`（目標 store 低於 format 17 時，#668）——後兩類的理由由
        /// 呼叫端經 `ReferenceCell.unavailable` 給。與 `provenanceSkipped` 不重疊：那個是
        /// 「來源欄位不齊、整筆都不寫」，這個只在來源齊備時才有。
        public var provenanceOmitted: [String: String]

        public init(addedFields: [String: String] = [:], addedDate: String? = nil,
                    addedAuthors: [Author] = [], addedDOIs: [DOI] = [], addedPMIDs: [PMID] = [],
                    addedISBNs: [ISBN] = [], refused: [String] = [], partial: [String] = [],
                    addedReferences: [ProvenanceReference] = [], provenanceSkipped: String? = nil,
                    provenanceOmitted: [String: String] = [:]) {
            self.addedFields = addedFields; self.addedDate = addedDate; self.addedAuthors = addedAuthors
            self.addedDOIs = addedDOIs; self.addedPMIDs = addedPMIDs; self.addedISBNs = addedISBNs
            self.refused = refused; self.partial = partial
            self.addedReferences = addedReferences; self.provenanceSkipped = provenanceSkipped
            self.provenanceOmitted = provenanceOmitted
        }

        public var nothingToAdd: Bool {
            addedFields.isEmpty && addedDate == nil && addedAuthors.isEmpty
                && addedDOIs.isEmpty && addedPMIDs.isEmpty && addedISBNs.isEmpty
        }
    }

    public struct Item: Equatable {
        /// 提案在輸入陣列裡的位置（0 起算）。
        public let proposalIndex: Int
        /// 定位到的 citekey；`ambiguous`／`notFound` 時為 nil。
        public let citekey: String?
        public let category: Category
        public let outcome: Outcome
        public let additions: [Addition]
        /// 提案給了、而記錄已經有值的鍵（含 `doi`／`pmid`／`isbn`／`date`／`authors`）。
        public let alreadyPresent: [String]
        public let reason: String?
        /// `ambiguous` 時全部命中的 citekey（排序）；其餘為空。
        public let matches: [String]
        /// 逐筆回顯 `Proposal.sourceDigest`。digest **單獨**不進 store；四個來源欄位齊備時它成為 retrieval reference
        /// 的 `content`（`retrievalKind`，#517），那時進 store 的是 reference，不是這個回顯欄位。reference 不寫時回顯的是驗過的那個值
        /// （trim 之後；只有空白的是 nil，#695 R4），寫的時候是原值（原值本來就要過形狀檢查才寫得進去）。
        public let sourceDigest: String?
    }

    public struct Result: Equatable {
        public var items: [Item]
        public init(items: [Item] = []) { self.items = items }
    }

    // MARK: - plan

    /// 算出補值計畫。**純函式、不寫檔**——套用由呼叫端做，dry-run 與 apply 讀的是同一份計畫。
    ///
    /// 同一批裡多筆提案指向同一筆記錄時**依序**計算：後面的提案看得到前面那筆會補的鍵
    /// （否則兩筆都報「added」而 apply 只寫得進一筆的內容）。
    ///
    /// `dateReference`／`fieldsReference`：目標 store 收不收得下 `date`（#655）與 `fields.<鍵>`（#668）的來源 reference
    /// （見 `ReferenceCell`）。
    public static func plan(entries: [Entry], proposals: [Proposal],
                            includeAbsentAuthors: Bool = false,
                            dateReference: ReferenceCell = .writable,
                            fieldsReference: ReferenceCell = .writable) throws -> Result {
        // 1. 整批驗證，零寫入——任一筆語法錯就不產生任何 item。
        let validated = try proposals.enumerated().map { try validate($1, index: $0 + 1) }

        // 完整的 load，**不經 citekey 去重**（#709 b36 verify MEDIUM 2、5）：先前是 `working[e.citekey] = e` 的字典、同 citekey 後者勝，
        // 而 load 先讀 entities/ 再讀 legacy——同 citekey 的 legacy 拷貝把 entities/ 那份擠掉。後果兩個：DOI 命中只剩拷貝，歧義理由說 entities/
        // 那份「不帶這個 DOI」、叫人刪拷貝「再跑」（刪了仍與真孿生歧義，#459 的指路不見）；entities/ 帶 DOI 而拷貝沒有時說「沒有記錄帶 DOI」，
        // 同一個 store 的 `create-entry --dry-run` 卻說「DOI 已在」。陣列保留每一筆；後面的提案看得到前面補的鍵，靠的是就地更新那一筆的位置。
        var working = entries
        var positions: [String: [Int]] = [:]
        // #888：只有這批確實按 DOI 定位時才建表。以陣列位置為單位，
        // 不把共用 citekey 的兩筆記錄或同一篇上的重複識別碼混為一談。
        let byDOI = validated.contains { $0.raw.doi != nil }
        var doiPositions: [String: Set<Int>] = [:]
        for (i, e) in entries.enumerated() {
            positions[e.citekey, default: []].append(i)
            if byDOI {
                for doi in e.canonicalDOIs { doiPositions[doi.normalized, default: []].insert(i) }
            }
        }
        // #628：citekey 在 store 裡不只一筆、或與另一筆共用 id——寫入以 citekey／id 定位，補值會落到猜的那一筆；#641 起也含檔案寫入時會被拒的
        let unlocatable = entries.unlocatableCitekeys

        var result = Result()
        for (i, p) in validated.enumerated() {
            let digest = p.raw.sourceDigest
            // 2. 定位
            let citekey: String
            if let ck = p.citekey {
                guard positions[ck] != nil else {
                    result.items.append(Item(proposalIndex: i, citekey: nil, category: .notFound,
                                             outcome: Outcome(), additions: [], alreadyPresent: [],
                                             reason: "citekey 不在 store 裡：「\(echo(ck))」",
                                             matches: [], sourceDigest: digest))
                    continue
                }
                citekey = ck
            } else {
                let rawDOI = p.doi ?? ""
                guard let target = DOI(rawDOI) else {
                    result.items.append(Item(proposalIndex: i, citekey: nil, category: .notFound,
                                             outcome: Outcome(), additions: [], alreadyPresent: [],
                                             reason: "不是合法的 DOI 形狀（\(DOI.shapeDescription)）：「\(echo(rawDOI))」",
                                             matches: [], sourceDigest: digest))
                    continue
                }
                let hits = (doiPositions[target.normalized] ?? []).sorted().map { working[$0] }
                // 同一個 citekey 的兩筆（同一筆記錄的 legacy 拷貝與 entities/ 那份）在 `matches` 只列一次；歧義與否看筆數
                let matches = Set(hits.map(\.citekey)).sorted()
                if hits.isEmpty {
                    result.items.append(Item(proposalIndex: i, citekey: nil, category: .notFound,
                                             outcome: Outcome(), additions: [], alreadyPresent: [],
                                             reason: "沒有記錄帶 DOI「\(echo(target.normalized))」",
                                             matches: [], sourceDigest: digest))
                    continue
                }
                if hits.count >= 2 {
                    result.items.append(Item(proposalIndex: i, citekey: nil, category: .ambiguous,
                                             outcome: Outcome(), additions: [], alreadyPresent: [],
                                             reason: ambiguousDOIReason(target, hits: hits, entries: working, unlocatable: unlocatable),
                                             matches: matches, sourceDigest: digest))
                    continue
                }
                citekey = matches[0]
            }
            // #628：定位到了，但那個 citekey 對不到唯一一筆——與 DOI 命中 ≥2 筆同一個類別（不判定哪一筆才對），
            // 理由分開說，該筆零寫入、其餘照補
            if unlocatable.contains(citekey) {
                result.items.append(Item(proposalIndex: i, citekey: nil, category: .ambiguous,
                                         outcome: Outcome(), additions: [], alreadyPresent: [],
                                         reason: "citekey 無法唯一定位（\(UnlocatableReason.work)）——零寫入；先修好（#628／#641）：「\(echo(citekey))」",
                                         matches: [citekey], sourceDigest: digest))
                continue
            }
            // 3. 政策（逐字自 ZoteroEnrichment.plan）。不在 `unlocatable` 的 citekey 恰好一筆（`unlocatableCitekeys` 含重複的 citekey）
            let position = positions[citekey]![0]
            let entry = working[position]
            let (outcome, alreadyPresent, note) = policy(entry: entry, proposal: p,
                                                         includeAbsentAuthors: includeAbsentAuthors,
                                                         dateReference: dateReference,
                                                         fieldsReference: fieldsReference)
            let category: Category
            if outcome.nothingToAdd {
                category = outcome.refused.isEmpty ? .skipped : .rejected
            } else {
                category = .added
                let updated = applied(outcome, to: entry)
                if byDOI, !outcome.addedDOIs.isEmpty {
                    // 結構化識別碼優先於殘留欄位。先撤銷原先的對應，再登記本筆的新值。
                    for doi in entry.canonicalDOIs { doiPositions[doi.normalized]?.remove(position) }
                    for doi in updated.canonicalDOIs { doiPositions[doi.normalized, default: []].insert(position) }
                }
                working[position] = updated
            }
            result.items.append(Item(proposalIndex: i, citekey: citekey, category: category,
                                     outcome: outcome, additions: additions(of: outcome),
                                     alreadyPresent: alreadyPresent, reason: note,
                                     matches: [], sourceDigest: digest))
        }
        return result
    }

    /// DOI 命中兩筆以上的理由（零寫入）。定位仍看完整的 load（寫入面）；只有理由分開說（#709）。`hits` 是**完整的**命中——不經 citekey 去重
    /// （`plan` 的 `working` 是陣列），所以同 citekey 的 legacy 拷貝與 entities/ 那份都在裡面（b36 verify MEDIUM 2、5）。`entries` 是同一份完整的 load
    /// （`plan` 的 `working`），用來找命中以外、與命中同 id 的拷貝。
    ///
    /// **哪一筆是 legacy 拷貝，只問 load 的標記**（`fileSituation.shadowedLegacyFile`，判準只有一份，在
    /// `LibraryStore.markLegacyCopiesShadowedByEntities`）——不以 id 相等自己推。#709 第四次 verify：先前以 `Dictionary(grouping:by: \.id)`
    /// 當代理，兩個 legacy 檔共用 UUID、entities/ 沒有那個 id 時（手動複製一個檔忘了換 id——validate 判成兩筆不同記錄的 error）照樣說
    /// 「是同一筆記錄的 entities/ 與 legacy 拷貝，不是兩篇作品：刪掉 legacy 那份」，可能把人導去刪掉一篇真的作品。
    ///
    /// **叫人刪的拷貝與判準算在同一個集合上**（b42 verify MEDIUM 0、LOW 4）：要刪的是命中裡的拷貝，**加上** store 裡與命中任一筆同 id、卻不帶這個
    /// DOI 的拷貝——後者 validate 的「UUID 被 N 筆 entry 共用」那一則同樣列出，不刪它，孿生照舊與它共用 id。這個集合交給
    /// `unlocatableCitekeys(afterDeletingCopiesAt:)` 算「刪掉之後還能不能唯一定位」，明細逐份列出同一個集合。先前判準在**全部**拷貝都刪掉的集合上算、
    /// 處置只叫人刪命中裡的那幾份：E:x:A（帶 DOI）、legacy x:A（帶）、legacy y:A（不帶）時理由以「，再跑」收尾，照做之後 y 仍與 x 共用 id A，
    /// 重跑被「無法唯一定位……先修好」擋下。同 citekey 而 id 不同的拷貝（另一筆記錄改名留下的）不在集合裡——它不是這幾筆記錄的拷貝，
    /// 它讓 citekey 重複，那一筆照第 1 類說先修好；validate 的「citekey 重複」那則會指出它是 legacy 拷貝。
    ///
    /// 四種情形分開說，**先修好的在前**：
    ///
    /// 1. 命中裡無法唯一定位的 citekey（`unlocatable`＝`plan` 的 `unlocatableCitekeys`，與只命中一筆時的那一支同一個集合、同一句
    ///    `UnlocatableReason.work`）：先修好（#628／#641）。b38 verify MEDIUM（logic、regression、devil's advocate）：同 citekey 而 id 不同、
    ///    兩筆都帶這個 DOI 的重複記錄（validate 的 error「citekey 重複」，不是 load 認得的拷貝）在 b37 改成看筆數之後落進 #459 的孿生指路，
    ///    而 `record-divergence` 對同一個 citekey 的兩個候選拒絕——訊息叫人做的事，程式隨即拒絕。
    ///
    ///    拷貝那一句與共用 id 的那一組另有自己的一句，不在這裡重說，但各有一個例外：
    ///    - 拷貝：只限**刪掉上面那個集合之後就能唯一定位**的 citekey。b40 verify MEDIUM 0（Codex）、LOW 4（logic）：同一個 citekey 另有一筆
    ///      **不帶這個 DOI**、id 不同的記錄時，刪掉拷貝之後 citekey 仍重複。命中的重複（b38 的 `duplicatedInRecords`）是這個判準的特例。
    ///    - 共用 id：除非那個 citekey 在命中裡另有一筆 id 不同的記錄（兩個 legacy 檔共用 id、其中一個的 citekey 又與 entities/ 的另一筆相同）。
    /// 2. 同 id 而沒有被標成拷貝的：UUID 重複是 error、指向 validate，**不**下「是不是同一篇」的結論。
    /// 3. 拿掉拷貝之後仍有兩個以上的 citekey：不判定哪一筆才對（#459）——拷貝加真孿生並存時，刪掉拷貝之後仍歧義，指路不能丟、也不說「再跑」。
    ///    看 citekey 的個數、不看筆數：同一個 citekey 的兩筆不是孿生管線收得下的候選（第 1 類）。
    ///
    ///    **為什麼排在前兩類之後**：前兩類說的是寫入之前要先修好的東西，而它們擋住寫入的方式不同（b40 verify LOW 5、INFO 12：先前這裡寫「前兩類都是
    ///    validate 的跨記錄 error，合併在修好之前也會被 `assertNoCrossRecordErrors` 擋」，對第 1 類裡的第 3 類不成立）——
    ///    - citekey 重複與 UUID 重複是跨記錄 **error**：`resolve-divergence` 先跑 `assertNoCrossRecordErrors`，修好之前合併做不了。
    ///    - 第 3 類（只有一份、load 判定寫入時會被拒的 legacy 殘留，例如不受 git 追蹤的單檔）在 validate 只是 **warning**、不經那道檢查；擋它的是
    ///      寫入當下的 #631 前置——load 用的就是同一組判斷，那筆記錄的檔寫不進去，以它為對象的寫入（合併改寫它、enrich 補它）都會被拒。
    ///    所以先修好的排在前面，與第 3 類是 error 還是 warning 無關。bootstrap 的 `--apply` 今天對第 3 類照樣拒絕（`LibraryLoad.planBlockers`）；
    ///    維持這樣、還是只在計數真的加倍時才拒，是 #709 `### Blocking` 裡待使用者裁決的一項（b42 verify INFO 11）。這裡只改理由的寫法，不改順序。
    /// 4. 拷貝（命中裡的，加上同 id 而不帶這個 DOI 的）：帶「確認 entities/ 那份是新的之後」（#705 的同一個前提——兩份可能已經分岔）再刪 legacy 那份。
    ///    只有這一類時，前三類的判準保證刪掉那個集合之後命中的記錄恰好剩一筆、而且能唯一定位：那時說「再跑」。命中**全是**拷貝時（entities/ 那份
    ///    都不帶這個 DOI），刪掉之後這個 DOI 對不到任何記錄——說出來，不說「再跑」（b42 verify INFO 13：先前照樣說「再跑」，重跑得 notFound）。
    ///
    /// **結論與處置在前、逐份明細在後**（b36 verify MEDIUM 0，LOW 9、13、15）：唯一出口 `AkashicService.enrich` 對整句 `displaySafe(max: 512)`，
    /// 而它在逃脫支數的是**輸入 Unicode scalar**。前段只含筆數、常數字面與 DOI；DOI 長於 `reasonEchoScalarLimit` 個 scalar 時截短（`echo`）——b38 verify LOW 7、13：
    /// 先前以 `Character`（字形群）計，一個字形群可以帶任意多個組合符號，600 個 U+0301 的後綴讓結論與處置整段被截掉。四類全在、拷貝那一句帶同 id 的
    /// 另外幾份時前段 465 個 scalar（筆數都到四位數時 489；不帶時 439／457），被截的只會是明細（`ShadowedPairReadersTests` 走 service 出口釘住）。
    ///
    /// 明細裡的 entities/ 那份一律以檔名指認（`entities/<id>.yaml`，b42 verify LOW 10）：先前孿生在命中裡時印它的 citekey，而 citekey 重複的 store
    /// （這個函式要處理的情形之一）裡同一個 citekey 有兩筆，指不出是哪一個檔。citekey 與拷貝不同（改名留下的）時另外寫出來。
    static func ambiguousDOIReason(_ target: DOI, hits: [Entry], entries: [Entry], unlocatable: Set<String>) -> String {
        let doi = echo(target.normalized)
        let byFile: (Entry, Entry) -> Bool = {
            ($0.citekey, $0.fileSituation.shadowedLegacyFile ?? "") < ($1.citekey, $1.fileSituation.shadowedLegacyFile ?? "")
        }
        let copies = hits.filter { $0.fileSituation.shadowedLegacyFile != nil }.sorted(by: byFile)
        let records = hits.filter { $0.fileSituation.shadowedLegacyFile == nil }
        // 要叫人刪的拷貝：命中裡的，加上 store 裡與命中任一筆同 id 而不帶這個 DOI 的（見 doc 的「同一個集合」）
        let hitIDs = Set(hits.map(\.id))
        let hitCopyFiles = Set(copies.compactMap(\.fileSituation.shadowedLegacyFile))
        let sameIDCopies = entries.filter { e in
            guard let file = e.fileSituation.shadowedLegacyFile else { return false }
            return hitIDs.contains(e.id) && !hitCopyFiles.contains(file)
        }.sorted(by: byFile)
        let allCopies = copies + sameIDCopies
        let toDelete = hitCopyFiles.union(sameIDCopies.compactMap(\.fileSituation.shadowedLegacyFile))
        let unlocatableAfterDeletingCopies = entries.unlocatableCitekeys(afterDeletingCopiesAt: toDelete)
        let sharedID = Dictionary(grouping: records, by: \.id).values.filter { $0.count > 1 }
            .map { $0.map(\.citekey).sorted() }.sorted { $0[0] < $1[0] }
        let recordsByCitekey = Dictionary(grouping: records, by: \.citekey)
        let duplicatedInRecords = Set(recordsByCitekey.filter { $0.value.count > 1 }.keys)
        let copyIDs = Set(allCopies.map(\.id))
        // 拷貝那一句說明得了的：拷貝與它的孿生（同 id）的 citekey——只限刪掉那個集合之後就能唯一定位的（見 doc 第 1 點的例外）
        let explainedByCopies = Set(copies.map(\.citekey)).union(records.filter { copyIDs.contains($0.id) }.map(\.citekey))
            .subtracting(unlocatableAfterDeletingCopies)
        // 共用 id 那一句說明得了的——除非那個 citekey 在命中裡另有一筆 id 不同的記錄（那是另一件事，要另外修）
        let explained = explainedByCopies.union(Set(sharedID.joined()).subtracting(duplicatedInRecords))
        let unlocatableHits = Set(recordsByCitekey.keys).intersection(unlocatable).subtracting(explained).sorted()
        let twins = recordsByCitekey.count >= 2

        var verdicts: [String] = []
        if !unlocatableHits.isEmpty {
            verdicts.append("命中裡有 \(unlocatableHits.count) 個 citekey 無法唯一定位（\(UnlocatableReason.work)），先修好（#628／#641）")   // display-safe-exempt: Int；UnlocatableReason.work 是常數字面
        }
        if !sharedID.isEmpty {
            verdicts.append("命中裡有 \(sharedID.count) 組共用同一個 id，卻不是 load 認得的 legacy 拷貝：UUID 重複是 error（akashic validate 列出），先修好")   // display-safe-exempt: Int
        }
        if twins {
            verdicts.append((copies.isEmpty ? "" : "拿掉 legacy 拷貝之後仍有 \(records.count) 筆記錄帶這個 DOI——") + "不判定哪一筆才對（#459）")   // display-safe-exempt: Int
        }
        if !allCopies.isEmpty {
            let lead = copies.isEmpty
                ? "命中的記錄另有 \(sameIDCopies.count) 份同 id 的 legacy 拷貝（不帶這個 DOI）"   // display-safe-exempt: Int
                : "命中裡有 \(copies.count) 份是同一筆記錄的 legacy 拷貝"   // display-safe-exempt: Int
                    + (sameIDCopies.isEmpty ? "" : "、同 id 另有 \(sameIDCopies.count) 份不帶這個 DOI")   // display-safe-exempt: Int
            let scope = copies.isEmpty || sameIDCopies.isEmpty ? "（akashic validate 列出）" : "（共 \(allCopies.count) 份，akashic validate 列出）"   // display-safe-exempt: Int
            // 只有這一類時才收尾：命中的記錄剩一筆→再跑；命中全是拷貝→刪掉之後這個 DOI 對不到任何記錄（見 doc 第 4 點）
            let tail = !verdicts.isEmpty ? "" : records.isEmpty ? "；entities/ 那份都不帶這個 DOI，刪掉之後它對不到任何記錄" : "，再跑"
            verdicts.append(lead + "：確認 entities/ 那份是新的之後刪掉 legacy 那份" + scope + tail)
        }
        var details: [String] = []
        if !unlocatableHits.isEmpty {
            // citekey 是原始值——同 `matches`，唯一出口 AkashicService.enrich 對整句 displaySafe(max: 512)，在這裡逃會二次逃脫
            details.append("無法唯一定位：" + unlocatableHits.prefix(5).joined(separator: "、")   // display-safe-exempt: unlocatableHits 是原始值，出口端逃一次
                + (unlocatableHits.count > 5 ? "…另 \(unlocatableHits.count - 5) 個" : ""))   // display-safe-exempt: Int
        }
        if !allCopies.isEmpty {
            let twinCitekey = Dictionary(entries.filter { $0.fileSituation.shadowedLegacyFile == nil }.map { ($0.id, $0.citekey) },
                                         uniquingKeysWith: { first, _ in first })
            let recordIDs = Set(records.map(\.id))
            details.append("拷貝：" + allCopies.prefix(5).map { copy -> String in
                let file = copy.fileSituation.shadowedLegacyFile ?? ""
                // entities/ 那份以檔名指認（citekey 可能重複）；citekey 與拷貝不同（改名留下的）時另外寫出來
                let renamed = twinCitekey[copy.id].flatMap { $0 == copy.citekey ? nil : "、citekey \($0)" } ?? ""
                let note = !hitCopyFiles.contains(file) ? "；這份不帶這個 DOI" : recordIDs.contains(copy.id) ? "" : "，它不帶這個 DOI"
                // citekey 與檔名是原始值——同 `matches`，唯一出口 AkashicService.enrich 對整句 displaySafe(max: 512)，在這裡逃會二次逃脫
                return "\(copy.citekey)（legacy 檔 \(file)；entities/ 那份是 entities/\(copy.id.uuidString).yaml\(renamed)\(note)）"   // display-safe-exempt: copy、file 與 renamed 是原始值，出口端逃一次
            }.joined(separator: "、") + (allCopies.count > 5 ? "…另 \(allCopies.count - 5) 份" : ""))   // display-safe-exempt: Int
        }
        if !sharedID.isEmpty {
            details.append("共用 id：" + sharedID.prefix(5).map { $0.joined(separator: "、") }.joined(separator: "／")   // 「；」留給段落之間
                + (sharedID.count > 5 ? "…另 \(sharedID.count - 5) 組" : ""))   // display-safe-exempt: Int
        }
        // 「命中 N 筆」數的是記錄；同一個 citekey 的兩筆在 `matches` 只列一次，個數不同時說出來（b38 verify MEDIUM、LOW 6：先前「命中 2 筆」與只列一個 citekey 的 `matches` 並列）
        let citekeyCount = Set(hits.map(\.citekey)).count
        let tally = "命中 \(hits.count) 筆" + (citekeyCount == hits.count ? "" : "（\(citekeyCount) 個 citekey）")   // display-safe-exempt: Int
        return "DOI「\(doi)」" + tally + "，零寫入：" + verdicts.joined(separator: "；")   // display-safe-exempt: doi 是原始值，出口端逃一次；tally 由 Int 與常數字面組成
            + (details.isEmpty ? "" : "。" + details.joined(separator: "；"))
    }

    /// 理由與拒絕訊息裡回顯的未信任字串（呼叫端給的 citekey、DOI、欄位名與值，store 裡的 citekey）的長度上限，以 **Unicode scalar** 計——
    /// 與出口 `displaySafe(max:)`／`displaySafeError(max:)` 的逃脫支同一個單位（b38 verify LOW 7、13）。
    static let reasonEchoScalarLimit = 100

    /// 回顯一個未信任字串：長於 `reasonEchoScalarLimit` 個 scalar 時截短、接「…」。**原始值**——消毒在出口端（同 `matches`，在這裡逃會二次逃脫）。
    ///
    /// 用它的句子一律**結論在前、回顯在後**（b40 verify LOW 6、7、10、11）：先前 `notFound` 的「「rawDOI」不是合法的 DOI 形狀」與
    /// 「citekey「…」不在 store 裡」把呼叫端的原字串放在結論之前、不截——5,000 個字元的不合法 DOI、或誤貼進 doi 欄位的一段摘要，讓出口在 512 處
    /// 截掉的正是結論。同一份計畫的其他句子（`refused`、`partial`、空值的附註、兩個欄位名的整批拒絕、只命中一筆而無法唯一定位）一起改。
    static func echo(_ s: String) -> String {
        let scalars = s.unicodeScalars
        guard !scalars.dropFirst(reasonEchoScalarLimit).isEmpty else { return s }
        return String(String.UnicodeScalarView(scalars.prefix(reasonEchoScalarLimit))) + "…"
    }

    /// 把一筆計畫套進 entry，回傳**新的** entry（不 mutate 傳入者）。
    ///
    /// 只碰 `fields` 的缺鍵、空的結構化識別碼、空的 `date`、空的 `authors`。斷言式防呆：
    /// 若計畫含一個 entry 已經有值的鍵，這裡**跳過它**而不是覆寫——計畫與套用之間若有落差
    /// （例如 plan 之後 store 被改過），保守側是不動既有值。
    public static func applied(_ outcome: Outcome, to entry: Entry) -> Entry {
        var out = entry
        for (k, v) in outcome.addedFields where out.fields[k] == nil {
            out.fields[k] = v
        }
        // 結構化識別碼：同一條保守側紀律——**只在仍為空時**補，不覆寫。
        if out.doi.isEmpty, !outcome.addedDOIs.isEmpty { out.doi = outcome.addedDOIs }
        if out.pmid.isEmpty, !outcome.addedPMIDs.isEmpty { out.pmid = outcome.addedPMIDs }
        if out.isbn.isEmpty, !outcome.addedISBNs.isEmpty { out.isbn = outcome.addedISBNs }
        if (out.date ?? "").isEmpty, let d = outcome.addedDate { out.date = d }
        // 同一條保守側紀律：計畫之後 store 若已長出作者，一律不動。
        if out.authors.isEmpty, !outcome.addedAuthors.isEmpty {
            out.authors = outcome.addedAuthors
        }
        // #517：來源 reference 與被補的值**同一次寫入**——同 #450 對拆分記錄的既有紀律
        // （分兩次寫會產生「補了值但沒有來源」的中間態）。冪等：完全相等的一筆不重複加。
        // 冪等比**位元組**（R26 D73；R25 verify 第 7／25 列：`contains(r)` 是 canonical，只差 NFC／NFD 的來源記錄曾被吞掉）
        var present = Set(out.references.map(\.byteExactKey))
        for r in outcome.addedReferences where present.insert(r.byteExactKey).inserted {
            out.references.append(r)
        }
        return out
    }

    // MARK: - Internals

    /// 驗證後的提案：鍵已正規化、兩鍵恰一。
    private struct Validated {
        let raw: Proposal
        let citekey: String?
        let doi: String?
        /// 正規化鍵 → 值（含空值——空值在政策層略過並具名）。
        let fields: [String: String]
    }

    private static func validate(_ p: Proposal, index: Int) throws -> Validated {
        func present(_ s: String?) -> String? {
            guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            return t
        }
        // **長度上限先查**（#519 Expected 2）：這是對未信任輸入的邊界檢查，在任何結構判斷
        // 之前做，才不會出現「因為別的理由先拒絕，於是超長那件事沒被說出來」。
        // 涵蓋提案攜帶的**每一個字串**——欄位鍵與值、date、每個 author、citekey、doi。
        // 判準是「core 收下的字串」而不是欄位名，所以未來新增的欄位自動在內。
        func checkLength(_ s: String?, _ label: String) throws {
            guard let s else { return }
            let n = s.utf8.count
            guard n > maxValueBytes else { return }
            throw InputError.invalidProposal(
                index: index,
                // 「整批拒絕，零寫入」由 `InputError` 的外框說（#695 R2 verify：這裡先前也說一次，同一則訊息出現兩次）
                reason: "\(label)長 \(n) bytes，超過上限 \(maxValueBytes)"
                      + "（不截斷——截斷會讓一個不是來源給的值進 store 而且不出聲）")
        }
        try checkLength(p.citekey, "citekey")
        try checkLength(p.doi, "doi")
        try checkLength(p.date, "date")
        // `sourceDigest` 單獨不進 store（`testSourceDigestIsReportedNotStored`；四欄齊備時成為 reference 的 content），但它**會回顯進報告**
        // ——而 MCP 面的報告直接進 LLM context。上一版的註解寫「每一個字串」卻沒列它，那是
        // 散文與程式碼的矛盾；補上而不是改小註解，因為回顯本身就是要被上限管的出口。
        try checkLength(p.sourceDigest, "sourceDigest")
        // #542 R2 verify（三席）：URL、取得日期、media type 自 #517 起**寫進 store**（每個補進去的欄位各帶一份），
        // 而上面那句「每一個字串」一直沒涵蓋它們；R1 把它們列進 MCP schema 之後就成了照規矩的呼叫也會送的東西。
        try checkLength(p.sourceURL, "sourceURL")
        try checkLength(p.sourceRetrieved, "sourceRetrieved")
        try checkLength(p.sourceMediaType, "sourceMediaType")
        // 空字串視同沒給——`retrievalKind`／`missingSourceFields` 的既有判準（#695）。
        func given(_ s: String?) -> String? { (s ?? "").isEmpty ? nil : s }
        // digest 的形狀與 store 同一條（`ProvenanceReference.isValidDigest`）。先前不驗：dry-run 說「會寫」，
        // apply 時才以 writeFailed 失敗，而且那一筆連合法的欄位也一起沒寫（R2 verify security）。
        // **驗的是寫進去的那個值**（#695 R2 verify 第 12 列）：先前以 trim 過的值驗、`retrievalKind` 卻把原值寫進 reference——
        // `" sha256:…\n"` 乾跑說會寫、apply 被寫入閘拒絕。現在不 trim，前後有空白就在這裡拒絕、說出是空白。
        //
        // **只在四個來源欄位齊備時才嚴格**（#695 R3 verify，三席各自重現；標題原寫「只在 reference 真的會寫的時候」，第三次 verify 更正——見本段末）：
        // 只給 digest 是回顯、不寫 reference（#517），那時前後的空白不會
        // 進 store，先前整批拒絕還說「reference 記的是送來的原值」是假的，而 `shasum` 的輸出帶換行、`present()` 原本就會 trim。回顯模式維持 trim 之後
        // 驗（只有空白的值視同沒給）。
        //
        // 判準是 `retrievalKind` 不是 nil（digest、url、取得日期、status 四欄齊備；#695 R4）。R3 用的是「給了 url、取得日期或 media type 之一」，
        // 比這寬：digest＋url＋status 而沒有取得日期時 reference 不寫（報告說「來源欄位不齊」），帶換行的 digest 卻整批拒絕。
        // **四欄齊備不等於 reference 會寫**（#695 第三次 verify）：這裡逐提案、不看 store，目標欄位已在、記錄找不到或不只一筆、store format 收不下
        // （`provenanceOmitted`）時 reference 不會寫，帶空白的 digest 仍整批拒絕；去掉空白的同一份提案在目標欄位已在時是「已有、沒補任何值」。行為不變
        // （訊息只說四欄齊備時會怎樣）。~~冪等重跑一份已套用的提案檔會多一次拒絕~~（#695 第四次 verify LOW 19、24：這裡不看 store，帶空白、四欄齊備
        // 的提案第一次就被拒，不可能先被套用——除非那份檔是接受空白的舊 binary 套用的）。
        let writesReference = p.retrievalKind != nil
        if let d = writesReference ? given(p.sourceDigest) : present(p.sourceDigest), !ProvenanceReference.isValidDigest(d) {
            if writesReference, ProvenanceReference.isValidDigest(d.trimmingCharacters(in: .whitespacesAndNewlines)) {
                throw InputError.invalidProposal(
                    index: index, reason: "sourceDigest 前後有空白或換行——四個來源欄位齊備時 reference 記原值，拿掉再送")
            }
            // #654：空內容的 digest 形狀合法卻不指認任何存檔（閘是 `isValidDigest` 本身）——分開說，對它說「形狀不對」是假話
            if d == ProvenanceReference.emptyContentDigest {
                throw InputError.invalidProposal(index: index, reason: "sourceDigest " + ProvenanceReference.emptyContentDigestReason)
            }
            throw InputError.invalidProposal(
                index: index,
                reason: "sourceDigest 不是 `sha256:` 加 64 個小寫十六進位（實得長 \(d.utf8.count) bytes）")
        }
        for (i, key) in p.fields.keys.sorted().enumerated() {
            // 鍵先於值，且**訊息裡放位置不放內容**——一個 64 KiB 的鍵印出來會淹掉錯誤本身。
            try checkLength(key, "第 \(i + 1) 個欄位鍵")
            try checkLength(p.fields[key], "欄位「\(echo(key))」的值")
        }
        for (i, a) in p.authors.enumerated() {
            try checkLength(a, "第 \(i + 1) 個 author")
        }
        // #695：來源欄位寫的是 retrieval reference——與 person／venue 的 references（#674）走**同一個**形狀檢查（`RetrievalWriteShape`）。
        // 空字串視同沒給（`given`，見上）；`sourceDigest` 單獨給是回顯、不是在寫 reference（#517），
        // 所以只有 url／retrieved／media type 讓 status 必填。回顯原樣：這個理由由消費端在擲出站點逃一次（見 `InputError`）；
        // 長度由 `RetrievalWriteShape.boundedForEcho` 在交來之前截好（#695 R2 verify 第 10 列）。
        if let why = RetrievalWriteShape.firstIssue(
            url: given(p.sourceURL), retrieved: given(p.sourceRetrieved), status: p.sourceStatus, mediaType: given(p.sourceMediaType),
            statusRequired: [p.sourceURL, p.sourceRetrieved, p.sourceMediaType].contains { given($0) != nil },
            names: sourceRetrievalNames, echo: { $0 }) {
            throw InputError.invalidProposal(index: index, reason: why)
        }
        let ck = present(p.citekey), doi = present(p.doi)
        switch (ck, doi) {
        case (.some, .some):
            throw InputError.invalidProposal(index: index, reason: "citekey 與 doi 只能給一個")
        case (.none, .none):
            throw InputError.invalidProposal(index: index, reason: "citekey 與 doi 必須給一個")
        default: break
        }
        // **鍵在這一層正規化**（#206 verify C1 的同一條理由：`Entry.fields` 的鍵直接成為匯出的
        // biblatex 欄位名，一個壞鍵讓整份 library 的 .bib 解析不了）。排序 → 撞鍵時的勝者是決定性的。
        var fields: [String: String] = [:]
        for key in p.fields.keys.sorted() {
            guard let k = FieldKey.normalized(key) else {
                throw InputError.invalidProposal(
                    index: index, reason: "欄位名無法表達成合法的 biblatex 欄位鍵：「\(echo(key))」")
            }
            guard fields[k] == nil else {
                throw InputError.invalidProposal(
                    index: index, reason: "欄位名正規化後與另一個欄位相撞：「\(echo(key))」（正規化為 \(echo(k))）")
            }
            fields[k] = p.fields[key]
        }
        let hasDate = present(p.date) != nil
        let hasAuthors = p.authors.contains { present($0) != nil }
        guard !fields.isEmpty || hasDate || hasAuthors else {
            throw InputError.invalidProposal(
                index: index, reason: "沒有任何可補的東西（fields 空、無 date、無 authors）")
        }
        // 回顯模式：報告回顯的是**驗過的那個值**（trim 之後；只有空白的視同沒給）——先前回顯原值，`"sha256:…\n"` 回顯成 `…\u{000A}`，
        // 拿去 `add_sources` 被拒，只有空白的值報告卻說「只給了 sourceDigest」（#695 R2 verify）。不寫 reference，所以改這個值不改 store 的任何東西；
        // 會寫的模式驗的與寫的都是原值，不動。
        var raw = p
        if !writesReference { raw.sourceDigest = present(p.sourceDigest) }
        return Validated(raw: raw, citekey: ck, doi: doi, fields: fields)
    }

    /// 欄位政策本體——**逐字**自 `ZoteroEnrichment.plan` 搬入（#340／#394 verify R7–R9）。
    private static func policy(entry: Entry, proposal p: Validated, includeAbsentAuthors: Bool,
                               dateReference: ReferenceCell, fieldsReference: ReferenceCell)
        -> (Outcome, alreadyPresent: [String], note: String?) {
        var added: [String: String] = [:]
        var addedDOIs: [DOI] = [], addedPMIDs: [PMID] = [], addedISBNs: [ISBN] = []
        var refused: [String] = []
        var partial: [String] = []
        var alreadyPresent: [String] = []
        var notes: [String] = []

        for k in p.fields.keys.sorted() {
            let v = p.fields[k]!
            guard !v.isEmpty else { notes.append("值為空，略過：「\(echo(k))」"); continue }   // 結論在前、鍵截短（`echo`；b40 verify LOW 6、7、10、11 的同一類）
            switch k {
            case "issn":
                // **work 一律不收 ISSN。** spec（entity-identifier）逐字：「WHEN a work record
                // carries an ISSN THEN the store SHALL treat that as a misplacement, because ISSN
                // identifies the serial and not the article」。補回去等於製造 spec 明文指為錯置的東西。
                refused.append("issn：ISSN 識別的是期刊不是文章，work 不收；要補請補到它的 venue——「\(echo(v))」")
            case "doi", "pmid", "isbn":
                // 三態（#394 verify R8／R9）：解析不出 → 拒；全解 → 進結構化欄位、不留殘留；
                // 部分解 → 值進結構化欄位**且**原字串保留在 `fields`（殘留是解不了的值唯一的棲身處）。
                // 判準問「這一輪有沒有解析出任何東西」，不問「欄位空不空」。
                let parsedCount: Int
                let unparseable: [String]
                let hasStructured: Bool
                switch k {
                case "doi":
                    let r = IdentifierTokenizer.parse(v, field: k, DOI.init)
                    parsedCount = r.values.count; unparseable = r.unparseable
                    hasStructured = !entry.canonicalDOIs.isEmpty
                    if parsedCount > 0, !hasStructured { addedDOIs = r.values }
                case "pmid":
                    let r = IdentifierTokenizer.parse(v, field: k, PMID.init)
                    parsedCount = r.values.count; unparseable = r.unparseable
                    hasStructured = !entry.canonicalPMIDs.isEmpty
                    if parsedCount > 0, !hasStructured { addedPMIDs = r.values }
                default:
                    let r = IdentifierTokenizer.parse(v, field: k, ISBN.init)
                    parsedCount = r.values.count; unparseable = r.unparseable
                    hasStructured = !entry.canonicalISBNs.isEmpty
                    if parsedCount > 0, !hasStructured { addedISBNs = r.values }
                }
                if parsedCount == 0 {
                    refused.append("\(k)：解析不出 \(k.uppercased()) 的形狀，不猜——「\(echo(v))」")
                } else {
                    if hasStructured { alreadyPresent.append(k) }
                    if !unparseable.isEmpty {
                        // **部分成功：真的保留原字串**（#394 verify R9）——add-only 的保守側
                        // 同樣適用，只在該鍵原本不存在時加。
                        let kept = entry.fields[k] == nil
                        if kept { added[k] = v }
                        partial.append("\(k)：只解析出 \(parsedCount) 個，"
                                       + "其餘 token 的形狀不認得；"
                                       + (kept ? "原字串已一併加進 fields 供人裁"
                                               : "fields 已有該鍵，原字串未動")
                                       + "——「\(echo(v))」")
                    }
                }
            default:
                if entry.fields[k] == nil { added[k] = v } else { alreadyPresent.append(k) }
            }
        }

        var addedDate: String?
        if let d = p.raw.date?.trimmingCharacters(in: .whitespacesAndNewlines), !d.isEmpty {
            if (entry.date ?? "").isEmpty { addedDate = d } else { alreadyPresent.append("date") }
        }
        // #340：只在 `authors` **完全為空**時補，且一律 `.literal`（`literal-first-then-key`）。
        var addedAuthors: [Author] = []
        let names = p.raw.authors
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if !names.isEmpty {
            if !entry.authors.isEmpty {
                alreadyPresent.append("authors")
            } else if includeAbsentAuthors {
                addedAuthors = names.map { Author.literal($0) }
            } else {
                notes.append("authors 未補：entry 的 authors 為空，但未開 includeAbsentAuthors")
            }
        }

        // ── #517：來源 reference ──
        //
        // **每個補進去的欄位一筆**（D1：清單住頂層、每筆自報欄位）。一份來源補了五個欄位就是
        // 五筆——它們除了 `field` 以外逐字相同，那是刻意的：少了任一筆，那個欄位就沒有來源，
        // 而「這一份來源大概涵蓋這幾個欄位」不是記錄，是推論。
        //
        // **只寫正結果。** 「查過了、沒有」同樣寫得出來（值域自本輪起收 value 缺席的 retrieval），
        // 但產生它的不是本型別——add-only 補值的前提是來源**給了**值。負結果的寫入端是查證
        // 流程，另案。
        var addedReferences: [ProvenanceReference] = []
        var provenanceSkipped: String?
        var provenanceOmitted: [String: String] = [:]
        if let kind = p.raw.retrievalKind {
            for k in added.keys.sorted() {
                let field = ProvenanceReference.workFieldPrefix + k
                switch fieldsReference {   // #668：`fields.<鍵>` 是 format 17 的格子；收不下時值照補、理由具名
                case .writable:
                    addedReferences.append(ProvenanceReference(field: field, value: nil, kind: kind))
                case .unavailable(let reason):
                    provenanceOmitted[field] = reason
                }
            }
            // 識別碼帶 value——它是清單，要說支持哪一個（既有規則，本輪不改）
            for d in addedDOIs {
                addedReferences.append(ProvenanceReference(field: "doi", value: d.normalized, kind: kind))
            }
            for m in addedPMIDs {
                addedReferences.append(ProvenanceReference(field: "pmid", value: m.normalized, kind: kind))
            }
            for b in addedISBNs {
                addedReferences.append(ProvenanceReference(field: "isbn", value: b.normalized, kind: kind))
            }
            // #655：`date` 一格（純量、不收 value，同 `fields.<鍵>`）；目標 store 收不下時值照補、理由具名。
            if addedDate != nil {
                switch dateReference {
                case .writable:
                    addedReferences.append(ProvenanceReference(
                        field: ProvenanceReference.workDateField, value: nil, kind: kind))
                case .unavailable(let reason):
                    provenanceOmitted[ProvenanceReference.workDateField] = reason
                }
            }
            // #655：`authors` 不寫——那一格是作者位記錄的（見型別頂部），說出來而不是沉默。
            if !addedAuthors.isEmpty {
                provenanceOmitted["authors"] = authorsProvenanceOmittedReason   // display-safe-exempt: authorsProvenanceOmittedReason：本型別的字面常量，不是 store 字串；payload 端另逃一次
            }
        } else if !p.raw.missingSourceFields.isEmpty {
            // 給了來源欄位卻寫不成 reference——說出來，不靜默（`lossless-intake` 執行細節 3）。
            // #542 R2 verify：先前只在「有 digest」時說；只給 URL 與日期的提案兩面都一聲不吭。
            if p.raw.missingSourceFields == ["sourceURL", "sourceRetrieved", "sourceStatus"] {
                // 只給 digest：離線來源的做法（#517、#695），不是缺東西——#695 R2 verify 第 3 列：先前說「來源欄位不齊」，
                // 讀的人會去補 url／取得日期，而少了 status 的那個形狀現在整批拒絕
                provenanceSkipped = "只給了 sourceDigest：回顯、不寫 reference（離線來源的做法）。要記一次網路取得，"
                    + "四欄一起給——sourceDigest、sourceURL、sourceRetrieved、sourceStatus（給了 URL 或取得日期就要給 status，否則整批拒絕）"
            } else {
                provenanceSkipped = "來源欄位不齊，缺 \(p.raw.missingSourceFields.joined(separator: "、"))"
                    + "——retrieval reference 要 digest、url、取得日期與 status 四欄（store 格式的必要欄位；"
                    + "一次取得的 url 與日期沒有別的地方記），所以這筆不寫 reference。給了的欄位仍在報告裡"
            }
        }

        let outcome = Outcome(addedFields: added, addedDate: addedDate, addedAuthors: addedAuthors,
                              addedDOIs: addedDOIs, addedPMIDs: addedPMIDs, addedISBNs: addedISBNs,
                              refused: refused, partial: partial,
                              addedReferences: addedReferences, provenanceSkipped: provenanceSkipped,
                              provenanceOmitted: provenanceOmitted)
        return (outcome, alreadyPresent, notes.isEmpty ? nil : notes.joined(separator: "；"))
    }

    private static func additions(of o: Outcome) -> [Addition] {
        var out: [Addition] = []
        for k in o.addedFields.keys.sorted() {
            out.append(Addition(key: k, valueSummary: o.addedFields[k]!, kind: .field))
        }
        if !o.addedDOIs.isEmpty {
            out.append(Addition(key: "doi", valueSummary: o.addedDOIs.map(\.normalized).joined(separator: ", "),
                                kind: .identifier))
        }
        if !o.addedPMIDs.isEmpty {
            out.append(Addition(key: "pmid", valueSummary: o.addedPMIDs.map(\.normalized).joined(separator: ", "),
                                kind: .identifier))
        }
        if !o.addedISBNs.isEmpty {
            out.append(Addition(key: "isbn", valueSummary: o.addedISBNs.map(\.normalized).joined(separator: ", "),
                                kind: .identifier))
        }
        if let d = o.addedDate { out.append(Addition(key: "date", valueSummary: d, kind: .date)) }
        if !o.addedAuthors.isEmpty {
            let names = o.addedAuthors.map { a -> String in
                if case .literal(let n) = a { return n }
                return "?"
            }
            out.append(Addition(key: "authors", valueSummary: names.joined(separator: "、"), kind: .authors))
        }
        return out
    }
}
