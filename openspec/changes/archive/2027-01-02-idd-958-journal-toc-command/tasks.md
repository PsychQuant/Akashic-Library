## 1. 檔案與版面

- [x] 1.1 （Requirement: A layout SHALL hold what differs between websites）版面檔：欄位逐一認得、不認得的具名拒絕、標題樣板、內建 `cambridge-core`；測試 Tests/AkashicKitTests/JournalCatalogFilesTests.swift 與 Tests/AkashicCLITests/JournalTocCLITests.swift
- [x] 1.2 [after: 1.1] （Requirement: The list of issues SHALL come from every page of the index）期別清單與進度檔：一期一行、整檔換寫、重取清單時的合併；測試 Tests/AkashicKitTests/JournalCatalogFilesTests.swift

## 2. 讀取

- [x] 2.1 [after: 1.2] （Requirement: The contents pages SHALL be read by the journal-toc command）頁面的收集運算式、卷期標題比對、分頁、狀態；對假瀏覽器的測試 Tests/AkashicKitTests/JournalContentsReaderTests.swift
- [x] 2.2 [after: 2.1] （Requirement: A stop SHALL tell what this computer could not do from what the website signalled）結束碼、重試與等待、上次停下的分頁先看一眼；同一個測試檔
- [x] 2.3 [after: 2.1] `list`：所有卷期頁與它的後續頁、換主機的連結、換了索引頁就拒絕；同一個測試檔

## 3. 檢查與人的判斷

- [x] 3.1 [after: 1.2] （Requirement: The check SHALL list what is not done and what may be misread）`check`：三組離線 fixture；測試 Tests/AkashicKitTests/JournalCatalogFilesTests.swift 與 Tests/AkashicCLITests/JournalTocCLITests.swift
- [x] 3.2 [after: 1.2] （Requirement: What a person judged SHALL be recorded with a note）`mark`；測試 Tests/AkashicCLITests/JournalTocCLITests.swift

## 4. 登記與文字

- [x] 4.1 [after: 2.3, 3.1, 3.2] 子命令登記到 CLI、寫入閘的裁決表、MCP 對照表；驗收：相關的登記測試全過
- [x] 4.2 [after: 4.1] SKILL.md、journal-toc.md、site-access.md 改成呼叫子命令，寫進這次量到的版面；Tests/AkashicCLITests/JournalCatalogProseTests.swift 釘住 skill 叫的是子命令
- [x] 4.3 [after: 4.2] plugin 版號、CHANGELOG、版號表、changelog

## 5. 檢查

- [x] 5.1 [after: 4.3] 以真的網站讀分頁的期別與專刊各至少一期，結果寫進 changelog；整套 `swift test` 與 `bash .githooks/run-guards.sh` 結束碼 0
