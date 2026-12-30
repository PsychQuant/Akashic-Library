# 2026-12-30 #727 Semantic Scholar 介面的五個邊界

#664 的驗證留下五個看過、沒有修的小決定，維護者 2026-12-25 選五項都修。

## 改了什麼

- **狀態檔目錄只在測試時改得動**：`AKASHIC_S2_STATE_DIR` 單獨設會離開全機共用的節流，現在以結束碼 1 拒絕；`AKASHIC_S2_BASE_URL` 或 `AKASHIC_S2_KEYCHAIN_SERVICE` 也生效時照收。
- **`batch` 只送認得的識別碼**：S2 文件列出的 sha 與八個前綴，加上裸 DOI。以前只擋含空白的行，`--ids-file` 指錯檔時 `API_KEY=…` 會原樣送給 S2。CLI 與 MCP 同一個檢查；有一個不是就整批不送，錯誤說第幾個與收哪些格式，不說內容。
- **排在 429 封鎖後面的時段留著**：時段的 60 秒過期門檻改從封鎖結束那一刻量。以前封鎖剩 60 秒時，第二個排隊的人把時段當成過期，每 1.05 秒醒來一次：測試裡同一個情境睡 58 次，現在睡 1 次。兩種寫法都沒有超速。
- **只有使用者給的 `limit` 會截斷**：S2 一頁給得比要的多時照收，下一頁從收到的筆數之後接。以前截到一頁要的筆數就停，沒給 `limit` 也會少資料。沒有量到過 S2 真的多給。
- **`akashic s2 status` 不把不確定說成「是」**：讀不到、而 keychain 也沒有回答「找不到」時寫「不確定」。`--json` 與 MCP 的 `present` 不變，skill 靠它選路。

## 代價與分不出來的

- S2 新增識別碼前綴時，要在 `S2Endpoints.isRecognizedPaperID` 手動加；加之前，新格式會被 `batch` 拒絕。單筆的端點（`paper`、`references` 等）不檢查格式。
- 剛好 40 個十六進位字元的機密與 S2 的 sha 分不開；寫在 `ARXIV:`、`ACL:` 後面，或 `URL:` 網址的路徑與參數裡的，也看不出來。

## 規格

`semantic-scholar-interface` 還在沒有封存的 change 裡，主規格沒有它可以改，所以寫成新的 capability `s2-interface-bounds`（change `idd-727-s2-interface-bounds`）。那份 change 裡與第一項牴觸的兩句、design 取捨表的四列一起改了。
