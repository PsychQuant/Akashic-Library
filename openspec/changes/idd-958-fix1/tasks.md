## 1. 程式與測試

- [x] 1.1 （Requirement: The check SHALL list what is not done and what may be misread）每一項各自判斷、兩個網站的配對、重複的 DOI、頁碼的位數、JSON；測試 Tests/AkashicKitTests/JournalCatalogFilesTests.swift 與 Tests/AkashicCLITests/JournalTocCLITests.swift
- [x] 1.2 （Requirement: The list of issues SHALL come from every page of the index）留著沒列出的期別、換網址的期別、空的進度檔；測試 Tests/AkashicKitTests/JournalContentsReaderTests.swift
- [x] 1.3 （Requirement: The contents pages SHALL be read by the journal-toc command）後續頁、重讀一期、標題印錯的期別、停頓、結尾說還剩哪些；測試 Tests/AkashicKitTests/JournalContentsReaderTests.swift 與 Tests/AkashicKitTests/JournalContentsStopTests.swift
- [x] 1.4 （Requirement: A stop SHALL tell what this computer could not do from what the website signalled）分頁被帶走、別的主機上的驗證字樣、錯誤狀態、晚出現的分頁；測試 Tests/AkashicKitTests/JournalContentsStopTests.swift
- [x] 1.5 （Requirement: What a person judged SHALL be recorded with a note）三種判斷與拒絕的情形；測試 Tests/AkashicKitTests/JournalCatalogFilesTests.swift
- [x] 1.6 [after: 1.1, 1.2, 1.3, 1.4, 1.5] 第 1 輪列出的每一種改壞，與這一輪新寫的判斷，各有測試失敗

## 2. 文字

- [x] 2.1 [after: 1.6] journal-toc.md、web-access.md、CHANGELOG、changelog 與版號表；量測的說法改成只說量到的

## 3. 檢查

- [ ] 3.1 [after: 2.1] 整套 `swift test` 與 `bash .githooks/run-guards.sh` 結束碼 0
