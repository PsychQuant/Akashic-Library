import ArgumentParser
import Foundation
import AkashicCore
import AkashicStoreIO

@main
struct AkashicCLI: ParsableCommand {
    /// **ArgumentParser 頂層錯誤輸出的消毒 choke point**（#114）。
    ///
    /// throw 路徑的終點曾完全沒有消毒：errorDescription 內插的使用者可控內容
    /// （store.yaml 逐字行、config key、Yams 錯誤展開）原樣落地 stderr——
    /// #112 verify 實測 ESC/BEL 穿透、2 MB 行無上限。逐條補 error 站點是假性
    /// 閉合（DA 裁決）：新增的 case 又會裸奔。這裡取代合成的 main()，在唯一
    /// 出口統一過 displaySafeMultiline（help/usage 是多行合法輸出——單行版
    /// displaySafe 會跳脫 LF 並截 200 字，不能直接用）。exit code 語意不變
    /// （沿用 ArgumentParser 的 exitCode(for:)）。
    static func main() {
        var parsed: ParsableCommand?
        do {
            var command = try parseAsRoot()
            parsed = command
            // #705：每一個命令都在收集範圍裡跑——「寫進 entities/、搬移後的 legacy 拷貝沒刪掉」的那一筆寫入照常回傳（它寫了），
            // 命令結束後印在輸出末尾（成功那一側）；命令擲錯時也印，排在錯誤訊息之前——寫進去的那一筆不跟著錯誤一起消失。
            let (result, written) = LegacyCopyLedger.collecting { try command.run() }
            var failed = false
            if case .failure = result { failed = true }
            LegacyCopyReport.printTrailer(written, commandFailed: failed)   // #705 R2 verify 第 19 列：JSON 命令失敗時 stdout 仍是一份 JSON
            try result.get()
            // #705（使用者 2026-10-05 裁決）：結束碼 0、但同一個操作之後的寫入沒套用時，stderr 多印一行——結束碼 0 時使用者最可能不看 stdout。
            // 非零結束走下面 catch 裡的 `stderrText`（第一行已說要重跑幾筆），兩條不會同時出現
            if let line = LegacyCopyReport.successStderrLine() {
                try? FileHandle.standardError.write(contentsOf: Data((line + "\n").utf8))   // display-safe-exempt: line：successStderrLine 只含筆數與字面
            }
        } catch {
            // **非 ArgumentParser 的錯誤先逃一次**（R31 D83；R30 verify 第 2 列）：五個包裝站點（#549 起是 `RuntimeFailure.state(displaySafeErrorText(…))`，原本是 `ValidationError`）之外，直接傳到頂層的
            // Yams／Foundation／StoreIO 錯誤在 R30 只經下面列舉式的 `displaySafeAssembled`——ZWSP／TAG 原樣落 stderr，而同一個錯誤在
            // MCP 面走性質式逃脫，兩面不同字串。`ErrorDisplay.EscapedOnce` 對自帶消毒的型別原樣、其餘逐行逃一次，`fullMessage` 對它
            // 走 `.other`（`Error: <text>`）——與原始錯誤同一條路；exit code 仍由**原始** error 決定。ArgumentParser 自己的錯誤
            // （parser／`ValidationError`／`CleanExit`／`ExitCode`）不動：它們的文字由 ArgumentParser 組、`ValidationError` 的 payload 已在擲出端逃。
            let isArgumentParserError = String(reflecting: type(of: error)).hasPrefix("ArgumentParser.")
            var full = fullMessage(for: isArgumentParserError ? error : ErrorDisplay.EscapedOnce(error))
            // #549：`run()` 裡拋出的 `ValidationError` 由 ArgumentParser 以**根命令**渲染（`Usage: akashic <subcommand>`），把讀者導向
            // 「子命令名稱打錯了」。parse 階段的錯誤本來就帶子命令的 usage；這裡對 run() 期間的那一類補上同樣的形狀。
            if let v = error as? ValidationError, let cmd = parsed, let path = commandPath(to: type(of: cmd)), path.count > 1 {
                full = "Error: \(v.message)\nUsage: \(usageString(for: type(of: cmd)))"   // display-safe-exempt: message 在擲出端已逃一次（ValidationError 的既有紀律）；usage 是程式產生
                    + "\n  See '\(path.joined(separator: " ")) --help' for more information."   // display-safe-exempt: commandName 是程式字面
            }
            // 這裡是 CLI 唯一的截斷點：`ValidationError` 包裝送進來的是 `displaySafeErrorText`（逃一次、不截）的文字，
            // ArgumentParser 加上 `Error: ` 之後在此逐行截 400——與 MCP 的 `displaySafeErrorMultiline(error, prefix: "Error: ")`
            // 同一條路、同一個字串（R30 D82；R29 verify 第 9 列）。
            // #297 item 1：頂層用不跳脫反斜線的變體——否則帶合法反斜線的常量
            // （`StoreKey.pattern`）與已消毒片段的 `\u{...}` 都會被弄壞。
            // 終端安全不受影響（控制字元／bidi 等仍全部跳脫），理由見該函式 doc。
            var safe = displaySafeAssembled(full)
            // #705 R2 verify 第 16／19 列：失敗時 stderr 的第一行也說 stdout 上報告過的那幾筆寫了——只擷取 stderr 的呼叫端讀得到那幾筆寫了、要不要重跑（#705 R2 verify 第 13／25 則：依情形措辭，見 `stderrText`）
            // 錯誤訊息是空的（`ExitCode(1)`）也要說（#705 R3 verify）——`stderrText` 處理兩種
            if exitCode(for: error) != .success { safe = LegacyCopyReport.stderrText(errorText: safe) }
            if !safe.isEmpty {
                let code = exitCode(for: error)
                // help/CleanExit 走 stdout（exit 0 的訊息是輸出不是錯誤），其餘 stderr。
                // **try? 是必要的**（#135 verify F1）：Foundation 的非 throwing
                // write(_:) 在 fd 已關（1>&- / daemon 情境）時擲不可捕捉的
                // NSFileHandleOperationException——程序 abort（rc 134）而
                // ArgumentParser 原版對寫入失敗是靜默忽略。EPIPE 兩者行為相同
                // （SIGPIPE），只有 EBADF 有差。
                let handle: FileHandle = code == .success ? .standardOutput : .standardError
                try? handle.write(contentsOf: Data((safe + "\n").utf8))
            }
            // 註：合成版 main 的 DEBUG async-misuse 檢查（failAsyncPlatform）未搬——
            // 本 CLI 無 AsyncParsableCommand；若未來加入 async 子命令需一併補回。
            Foundation.exit(exitCode(for: error).rawValue)
        }
    }

    /// 由根命令走到 `target` 的 commandName 路徑（`["akashic", "library", "create"]`）；不在子命令樹裡回 nil。
    static func commandPath(to target: ParsableCommand.Type) -> [String]? {
        func walk(_ t: ParsableCommand.Type, _ prefix: [String]) -> [String]? {
            let here = prefix + [t._commandName]
            if ObjectIdentifier(t) == ObjectIdentifier(target) { return here }
            for s in t.configuration.subcommands { if let found = walk(s, here) { return found } }
            return nil
        }
        return walk(Self.self, [])
    }

    static let configuration = CommandConfiguration(
        commandName: "akashic",
        abstract: "Akashic-Library — 檔案為本的文獻整合系統",
        // #775：建置時的 commit（`scripts/stamp-version.sh` 寫入；平常的建置是 `unknown`）。SessionStart hook 讀它判斷 CLI 是否過期
        version: BuildVersion.value,
        subcommands: [
            ImportZotero.self, Validate.self, ExportBib.self,
            ResolvePeople.self, Doctor.self, Query.self, Graph.self, Rename.self, RenamePerson.self, LibraryCmd.self, FileCmd.self,
            Migrate.self, MigrateProvenance.self, MigratePersonIdentity.self,
            ExportTables.self, ImportWoS.self, BootstrapPeople.self,
            ResolveDivergence.self, DismissDivergence.self, RecordDivergence.self, AuthorizeNames.self,
            BootstrapOrganizations.self, ResolveOrganizations.self,
            BootstrapVenues.self,
            EnrichFromZotero.self,   // #340：逐筆補值（add-only；與 pull 語意刻意不同）
            CopyZoteroAttachments.self,   // #606：Zotero 附件檔複製進 sources/ 並連到 akashic.sources（乾跑預設；CLI-only）
            EnrichCmd.self,          // #458：generic add-only 補值（citekey／DOI 定位；Zotero 版是它的 adapter）
            UpdatePersonCmd.self,
            Fmt.self, ViewCmd.self, CreateEntryCmd.self,
            UpdateEntryCmd.self,   // #544：work 的部分更新（--remove-field）
            PersonCmd.self,   // #218：person 的讀取面（寫入面是上面的 UpdatePersonCmd）
            // #219：parity 家族其餘五格——讀取聚合 ×2 + 關係／狀態寫入 ×3
            PeopleCmd.self, GetEntryCmd.self,
            LinkCmd.self, TagCmd.self, SetStatusCmd.self,
            AddPersonCmd.self,
        StoreSourceCmd.self, DivergencesCmd.self,
            // #304：venue 四能力（讀取 ×2 + 建檔 + 消歧）＋ migrate-venues；
            // MCP 對應面在同一 change 落表（mcp-cli-parity）
            VenueCmd.self, VenuesCmd.self, AddVenueCmd.self, UpdateVenueCmd.self, ResolveVenuesCmd.self,
            UpdateOrganizationCmd.self,   // #557：organization 的 authorized 寫入面（MCP 對應 akashic_update_organization）
            MigrateVenues.self,
            RepairVenueNames.self,   // #575：venue 名字 canonical 形的機械修復（乾跑預設，CLI-only 維運例外）
            LiteralCensusCmd.self,   // #629：四域 literal 普查（原 literal-census.sh；唯讀，skill 的量測步驟）
            ScanYAMLProfileCmd.self,   // #629：YAML profile 外語法的統計（原 scan-yaml-profile.py；開發用、唯讀）
        MigrateIdentifiers.self,
            ReferencesCmd.self,   // #617：skill 的中間運算（extract），不寫 store、不打網路
            FulltextCmd.self,   // #629：取全文 skill 的驗證／訊號／抖動／導航與收檔（#613）／校準（原 scripts/*.py 與 fetch-fulltext.sh）
            WebReadCmd.self,   // #692 R4：web-access.md 讀頁面的檢查（原文件裡的 check-read.py；不寫 store、不連網）
            JournalTocCmd.self,   // #958：從期刊網站逐期讀目錄（只在使用者的 Safari 裡開頁面；不寫 store、本身不連網）
            CrossrefMatchCmd.self,   // #629：標題＋期刊＋年份比對 Crossref（原 crossref_match.py；重播式，不連網）
            AbstractsToProposalsCmd.self,   // #629：階段 B 摘要 NDJSON → enrich 提案（原 ndjson-abstracts-to-proposals.py）
            S2Cmd.self,           // #664：Semantic Scholar 查詢——CLI 中唯一會連網的子命令群（AkashicS2）
        ])
}

/// library root 解析：--library flag → $AKASHIC_LIBRARY → ~/.akashic/config.yaml。
/// 全 config 驅動，無寫死個人路徑（發布餘地）。
struct LibraryOptions: ParsableArguments {
    // #315：「library」在本專案承載三義，而**最危險的一對就在這裡與 MCP 之間**：
    // 這個旗標是「開哪個 store」（檔案系統路徑），MCP 的同名參數是「在這個 store 裡篩
    // 哪個 membership 分類」（`StoreKey`）。同名、鄰接、不同型別、不同語意，而**錯用
    // 不會報錯**——只會 scope 到錯的東西，然後回一個看起來完全合理的子集。
    //
    // help 文字因此明寫它**不是**什麼。這是 #315 的 option (2)（零成本下限）；改名
    // （option 1）需要裁決，而裁決本身有一個反直覺的方向：store 自己的目錄叫
    // `libraries/`，所以 membership 那個意思才是 store 的原生詞彙——**本旗標才是異類**。
    @Option(name: .long, help: """
        store root 路徑（預設 $AKASHIC_LIBRARY 或 ~/.akashic/config.yaml 的 library:）。        **不是** membership 分類——那是 MCP tool 的同名參數（見 #315）
        """)
    var library: String?

    /// 破壞性 `--apply` 的知情同意（#298）。
    ///
    /// 語意**不是**「跳過確認」而是「**我已確認目標就是 registry 解析到的那個**」
    /// ——它的安全性來自拒絕訊息**先說出了目標**，使用者是看過之後才加上它的。
    ///
    /// 說明由 `DestructiveTargetGate` 的裁決表現算（#658）——先前這裡手寫一份命令清單，#653／#572 各漂過一次。
    @Flag(name: .long, help: ArgumentHelp(DestructiveTargetGate.yesHelp))
    var yes = false

    /// 破壞性寫入前的目標確認（#298）。**只在真的要寫時呼叫**——dry-run 不得被擋。
    ///
    /// 2026-08-16 的事故：在 scratch 目錄執行無 `--library` 的 `--apply`，解析循
    /// registry 打到真 store，867 個 person 檔被改名重發 id。核心不是解析錯了，是
    /// **呼叫者以為自己在 scratch**，而沒有任何東西告訴他。
    func assertDestructiveTargetNamed(_ command: String, flag: String = "--apply", hasDryRun: Bool = true,
                                      dryRunFlag: String? = nil, noPreviewHint: String? = nil) throws {
        try DestructiveTargetGate.assertTargetNamed(
            command: command, flag: flag, hasDryRun: hasDryRun, dryRunFlag: dryRunFlag, noPreviewHint: noPreviewHint,
            explicitLibrary: library, yes: yes,
            resolved: try resolved().root)
    }

    /// 開 library，佈局不存在就建（`doctor` / `import-zotero` 用）。
    ///
    /// **必須經由這裡，不要自己 `LibraryStore(root:)`**（#101）。它與 `openStore()` 的
    /// 差別只在「不存在就建」vs「不存在就拒絕」，兩者都保留 registry key。
    ///
    /// 曾經有一個 `resolveRoot()` 只回傳 root，而它的**兩個呼叫點都因此丟掉了 key**：
    /// `doctor` 與 `import-zotero` 於是把已註冊 store 當成未註冊的，替它建一個永遠用
    /// 不到的 in-store `.akashic/`，並且**重建錯的那個 index**——`~/.akashic/index/
    /// <key>.sqlite` 從來沒被 `doctor` 更新過。少一個丟得掉 key 的入口，比修兩個呼叫點
    /// 更可靠。
    ///
    /// `sourcesIgnore`（#700 b31 W5）：預設 `.refuse`（讀不懂的 `.gitignore` 在建立任何東西之前拒絕）；`doctor` 與 `import-zotero` 用 `.report`
    /// （照常建佈局、`.gitignore` 不動，回傳的原因由呼叫端印成 warning——`import-zotero` 自 2026-10-05 的裁決起，#700 b35）。
    func openOrCreateStore(sourcesIgnore policy: SourcesIgnorePolicy = .refuse) throws
        -> (store: LibraryStore, sourcesIgnoreProblem: SourcesIgnoreProblem?) {
        let r = try resolved()
        let store = LibraryStore(root: r.root, key: r.key)
        let problem = try store.ensureLayout(sourcesIgnore: policy)
        return (store, problem)
    }

    /// #37：index 位置取決於 registry key，所以解析要保留 key 而不只是 root。
    func resolved() throws -> LibraryLocator.Resolved {
        do {
            return try LibraryLocator.resolveDetailed(explicit: library)
        } catch {
            throw RuntimeFailure.state(displaySafeErrorText(error))
        }
    }

    /// 開既有 library；不自動建立。
    ///
    /// **#35：兩種佈局都算數。** 判準原本只看 `entries/`，format 2 的 store 沒有那個
    /// 目錄——遷移完成後每個指令都會說「這不是 Akashic library」。
    func openStore() throws -> LibraryStore {
        let r = try resolved()
        let root = r.root
        let store = LibraryStore(root: root, key: r.key)
        // **version check 先於佈局檢查**（#134 verify F1）：refuse-if-newer 的存在
        // 理由正是「未來的 format 可能改目錄結構」（format 2 的 entries→entities
        // 就是先例）——若 layout guard 先跑，一個把目錄改名的 v7 store 會被告知
        // 「不是 Akashic library、先跑 doctor 建佈局」：診斷錯、指路也錯。
        try StoreVersion.check(root: root)
        let fm = FileManager.default
        guard fm.fileExists(atPath: store.entitiesDir.path)
                || fm.fileExists(atPath: store.entriesDir.path) else {
            throw RuntimeFailure.state("『\(displaySafeInvisible(root.path, max: 300))』不是 Akashic library（缺 entities/ 與 entries/）。先跑 akashic doctor --library <path> 建立佈局。")
        }
        // 上面的 StoreVersion.check 即 refuse-if-newer 的 choke point（#115）：
        // 曾只在 load() 被呼叫——凡不經 load() 的路徑全部繞過（fmt 的全庫
        // read-modify-write 在 format 太新的 store 上照改寫 exit 0，#112 DA 實測；
        // library create 對 malformed marker 照走）。放 openStore 讓全部 CLI 指令
        // 一次涵蓋；與 load() 內的 check 冗餘無害。openOrCreateStore 由 #106 的
        // strict ensureLayout 保護，不重複。
        return store
    }
}

extension LibraryLoad {
    /// 人類可讀的 quarantine 報告行。
    /// R11（R10-verify M18/M19）：reason 是 Yams 展開的**逐字檔案內容**、
    /// 不截斷且可含 double-quoted scalar 解碼出的真 ESC——經 displaySafe
    /// 消毒後才進 stdout（未消毒時可清螢幕並在報告裡偽造統計行）。
    var quarantineLines: [String] {
        quarantined.map { "  ✗ \(displaySafeInvisible($0.file, max: 200)) — \(displaySafeClipOnly($0.reason, max: 4_096))" }   // display-safe-exempt: $0.reason：reason 已消毒（QuarantinedFile 生產端 displaySafeInvisible，R27 D75），只截——displaySafe 不冪等
    }
}
