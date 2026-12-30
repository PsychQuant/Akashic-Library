# #950：其餘 target 與 App 升到 Swift 6 語言模式

#944 只讓 `akashic-mcp` 用 Swift 6 語言模式。其他 target 還在 Swift 5 模式，編譯器在那裡不回報大部分的 data race。

## 改了什麼

- `Package.swift`：整個 package 用 `.v6`，`akashic-mcp` 不再單獨設定。`AkashicApp/project.yml` 的 `SWIFT_VERSION` 改成 6.0。
- 核心資料模型（`Entry`、`Person`、`Organization`、識別碼、provenance、命題與估值）都是值，標成 `Sendable`。`TemporalValue` 與 `TimelineOf` 在內容是 `Sendable` 時才是。
- 三個改名與裁決的報告型別也標了；先前註解說明「要加就整族一起加」的理由已經不成立，拿掉。
- 編譯器看不出來的全域狀態標成 `nonisolated(unsafe)`，各自寫明依據：`SourcePlacement` 進行中的暫存檔登記（持有鎖才讀寫）、`LegacyCopyReport` 的三個計數（一個 process 只有一個命令、依序執行）、`YAML` 的 formatter 與 tag 常數。
- 三個測試接縫的預設值 `noOp` 從常數改成每次取得一個值；它們沒有狀態。
- 三處把 C 字串緩衝區轉成 `String` 的寫法被列為過時，改成建議的寫法；結果相同（同樣到第一個 0 為止、同樣修補不合法的 UTF-8）。
- `FileWatcher` 的兩個閉包標成 `@Sendable`：它們本來就在監看器自己的佇列上被呼叫。App 建立監看器的兩段相同程式合成一個函式。
- 測試：放到背景執行緒的部分，改成只帶需要的值，或寫明為什麼安全。

## 影響

使用者看不到差別：工具、命令、輸出與檔案格式都沒有改。
