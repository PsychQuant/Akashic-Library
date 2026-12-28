## 1. 骨架與測試先寫（在 492ab7a8 上看它們失敗）

- [x] 1.1 骨架，依「標記是必填欄位，沒有預設值」：`LooseNameKey.isInitialAsFamilyKey(_:)` 先固定回 false；`ResolutionCandidate.initialAsFamilyOnly` 與 `AmbiguousMatch.initialAsFamilyOnlyKeys` 加為建構子必填欄位，`PersonResolver` 與各測試的建構處暫帶 false／空清單。完成時行為完全不變。驗證：`swift build -Xswiftc -warnings-as-errors` 通過，全套 `swift test` 維持全綠
- [x] 1.2 [P] （Requirement: An initials nomination that rests only on an initial read as the family name SHALL be disclosed）`Tests/AkashicKitTests/LooseNameKeyTests.swift` 與 `Tests/AkashicKitTests/PersonResolverTests.swift` 加三支測試，各帶標記 `spectra-scenario: person-resolution / <Scenario 標題> / Which shared keys mark a candidate`、`spectra-scenario: person-resolution / <Scenario 標題> / J. Stone still nominates J. Smith`、`spectra-scenario: person-resolution / <Scenario 標題> / J. Smith hits two people`：表格七列逐一斷言鍵判斷與候選標記（含 `HH Liu` 那一列不被標記）；J. Stone 仍以 initials 層提名 J. Smith、沒有歧義；J. Smith 的歧義列出兩人、標記清單只有 J. Stone 那位。驗證：在 1.1 的骨架上以斷言失敗（不是編譯錯誤）
- [x] 1.3 [P] （Requirement: An initials nomination that rests only on an initial read as the family name SHALL be disclosed）`Tests/AkashicMCPTests/ResolutionVerdictServiceTests.swift` 加帶標記 `spectra-scenario: person-resolution / <Scenario 標題> / MCP rows carry the field` 的測試：`akashic_resolve_people` 的 J. Stone 列 `initialAsFamilyOnly` 為 true、Chen 列為 false，歧義列帶 `initialAsFamilyOnlyRefs`。驗證：在骨架上失敗（鍵不存在）
- [x] 1.4 [P] （Requirement: A nomination that rests only on an initial read as the family name SHALL NOT be bulk-applied or addressed by position）`Tests/AkashicCLITests/ResolveVerdictCLITests.swift` 加四支測試，各帶標記 `spectra-scenario: person-resolution / <Scenario 標題> / Only the Chen row is applied`、`spectra-scenario: person-resolution / <Scenario 標題> / Nothing left to apply`、`spectra-scenario: person-resolution / <Scenario 標題> / Eliminated and marked`、`spectra-scenario: person-resolution / <Scenario 標題> / Judge J. Stone for J. Smith`：`--apply --tier initials` 只寫 Chen、J. Stone 留 literal 並列為排除；只剩標記列時不寫入且非零結束；同時屬淘汰而得與首字母當姓的列只列一次、排除筆數相加等於排除列數；`--judge` 三段 id 照常寫入。驗證：前兩支在骨架上失敗；另兩支在骨架上就會通過，2、3 節完成後仍要通過——`Judge J. Stone for J. Smith` 鎖的是逐筆判定不受排除影響，`Eliminated and marked` 鎖的是新的排除清單不重複列出淘汰而得的那一列（把新清單改成不看優先序時這支要失敗；審查後它另外要求 reason 仍說出首字母當姓，那一句在骨架上不成立）
- [x] 1.5 [P] （Requirement: A nomination that rests only on an initial read as the family name SHALL NOT be bulk-applied or addressed by position）`Tests/AkashicMCPTests/ResolutionVerdictServiceTests.swift` 加帶標記 `spectra-scenario: person-resolution / <Scenario 標題> / MCP apply by position is refused` 的測試：兩段 id apply 被拒、不寫入，三段 id apply 成功；同一支測試另斷言 MCP reject 與 CLI `--reject` 帶兩段 id 也被拒。驗證：在骨架上失敗
- [x] 1.6 commit 骨架與紅燈測試，subject 尾端帶 `(#760)`。驗證：`git log -1` 的訊息沒有任何關閉關鍵字緊鄰 issue 號

## 2. 鍵判斷與 resolver

- [x] 2.1 依「判斷只看鍵字串，單一定義放在 LooseNameKey」實作 `LooseNameKey.isInitialAsFamilyKey(_:)`：鍵最後一個以空白分開的部分是首字母，其餘是姓，姓以空白與連字號切段、每段恰好一個字母時回 true；`initialsKeys` 不動。驗證：1.2 表格的鍵判斷那一欄全過，既有的 `LooseNameKeyTests` 全過
- [x] 2.2 依「initials 層逐人收集命中的鍵」改 `PersonResolver.resolve` 的 initials 層：命中集合改由「person key → 命中的鍵」那張表的 key 組成（提名與歧義判定不變），候選與歧義依 2.1 帶上標記；依「reason 與 CLI 標記的字樣」在 reason 後加「（首字母當姓：共用的鍵裡姓的每一段都只有一個字母，多半是首字母而不是姓）」。驗證：1.2 的三支測試全過，`PersonResolverTests` 與 `EntityTests` 全過

## 3. CLI 與 MCP

- [x] 3.1 [P] CLI `resolve-people`（`Sources/akashic/Commands.swift`）：列表依「reason 與 CLI 標記的字樣」加「⟨首字母當姓：--apply 不套用，要逐筆 --judge⟩」，歧義列標出屬於這一類的人；篩選式批次依「排除類別的優先序：一列只進一個排除清單」新增排除清單（無法唯一定位 > 淘汰而得 > 首字母當姓 > 查過未決），tier 閘看四類排除後的套用集、訊息另報這一類筆數，排除後套用集為空的錯誤訊息也報這一類筆數，排除清單印出後指向逐筆 `--judge`；`--help` 寫明兩段 id 的拒絕。驗證：1.4 的四支測試全過，`ResolveVerdictCLITests` 全過
- [x] 3.2 [P] MCP（`Sources/AkashicMCPKit/AkashicService.swift`）：依「兩段 id 的拒絕沿用 #624 的規則」，兩段 id 指到 `initialAsFamilyOnly` 的候選時，在既有的淘汰而得拒絕分支旁回 invalid 錯誤並說明要用三段形；依「MCP 回應的鍵」候選列加 `initialAsFamilyOnly`、歧義列加 `initialAsFamilyOnlyRefs`。驗證：1.3、1.5 全過，`ResolutionVerdictServiceTests` 全過
- [x] 3.3 `Sources/akashic-mcp/Server.swift` 的 `akashic_resolve_people` 說明用一句話點名兩個新鍵與兩段 id 的拒絕。驗證：`ToolPayloadKeyGuardTests` 通過，量得工具說明合計不超過 65,000 bytes

## 4. 文件與版號

- [x] 4.1 規則與 skill 指引：`docs/rulings/mcp-cli-parity.md` 的 `akashic_resolve_people` 那一列補上 MCP 列表帶標記、兩段 id 被拒、CLI 篩選式批次排除；`plugin/skills/akashic-promote-literals/SKILL.md`、`plugin/skills/akashic-disambiguate/SKILL.md`、`plugin/skills/akashic-bootstrap/references/writing-to-the-store.md` 寫明這類候選怎麼認（CLI 標記、MCP 的 `initialAsFamilyOnly`）、為什麼批次不套用、要逐筆查證後 `--judge`，並寫明沒有標記不代表安全：沒有分隔符號的首字母（`HH Liu`）不會被標記，initials 層的批次套用仍要先查證。驗證：parity 那一列與 3.1、3.2 的行為一致，三處 skill 指引的標記字樣與 CLI 實際印出的相同
- [x] 4.2 `plugin/CHANGELOG.md` 加條目、`plugin/.claude-plugin/plugin.json` 升版、`.githooks/plugin-shell-versions.txt` 接守衛印出的那一列；`changelog/` 新增以實作日期與 #760 命名的變更紀錄，寫明本 change 依「規格差異只用 ADDED」不改寫既有 requirement 的理由。驗證：`bash .githooks/run-guards.sh` 的 plugin-shell-version 守衛通過

## 5. 驗證

- [x] 5.1 `swift build -Xswiftc -warnings-as-errors`、全套 `swift test`、`bash .githooks/run-guards.sh`、`spectra validate idd-760-initial-as-family-name` 全部通過；規格差異裡只有 `## ADDED Requirements`。驗證：四個指令的輸出與 spec 檔的標題
- [x] 5.2 在一個實際的 store 上，改動前與改動後各跑一次 `resolve-people`（CLI 沒有 `--json`，比文字輸出；`--rows` 放大到歧義列全部列出）：去掉標記與新增的 reason 文字後，提名配對集合與歧義集合逐筆相同；被標記的配對全在 initials 層；`bootstrap-people` 的分組數不變。驗證：比對腳本的輸出；數字寫進 #760 的 comment，不寫進 repo
