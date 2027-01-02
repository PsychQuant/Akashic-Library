## 1. 程式與測試

- [x] 1.1 （Requirement: A layout SHALL hold what differs between websites）讀得到總頁數就用它，缺 `issue.more` 時停下並點名；測試 Tests/AkashicKitTests/JournalPageBeforeTests.swift，先看到失敗
- [x] 1.2 （Requirement: A layout SHALL hold what differs between websites）`issue.position` 的寫法一律檢查；測試同一個檔
- [x] 1.3 [after: 1.1, 1.2] 每一個新的判斷改壞之後，都有測試失敗

## 2. 文字

- [x] 2.1 [after: 1.3] references/journal-toc.md 與 `layout` 的指令說明寫明缺 `issue.more` 時會停下

## 3. 檢查

- [x] 3.1 [after: 2.1] 目錄讀取與規則的測試、`bash .githooks/run-guards.sh` 結束碼 0；整套 `swift test` 由推送前的 hook 跑，不過就推不出去
