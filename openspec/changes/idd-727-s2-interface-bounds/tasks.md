## 1. 測試先寫（在改動前看到失敗）

- [x] 1.1 `Tests/AkashicS2Tests/S2InterfaceBoundsTests.swift`：每個 Example 一支帶標記的測試。驗證：先加名稱的骨架、行為不變時，10 支有 8 支因斷言失敗；另外 2 支（測試覆寫下接受狀態檔目錄、收下全部格式）鎖住不該改變的行為
- [x] 1.2 `Tests/AkashicCLITests/S2CommandTests.swift`：單獨設狀態檔目錄回 1、`API_KEY=…` 那一行不送出也不回顯、`status` 的措辭。驗證：由 PR 的 macOS 檢查編譯

## 2. 實作

- [x] 2.1 「The throttle state directory is redirected only beside another test override」：`S2Settings.resolve`
- [x] 2.2 「Batch sends only documented identifier forms」：`S2Endpoints.isRecognizedPaperID`，CLI 與 MCP 共用
- [x] 2.3 「Slots queued behind a back-off are kept」：`S2FileThrottle.reserveSlot`
- [x] 2.4 「Only the caller's limit shortens a paged result」：`S2Endpoints.paginate`
- [x] 2.5 「The status text does not claim an unconfirmed key」：`S2Output.presenceText`，JSON 不變

## 3. 文件

- [x] 3.1 開著的 change `semantic-scholar-interface` 裡牴觸的兩句與取捨表的四列；`docs/rulings/mcp-cli-parity.md` 的 `akashic_s2` 一列
- [x] 3.2 設定文件 `semantic-scholar.md`、`plugin/CHANGELOG.md`、plugin 版號與版號表；`changelog/2026-12-30-s2-interface-bounds-727.md`
