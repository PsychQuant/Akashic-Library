## 1. 發布與增量更新的行為

- [x] 1.1 落實設計決定〈刪掉第 6 版索引的補建路徑〉：增量更新不再改動既有索引的 schema，`idx_entry_libraries_entry` 只在完整重建時建立。原本驗證補建行為的 `testMembershipUpdatesAreIndexedByEntryID` 改成驗證完整重建出來的索引就有它。驗證：該測試通過，且在 Sources/ 搜尋 `idx_entry_libraries_entry` 只剩完整重建那一處。
- [x] 1.2 讓取鎖的動作可以由測試替換，並落實設計決定〈檔案系統不支援鎖時退回不取鎖的完整重建〉與 requirement〈A new index SHALL replace the old one only after its sources are checked again〉的鎖定部分：回報 `ENOTSUP` 或 `EOPNOTSUPP` 時，完整重建不取鎖就發布，增量更新改走完整重建；其他錯誤與等候 10 秒逾時照樣回報。先寫測試並看到它們失敗。驗證：Tests/AkashicKitTests/IndexPublicationTests.swift 裡標記 `edit on a file system without locking` 與 `lock never released` 的兩個測試通過，且逾時測試不真的等 10 秒。
- [x] 1.3 [after: 1.2] `LibraryIndex` 提供 `incrementalBlockers()`，落實設計決定〈doctor 回報增量更新是否可用〉的判斷部分：只讀地回傳四種原因（隔離檔與個數、舊佈局的作品檔、不支援鎖、取不到來源清單），空的代表可用。驗證：IndexPublicationTests 對四種狀態與「兩個原因同時成立」各有斷言，且呼叫前後索引檔的位元組不變。

## 2. doctor 的兩個面

- [x] 2.1 [after: 1.3] 落實 requirement〈The doctor SHALL report whether incremental updates are available〉的 CLI 部分：`akashic doctor` 重建索引之後一律印一行「增量更新索引：可用」或「增量更新索引：不可用（原因）」；因跨記錄錯誤而不重建時不印。驗證：Tests/AkashicCLITests/DoctorSinglePathTests.swift 新增的測試執行真的 CLI，涵蓋可用、不可用、不重建三種情形。
- [x] 2.2 [after: 1.3] 同一條 requirement 的 MCP 部分：`akashic_doctor` 重建索引之後，回應帶 `incrementalIndex`（`available`、`reasons`），原因與 CLI 相同，工具描述提到這個鍵。驗證：標記 `availability by store state` 的測試比對兩個面的結果；`ToolPayloadKeyGuardTests` 與 `testToolsListResponseStaysWithinByteBudget` 通過。

## 3. 規格要求的測試

- [x] 3.1 requirement〈An incremental update SHALL produce the same index as a full rebuild〉的兩個 Example（`tag added to a cited work`、`two works created in one batch`）各有一個帶 `spectra-scenario` 標記的測試，既有測試已涵蓋時補標記並補足缺少的斷言。驗證：Tests/AkashicKitTests/IncrementalIndexTests.swift 通過，且測試以逐表比對完整重建的結果作為判準。
- [x] 3.2 requirement〈The index SHALL be rebuilt in full whenever an incremental update cannot be proven safe〉與設計決定〈拿不準就完整重建〉：四個 Example（`one quarantined file, then repaired`、`a second work gains a citation during the edit`、`a table is missing from the index`、`an index one version behind`）各有一個帶標記的測試，並能分辨這次是增量還是完整重建。驗證：IncrementalIndexTests 通過。
- [x] 3.3 requirement〈An index SHALL be trusted only while its recorded sources match the files on disk〉與設計決定〈索引的失效條件與 StoreRevision 分開〉：Example `size and modification time are kept` 有帶標記的測試，測試本身斷言改寫後的大小與修改時間真的與原先相同。驗證：IncrementalIndexTests 通過。
- [x] 3.4 requirement〈Reading one record SHALL decode only that record while the index is trusted〉：Example `absent key with and without a quarantined file` 有帶標記的測試，表格的兩列都驗。驗證：Tests/AkashicMCPTests/LibraryOperationTests.swift 通過。
- [x] 3.5 requirement〈A new index SHALL replace the old one only after its sources are checked again〉的 Example `status set while a rebuild is running` 有帶標記的測試；另驗證來源持續變動時試三次後回報錯誤、舊索引不變。驗證：IncrementalIndexTests 與 IndexPublicationTests 通過。
- [x] 3.6 requirement〈Dry run is the default and apply is gated on the CLI only〉的 Example `two proposals located by citekey` 有帶標記的測試，斷言其他作品的列沒有被重寫。驗證：Tests/AkashicMCPTests/EnrichServiceTests.swift 通過。
- [x] 3.7 requirement〈A new index SHALL replace the old one only after its sources are checked again〉的 Example `the second attempt loses to a published index`、`works created while the lock is held`、`a work created on the CLI while the index file cannot be replaced`，與 requirement〈Reading one record SHALL decode only that record while the index is trusted〉的 Example `two works share a citekey` 各有一個帶標記的測試；書單操作的報告另有不帶標記的測試。驗證：IndexPublicationTests、IndexQueryTests、CreateEntryCLITests 與 LibraryRuleCLITests 通過。

## 4. 文件與量測

- [x] 4.1 docs/store-format.md 的索引一段寫明：索引記有來源清單、什麼時候會自動重建、`doctor` 那一行怎麼讀；內容依設計決定〈規格只寫行為，不寫做法〉指向 `library-index` 規格，不重抄清單。README.md 與 changelog/2026-12-17-incremental-index-893.md 同步，拿掉「第一次更新會補上」那一句並寫明不支援鎖時的行為。驗證：內容審閱，逐句對照規格沒有不一致。
- [x] 4.2 [after: 2.2] docs/operation-performance.csv 加入在目前基底上重量的四種操作（加標籤、讀單筆、批次建立 10 篇、外部改檔後加標籤），5,000 篇合成庫、新舊兩版各五輪，記錄等待時間與 CPU 時間；舊基底的列保留，並在「版本與環境」分得出是哪一次。驗證：以 CSV 解析器確認欄數一致、紀錄代碼唯一、中位數可由各輪數值重算，且不含本機路徑。
- [x] 4.3 [after: 4.1, 4.2] 整體驗證：`swift test` 涵蓋的全部測試目標（分別執行，合計 5,885 個測試）與 .githooks/run-guards.sh 的整套守衛（28 支）都沒有失敗。驗證：保存兩者的完整輸出，記下執行的測試數與守衛數。
- [ ] 4.4 [after: 4.3] 併入 main 之後，在 macOS 上重跑 4.3 的兩項。4.3 早於併入 main，之後又有修改；PR 的 CI 只跑建置與守衛，不跑測試。驗證：同 4.3。
