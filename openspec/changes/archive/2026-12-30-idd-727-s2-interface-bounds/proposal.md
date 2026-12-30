## Why

#664 的驗證留下五個看過、沒有修的小決定（#727）：一個測試用的設定能讓程式離開全機共用的節流；`batch` 會把指錯的檔案原樣送給 Semantic Scholar；排在 429 封鎖後面的人每 1.05 秒醒來一次；S2 一頁多給時會少資料；`status` 在 keychain 狀態不明時寫「存在：是」。維護者 2026-12-25 選五項都修。

## What Changes

- `AKASHIC_S2_STATE_DIR` 只在 `AKASHIC_S2_BASE_URL` 或 `AKASHIC_S2_KEYCHAIN_SERVICE` 也生效時接受，否則結束碼 1。
- `batch`（CLI 與 MCP）只送 S2 文件列出的識別碼格式；其他的在送出前整批拒絕，錯誤說第幾個、不說內容。
- 送出時段的過期門檻：有 429 封鎖時從封鎖結束那一刻量。
- 分頁只被呼叫端的 `limit` 截斷；一頁多給的照收，下一頁從收到的筆數之後接。
- `akashic s2 status` 人可讀的輸出，在項目讀不到、keychain 也沒說找不到時寫「不確定」。JSON 不變。

`semantic-scholar-interface` 還在沒有封存的 change 裡，主規格沒有它可以修改，所以這五條寫成新的 capability；那份 change 裡與第一條牴觸的兩句在同一個 PR 改掉。

ASSUMPTION: `PMCID:` 後面接受有或沒有 `PMC` 的數字；S2 的文件只舉了沒有 `PMC` 的例子。

## Capabilities

### New Capabilities

- `s2-interface-bounds`: Semantic Scholar 介面的五個邊界——測試覆寫、送出的識別碼、封鎖後的時段、分頁的截斷、狀態的措辭。

### Modified Capabilities

(none)

## Impact

- Affected specs: s2-interface-bounds
- Affected code:
  - Modified: Sources/AkashicS2/S2Client.swift, Sources/AkashicS2/S2Endpoints.swift, Sources/AkashicS2/S2Throttle.swift, Sources/AkashicS2/S2Output.swift, Sources/akashic/S2Commands.swift, Tests/AkashicS2Tests/S2ClientTests.swift, Tests/AkashicCLITests/S2CommandTests.swift, docs/rulings/mcp-cli-parity.md, plugin/skills/akashic-bootstrap/references/semantic-scholar.md, plugin/CHANGELOG.md, plugin/.claude-plugin/plugin.json, .githooks/plugin-shell-versions.txt, openspec/changes/semantic-scholar-interface/design.md, openspec/changes/semantic-scholar-interface/specs/semantic-scholar-interface/spec.md
  - New: Tests/AkashicS2Tests/S2InterfaceBoundsTests.swift, changelog/2026-12-30-s2-interface-bounds-727.md
  - Removed: (none)
