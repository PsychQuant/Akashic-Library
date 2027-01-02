## 1. 程式與測試

- [x] 1.1 （Requirement: The list of issues SHALL come from every page of the index）逐字相同才是同一期、重取清單時的配對；測試 Tests/AkashicKitTests/JournalCatalogListTests.swift，含固定種子的隨機測試
- [x] 1.2 （Requirement: The check SHALL list what is not done and what may be misread）由文章認出同一期、兩個名稱都列；測試 Tests/AkashicKitTests/JournalCatalogFilesTests.swift，含固定種子的隨機測試
- [x] 1.3 （Requirement: The contents pages SHALL be read by the journal-toc command）最久沒試的先、人認可過的標題、以網址指定；測試 Tests/AkashicKitTests/JournalContentsOrderTests.swift 與 Tests/AkashicKitTests/JournalContentsReaderTests.swift，含固定種子的隨機測試
- [x] 1.4 （Requirement: A stop SHALL tell what this computer could not do from what the website signalled）重新載入、登入頁、不印查詢字串；測試 Tests/AkashicKitTests/JournalContentsOrderTests.swift，重新載入另在真的網頁引擎裡跑
- [x] 1.5 （Requirement: What a person judged SHALL be recorded with a note）同名的兩項、季節、寫不進去；測試 Tests/AkashicKitTests/JournalCatalogFilesTests.swift 與 Tests/AkashicCLITests/JournalTocCLITests.swift
- [x] 1.6 [after: 1.1, 1.2, 1.3, 1.4, 1.5] 第 3 輪第 17 列的四種改壞，與這一輪新寫的判斷，各有測試失敗

## 2. 文字

- [x] 2.1 [after: 1.6] （Requirement: Every issue SHALL have a state）指令說明、journal-toc.md、SKILL.md、changelog 與版號表

## 3. 檢查

- [x] 3.1 [after: 2.1] 整套 `swift test` 與 `bash .githooks/run-guards.sh` 結束碼 0
