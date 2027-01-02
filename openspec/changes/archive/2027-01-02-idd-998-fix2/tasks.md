## 1. 程式與測試

- [x] 1.1 （Requirement: The contents pages SHALL be read by the journal-toc command）拿掉有死路的規則，重新載入時印一行；測試 Tests/AkashicKitTests/JournalPageBeforeTests.swift
- [x] 1.2 （Requirement: Every issue SHALL have a state）重新要了一次之後就忘掉；測試同一個檔
- [x] 1.3 [after: 1.1, 1.2] 每一個新的判斷改壞之後，都有測試失敗；第 2 輪的反例再跑一次

## 2. 文字

- [x] 2.1 [after: 1.3] （Requirement: What a person judged SHALL be recorded with a note）指令說明、references/journal-toc.md、changelog 與版號表

## 3. 檢查

- [x] 3.1 [after: 2.1] 目錄讀取與規則的測試結束碼 0；整套 `swift test` 與守衛由推送前的 hook 跑，不過就推不出去
