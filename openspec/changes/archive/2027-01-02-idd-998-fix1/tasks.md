## 1. 程式與測試

- [x] 1.1 （Requirement: Every issue SHALL have a state）（Requirement: The contents pages SHALL be read by the journal-toc command）重新載入一次，不停下；測試 Tests/AkashicKitTests/JournalPageBeforeTests.swift，隨機測試含通往別期的連結、兩頁的期別與中途中斷
- [x] 1.2 [after: 1.1] （Requirement: The contents pages SHALL be read by the journal-toc command）換頁之前的文章寫進資料夾，分頁關掉就忘掉；測試同一個檔
- [x] 1.3 （Requirement: The check SHALL list what is not done and what may be misread）三期共用時也列出網址；測試 Tests/AkashicKitTests/JournalCatalogFilesTests.swift
- [x] 1.4 [after: 1.1, 1.2, 1.3] 每一個新的判斷改壞之後，都有測試失敗

## 2. 文字

- [x] 2.1 [after: 1.4] （Requirement: What a person judged SHALL be recorded with a note）`no-articles` 的定義：指令說明、references/journal-toc.md、changelog 與版號表

## 3. 檢查

- [x] 3.1 [after: 2.1] 目錄讀取與規則的測試、`bash .githooks/run-guards.sh` 結束碼 0；整套 `swift test` 由推送前的 hook 跑，不過就推不出去
