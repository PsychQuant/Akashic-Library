## 1. 程式與測試

- [x] 1.1 （Requirement: Every issue SHALL have a state）標題對另一期也對就不採用；測試 Tests/AkashicKitTests/JournalWhichIssueTests.swift，含固定種子的隨機測試
- [x] 1.2 （Requirement: The check SHALL list what is not done and what may be misread）沒有文章、沒有期號、逐篇比、拆成兩期；測試 Tests/AkashicKitTests/JournalCatalogFilesTests.swift
- [x] 1.3 （Requirement: The contents pages SHALL be read by the journal-toc command）次序不看時鐘、再認可一次標題；測試 Tests/AkashicKitTests/JournalContentsOrderTests.swift 與 Tests/AkashicKitTests/JournalContentsReaderTests.swift
- [x] 1.4 （Requirement: A stop SHALL tell what this computer could not do from what the website signalled）登入頁、舊的錯誤頁、拒絕的網址；測試 Tests/AkashicKitTests/JournalContentsOrderTests.swift
- [x] 1.5 （Requirement: What a person judged SHALL be recorded with a note）期別只寫月份；測試 Tests/AkashicKitTests/JournalCatalogFilesTests.swift
- [x] 1.6 [after: 1.1, 1.2, 1.3, 1.4, 1.5] 第 4 輪列出的三種改壞，與這一輪新寫的判斷，各有測試失敗

## 2. 文字

- [x] 2.1 [after: 1.6] （Requirement: The list of a journal's articles SHALL come from the journal's own website）（Requirement: A new catalogue SHALL record where it was read from）逐期同意才匯入與存檔：SKILL.md、journal-toc.md；另有指令說明、changelog 與版號表

## 3. 檢查

- [x] 3.1 [after: 2.1] 整套 `swift test` 與 `bash .githooks/run-guards.sh` 結束碼 0
