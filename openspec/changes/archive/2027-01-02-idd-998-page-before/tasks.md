## 1. 程式與測試

- [x] 1.1 （Requirement: Every issue SHALL have a state）（Requirement: The contents pages SHALL be read by the journal-toc command）換頁之前的文章與新的一頁比；測試 Tests/AkashicKitTests/JournalPageBeforeTests.swift，含固定種子的隨機測試，先看到失敗
- [x] 1.2 [after: 1.1] （Requirement: The contents pages SHALL be read by the journal-toc command）靠人認可才採用時，文章全在另一期的那一行裡就停下；測試同一個檔
- [x] 1.3 （Requirement: The check SHALL list what is not done and what may be misread）同一個網站的兩期共用的文章網址；測試 Tests/AkashicKitTests/JournalCatalogFilesTests.swift
- [x] 1.4 [after: 1.2, 1.3] 每一個新的判斷改壞之後，都有測試失敗

## 2. 文字

- [x] 2.1 [after: 1.4] references/journal-toc.md 的規則與結束碼 5、指令說明、changelog、plugin 版號與版號表；驗收：規則測試與守衛通過

## 3. 檢查

- [x] 3.1 [after: 2.1] 目錄讀取與規則的測試、`bash .githooks/run-guards.sh` 結束碼 0；整套 `swift test` 由推送前的 hook 跑，不過就推不出去
