## 1. 程式與測試

- [x] 1.1 （Requirement: The list of issues SHALL come from every page of the index）四樣都相同才是同一項、一對一配對、清單的後續頁；測試 Tests/AkashicKitTests/JournalCatalogListTests.swift，含固定種子的隨機測試
- [x] 1.2 （Requirement: A stop SHALL tell what this computer could not do from what the website signalled）只認記號、換頁之前先看、短的頁面、錯誤訊息；測試 Tests/AkashicKitTests/JournalContentsTabTests.swift 與 Tests/AkashicKitTests/JournalContentsStopTests.swift
- [x] 1.3 （Requirement: The contents pages SHALL be read by the journal-toc command）停下的期別排到最後、重讀比原來少、只有一篇的期別；測試 Tests/AkashicKitTests/JournalContentsReaderTests.swift 與 Tests/AkashicKitTests/JournalCatalogListTests.swift，含固定種子的隨機測試
- [x] 1.4 （Requirement: The check SHALL list what is not done and what may be misread）期別的身分、連字號、只有一篇的提示；測試 Tests/AkashicKitTests/JournalCatalogFilesTests.swift，含固定種子的隨機測試
- [x] 1.5 （Requirement: What a person judged SHALL be recorded with a note）少打一部分的期別、沒有網址的期別；測試 Tests/AkashicKitTests/JournalCatalogFilesTests.swift
- [x] 1.6 [after: 1.1, 1.2, 1.3, 1.4, 1.5] 第 2 輪第 27 列的九種改壞，與這一輪新寫的判斷，各有測試失敗

## 2. 文字

- [x] 2.1 [after: 1.6] 指令說明、journal-toc.md、site-access.md、寫入面的分類、changelog 與版號表

## 3. 檢查

- [x] 3.1 [after: 2.1] 整套 `swift test` 與 `bash .githooks/run-guards.sh` 結束碼 0
