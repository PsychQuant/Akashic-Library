import Foundation
import Observation
import AkashicCore
import AkashicStoreIO
import AkashicIndex

/// App 的中心狀態：載入/篩選/衍生層編輯/rename。
/// 寫入邊界與 MCP 相同（衍生層 + rename + orphan 裁決）；寫後 reload + reindex。
@Observable
public final class AppState {
    /// #18 多檔案：switchFile 時重指（session-scoped；不寫 config）。
    public private(set) var root: URL
    /// registry key（#101）。**與 root 同生共死**——它決定衍生 index 的**命名與位置**：
    /// 有 key → `<akashic home>/index/<key>.sqlite`；nil → in-store `.akashic/index.sqlite`。
    ///
    /// 注意這**不等於**「index 一定在 store 之外」：預設 store 的 root 就是 akashic home
    /// （`~/.akashic`），所以它的 index 字面上仍在 store root 內（`~/.akashic/index/`）。
    /// 分離的實益是「不在 canonical 樹裡、且有名字」，不是路徑上的包含關係。
    ///
    /// 曾經 App 只保留 root、丟掉 key，於是它對**已註冊**的 store 也走 keyless 路徑：
    /// 每次寫入後的 `reindexAndReload()` 會在 store root 內重建一份 in-store index，
    /// 而 CLI / MCP 讀的是 `index/<key>.sqlite`——同一個 store 兩份索引各自為政，且
    /// 使用者刪掉 `.akashic/` 之後只要開 App 編輯一次就長回來。
    public private(set) var storeKey: String?
    let configURL: URL
    /// config 的 files registry（App 端唯讀視圖；load() 時同步刷新）。
    public private(set) var availableFiles: [RegisteredFile] = []

    public private(set) var entries: [Entry] = []
    public private(set) var people: [Person] = []
    /// Library registry（#13 membership views）
    public private(set) var libraries: [Library] = []
    public private(set) var quarantined: [QuarantinedFile] = []
    /// #31：含未知欄位（較新 binary 寫入）的檔案清單。與 quarantined 並列而非合併——
    /// 語意完全不同：quarantined 是「這個檔壞了、沒載入」，unknown-field 是
    /// 「這個檔**正常載入且完整保留**，只是本 binary 看不懂其中一部分」。
    /// 合併會讓使用者以為資料出事了。
    public private(set) var unknownFieldFiles: [String] = []

    /// store 的唯讀健康事實（#263）。`nil` ＝ 還沒 load 過。
    ///
    /// **與 `doctor()` 共用同一條實作路徑**（`LibraryStore.health(from:)`）。App 是
    /// 取代 Zotero 的主要 UI（`replace-endnote-and-zotero`）——只用 App 的使用者
    /// 先前永遠不會知道 audit trail 正在腐爛。
    public private(set) var health: StoreHealth?
    /// 每次 load() 遞增。App 層 model（People/Quarantine/Graph）以此為
    /// re-create 訊號，外部變更（FileWatcher reload）才會反映到快取清單。
    public private(set) var reloadCount: Int = 0
    /// 畫面與索引的共同輸入。觀察者只需在整份資料套用完畢後看 reloadCount。
    @ObservationIgnored private(set) var loadedRecords: LibraryIndex.Records?
    @ObservationIgnored private var awaitingOwnChange = false
    /// 最近一次外部變更同步的時間（FileWatcher 觸發）。UI 以此顯示
    /// 「外部變更已同步」提示——App 是 write-through 模型（沒有草稿緩衝），
    /// 外部覆蓋不會遺失使用者輸入，但要讓使用者知道畫面剛被外部更新。
    public private(set) var lastExternalSyncAt: Date?
    /// App 的寫入寫進 `entities/`、搬移後的 legacy 拷貝沒刪掉時收到的那幾筆（#708）。`nil`＝沒有要清的。
    ///
    /// 使用者 2026-09-30 裁決：動作照常算成功，另以非阻斷的提示列出要清的 legacy 檔——與 CLI／MCP／import-zotero 的
    /// `writtenWithLegacyCopy`（#705）同一個說法。累積到使用者按「知道了」（`dismissLegacyCopyNotice`）為止；每次 `load()` 拿掉
    /// legacy 檔已經不在的那幾筆；切換檔案時清空（它列的是舊 universe 的路徑）。
    public private(set) var legacyCopyNotice: LegacyCopyNotice?

    public var searchText: String = ""
    public var filterType: String?
    public var filterTag: String?
    public var filterJournal: String?
    /// 選定的 library view（#13）；nil＝全集
    public var filterLibrary: String?
    /// People 裁決台 session 內 skip 的候選 id（三段 pinned 形 `citekey:authorIndex:personKey`，R4-8 起）。
    /// 放這裡（session 生命週期）而非 PeopleResolveModel——model 會被
    /// `.task(id: reloadCount)` 重建，集合放 model 內會在每次 reload 後歸零。
    public var skippedPeopleCandidates = Set<String>()

    /// 環境變數視圖（#101）。**存在的唯一理由是可測試性**：已註冊 store 的 index 位置由
    /// `AKASHIC_HOME` 決定，若這裡寫死 `ProcessInfo.processInfo.environment`，任何測試只要
    /// 帶 key 就會去重建**使用者真實的** `~/.akashic/index/<key>.sqlite`。
    /// （這不是假想——本欄位正是在 #101 verify 時被這樣打中一次才補上的。）
    let environment: [String: String]

    public init(root: URL, key: String? = nil,
                configURL: URL? = nil,
                environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.root = root
        self.storeKey = key
        self.environment = environment
        // **configURL 必須與 environment 同源**（#101 verify R2）。從前它預設
        // 寫死真實家目錄的常數（已於 #110 移除）——它**不認 `AKASHIC_HOME`**，
        // 而 `environment` 決定 index 住哪。兩者於是可以指向不同的 home：
        // 設了 `AKASHIC_HOME` 時，開機由 env-aware 的 `resolveDetailed` 解析 root/key，
        // 而 `availableFiles` / `switchFile` 卻讀**真實**的 `~/.akashic/config.yaml`——
        // `switchFile(key:)` 會拿真實 registry 的路徑當 root，把 index 寫進 override
        // home。root、registry、index 三者跨 profile 混用。
        self.configURL = configURL ?? AkashicHome.configURL(environment: environment)
    }

    public struct RegisteredFile: Identifiable, Equatable {
        public var key: String
        public var path: String
        public var isCurrent: Bool
        public var id: String { key }
    }

    /// 切換到 registry 內另一個檔案：重指 root、清空 per-universe 狀態、整批重載。
    /// 互不相通——filter/搜尋/skip 集合對新 universe 無意義，一律歸零。
    public func switchFile(key: String) throws {
        let config = try AkashicConfig.read(from: configURL)
        guard let path = config.files[key] else {
            throw AppStateError.unknownFile(key)
        }
        let newRoot = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        guard LibraryStore.isLibraryRoot(newRoot) else {
            throw AppStateError.notALibrary(path)
        }
        let oldRoot = root
        let oldKey = storeKey
        let oldNotice = legacyCopyNotice
        root = newRoot
        storeKey = key          // #101：key 與 root 同生共死，回滾時一併還原
        // #708：提示列的是舊 universe 的 legacy 檔，換到**另一個** store 就清空。切到目前已經是的那個 store 時不清：legacy 檔還在磁碟上，
        // load 仍會把那筆記錄標成無法唯一定位、App 的下一次寫入仍被拒，提示是使用者知道要清哪個檔的唯一線索（R1 verify 第 19 列；
        // 側欄的「檔案」區塊對目前的 store 也是可按的）。同一個 store＝標準化、解開 symlink 之後的路徑相同。
        if Self.canonicalPath(newRoot) != Self.canonicalPath(oldRoot) { legacyCopyNotice = nil }
        searchText = ""
        filterType = nil
        filterTag = nil
        filterJournal = nil
        filterLibrary = nil
        skippedPeopleCandidates = []
        do {
            try load()
        } catch {
            // rollback：root 標籤與資料不可分離（verify R1 MEDIUM）——
            // 新 universe 載入失敗就回到舊 universe，best-effort 重載舊快照
            root = oldRoot
            storeKey = oldKey
            legacyCopyNotice = oldNotice
            try? load()
            throw error
        }
    }

    /// 兩個 root 是不是同一個目錄：標準化（`.`／`..`）並解開 symlink 之後比路徑。
    private static func canonicalPath(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// **App 端建 store 的唯一入口**（#101 verify R2）。
    ///
    /// 從前它是 `internal`，於是 `AkashicApp/` 只好各自 `LibraryStore(root:)`——四個
    /// 建構點、全部丟掉 key。其中 `GraphCanvasView.rebuildIndexThenGraph()` 會在圖形
    /// 分頁出現時與**每一次編輯後**重建索引，於是 `.akashic/` 在已註冊的 store 裡照樣
    /// 長回來（R1 說的那個後果一字不差地仍然成立），而且與 `reindexAndReload()` 寫的
    /// `index/<key>.sqlite` 變成同一個 store 上的兩份索引。
    ///
    /// 開放它是為了讓「別自己 `LibraryStore(root:)`」這條規則**有地方可去**。
    public var store: LibraryStore { LibraryStore(root: root, key: storeKey, environment: environment) }

    /// **registry 解析過的 store**（#125）。`storeKey` 由開機的 `resolveDetailed`
    /// 或 `switchFile` 決定，兩者都查過 registry——所以這裡的 store 是「有沒有 key
    /// 這件事被查過」的那一種，可以交給只收 `ResolvedStore` 的消費端。
    ///
    /// **不快取**：`store` 是 computed（每次用當下的 `root`/`storeKey` 現造），
    /// 而那兩個是 `private(set) var`，`switchFile` 會改。持有一顆會在切檔後指著
    /// 舊 library（#160 verify 實測 `stale=true`）。
    public var resolvedStore: ResolvedStore { .resolved(store) }

    // MARK: - 載入與統計

    public func load() throws {
        install(try LibraryIndex(store: store).readRecords())
    }

    private func install(_ records: LibraryIndex.Records, afterWrite: Bool = false) {
        let loaded = records.load
        // #709：清單與裁決台以 entities/ 那份為準（同一筆記錄的 legacy 拷貝不列）；逐筆的可寫性不因過濾改變（見 helper 的 doc；裁決台逐筆定位寫入，所以這句在這裡成立）。
        // 健康總覽照舊用完整的 `loaded`——兩份並存要看得到。
        let view = loaded.withoutShadowedLegacyCopies()
        entries = view.entries
        people = view.people
        libraries = loaded.libraries
        quarantined = loaded.quarantined
        unknownFieldFiles = loaded.unknownFieldFiles
        // #263：健康事實走**同一條路徑**（`StoreHealth`），不再由 App 自行推導。
        //
        // 先前 App 完全不呼叫 `doctor()`，六個數字全是自己算的——那不是 doctor 的
        // 子集而是**第三條獨立實作路徑**。子集只會少，獨立路徑會**分岔**：App 可能
        // 顯示健康數字而 `doctor` 對同一 store 報問題，使用者沒有線索知道哪個對。
        //
        // 用**同一份 `loaded` 快照**算，不重新 load——兩份快照可能不一致。
        health = store.health(from: loaded)
        // registry 同步刷新（config 讀不到→空清單；App 不因 config 壞而擋 load）
        if let config = try? AkashicConfig.read(from: configURL) {
            availableFiles = config.files.keys.sorted().map {
                RegisteredFile(key: $0, path: config.files[$0]!, isCurrent: $0 == config.current)
            }
        } else {
            availableFiles = []
        }
        // #708：使用者刪掉 legacy 那份之後，提示不再叫他去清一個已經不在的檔
        legacyCopyNotice = legacyCopyNotice?.stillPresent()
        loadedRecords = records
        awaitingOwnChange = afterWrite
        reloadCount += 1
    }

    /// 使用者看過了（#708）。只收起提示，磁碟不動——legacy 檔還在的話，load 照樣把那筆記錄標成無法唯一定位，App 對它的下一次寫入
    /// 照樣被拒（#627／#641 的既有閘）。
    public func dismissLegacyCopyNotice() {
        legacyCopyNotice = nil
    }

    /// FileWatcher 的 reload 入口：同 load()，另外蓋上外部同步時戳。
    public func externalReload() throws {
        // FileWatcher 也會看見本機原子換檔。只略過與本次寫入完全吻合的通知。
        if awaitingOwnChange, loadedRecords?.matches(store) == true {
            awaitingOwnChange = false
            return
        }
        try load()
        lastExternalSyncAt = Date()
    }

    /// **走 `health`，不自己重算**（#484）。
    ///
    /// 這裡原本有一份獨立實作（`entries.reduce` 數 `.literal` 作者），而
    /// `StoreHealth.unresolvedAuthorLiterals` 算的是**逐字相同的東西**——同一個數字
    /// 兩個來源。`testAppStateDoesNotRederiveHealthFacts` 本來就是為了防這件事，
    /// 但它的禁令是三個寫死的方法名（`crossRecordIssues()`／`auditSourceIndex()`／
    /// `layoutResidue()`），對「自己寫一個等價的 reduce」完全看不見。
    ///
    /// `health` 為 nil ＝ load 失敗，那時整個總覽都沒有意義，回 0 不會誤導。
    public var unresolvedLiteralCount: Int { health?.unresolvedAuthorLiterals ?? 0 }

    /// **哪些是 orphan 由 `health` 決定**（#484）——這裡只負責把 citekey 換回 `Entry`
    /// （裁決台需要整筆記錄，不只是計數）。判準只有一份：`Entry.zoteroLinkState == .orphaned`（#609），
    /// 即 `StoreHealth.orphanedCitekeys`——主來源已刪除，或沒有主來源而附加來源全部已刪除。
    /// 謂詞先前在這裡複製了一份（只看主來源），#484 收掉、#609 換成上面那個判準。
    public var orphanedEntries: [Entry] {
        guard let keys = health.map({ Set($0.orphanedCitekeys) }) else { return [] }
        return entries.filter { keys.contains($0.citekey) }
    }

    /// 主連結仍在、至少一個附加來源已在 Zotero 端刪除的 entry（#609）——同樣由 `health` 決定，這裡只換回 `Entry`。
    /// 與 `orphanedEntries` 不相交；裁決台的處置是「拿掉已刪除的附加來源」。
    public var entriesWithOrphanedAdditionalSource: [Entry] {
        guard let keys = health.map({ Set($0.orphanedAdditionalSourceCitekeys) }) else { return [] }
        return entries.filter { keys.contains($0.citekey) }
    }

    public var filteredEntries: [Entry] {
        let query = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        let journal = filterJournal?.lowercased()
        return entries.filter { entry in
            if let type = filterType, entry.type.rawValue != type { return false }
            if let tag = filterTag, !entry.akashic.tags.contains(tag) { return false }
            if let journal, entry.fields["journaltitle"]?.lowercased() != journal { return false }
            if let library = filterLibrary,
               !entry.akashic.libraries.contains(library) { return false }
            if !query.isEmpty {
                let haystack = ([entry.citekey, entry.title]
                    + entry.authors.map(\.displayName)).joined(separator: "\n").lowercased()
                if !haystack.contains(query) { return false }
            }
            return true
        }
    }

    // MARK: - 衍生層編輯（寫檔 + reload + reindex）

    public func setStatus(citekey: String, status: String?) throws {
        try mutate(citekey) { $0.akashic.status = status }
    }

    public func addTag(citekey: String, tag: String) throws {
        try mutate(citekey) {
            if !$0.akashic.tags.contains(tag) { $0.akashic.tags.append(tag) }
        }
    }

    public func removeTag(citekey: String, tag: String) throws {
        try mutate(citekey) { $0.akashic.tags.removeAll { $0 == tag } }
    }

    /// #15：把 entry 加進 library。
    ///
    /// **與 `addTag` 的關鍵差異：library key 必須指向 registry 裡存在的項。**
    /// tag 是自由字串（打錯只是多一個沒人用的 tag），library key 是**參照**——
    /// 打錯會產生懸空成員關係：entry 說它屬於某個 library，而那個 library 不存在。
    /// `#7b` 的跨記錄驗證會把它報成 warning，但更好的做法是**一開始就不讓它發生**。
    /// 所以這裡 fail-loud，UI 端則只提供選單而非自由輸入。
    public func addToLibrary(citekey: String, libraryKey: String) throws {
        // #642 R1 verify：規則判定用**磁碟上剛讀到的** registry 與 entries，不用記憶體快照。`FileWatcher` 不監看 `libraries/`，
        // 而 `mutate()` 只重讀 entries——CLI／MCP 把一個 library 從 topic 改成 rule 之後，快照裡它仍是 topic，選單加入完全不比對規則
        // （一直要到下一次 entities 變動才更新）。比照 `mutate()` 的理由：「三面同一份判定」的宣稱，輸入也要是同一份。
        try mutate(citekey, checking: { load, entry in
            guard let library = load.libraries.first(where: { $0.key == libraryKey }) else {
                throw AppStateError.unknownLibrary(libraryKey)
            }
            // #642：App 是第三個寫入面。依據與 CLI／MCP 的 add 同一份判定（`LibraryMembershipCheck`）：
            // 未標性質＝查不到依據→不寫；規則型／文件型不符→不寫並說原因（不是照寫）
            guard library.membership != nil else { throw AppStateError.libraryUnmarked(libraryKey) }
            if let v = LibraryMembershipCheck(library: library, entries: load.entries, venues: load.venues).violation(of: entry) {
                throw AppStateError.libraryRuleViolation(library: libraryKey, citekey: citekey, reason: v.message)   // display-safe-exempt: v.message 已逐項消毒（LibraryMembershipViolation.message）；libraryKey／citekey 在描述端逃
            }
        }) {
            if !$0.akashic.libraries.contains(libraryKey) {
                $0.akashic.libraries.append(libraryKey)
                $0.akashic.libraries.sort()   // 穩定順序——避免 diff 噪音
            }
        }
    }

    /// 移出 library。**不檢查 registry 存在性**——要能把懸空的成員關係清掉，
    /// 而那正是 registry 已經沒有該 library 的情況。
    public func removeFromLibrary(citekey: String, libraryKey: String) throws {
        try mutate(citekey) { $0.akashic.libraries.removeAll { $0 == libraryKey } }
    }

    /// 這個 entry 還沒加入的、registry 裡有的 library（供 UI 出選單）。
    public func availableLibraries(for citekey: String) -> [Library] {
        let joined = Set(entries.first { $0.citekey == citekey }?.akashic.libraries ?? [])
        return libraries.filter { !joined.contains($0.key) }.sorted { $0.key < $1.key }
    }

    public func addRelation(citekey: String, kind: RelationKind, target: String) throws {
        try mutate(citekey) {
            switch kind {
            case .cites:
                if !$0.akashic.relations.cites.contains(target) { $0.akashic.relations.cites.append(target) }
            case .related:
                if !$0.akashic.relations.related.contains(target) { $0.akashic.relations.related.append(target) }
            }
        }
    }

    public func removeRelation(citekey: String, kind: RelationKind, target: String) throws {
        try mutate(citekey) {
            switch kind {
            case .cites: $0.akashic.relations.cites.removeAll { $0 == target }
            case .related: $0.akashic.relations.related.removeAll { $0 == target }
            }
        }
    }

    /// 改名 citekey，並把 `renameEntry` 的遷移報告**回傳給呼叫端**（#465）。
    ///
    /// 先前這裡 `_ =` 丟掉了 `RenameReport`——CLI 面印出 relations／歧異候選／verdict 三類
    /// 連帶改寫，App 面卻對使用者一句不說。改名的副作用是全庫改寫（#71、#232、#460），
    /// 使用者在 App 裡按下「改名」後**看不到動了什麼**——`entity-backlink-completeness` 執行
    /// 細節 2 的形狀：三面走同一條 `renameEntry`，而 App 這一面把它的輸出丟了一半。
    ///
    /// **刻意不標 `@discardableResult`**：那個 attribute 會把「報告可以被安靜丟掉」重新合法化，
    /// 而那正是 #465 的 root cause。呼叫端不要報告就寫 `_ =`，讓丟棄在原始碼上看得見（verify DA）。
    ///
    /// **報告的邊界（已於 2026-09-03 消失）**：本段原本記著 `renameEntry` 只遷 people 與 venues
    /// 持有的 verdict、不遷 organizations 的（#463 的格；live store 有 9 條）。#463（PR #493）同日
    /// 落地後三種 holder 都遷，`verdictValuesRewritten` 現在涵蓋 person／organization／venue 持有的。
    /// 使用者面字串從未標過那個邊界（會製造 App／CLI 分岔、且 #463 落地當天過期——現在就是那一天），
    /// 所以這次只改這裡與 changelog。
    public func rename(from oldKey: String, to newKey: String) throws -> RenameReport {
        // #708：範圍只包 `renameEntry`。之後的重建失敗走下面的 `renamedButReloadFailed`——那個錯誤本身就說「改名已寫入磁碟」、帶著報告，
        // 不包成 `LegacyCopyLeftBeforeFailure`（包了會讓 view 認不出這個部分成功的回執）；留下的 legacy 拷貝照樣在提示裡。
        let bringsInExternalChange = hasUnshownExternalChange()
        let report = try recordingLegacyCopies { try store.renameEntry(from: oldKey, to: newKey) }
        do {
            try reindexAndReload(bringsInExternalChange: bringsInExternalChange)
        } catch {
            // 改名已經寫進磁碟（全庫改寫完成），只是 index／快照沒跟上。錯誤訊息要說出這件事，
            // 而且帶著報告——否則本張要修的形狀在更窄的窗口重演（verify regression／logic）。
            // 根治（`attempt` 的簽名、兩條分支都不丟）屬 follow-up。
            throw AppStateError.renamedButReloadFailed(
                report: report,
                underlying: displaySafeError(error, max: 2_400))
        }
        return report
    }

    public enum RelationKind {
        case cites, related
    }

    // MARK: - Internals

    func mutate(_ citekey: String, _ change: (inout Entry) -> Void) throws {
        try mutate(citekey, checking: nil, change)
    }

    /// `checking`：寫入前拿**同一次從磁碟讀到的**整份 store 與那筆 entry 做檢查（可 throw，throw 即零寫入）——
    /// 需要看 registry 或其他記錄的寫入（`addToLibrary` 的成員規則）用它，不必再 load 一次、也不會拿記憶體快照判定。
    func mutate(_ citekey: String, checking: ((LibraryLoad, Entry) throws -> Void)?, _ change: (inout Entry) -> Void) throws {
        // 從磁碟重讀最新版本再 patch——記憶體快照可能落後外部工具（CLI/MCP/
        // Zotero pull）最多一個 FileWatcher debounce 視窗；用舊快照整筆寫回
        // 會把外部剛更新的書目層（title/authors/fields）蓋回舊值（lost update）。
        let index = LibraryIndex(store: store)
        let edit = loadedRecords.flatMap { index.prepareEdit(citekey: citekey, matching: $0) }
        let records: LibraryIndex.Records
        if edit != nil, let loadedRecords {
            records = loadedRecords
        } else {
            records = try index.readRecords()
        }
        let load = records.load
        let entries = load.entries
        // #628（R1 verify）：citekey 重複或與另一筆共用 id 時 `first(where:)` 會猜是哪一筆——拒絕
        if edit == nil, entries.unlocatableCitekeys.contains(citekey) {
            throw StoreIOError.invalidKey("citekey（無法唯一定位：\(UnlocatableReason.work)；先修好，#628／#641）", citekey)
        }
        guard var entry = edit?.entry ?? entries.first(where: { $0.citekey == citekey }) else {
            throw StoreIOError.invalidKey("citekey（不存在）", citekey)
        }
        // 別的程式改過檔，而這次寫入會順帶把它讀進畫面。之後的監看事件不再重載，所以同步提示要在這裡留下。
        let bringsInExternalChange = edit == nil && loadedRecords?.hasSameSource(as: records) == false
        try checking?(load, entry)
        let original = entry
        change(&entry)
        if try store.canKeepFile(original, entry) {
            if edit == nil { try index.ensureFresh(reusing: records) }
            if loadedRecords?.hasSameSource(as: records) != true { install(records) }
            return
        }
        try recordingLegacyCopies {   // #708
            try store.writeEntry(entry)
            install(try index.updateAndLoad(edit?.update, reusing: records), afterWrite: true)
            if bringsInExternalChange { lastExternalSyncAt = Date() }
        }
    }

    /// 別的程式在上次載入之後改過檔，畫面還沒顯示。要在寫入之前問：寫入之後來源一定不同，分不出是誰改的。
    func hasUnshownExternalChange() -> Bool { loadedRecords?.matches(store) == false }

    /// 改名與裁決寫入之後的重建與重載。`bringsInExternalChange`：這次重載順帶顯示別的程式的修改，之後的監看事件不再重載，
    /// 同步提示在這裡留下（`mutate` 自己判斷）。
    func reindexAndReload(bringsInExternalChange: Bool = false) throws {
        let result = try LibraryIndex(store: store).rebuildAndLoad()
        install(result.records, afterWrite: true)
        if bringsInExternalChange { lastExternalSyncAt = Date() }
    }

    /// App 寫入者的收集範圍（#708）。`body` 裡的 `writeEntry`／`writePerson` 寫進 `entities/`、而搬移後的 legacy 拷貝刪不掉時，
    /// 那一筆記下、寫入照常回傳（它寫了）——結束後併進 `legacyCopyNotice`，動作算成功。沒有這個範圍時（#708 之前的 App）同一件事擲
    /// `legacyCopyNotRemoved`，畫面上是「操作失敗」。
    ///
    /// `body` 在留下拷貝**之後**因別的原因失敗（最常見的是 index 重建）：拷貝照樣進提示，擲出的是 `LegacyCopyLedger.get` 的
    /// `LegacyCopyLeftBeforeFailure`——描述先說寫了什麼、再說錯誤（與 CLI／MCP 的錯誤回應同一個順序），所以失敗提示不會讓人以為那一筆沒寫。
    ///
    /// **App 的每一個寫入者都要在這個範圍裡**（`AppLegacyCopyNoticeTests.testEveryAppStoreWriteIsInsideTheScope` 掃源碼釘住）：
    /// App 沒有 CLI 進入點或 MCP 分派那樣的單一出口可以一次包住，範圍開在各寫入點。
    func recordingLegacyCopies<R>(_ body: () throws -> R) throws -> R {
        let (result, written) = LegacyCopyLedger.collecting(body)
        if !written.isEmpty {
            legacyCopyNotice = (legacyCopyNotice ?? LegacyCopyNotice(items: [], root: root)).adding(written)
        }
        return try LegacyCopyLedger.get(result, written: written)
    }
}

public enum AppStateError: Error, LocalizedError, SanitizedErrorDescription {
    case unknownFile(String)
    case notALibrary(String)
    /// #465：改名已寫入磁碟，但 index 重建或重載失敗。帶著報告，讓使用者知道全庫已被改寫了什麼。
    case renamedButReloadFailed(report: RenameReport, underlying: String)
    /// #15：library key 是**參照**不是自由字串——加進不存在的 library 會產生懸空成員關係。
    case unknownLibrary(String)
    /// #642：library 沒有標成員性質——查不到成員的依據，不寫。
    case libraryUnmarked(String)
    /// #642：entry 不符 library 的成員規則。`reason` 已逐項消毒（`LibraryMembershipViolation.message`）。
    case libraryRuleViolation(library: String, citekey: String, reason: String)

    public var errorDescription: String? {
        switch self {
        case .unknownLibrary(let key):
            return "library「\(displaySafeInvisible(key, max: 200))」不在 registry 裡"
                 + "——先用 akashic library create 建立，或從清單挑一個既有的"
        case .libraryUnmarked(let key):
            // App 沒有標性質的面（#642 R1 verify）：訊息裡的 set-kind 是 CLI／MCP 的動作，GUI 使用者要知道去哪裡做
            return "library「\(displaySafeInvisible(key, max: 200))」：\(Library.unmarkedMessage)。"   // display-safe-exempt: Library.unmarkedMessage 是常量
                 + "App 沒有標性質的面——請在終端機執行 akashic library set-kind，標完再回來加入"
        case let .libraryRuleViolation(library, citekey, reason):
            return "「\(displaySafeInvisible(citekey, max: 200))」不符 library「\(displaySafeInvisible(library, max: 200))」的成員規則，未加入——"
                 + displaySafeClipOnly(reason, max: 1_200)   // display-safe-exempt: reason 已逐項消毒（LibraryMembershipViolation.message），只截
        // #155：key／path 來自 config.yaml 與使用者輸入——同 unknownLibrary 消毒
        case .unknownFile(let key):
            return "檔案 key「\(displaySafeInvisible(key, max: 200))」未註冊於 config"
        case .notALibrary(let path):
            return "「\(displaySafeInvisible(path, max: 300))」不是 Akashic library（缺 entries/）"
        case .renamedButReloadFailed(let report, let underlying):
            // 純文字（`Text(String)` 不解析 Markdown）；摘要用 View 之外的 formatter（model 不依賴 View）
            return "改名已寫入磁碟，但索引重建或重載失敗：\(displaySafeClipOnly(underlying, max: 2_400))\n\n"   // display-safe-exempt: 已消毒（underlying 由 displaySafeError 產出，R29 D81），只截
                 + RenameReportSummary.lines(report) + "\n\n重新開啟檔案或跑 akashic doctor 重建索引。"
        }
    }
}
