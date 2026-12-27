import Foundation

/// 對某個發表載體的指涉，或一段尚未歸戶的字面文字。
///
/// 形狀與 `Author`／`OrgRef` 相同（`.key` / `.literal`）——同型問題的第三次實例。
/// **刻意不與 OrgRef 共用型別**：venue 與 organization 是不同的 predicate 定義域
/// （發表載體 vs 機構），共用型別就是把兩個定義域攤平（§7；同 OrgRef 不與人的
/// 隸屬共用的理由）。
///
/// 進庫紀律見 `.claude/rules/literal-first-then-key.md`：匯入端只產生 `.literal`，
/// 升格為 `.key` 是顯式消歧動作。
public enum VenueRef: Equatable, Comparable, Sendable {
    /// 指向一筆 venue 記錄的 key。
    case key(String)
    /// 尚未歸戶的載體名稱原文（WoS 全大寫形等）。**這是合法狀態**，不是髒資料。
    case literal(String)

    public var displayName: String {
        switch self {
        case .key(let k): return k
        case .literal(let s): return s
        }
    }

    public static func < (a: VenueRef, b: VenueRef) -> Bool {
        switch (a, b) {
        case (.key(let x), .key(let y)):         return x < y
        case (.literal(let x), .literal(let y)): return x < y
        case (.key, .literal):                   return true
        case (.literal, .key):                   return false
        }
    }
}

/// 發表載體的種類。**封閉列舉六值**，值域**細分** APA7 §9.23–9.33 的 source 類型學
/// （#324）；decode 對未知值整檔拒讀、不猜。
///
/// ## 判準（為什麼是這六個）
///
/// APA7 的分類不是按「載體長什麼樣」，而是按**這個載體要向參考文獻貢獻哪一組欄位**
/// ——§9.24：「The source element has **one or two parts, depending on the reference
/// category**」。這與本檔 `Venue` 的 §11 判準（「它決定了哪些欄位存在」）同源，所以
/// 兩者可以疊起來用。
///
/// | APA7 § | 值 | 索取的欄位組 |
/// |---|---|---|
/// | 9.25–9.27 | `periodical` | title, volume, issue, pages／article number |
/// | 9.29 | `publisher` | publisher 名（**明文不含地點**）|
/// | 9.30 | `database` | database／archive 名 |
/// | 9.31 | `conference` | 會議名＋地點資訊 |
/// | 9.32 | `socialMedia` | site 名 |
/// | 9.33 | `website` | site 名 |
///
/// ## 為什麼 `journal` 更名為 `periodical`
///
/// APA7 的 periodical 涵蓋 journal／magazine／newspaper／newsletter／blog——它們
/// **索取同一組欄位**，是同一類。叫 `journal` 會讓下一個人以為報紙要另立一格，那正是
/// 判準缺席造成的爭議（#304 的原始三值以「一次到位」收錄，不是判準）。
///
/// ## 為什麼**沒有** APA7 的第七類（§9.28 edited book / reference work）
///
/// 一本編著**有編者、書名、版次、出版社**，而 `Venue` 的全部欄位是
/// `id / key / type / names / authorized / variant / paginated / issn / note / references / unknownFields`——**一個
/// 都裝不下**。（這份列舉是欄位表的第二份副本，因此有守衛：
/// `IdentifierPlacementTests.testVenueDocFieldEnumerationMatchesTheActualFields`
/// 會在它與實際欄位分岔時變紅。守衛查的是**一致性**不是**論證仍成立**——加一個
/// 裝得下編者的欄位不會被它擋下，那一步永遠是人工裁決。）它是 **work**，其容器關係是 work→work；它的 *publisher* 才是 venue。
/// store 早就這樣存了：`incollection` 的 `venues:` 放出版社、書名放 `fields.booktitle`
/// （正是 §9.28 描述的兩部分 source）。硬把它塞進本列舉會製造一個結構上無法持有 APA7
/// 要求欄位的 venue——把「模型接不住」搬個位置而不是修掉。
///
/// ## 細分關係，不是相等
///
/// 依 `.claude/rules/apa7-is-the-work-floor.md`：專案的值域**可以更細、不能更粗**。
/// 本列舉目前與 APA7 的六類一一對應，但將來若要把 `periodical` 再拆（例如
/// `newspaper` 另立），只要它仍對映回 §9.25 即合法。
public enum VenueType: String, CaseIterable, Equatable, Sendable {
    case periodical
    case conference
    case publisher
    case database
    case socialMedia
    case website

    /// 給錯誤訊息用的值域字串。**從 `allCases` 生成，不得寫死**——#324 改值域時
    /// 發現三處錯誤訊息各自寫死「journal / conference / publisher」，值域改了而訊息
    /// 還在報舊值，會直接誤導使用者去試一個不存在的值。
    public static var domainDescription: String {
        allCases.map(\.rawValue).joined(separator: " / ")
    }
}

/// 發表載體（`entities/<uuid>.yaml`，形狀標籤 `venue:`）。
///
/// ## 為什麼它是第五種形狀
///
/// 它通過 §11 的必要條件：它決定了哪些欄位存在。venue 沒有 citekey、沒有作者、
/// 沒有隸屬；它有載體種類、刊名沿革。載入器為它分岔到不同的 decoder。
///
/// ## 與 organization 的關係
///
/// 期刊不是機構（出版載體 vs 法人單位）——#304 診斷否決了「塞進 organization」。
/// 但兩者共享同一套**機制**：names 是 `TimelineOf<String>`（改名史免費獲得，
/// 裁決五b）、authorized 子集在執行期驗證（#227 的不對稱：巢狀化是 person 專屬）。
public struct Venue: Equatable {
    /// 「同一 work 多個 confirmed literal」warning 的家族前綴（#554 R14 D36、R15 D39 兩類共用）——`StoreHealth.confirmedLiteralAmbiguities`
    /// 用它篩、doctor 與 App 各一個計數。**單一定義**：訊息由它組出、StoreHealth 只引用。
    public static let confirmedLiteralAmbiguityPrefix = "同一 work 多個 confirmed literal"
    /// 不變的機器身分。**v4 隨機**（#241 doctrine：單一來源事件發放、永不由
    /// 名字重算——venue 從第一天就沒有 v5 遺產，不需要 legacy 補值入口）。
    public var id: UUID
    /// 人類可讀鍵（`StoreKey` 規則）。
    public var key: String
    /// 載體種類（封閉列舉；值域見 `VenueType`）。
    ///
    /// **出貨面的值域字串由 `VenueType.domainDescription` 現算**——`akashic-mcp` 的
    /// `add_venue`／`update_venue`（tool 說明與 per-parameter 描述）與 CLI 對應命令的
    /// abstract 與 `--type` 說明，共六處。實測 `Sources/` 內已無寫死的值域清單。
    /// 刻意**不**寫成「錯誤訊息一律用它生成」那種全稱保證：那句話沒有守衛支撐，
    /// 而它涵蓋的是本 diff 沒有逐一查過的每一個未來錯誤訊息（#407 R5 finding 28）。
    public var type: VenueType
    /// 名稱變體與各自的效期（改名、縮寫、WoS 大寫形）。時間軸而非單值——
    /// **改名之後舊文章仍指向同一個 identity**（裁決五b 的刊名沿革）。
    public var names: TimelineOf<String>
    /// 對外可稱呼的名稱（#81 慣例；子集檢查在執行期，比對整條時間軸）。
    public var authorized: [String]

    /// **異寫法**（#422）。與 `authorized` 並列的第二個分割。
    ///
    /// ## 為什麼 `names` 的時間軸裝不下它
    ///
    /// `names` 的型別是時間軸、spec 宣稱它模型化刊名沿革，而實測（2026-08-28，405 筆
    /// venue）：`names` 多筆的 **35** 筆裡**帶時間欄位的 0 筆**，內容全是同一本刊的不同
    /// 寫法（`wikipedia` 的 zh／en、`plos-one` 的大小寫）。**一個欄位在說謊**——讀它的人
    /// 以為拿到時間序，實際拿到任意順序的別名。
    ///
    /// 這推翻 `venue-entity` spec 的「organization pattern; **NOT** the nested person
    /// partition」。那條裁決（`add-venue-entities`，2026-08-17）不是疏漏，它預測
    /// `names` 的多筆會裝沿革；11 天後的實測是那個預測完全反了。
    ///
    /// ## 形狀：頂層清單，不是 person 的巢狀分割
    ///
    /// 402 筆已有 `authorized` 在**頂層**，改成巢狀要動那 402 筆而只換到與 person 外觀
    /// 一致。兩個分割**不得有交集**（`validate()` 檢查）——一個名字不能既權威又是它的異寫。
    public var variant: [String] = []

    /// **本刊使用頁碼嗎**（#406）。`nil` ＝ 尚未判定。
    ///
    /// ## 為什麼判準屬 venue 不屬 work
    ///
    /// 決定「這篇有沒有頁碼」的是**刊物的性質**：`Frontiers in Psychology` 的每一篇都
    /// 沒有頁碼（article number 制），`The Annals of Statistics` 的每一篇都有。實測 70 筆
    /// 期刊論文缺 `pages`，而「本來就沒有」與「真的漏了」在模型裡分不出來。
    ///
    /// 四個外部來源（Crossref／OpenAlex／Zotero／識別碼覆蓋率）**全部量過，全部不提供
    /// 頁碼**——Zotero 那條是 2026-08-28 的全量 dry-run，0/70。所以這不是抓取問題，
    /// 是模型缺一個格子。
    ///
    /// ## `nil` 不得折成任何預設值
    ///
    /// 「未判定」與「判定為不使用頁碼」是兩件事：前者是 APA7 下限**仍該報缺**的狀態，
    /// 後者才是「這筆沒有頁碼是正確的」。折成 `false` 會讓所有未查的刊靜默通過下限檢查。
    ///
    /// 判定要留 verdict 與證據（`references`，第 11 條邊）——依
    /// `identity-is-judged-not-matched`，「本刊不用頁碼」是關於世界的斷言，不是字串謂詞
    /// 做得出來的。
    public var paginated: Bool?
    /// 這個期刊的 ISSN（#394）。**清單而非純量**——print 與 electronic 是兩個**真的**
    /// 號（實測 Behavior Research Methods 的 `1554-351X` 與 `1554-3528`），一律純量會
    /// 丟掉一個。基數不是風格選擇：它決定 `ProvenanceReference` 走哪條驗證分支
    /// （清單型比照 `names` 必須帶 `value`，純量型比照 `orcid` 拒收 `value`）。
    ///
    /// ISSN 識別的是**期刊**，不是文章——它先前住在 work 的 `fields` 裡（實測 64 筆），
    /// 只因為 venue 沒有地方放它。空清單不序列化（既有記錄零 diff）。
    public var issn: [ISSN]
    public var note: String?
    /// 欄位層級 provenance（#66）；venue 消歧的 resolution verdict 也落這裡
    /// （封閉列舉第 13 條邊的 venue 面）。空清單不序列化。
    public var references: [ProvenanceReference]
    /// 較新版本寫入、本 binary 不認得的欄位（§5 tolerant-preserve）。
    public var unknownFields: [UnknownField]

    public init(key: String, type: VenueType,
                names: TimelineOf<String> = Timeline(),
                authorized: [String] = [],
                issn: [ISSN] = [],
                note: String? = nil, id: UUID? = nil,
                references: [ProvenanceReference] = [],
                unknownFields: [UnknownField] = []) {
        self.key = key
        self.type = type
        self.names = names
        self.authorized = authorized
        self.issn = issn
        self.note = note
        // v4 直接產生——不經任何名字推導（對照 Organization 的 legacy 補值，
        // venue 無遺產故無該入口；`no-compat-fallback` 規則的順向案例）。
        self.id = id ?? UUID()
        self.references = references
        self.unknownFields = unknownFields
    }

    /// Schema 驗證（與 organization 對齊：key 格式＋authorized 子集＋未知欄位警告）。
    ///
    /// `listing`（#581）：`.capped` 是讀取路徑與寫入閘的預設；`.full` 是單筆完整明細，放寬三族的「每筆記錄至多
    /// `Entry.perRecordWarningCap` 則／組／筆」——名字內容、names／authorized／variant 近重複、同一 work 多個 confirmed literal。
    /// 求值上限（組內 5,000 對、整筆 100,000 對）與每組列 3 對不動（理由見 `PerRecordListing`）。寫入閘（`assertVenueWritable`）
    /// 只看有沒有 error，不受列出上限影響，所以永遠用預設。
    public func validate(listing: PerRecordListing = .capped) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        if !StoreKey.isValid(key) {
            issues.append(ValidationIssue(
                severity: .error,
                message: "venue key '\(displaySafeInvisible(key, max: 120))' 不符合 \(StoreKey.pattern)"))
        }
        issues += AuthorizedNames.validate(authorized: authorized,
                                           names: names.entries.map(\.value), ownerKey: key)
        // **兩個分割不得有交集**（#422）：一個名字不能既是權威形又是它自己的異寫。
        // 這是 error 不是 warning——它不是「資料不完整」，是**自相矛盾**：
        // 讀取面對同一個字串會得到兩個相反的答案。
        //
        // 判定走 `AuthorizedNames.validateDisjointPartitions`——與 person 同一份守衛，用
        // `NameIdentity`（只收前後與內部空白、**不**大小寫摺疊）而非精確 `String ==`：
        // #296 已量過只差空白的近重複會穿透精確比對；#422 verify R1 四席一致指出第一版
        // 在 venue 上重造了那個較弱的副本。大小寫不摺疊是刻意的——WoS 全大寫 vs 正常
        // 大小寫正是本分割要裝的那種異寫（實測 32 筆遷移 variant 全是此形）。
        issues += AuthorizedNames.validateDisjointPartitions(authorized: authorized,
                                                             variant: variant, ownerKey: key)
        // **variant 的名字必須在 `names` 裡**（同 `authorized` 的既有立場）：
        // 兩個分割都是**對 `names` 的標記**，不是獨立的清單。
        //
        // **severity 在 #473 從 warning 提到 error。** 先前這段註解宣稱「同 `authorized`
        // 的既有立場」而 `authorized` 那邊是 `.error`——不是註解說謊就是程式說謊，而註解
        // 說的原則是對的。第二個理由更硬：`VenueResolver.resolve` 的提名**只從
        // `names.entries` 建 aliasMap**，所以提名正確性依賴 `variant ⊆ names`；而
        // `writeVenue` 只擋 error，warning 級的話孤兒 variant 寫得進去、提名靜默少一個
        // 候選——缺口偽裝成一次通過。2026-09-09 實測 live store 孤兒 variant **0 筆**，
        // 所以提級不拒絕任何既有記錄。
        //
        // **decode 期 vs 寫入期的不對稱是真的，而它的理由沒有被記下來**（#473 一併問的）：
        // person 的分割互斥在 `YAML.swift` 的 decode 就 fail-closed（整檔 quarantine），
        // venue 的兩條分割檢查都在寫入期。兩者的**後果**不同——decode 期拒絕會讓那筆
        // venue 從目錄裡整個消失，而一個分割標錯的 venue 仍然是一本可用的刊物。本輪
        // **不統一**：把 venue 移到 decode 期是遠比提 severity 大的行為改變（它把「寫不
        // 進去」換成「讀不出來」），值得它自己的裁決。這裡只記下差異與各自的後果，不
        // 替它發明一個原則。
        // **名字內容的不變式住在這裡**（#554 R4 verify，使用者裁決 D8）：canonical 形、無
        // 控制／格式字元、至少一個字母或數字、names 內無 canonical-相等對。R2→R4 三輪把這些
        // 閘裝在 `updateVenue` 的三個迴圈裡，R4 verify 指出 `addVenue` 與 `VenueBootstrap` 是
        // 同一欄位的另外兩個寫入者——`add-venue --names "Psychometrika "` 種下的髒條目會被
        // `--authorize` 升成 displayName、乾淨拼法永遠進不了。與本段上方 dated-variant 守衛的
        // 教訓同一句：守衛住在 validate → writeVenue 的交會處才擋得住所有路徑。
        // error 級——2026-09-12 實測 live store 485 筆 venue：非 canonical 0、含 Cf／Cc 0、
        // 無字母無數字 0、近重複對 0，提級不拒絕任何既有記錄。謂詞一份住
        // `NameIdentity.wellFormednessIssue`——#569 起它拒的集合＝輸出閘 `UnsafeToEmitScalar.contains` 扣掉私用區，所以兩個方向都為真：
        // 進得了 store 的名字輸出時安全，被拒的名字迴送時也被逃脫（R9 verify 第 2 列記過 #569 之前 TAG 字元原樣進錯誤訊息）。
        // 則數有上限（R16；R15 verify 第 15 列：同一函式的近重複與配對唯一性檢查都為「讀取路徑上對未信任的 store 內容跑」加了上限，
        // 這個迴圈與下方的近重複組卻逐筆無上限——`add_names` 無上限、無移除面）。其餘一句概括，概括句用自己的前綴、不進任何家族。
        var listedNames = 0, unlistedNames = 0
        for (label, list) in [("names", names.entries.map(\.value)), ("authorized", authorized), ("variant", variant)] {
            for n in list {
                if let why = NameIdentity.wellFormednessIssue(n) {
                    guard listedNames < listing.cap else { unlistedNames += 1; continue }
                    listedNames += 1
                    issues.append(ValidationIssue(
                        severity: .error,
                        message: Self.wellFormednessMessage(key: key, label: label, value: n, why: why)))
                }
            }
        }
        if unlistedNames > 0 {
            issues.append(ValidationIssue(
                severity: .error,
                message: "\(Entry.perRecordCapSummaryPrefix)：venue '\(displaySafeInvisible(key, max: 120))' 另有 \(unlistedNames) 個名字含不合法字元或形式、未列出"   // display-safe-exempt: 前綴是常量；Int
                       + "（每筆記錄最多列 \(Entry.perRecordWarningCap) 個——本檢查在讀取路徑上對未信任的 store 內容跑）"))   // display-safe-exempt: Int 常量
        }
        // **canonical-相等對**：同一個名字寫兩筆是自相矛盾的一種（哪一筆是「這個名字」？）。
        // `names` 有一個合法例外（R5 verify 第 4 列）：**沿革改回舊名**——`TimelineOf` 明寫同一 value
        // 可在多段，row 22 保留沿革正是為了它（Sankhyā 1933–1960 → 分刊 → 2002–2007 合回同名 → 再分）。
        // 豁免的判準：**兩段都作時間宣稱、且依 `segmentsAreDisjoint` 不相交**；任一段無時間宣稱（那筆說的
        // 是「現在」，與另一筆的「某段期間」必然重疊）或無從判定不相交，仍是近重複對。`authorized`／
        // `variant` 沒有時間軸，所以那兩張清單沒有例外（R5 只掃 names——第 11 列：`variant` 內兩筆完全
        // 相同通過 validate，工具不會造出、手改會）。
        //
        // **先以 canonical 鍵分組、只在同鍵組內比對**（R6 verify 第 21 列）：R6 是 O(n²) 且每對重算
        // canonical——`add_names` 無上限、無移除面，一個被灌進上萬個名字的 venue 之後每次寫入與每次
        // doctor／App 側欄都付分鐘級的代價。正常情況每組一筆，分組後是 O(n)。
        var groups: [String: [TemporalValue<String>]] = [:]
        var order: [String] = []
        for seg in names.entries {
            let k = NameIdentity.canonical(seg.value)
            if groups[k] == nil { order.append(k) }
            groups[k, default: []].append(seg)
        }
        // **每組最多逐一列 3 對，找滿就停**（R9 verify security 第 3 列）：本檢查在讀取路徑上對未信任的 store 內容跑
        // （`StoreHealth` → doctor／App），O(k²) 對、每對一則訊息——上萬筆同名段會在任何截斷生效之前撐爆記憶體。
        // 結論在第一對就定了（error），多列的只是說明；剩下的以「另至多 M 對未評估」概括（上界：未比對的對數，其中可能有
        // 合法的沿革豁免對，所以說「至多」不說「另有」；量的是**未評估**的對數——已評估而豁免的對同樣沒被列出，
        // R10 寫「未逐一列出」少算了它們，R10 verify regression 第 18 列）。
        // **求值也設上限**（R10 verify 五席同指：Codex 第 4、logic 第 8、requirements 第 13、security 第 15、regression 第 17 列）：
        // `listed` 只在非豁免對上遞增，一組全部成對豁免的同名沿革段仍跑滿 k(k−1)/2 次 `segmentsAreDisjoint`——真 binary
        // 4,500 段 20 秒、全綠，記憶體那一半關掉了、CPU 那一半原封不動。5,000 對 ≈ 100 筆同名段；超過即 error（fail-closed：
        // `add_names` 不帶時間欄位、造不出全豁免組，手改或匯入的 store 才造得出，而一本刊改回同名一百次不是真的沿革）。
        // 上限內的求值與 R10 逐位相同，verdict 不變。
        let pairsToList = 3
        let pairsToEvaluate = 5_000
        // **組數也有上限，而配額只數真的出聲的組**（R16 → R17，Claude 代裁 D48；R16 verify DA 第 2 列 HIGH、Codex／logic／security 同指：
        // R16 在判定該組有沒有違反**之前**就遞增——21 組合法的同名沿革段（每組兩段、時間不相交、零違反）讓 validate 憑空報一則 error、
        // `assertVenueWritable` 從此對這筆 venue **所有**寫入面關門，而前 20 組合法時第 21 組的真近重複整條被吞進概括句；同一函式的
        // 名字內容迴圈與 authorized／variant 分支都只在真的出聲時遞增，只有這一格反了，且與組內 `listed` 的既有紀律（只在非豁免對上
        // 遞增）自相矛盾）。每一組都照常求值（求值上限在組內：5,000 對），上限只管**列出**：有違反的組超過 20 的部分以一句概括，而
        // 被概括的每一組都真的違反。
        // **整筆記錄另有求值總量上限**（R18，Claude 代裁 D52；R17 verify requirements 第 5 列、regression 第 20 列、security 第 28 列：
        // R16 的配額在求值之前判斷，整筆記錄最壞 20 組 × 5,000 對 ＝ 100,000 次 `segmentsAreDisjoint`；R17 為了修「憑空報 error」把配額
        // 移到求值之後，總量變成隨組數線性成長——而這條路徑在讀取面對未信任內容跑）。總量＝R16 的那個常數；超過即 error（fail-closed，與組內
        // 上限同一個方向）並說出幾組沒評估。
        let pairsToEvaluatePerRecord = 100_000
        // **沿插入序、預算鎖存——與 person 側（`AuthorizedNames.validateNearDuplicates`）刻意不同**（R29；R28 verify 第 43／45 列）：這裡
        // 觸頂是 error、整筆拒絕，任何一組觸頂結果都相同，順序不影響任何人看得到什麼；person 側只計數，才需要小組先評估。
        var listedGroups = 0, unlistedViolating = 0, unlistedCapHit = 0, listedCapHit = 0
        var evaluatedTotal = 0, unevaluatedGroups = 0, budgetHit = false
        // 回傳值分兩個旗標（R27 D77；R26 verify Codex 第 5 列、logic 第 12 列：R26 回傳 `capHit && listed == 0`，那是 R11 為**措辭**定的旗標，
        // 拿它當「這一組的求值被截了嗎」用——一組列出 1–2 對違反、其餘評到 5,000 對上限時 `listedCapHit` 不遞增、整筆記錄零概括句、
        // `cappedRecords` 漏計；R26 的測試用 110 段全不相交、`listed == 0`，與缺陷互補而非覆蓋）：`capHit`＝求值被截、`violating`＝至少一對違反。
        // R28（R27 verify Codex 第 6 列、requirements 第 23 列）：`truncated`＝求值提前停止（列滿 `pairsToList` 對**或**達 `pairsToEvaluate`）——
        // 兩種提前離開都讓「另至多 M 對未評估」為真，都要進 `cappedRecords`；`capHit` 只管 5,000 那一個截點（措辭與 unlisted 的分類用它）
        func evaluateGroup(_ segs: [TemporalValue<String>]) -> (issues: [ValidationIssue], capHit: Bool, truncated: Bool, violating: Bool, evaluated: Int) {
            var out: [ValidationIssue] = []
                var listed = 0, evaluated = 0
                let total = segs.count * (segs.count - 1) / 2
                for i in segs.indices {
                    for j in segs.indices where j > i {
                        if listed == pairsToList || evaluated == pairsToEvaluate {
                            // 求值上限觸發時 listed 可以是 0——訊息用自己的開頭詞「同名段過多」（R11 verify regression 第 31 列：那一組
                            // 沒有任何一對被判定違反，`grep -c '近重複'` 不該把它算成近重複）；兩個上限同輪到頂時也說出上限（第 24 列）
                            let capHit = evaluated == pairsToEvaluate
                            out.append(ValidationIssue(
                                severity: .error,
                                message: "venue '\(displaySafeInvisible(key, max: 120))' 的 names \(capHit ? "同名段過多" : "近重複")「\(displaySafeInvisible(segs[i].value, max: 120))」共 \(segs.count) 筆同名段，"   // display-safe-exempt: Int；固定字串
                                       + "已評估 \(evaluated) 對（列出其中 \(listed) 對違反），另至多 \(total - evaluated) 對未評估"   // display-safe-exempt: Int
                                       + (capHit
                                          ? "——同名段超過逐對評估的上限（\(pairsToEvaluate) 對，約 100 筆）一律拒絕：請把同名沿革段收攏，或在 YAML 裡留一筆"   // display-safe-exempt: Int 常量
                                          : "——請在 YAML 裡留一筆（沿革改回舊名要兩段都帶不相交的時間）")))
                            return (out, capHit, true, listed > 0, evaluated)
                        }
                        evaluated += 1
                        let a = segs[i].range, b = segs[j].range
                        if Self.sameNameSegmentsCanCoexist(a, b) { continue }
                        listed += 1
                        let why = a.makesTemporalClaim && b.makesTemporalClaim
                            ? "兩段的時間重疊或無從判定不相交——同名的沿革段要一段有 end、另一段有 start，"
                              + "且前段的 end 早於後段的 start（同年或端點相等算重疊、粒度不同時以較粗的比），"
                              + "請在 YAML 裡修時間欄位或留一筆"
                            : "只差空白或正規化的兩個字串是同一個名字，請在 YAML 裡留一筆（沿革改回舊名要兩段都帶不相交的時間）"
                        out.append(ValidationIssue(
                            severity: .error,
                            // 近重複對的兩筆只差空白類或 NFC 形——`displaySafe` 不逃脫 NBSP／U+2000–200A 等 Zs，兩個字串會印成逐像素相同
                            // 而訊息叫人「留一筆」（R13 verify security 第 12 列、requirements 第 18 列）：以性質逃脫
                            message: "venue '\(displaySafeInvisible(key, max: 120))' 的 names 有兩筆近重複「\(displaySafeInvisible(segs[i].value, max: 120))」"
                                   + "與「\(displaySafeInvisible(segs[j].value, max: 120))」——\(why)"))   // display-safe-exempt: why 是本函式的兩句字面常量
                    }
                }
            return (out, false, false, listed > 0, evaluated)
        }
        for k in order {
            let segs = groups[k]!
            guard segs.count > 1 else { continue }
            let pairs = segs.count * (segs.count - 1) / 2
            if budgetHit || evaluatedTotal + min(pairs, pairsToEvaluate) > pairsToEvaluatePerRecord {
                budgetHit = true; unevaluatedGroups += 1; continue
            }
            let found = evaluateGroup(segs)
            evaluatedTotal += found.evaluated
            guard !found.issues.isEmpty else { continue }
            // 配額只數真的出聲的組（D48）；出聲的組分兩類，概括句分開數、分開說（D52；R17 verify requirements 第 4 列、logic 第 14 列：
            // R17 的概括句對只觸發組內求值上限的組說「已評估且真的違反」，兩句都假）
            guard listedGroups < listing.cap else { if found.capHit && !found.violating { unlistedCapHit += 1 } else { unlistedViolating += 1 }; continue }
            listedGroups += 1
            if found.truncated { listedCapHit += 1 }
            issues.append(contentsOf: found.issues)
        }
        if budgetHit {
            issues.append(ValidationIssue(
                severity: .error,
                message: "venue '\(displaySafeInvisible(key, max: 120))' 的 names 同名段求值總量已達上限（\(pairsToEvaluatePerRecord) 對，約 20 組各 100 筆同名段）："   // display-safe-exempt: Int 常量
                       + "另有 \(unevaluatedGroups) 組同名段未評估——一律拒絕：請把同名沿革段收攏，或在 YAML 裡留一筆"))   // display-safe-exempt: Int
        }
        // authorized／variant **也先以 canonical 分組**（D52；R17 verify logic 第 15 列、regression 第 21 列：R17 在這裡每一筆重複條目各
        // 遞增一次配額，四筆同鍵算三「組」，概括句的量詞對兩類不一致）：一組一則、佔一個名額，同鍵超過兩筆時說出筆數
        for (label, list) in [("authorized", authorized), ("variant", variant)] {
            var firstByKey: [String: String] = [:], dupsByKey: [String: [String]] = [:], keyOrder: [String] = []
            for n in list {
                let k = NameIdentity.canonical(n)
                if firstByKey[k] == nil { firstByKey[k] = n; keyOrder.append(k) } else { dupsByKey[k, default: []].append(n) }
            }
            for k in keyOrder {
                guard let dups = dupsByKey[k], let first = firstByKey[k] else { continue }
                guard listedGroups < listing.cap else { unlistedViolating += 1; continue }
                listedGroups += 1
                issues.append(ValidationIssue(
                    severity: .error,
                    message: "venue '\(displaySafeInvisible(key, max: 120))' 的 \(label) 有兩筆近重複「\(displaySafeInvisible(first, max: 120))」"   // display-safe-exempt: label 是本函式的字面常量
                           + "與「\(displaySafeInvisible(dups[0], max: 120))」\(dups.count > 1 ? "（同鍵共 \(dups.count + 1) 筆）" : "")"   // display-safe-exempt: Int
                           + "——只差空白或正規化的兩個字串是同一個名字，請在 YAML 裡留一筆"))
            }
        }
        // **一筆記錄一句概括**（R27 D77；R26 verify regression 第 42 列：R26 對同一筆記錄可以吐三句上限類訊息、其中兩句重複同一個數字，
        // `listedCapHit > 0 && !budgetHit` 時還說「有 0 組同名段未評估」）：未列出的兩類、已列出但被截的組、整筆總量擋掉的組，各自只在非零時出現。
        // 求值上限命中也要走 `perRecordCapSummaryPrefix`——否則 `StoreHealth.cappedRecords` 漏計、App 的「≥」不出現、doctor 的計數被當成精確值
        // （R26；R25 verify 第 23／31 列）。severity：有未列出的組（真違反或觸頂）是 error（與被概括的那幾組同級）；只有「已列出但被截」或整筆上限
        // 擋掉的組是 warning——整筆上限自己另有一則 error（上面那句），這一句是給 `cappedRecords` 讀的記號，不重複 fail-closed。
        if unlistedViolating + unlistedCapHit + listedCapHit + unevaluatedGroups > 0 {
            var parts: [String] = []
            if unlistedViolating > 0 { parts.append("另有 \(unlistedViolating) 組近重複（每一組都真的違反；部分組可能只評估到組內上限）未列出") }
            if unlistedCapHit > 0 { parts.append("另有 \(unlistedCapHit) 組同名段過多（求值到組內上限即拒，沒有一對被判定違反）未列出") }
            if listedCapHit > 0 { parts.append("已列出的組裡 \(listedCapHit) 組求值提前停止（列滿 \(pairsToList) 對違反、或達組內 \(pairsToEvaluate) 對的上限）") }
            if unevaluatedGroups > 0 { parts.append("\(unevaluatedGroups) 組同名段未評估（整筆記錄求值總量已達 \(pairsToEvaluatePerRecord) 對的上限）") }
            issues.append(ValidationIssue(
                severity: unlistedViolating + unlistedCapHit > 0 ? .error : .warning,
                message: "\(Entry.perRecordCapSummaryPrefix)：venue '\(displaySafeInvisible(key, max: 120))' 的 names／authorized／variant \(parts.joined(separator: "；"))"   // display-safe-exempt: 前綴是常量；parts 是本函式的字面常量＋Int
                       + "——\(listing.listingClause(unit: "組"))、組內至多評估 \(pairsToEvaluate) 對、整筆至多 \(pairsToEvaluatePerRecord) 對；本檢查在讀取路徑上對未信任的 store 內容跑"))   // display-safe-exempt: listing 的子句是字面常量＋Int；其餘是 Int 常量
        }
        // **配對唯一性的第二半有掃描面了**（#554 R14，Claude 代裁 D36；`zero-instance-guards` 第 27 列）：同一 work 上 ≥2 個
        // 正規化後不同的 confirmed literal——§3.5 那句 normative 的後半。第一半（同一 work 兩條 key 邊指同一 venue）住在
        // `Entry.validate()`（第 26 列），而真正造出第二半的路徑（work 合併把兩筆 work 的邊連同 verdict 併到一筆）結構上
        // 不會點亮第一半的燈（R13 verify DA 第 16 列）：R13 verify 之前這一半全庫零掃描面，只有 demote／repoint 撞上 D23 時才
        // 知道。warning 級（記錄合法可載入，失效的是判定逆轉的前提；處置是手改 YAML 留一筆，#572 落地前沒有工具面——與第 26
        // 列同一條理由）。
        // **掃描以位元組分兩類**（R15，Claude 代裁 D39；R14 verify Codex 第 3 列、requirements 第 5 列：D23 的拒絕
        // （`AkashicService.confirmedLiteral`）比**位元組**，而 R14 的掃描只算 `matchingKey` 不同的——只差大小寫或 NFC 形的兩筆
        // confirmed 讓 demote／repoint 必拒而 validate 零診斷，R14 寫的「鍵與 D23 同一把」是假的）：正規化後不同＝不變式
        // （§3.5）的違反；只差位元組＝重複的判定記錄（`appendIfAbsent`／`supersede`／合併遷移都以記錄鍵 `verdictRecordKey` 去重——confirmed 同層級時等同 `verdictEqualityKey`，
        // 工具面寫不出它——手改或舊 binary 寫的）。兩類同一家族前綴（`confirmedLiteralAmbiguityPrefix`，StoreHealth 用它篩）、
        // 措辭分開。則數有上限（`Entry.perRecordWarningCap`；R14 verify logic 第 16 列、security 第 18 列：本檢查在讀取路徑上對
        // 未信任的 store 內容跑，同一函式的近重複檢查為同一條理由剛加了上限）。
        // **「位元組」要真的是位元組**（R16，Claude 代裁 D42；R15 verify 第 1 列 HIGH、第 4／8 列）：R15 的去重寫 `$0.literal == p.literal`，
        // 而 Swift 的 `String ==` 是 canonical equivalence——NFC 與 NFD 的兩筆被收攏成一筆、`lits.count > 1` 放行、兩類 warning 都不出，
        // 而 D23 對同一筆記錄照拒。去重鍵改 UTF-8 位元組（`Set<[UInt8]>`，與 `confirmedLiteral`／`otherConfirmedLiterals` 同一把；
        // 順便把 R15 的 O(N²) `contains(where:)` 換成 O(N)——第 7 列）。混合情形（三筆裡兩筆只差位元組——第 23 列）第一類訊息也點名
        // 那一組，兩類的計數才對得上；概括句用 `Entry.perRecordCapSummaryPrefix`，不帶家族前綴（第 29 列：R15 讓 `StoreHealth` 把它算成一則）。
        // 儲存是首見序；第一類訊息列的是每個 matchingKey 的首見 literal、依 matchingKey 字典序（>5 時哪幾筆被印取決於鍵序，不是 YAML 順序），
        // 第二類訊息依首見序（R16 verify logic 第 26 列）
        var literalsByWork: [String: [(literal: String, key: String)]] = [:]   // work → 位元組相異的 confirmed literal（首見序）與其 matchingKey
        var seenBytesByWork: [String: Set<[UInt8]>] = [:]
        var workOrder: [String] = []
        for r in references where r.field == "resolution-confirmed" {
            guard let v = r.value, let p = ProvenanceReference.VerdictPairingValue.parse(v), p.holderKind == .work else { continue }
            if literalsByWork[p.holder] == nil { workOrder.append(p.holder) }
            if seenBytesByWork[p.holder, default: []].insert(Array(p.literal.utf8)).inserted {
                literalsByWork[p.holder, default: []].append((p.literal, NameNormalization.matchingKey(p.literal)))
            }
        }
        var listedWorks = 0, unlistedWorks = 0
        for w in workOrder {
            let lits = literalsByWork[w]!
            guard lits.count > 1 else { continue }
            guard listedWorks < listing.cap else { unlistedWorks += 1; continue }
            listedWorks += 1
            var firstByKey: [String: String] = [:]
            var countByKey: [String: Int] = [:]
            var keyOrder: [String] = []
            for l in lits {
                countByKey[l.key, default: 0] += 1
                if firstByKey[l.key] == nil { firstByKey[l.key] = l.literal; keyOrder.append(l.key) }
            }
            if keyOrder.count > 1 {
                let shown = keyOrder.sorted().prefix(5).map { "「\(displaySafeInvisible(firstByKey[$0]!, max: 120))」" }.joined(separator: "、")
                let dupGroups = keyOrder.sorted().filter { countByKey[$0]! > 1 }
                let byteDup = dupGroups.prefix(5)
                    .map { "「\(displaySafeInvisible(firstByKey[$0]!, max: 120))」另有 \(countByKey[$0]! - 1) 筆" }   // display-safe-exempt: Int
                // 截在 5 組時要揭露（R16 verify requirements 第 12 列：靜默截斷讓「兩類的計數對得上」從第 6 組起為假）
                let dupNote = byteDup.isEmpty ? "" : "；其中 " + byteDup.joined(separator: "、")   // display-safe-exempt: byteDup 逐項 displaySafeInvisible
                    + (dupGroups.count > 5 ? "…共 \(dupGroups.count) 組" : "") + "只差位元組的重複記錄"   // display-safe-exempt: Int
                issues.append(ValidationIssue(
                    severity: .warning,
                    message: "\(Self.confirmedLiteralAmbiguityPrefix)：venue '\(displaySafeInvisible(key, max: 120))' 對 work「\(displaySafeInvisible(w, max: 120))」持有 \(keyOrder.count) 個正規化後不同的 confirmed literal（"   // display-safe-exempt: 前綴是常量；Int
                           + shown + (keyOrder.count > 5 ? "…" : "")   // display-safe-exempt: shown 由上一行逐項 displaySafeInvisible 組成
                           + "）——verdict 不帶 index，resolve-venues 的 demote／repoint 對這筆 work 會被拒（D23）；修法是手改 YAML 留一筆（#572 落地前沒有工具面）"
                           + dupNote   // display-safe-exempt: 見 dupNote
                           // 第一類也要指路（R27；R26 verify logic 第 11 列：D71 的限定詞只加在第二類，而本分支的 dupNote 點名的那幾組可以帶相反的 judgement）
                           + (dupNote.isEmpty ? "" : "——本掃描只比 literal：只差位元組的那幾筆 judgement／rests-on 若不同，「重複的判定記錄」那一族會另報一則，留一筆之前先看它（R27）")))
            } else {
                let shown = lits.prefix(5).map { "「\(displaySafeInvisible($0.literal, max: 120))」" }.joined(separator: "、")
                issues.append(ValidationIssue(
                    severity: .warning,
                    message: "\(Self.confirmedLiteralAmbiguityPrefix)：venue '\(displaySafeInvisible(key, max: 120))' 對 work「\(displaySafeInvisible(w, max: 120))」持有 \(lits.count) 筆只差位元組的 confirmed literal（"   // display-safe-exempt: 前綴是常量；Int
                           + shown + (lits.count > 5 ? "…" : "")   // display-safe-exempt: shown 由上一行逐項 displaySafeInvisible 組成
                           + "）——正規化後是同一個配對（重複的判定記錄——工具面以記錄鍵去重、寫不出它：是手改、舊 binary 寫的，或由 rename 從舊鍵原樣帶過來），"
                           + "而 D23 的拒絕比位元組，resolve-venues 的 demote／repoint 對這筆 work 同樣會被拒；修法是手改 YAML 留一筆——"
                           + "本掃描只比 literal：兩筆的 judgement／rests-on 若不同，「重複的判定記錄」那一族會另報一則，留一筆之前先看它（R26 D71）"))
            }
        }
        if unlistedWorks > 0 {
            issues.append(ValidationIssue(
                severity: .warning,
                // 正文刻意不引家族前綴的字面：guards 第 27 列的 `grep -c '同一 work 多個 confirmed literal'` 才真的不含概括句（E2E 抓到 21）
                message: "\(Entry.perRecordCapSummaryPrefix)：venue '\(displaySafeInvisible(key, max: 120))' 另有 \(unlistedWorks) 筆 work 未列出"   // display-safe-exempt: 前綴是常量；Int
                       + "（同樣對同一筆 work 持有多個 confirmed literal；每筆記錄最多列 \(Entry.perRecordWarningCap) 筆——本檢查在讀取路徑上對未信任的 store 內容跑）"))   // display-safe-exempt: Int 常量
        }
        let known = Set(names.entries.map(\.value))
        let orphan = variant.filter { !known.contains($0) }.sorted()
        if !orphan.isEmpty {
            issues.append(ValidationIssue(
                severity: .error,
                message: "venue '\(displaySafeInvisible(key, max: 120))' 的 variant "
                       + "「\(displaySafeInvisible(orphan.joined(separator: "、"), max: 200))」"
                       + "不在 names 裡——分割是對 names 的標記，不是獨立清單"))
        }
        // **variant 不得帶時間欄位**（#422 spec：「Names listed in the `variant` partition
        // SHALL NOT carry temporal fields」＋ Scenario「A variant carrying a date fails
        // validation」）。異寫法沒有「何時起生效」可言——問 `PLoS One` 何時開始是
        // `PLOS ONE` 的異寫，不是一個關於世界的問題；時間欄位保留給沿革。這是 error：
        // 同一筆記錄同時斷言「這是異寫」與「這是某段期間的刊名」是自相矛盾。
        // #422 verify R1 實測第一版零實作——遷移的「帶時間整筆跳過」只保證遷移自己
        // 不造出這種記錄，擋不了手改 YAML 與未來寫入面；守衛住在 validate → writeVenue
        // 的交會處才擋得住所有路徑。判準與遷移共用 `DateRange.makesTemporalClaim`。
        let variantSet = Set(variant)
        let datedVariants = names.entries
            .filter { variantSet.contains($0.value) && $0.range.makesTemporalClaim }
            .map(\.value)
        if !datedVariants.isEmpty {
            issues.append(ValidationIssue(
                severity: .error,
                message: "venue '\(displaySafeInvisible(key, max: 120))' 的 variant "
                       + "「\(displaySafeInvisible(datedVariants.joined(separator: "、"), max: 200))」"
                       + "帶時間欄位——異寫法沒有生效期間；時間欄位是沿革的，二者擇一"))
        }
        issues += IdentifierDiagnostics.nonNormal(issn, field: "venue.issn")
        // 認不出的 ISSN 角色**保留原值並報出來**（#394 verify）——不猜、也不靜默丟。
        // 形狀與上一行的非正規形診斷同構：讀取面寬容、`validate` 出聲。
        for i in issn where i.qualifierRaw != nil && i.medium == nil {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "venue.issn「\(displaySafeInvisible(i.normalized, max: 40))」的 qualifier"
                       + "「\(displaySafeInvisible(i.qualifierRaw ?? "", max: 60))」不是 ISSN 標準的"
                       + "三個角色（print／electronic／linking）——原值已保留，"
                       + "但 medium 未判定；改成標準寫法即可（例：Online → electronic）"))
        }
        for f in unknownFields {
            issues.append(ValidationIssue(severity: .warning,
                message: "未知欄位「\(displaySafeInvisible(f.key, max: 120))」——可能由較新版本寫入（已保留；升級 binary 或檢查 typo）"))
        }
        return issues
    }

    /// 一個字串違反名字內容不變式時的訊息（#554 D8）。**單一定義**：`validate()` 用它組訊息，`VenueNameRepair`（#575）用它認出
    /// 哪些 error 是逐字串的、它已經自己具名過——兩邊若各寫一份格式，修復報告會對同一個字串說兩次、而且哪天分岔了沒有東西會紅。
    static func wellFormednessMessage(key: String, label: String, value: String, why: String) -> String {
        "venue '\(displaySafeInvisible(key, max: 120))' 的 \(label)「\(displaySafeInvisible(value, max: 120))」\(why)"   // display-safe-exempt: label 是呼叫端的字面常量（names／authorized／variant）；why 是 NameIdentity 的固定訊息（含 U+ 十六進位，非 store 字串）
    }

    /// 同名（canonical 相等）的兩段 `names` 能不能並存——沿革改回舊名的豁免：**兩段都作時間宣稱、且依
    /// `segmentsAreDisjoint` 不相交**。`validate()` 的近重複檢查與 venue 合併（#565：被併者同名的一段能不能搬進
    /// 倖存者）共用這一份——兩處若各寫一份，合併會放行一段寫入閘隨即拒絕的名字，或拒絕一段其實合法的沿革。
    public static func sameNameSegmentsCanCoexist(_ a: DateRange, _ b: DateRange) -> Bool {
        a.makesTemporalClaim && b.makesTemporalClaim && segmentsAreDisjoint(a, b)
    }

    /// 沿革豁免用的「不相交」——**保守方向**，與 `DateRange.overlaps` 刻意不同（R6 verify 第 9／35／47 列）。
    /// `overlaps` 是給提醒／守衛用的（多報安全），而這裡是**放行**條件，第一次拿它當放行就露出兩個洞：
    /// 字串比較對混合粒度 fail-open（`end: "1960"` < `start: "1960-06"` 判「在前」，而 1960 年涵蓋
    /// 1960-06），且 attested-only／`endedUnknown` 段根本沒有可比的端點卻被訊息說成「修時間欄位」。
    /// 判準：一段要有 `end`、另一段要有 `start`，以兩者中較粗的粒度截斷後**嚴格**小於（同年、端點相等
    /// 都算重疊——spec 的銜接年慣例 `end: 2003`／`start: 2003` 對**同名**段因此被拒，那是刻意的：同名
    /// 的兩段在同一年並存，讀者分不出哪一筆是那一年的名字）。
    static func segmentsAreDisjoint(_ a: DateRange, _ b: DateRange) -> Bool {
        // **兩端都要是 ISO 8601 前綴**（R7 verify 第 2／3／7 列，三席）：venue `names` 的日期 decode 不驗
        // （#85）、`dateFieldAnomalies` 不掃 venue，一個手改的 `2003-1`／`民國49`／`1960 ` 既沒人報、又能解鎖
        // 豁免——而這是放行條件。`ISO8601Prefix.compatible` 的 doc 早寫著「非 ISO 前綴一律當成不相容」，
        // 同一條先例。三種定寬形（YYYY／YYYY-MM／YYYY-MM-DD）讓 `min(count)` 的截斷自動落在分隔點。
        func before(_ end: String?, _ start: String?) -> Bool {
            guard let e = end, let s = start, ISO8601Prefix.isValid(e), ISO8601Prefix.isValid(s) else { return false }
            let n = min(e.count, s.count)
            return String(e.prefix(n)) < String(s.prefix(n))
        }
        // **兩段本身都要是有效區間**（R11 verify Codex 第 3 列）：R7 只驗參與比較的 `a.end`／`b.start`，`{start: 2000, end: 1900}`
        // 對 `{1950–1960}` 以 `"1900" < "1950"` 解鎖豁免——拿一個倒置的無效區間當沿革。在場的每個端點都要是 ISO 前綴、且
        // start 以較粗粒度截斷後 ≤ end；證明不了區間有效就不授予豁免（放行條件 fail-closed，與 R7 同一方向）。
        return segmentIsWellFormed(a) && segmentIsWellFormed(b)
            && (before(a.end, b.start) || before(b.end, a.start))
    }

    /// 在場的端點都是 ISO 8601 前綴，且 `start` 不晚於 `end`（較粗粒度截斷後比較；同年內的細粒度 `end` 合法）。
    static func segmentIsWellFormed(_ r: DateRange) -> Bool { endpointIssue(r) == nil }

    /// `segmentIsWellFormed` 不成立時的一句說明（回 nil 即成立）。判準只有這一份——沿革豁免的放行條件（`segmentsAreDisjoint`）與
    /// 寫入面在寫之前的輸入檢查（`nameSegmentRangeIssue`）各自呼叫它，兩處不會對「這個區間有效嗎」給出不同的答案。
    /// 成功路徑不配置任何東西、不建陣列（`segmentsAreDisjoint` 在同名組的求值迴圈裡最多跑 100,000 次）。
    static func endpointIssue(_ r: DateRange) -> String? {
        func notISO(_ label: String, _ p: String) -> String {
            "\(label)「\(displaySafeInvisible(p, max: 40))」不是 ISO 8601 前綴（YYYY、YYYY-MM、YYYY-MM-DD；月 01–12、日 01–31）"   // display-safe-exempt: label 是本函式的字面常量
        }
        if let p = r.start, !ISO8601Prefix.isValid(p) { return notISO("start", p) }
        if let p = r.end, !ISO8601Prefix.isValid(p) { return notISO("end", p) }
        if let s = r.start, let e = r.end {
            let n = min(s.count, e.count)
            if String(s.prefix(n)) > String(e.prefix(n)) {
                return "start「\(displaySafeInvisible(s, max: 40))」晚於 end「\(displaySafeInvisible(e, max: 40))」（以兩者較粗的粒度截斷後比較）——起訖倒置的區間不是一段沿革"
            }
        }
        return nil
    }

    /// 一段 `names` 的時間欄位能不能寫進去（#675，`update-venue --edit-name-segment` 在寫之前的輸入檢查）——回 nil 表示可以，
    /// 否則是一句說明。判準：欄位之間不矛盾（`DateRange.contradictionDescription`，YAML 邊界用的同一份）、`start`／`end` 是有效區間
    /// （`endpointIssue`）、`attested` 的每個觀測點是 ISO 8601 前綴。
    ///
    /// **這是寫入面的輸入檢查，不是 store 的不變式**：載入端對 venue `names` 的日期不驗（#85，`dateFieldAnomalies` 也不掃 venue），
    /// 手改出來的非 ISO 值照樣載入——工具面只是不替它造出新的一筆。要不要把它升成 `validate()` 的 error 是另一個裁決（會讓
    /// 既有的手改值從「載入得了」變成「所有寫入被拒」）。
    public static func nameSegmentRangeIssue(_ r: DateRange) -> String? {
        if let why = r.contradictionDescription { return why }
        if let why = endpointIssue(r) { return why }
        for point in r.attested where !ISO8601Prefix.isValid(point) {
            return "attested 的觀測點「\(displaySafeInvisible(point, max: 40))」不是 ISO 8601 前綴（YYYY、YYYY-MM、YYYY-MM-DD；月 01–12、日 01–31）"
        }
        return nil
    }

    /// 對外可稱呼的名稱：authorized 書寫系統相符者 → 任一 authorized →
    /// 沿革的當前名稱（`names.current`）→ **序列化第一筆** → key。
    ///
    /// **第四階在 #475 從「`names.current`」改成「序列化第一筆」，而且只在時間軸不帶
    /// 任何時間宣稱時。** `TimelineOf.current` 在全段無 `start` 時取的是**序列化最後
    /// 一筆**——那是實作細節，沒有人裁決過它該當顯示名。實測三筆 unclassified venue
    /// 因此顯示成「維基百科」「SEP」「…Academia Sinica NEW SERIES」（#422 verify logic 3）。
    ///
    /// 取第一筆的理由不是「第一筆比較好」，是**它是唯一一個有人選過的位置**：
    /// `add-venue --names A B` 的 A 是使用者先打的那個，而 `VenueBootstrap` 在 #563 之前建檔時設
    /// `authorized: [names[0]]` ——同一個慣例（#563 起它留空，顯示名由本階取同一個名字，顯示不變）。與 `identity-is-judged-not-matched`
    /// 對齊的方式是：顯示名不是判定，但**不該由序列化順序偷偷代替判定**；沒有
    /// authorized 時退回「使用者先寫的那個」比退回「檔案裡排最後的那個」誠實。
    ///
    /// **時間軸真的帶沿革時仍走 `current`**——那時「當前有效名稱」是一個關於世界的
    /// 事實，不是排列的副產品。判準與遷移共用 `DateRange.makesTemporalClaim`。
    public var displayName: String { displayName(in: nil) }

    public func displayName(in script: WritingSystem?) -> String {
        if let script, let hit = authorized.first(where: { WritingSystem.of($0) == script }) {
            return hit
        }
        if let a = authorized.first { return a }
        let dated = names.entries.contains { $0.range.makesTemporalClaim }
        if dated, let c = names.current?.value { return c }
        return names.entries.first?.value ?? key
    }
}

/// 從書目字串欄位推導 venue literal ref 的**唯一**對映（design D4）。
///
/// migration 回填與兩個 importer 共用本函式——兩份對映清單會分岔
/// （`lossless-intake` 的 consumedColumns 教訓同型），所以只有這一份。
/// 只產生 `.literal`（`literal-first-then-key`：進庫不猜 key）；順序帶語意
/// （主要載體在前）；type 推定不寫進 ref，歸戶時人裁。
public enum VenueDerivation {
    /// `booktitle` 是**載體**而非書名的 entry type（封閉列舉，現有 2 個）。
    ///
    /// 判準是 #324 的 §11 那一條：**它決定了哪些欄位存在**。
    ///
    /// | 型別 | `booktitle` 是什麼 | 收不收 | 理由 |
    /// |---|---|---|---|
    /// | `.conferenceSession` | 會議名／論文集名 | ✅ | 論文集論文的 booktitle 是載體（`VenueMigrationTests.testProceedingsBooktitleAndPublisher` 釘住：會議與出版社**各自**成為一個 venue）。**#417 R1 曾據「`INPROCEEDINGS` 含 `PUBLISHER`」把它移除，被那條測試抓到並還原**——出版社不是 venue 持不住的東西，它自己就是一個 venue |
    /// | `.referenceWorkEntry` | 參考工具書名 | ✅ | 持續出版的線上參考工具，沒有逐卷編者（#339，2026-08-23 裁決） |
    /// | `.bookChapter` | **書名** | ❌ | 編著索取 `BOOKTITLE + EDITOR + PUBLISHER`（APA7 §9.28），venue 結構上持不住——#324 明文關掉這條路 |
    ///
    /// **不得依性質相似類推第三個**：`.referenceWorkEntry` 之所以進來，不是因為它「看起來
    /// 像 proceedings」，是因為對它做了與 #324 同一個判準的獨立評估，而答案不同。
    /// #324 關掉的是**編著**那條路，不是「凡是 booktitle」。
    ///
    /// ## 這條禁令能執行到什麼程度（#414，2026-08-23 量測後改寫）
    ///
    /// 跨模型審查指出：上面那句禁令**沒有可機械執行的判準程序**——下一個線上百科／
    /// 辭典型別仍只能靠人判斷「像不像」。那是對的，而先前這段散文沒有承認它。
    ///
    /// 現在有一個**部分**的對應物：`Entry.validate()` 對「本表成員卻帶 `editor`」出聲。
    /// 它把 #324 排除編著的那個結構性理由（`Venue` 沒有編者欄位，持不住）變成對成員的
    /// 可執行約束。實測 54 筆成員記錄（37 conference-session ＋ 17 reference-work-entry）
    /// 零筆觸發，全 corpus 帶 `editor` 的只有 2 筆、全是 `.bookChapter`——正是被排除的
    /// 那一個。
    ///
    /// **兩個成員在「booktitle 是否在場」上落在光譜兩端**（#414 R1 自審量測）：
    /// 37 筆 `conference-session` **零筆**帶 booktitle（它們用 `eventtitle`／`venue`），
    /// 17 筆 `reference-work-entry` **全部**帶。所以守衛的訊息分兩支——一律說
    /// 「venue 持不住編者」會對前者斷言一個沒發生的推導。**前件不因此收窄**：
    /// §11 判準問的是型別，不是個別記錄。
    ///
    /// **它是必要條件不是充分條件**（同 `apa7-is-the-work-floor` 對 113 例的立場）：
    /// 一個新型別即使不帶 `editor` 也未必該進表，那一步仍是人工裁決。所以這段不再說
    /// 禁令「有程序」——它擋掉的是**已知會錯**的那一類，不保證通過的都對。
    ///
    /// **上表原本還有一個理由被量測否掉**：`.referenceWorkEntry` 那列曾寫「沒有逐卷編者
    /// 與**同義的出版社**」。後半是假的——`VenueType` 本身就有 `.publisher`，而下面的
    /// `literals(for:)` 第三個分支無條件把 publisher 變成另一個 venue literal。出版社不是
    /// 持不住，是它自己就是一個 venue（全 corpus 82 筆帶它）。該半句已刪。
    ///
    /// **#414 方向 1 已做，而它不需要新表**（2026-08-24 量測推翻了原本的判斷）。
    /// 原本的顧慮是「讓成員資格由欄位契約推導要新增第三張必要欄位表」，而
    /// `apa7-is-the-work-floor` 記過三張表會各自分岔。實測既有的
    /// `requiredFields(for:)` ＋ `recommendedFields(for:)` **就能區辨**——
    /// `INCOLLECTION` 的 recommended 含 `EDITOR,PUBLISHER`，本表兩個成員都不含。
    ///
    /// 判準因此有了程式層對應物：`BooktitleCarrierDerivationTests` 逐型別比對
    /// 「契約含 `BOOKTITLE` 且不含 `EDITOR`」與本表，**16/17 相符**。
    ///
    /// **判準只排除 `EDITOR`**。曾經多一個 `¬PUBLISHER`，而那與本檔下方
    /// `literals(for:)` 的第三個分支矛盾——它無條件把 publisher 變成另一個 venue
    /// literal。#417 R1 依那個錯誤子句改了表，被 `VenueMigrationTests` 抓到（見上表）。
    ///
    /// 守衛住在測試而非產品程式，因為 `VenueDerivation` 在 `AkashicCore` 而欄位契約在
    /// `AkashicExport`——讓 core 讀 export 會把依賴方向倒過來。集合維持人工維護，
    /// 但**判準可檢查**，這正是 #414 要的：不是集合被自動生成。
    ///
    /// **唯一的不合是具名例外，而它是「契約不完整」而非「表錯了」**：`.conferenceSession` 的契約
    /// （`PRESENTATION`）**完全沒有 `BOOKTITLE`**——它的容器是 `EVENTTITLE`。與資料層
    /// 互相印證：37 筆 conference-session 零筆帶 booktitle。也就是說它在本表的成員資格
    /// **目前對任何一筆記錄都不生效**；留著是為了「論文集中的論文」那種形狀，而
    /// APA7 §10.5 把它與「會議發表」併在同一節，`WorkType` 也只給了一個格子。
    /// **例外的退場條件是可執行的**：`INPROCEEDINGS` 的契約含 `BOOKTITLE` 而**不含**
    /// `EDITOR`，所以正向哪天改送它（#417 的方向 2），現行判準會自動接受，
    /// `namedException` 即可清空。那條斷言在測試裡。
    ///
    /// 「該不該拆 `.conferenceSession` 這個型別」仍是建模裁決（#417），本表不預判。
    ///
    /// **那個已知缺口已於 2026-08-23 由 #409 關閉。** 它原本寫著：3 筆 SEP 條目的型別是
    /// `.bookChapter`，與這些維基條目是同一種東西，但把 `.bookChapter` 加進本表會把 14 筆
    /// 真正的編著章節一起掃進來——所以要修的是**它們的型別**（當時的 `.wikipediaEntry`
    /// 這個名字對 SEP 過窄）。
    ///
    /// #409 就是去修那個型別的：`.wikipediaEntry` → `.referenceWorkEntry`。那 3 筆一併改
    /// 型別後即走進本表，歸戶到 `stanford-encyclopedia-of-philosophy`。
    ///
    /// **這段保留而不刪**：#324 為什麼排除 `.bookChapter`、以及「同一種東西卻因型別標籤
    /// 而分流」曾經是個真問題——那是本表判準的實例，刪掉會讓下一個人重新踩一次。
    public static // #325 階段二：三個字串猜測（"inproceedings"／"proceedings"／"conference"）
        // 收斂成**一個列舉值**。實測舊值域只出現過 `inproceedings`（4 筆），另兩個
        // 從未被任何 importer 寫入——它們是防禦性猜測，而封閉列舉讓猜測不再必要。
        let booktitleCarrierTypes: Set<WorkType> = [.conferenceSession, .referenceWorkEntry]

    public static func literals(for entry: Entry) -> [VenueRef] {
        var out: [String] = []
        if let j = entry.fields["journaltitle"], !j.isEmpty { out.append(j) }
        if booktitleCarrierTypes.contains(entry.type),
           let b = entry.fields["booktitle"], !b.isEmpty, !out.contains(b) {
            out.append(b)
        }
        if let p = entry.fields["publisher"], !p.isEmpty, !out.contains(p) {
            out.append(p)
        }
        return out.map { .literal($0) }
    }
}

// MARK: - 刪掉名字段的前提（#675／#565 R1 verify）

extension Venue {
    /// 刪掉 `names` 的某幾段之後會出事的原因。封閉列舉，順序就是檢查順序。
    public enum NameSegmentRemovalBlocker: Equatable {
        /// 刪完 venue 沒有任何名字（venue 至少要有一個名字，`add_venue` 同）。
        case noNamesLeft
        /// 被刪光的名字還在 `authorized`（改對外形是判定，程式不替人改）。
        case authorized(name: String)
        /// 被刪光的名字還在 `variant`（孤兒 variant 是 error）。
        case variant(name: String)
        /// 被刪光的名字有 `field: names` 的 reference 指著它（provenance 成孤兒、寫入會被拒）。
        case pinnedByReferences(name: String, count: Int)
        /// 被刪光的名字有名字分類的判定記錄指著它，而**最後一筆不是「撤回」**（#564：記錄錨定 names，名字消失它們就成孤兒；人說過的判定還成立）。
        /// 最後一筆是撤回的不擋——名字連同它的記錄一起刪（使用者 2026-10-02 裁決 #564 第 2 點；`removingRecords` 列出那幾筆）。
        case judgementHistory(name: String, count: Int)
    }

    /// 刪掉 `names.entries` 裡位置在 `removing` 的那幾段之後，第一個會出事的原因；`nil`＝可以刪。
    ///
    /// **只有這一份判準**：`update-venue --edit-name-segment` 的 `remove` 以它拒絕（逐條訊息在那邊），venue 合併的 #565 拒絕訊息以它決定
    /// 要不要推薦 `remove`——兩處各寫一份的話，訊息推薦的路會被編輯面拒絕而沒有人發現（#675 R1 verify 第 12 列：最常見的形狀——衝突的名字
    /// 是被併者的對外形或唯一的名字——訊息推 `remove`，編輯面必拒）。一個名字只有在**它的每一段都被刪掉**時才算消失；相等看 canonical。
    public func nameSegmentRemovalBlocker(removing: Set<Int>) -> NameSegmentRemovalBlocker? {
        let kept = names.entries.enumerated().filter { !removing.contains($0.offset) }.map(\.element)
        guard !kept.isEmpty else { return .noNamesLeft }
        let remaining = Set(kept.map { NameIdentity.canonical($0.value) })
        var seen = Set<String>()
        for e in names.entries {
            let k = NameIdentity.canonical(e.value)
            guard !remaining.contains(k), seen.insert(k).inserted else { continue }
            if authorized.contains(where: { NameIdentity.canonical($0) == k }) { return .authorized(name: e.value) }
            if variant.contains(where: { NameIdentity.canonical($0) == k }) { return .variant(name: e.value) }
            let pinned = references.filter { $0.field == "names" && $0.value.map { NameIdentity.canonical($0) == k } == true }.count
            if pinned > 0 { return .pinnedByReferences(name: e.value, count: pinned) }
            let judged = NameClassificationRecord.allRecords(in: references, name: e.value).count
            if judged > 0, NameClassificationRecord.latestAction(in: references, name: e.value) != .withdraw {
                return .judgementHistory(name: e.value, count: judged)
            }
        }
        return nil
    }

    /// 刪掉 `names.entries` 裡位置在 `removing` 的那幾段之後，**整個消失**的名字的名字分類記錄——`nameSegmentRemovalBlocker` 放行的前提下，
    /// 它們的最後一筆都是「撤回」，隨名字一起刪（#564 第 2 點）。相等看 canonical，與 blocker 同一把。
    public func classificationRecordsRemoved(removing: Set<Int>) -> [ProvenanceReference] {
        let remaining = Set(names.entries.enumerated().filter { !removing.contains($0.offset) }.map { NameIdentity.canonical($0.element.value) })
        var seen = Set<String>()
        var out: [ProvenanceReference] = []
        for e in names.entries {
            let k = NameIdentity.canonical(e.value)
            guard !remaining.contains(k), seen.insert(k).inserted else { continue }
            out += NameClassificationRecord.allRecords(in: references, name: e.value)
        }
        return out
    }
}
