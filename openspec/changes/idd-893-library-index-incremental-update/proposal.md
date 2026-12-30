## Why

改一篇作品，Akashic 會在寫入前後各讀一次整個文獻庫，再重寫整份索引，所以等待時間跟庫的大小走，跟改了多少無關。在一份 5,948 篇的真實庫副本上，加一個標籤要用掉約 15 秒的 CPU 時間；增量更新降到約 0.5 秒（#893）。

索引什麼時候可以信任、什麼時候可以只改幾列，目前沒有任何規格寫下來，而 CLI、MCP、App 三個面都依賴它（#889、#893）。這個 change 把行為定下來，並補上實作與結論之間的差距。

## What Changes

- **新規格 `library-index`**：增量更新的結果和完整重建一樣；列出必須改走完整重建的情形；索引以來源檔案的現況判斷還能不能信任；換檔前重新核對來源；單筆讀取只解碼目標檔。
- **刪掉補建索引的相容路徑**：`idx_entry_libraries_entry` 只在完整重建時建立。增量更新不再替舊索引補建。
- **不支援檔案鎖的檔案系統**：完整重建照做、不取鎖；增量更新放棄，改走完整重建。現在兩條路都會失敗，而那時 YAML 已經寫進去了。
- **`doctor` 說出目前能不能增量更新**：CLI 每次多印一行，MCP 的回應多一個鍵 `incrementalIndex`。不能的時候寫出原因。
- **索引沒有更新時照樣交回報告**：建立作品與加入、移出書單的操作，作品已寫入而索引更新失敗時，報告列出建立的 citekey 或已寫入的作品，另附索引的原因。只回報錯誤的話，重試會重複建檔。
- **`add-only-enrichment` 的一句規範放寬**：從「讀一次整庫、重建一次索引」改成「每次呼叫至多讀一次整庫、更新一次索引」（完整重建自己的讀取不算在內）。

增量更新與單筆讀取本身已經在 branch `idd/893-incremental-index-cluster` 上實作（commit `1a99eb87`）。這個 change 的程式工作是上面第 2 到第 5 點，以及替既有行為補齊規格要求的測試。

## Capabilities

### New Capabilities

- `library-index`: 衍生索引的信任條件、增量更新與完整重建的關係、發布時的核對與互斥，以及 `doctor` 對增量更新是否可用的回報

### Modified Capabilities

- `add-only-enrichment`: 〈Dry run is the default and apply is gated on the CLI only〉對載入與索引更新次數的要求

## Impact

- Affected specs: `library-index`（新增）、`add-only-enrichment`（修改）
- Affected code:
  - New: Sources/AkashicIndex/IncrementalIndex.swift, Sources/AkashicIndex/RecordLookup.swift, Sources/AkashicIndex/IndexInputs.swift, Sources/AkashicIndex/IndexLock.swift, Sources/AkashicIndex/IncrementalAvailability.swift, Tests/AkashicKitTests/IndexTables.swift, Tests/AkashicKitTests/IndexPublicationTests.swift, Tests/AkashicKitTests/IncrementalIndexTests.swift, Tests/AkashicMCPTests/LibraryOperationTests.swift, docs/operation-performance.csv, changelog/2026-12-17-incremental-index-893.md
  - Modified: Sources/AkashicIndex/LibraryIndex.swift, Sources/AkashicMCPKit/AkashicService.swift, Sources/AkashicMCPKit/EntryUpdate.swift, Sources/AkashicMCPKit/RemovalReportSupport.swift, Sources/AkashicQuery/QueryEngine.swift, Sources/AkashicStoreIO/LibraryStore.swift, Sources/AkashicAppKit/AppState.swift, Sources/AkashicAppKit/Adjudication.swift, Sources/akashic/Commands.swift, Sources/akashic/CreateEntryCommand.swift, Sources/akashic/LibraryCommands.swift, Sources/akashic/EntryEditCommands.swift, Sources/akashic/FulltextCommands.swift, Sources/akashic-mcp/Server.swift, Tests/AkashicKitTests/IndexQueryTests.swift, Tests/AkashicAppKitTests/AppStateTests.swift, Tests/AkashicAppKitTests/AdjudicationTests.swift, Tests/AkashicMCPTests/EnrichServiceTests.swift, Tests/AkashicCLITests/DoctorSinglePathTests.swift, Tests/AkashicCLITests/CreateEntryCLITests.swift, Tests/AkashicCLITests/LibraryRuleCLITests.swift, docs/store-format.md, docs/rulings/mcp-cli-parity.md, docs/rulings/zero-instance-guards.md, README.md
  - Removed: (none)
- 相關 issue：#889、#893。同一個 PR 另含 #885、#888、#890、#891、#892，它們的規格或宣告各自處理，不在這個 change 裡。
