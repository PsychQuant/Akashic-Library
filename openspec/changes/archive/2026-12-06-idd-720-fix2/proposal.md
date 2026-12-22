## Why

#720 verify 第 2 輪：`akashic-bootstrap` 第 1 步說舊版 binary「只比對 literal」，其實舊版的 person key 也是完全命中；而且要不要再用 person key 查，條件寫成「用名字查不到」，漏掉了「回了別的條目、但沒有要找的那一篇」。另有三個測試缺口：跨名字測試的 CRLF 斷言分不出位元組判斷與 `Character` 判斷，說明文字測試可被註解行與缺參數的指令騙過，沒有「literal 本身含換行」的正向測試。

## What Changes

- `akashic-bootstrap` 第 1 步：舊版 binary 的 person key 仍是完全命中，只是姓名子字串只比對未歸戶的 literal；用名字查時，只要結果沒有確認到要找的那一篇（即使回了別的條目），都不能當成 store 沒有，要先找 person key 再查一次。
- 測試：CR LF 接縫的判別測試、literal 含換行的正向測試；說明文字測試只認 Option 屬性開頭的那一行、計數指令要帶 `<person-key>`。
- 更正修正輪 1 的紀錄裡「注入 E 讓測試失敗」那一句。

## Non-Goals

- 不改 `QueryEngine.find` 的行為：第 2 輪各席都判定程式正確，這次只補測試與文件。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `author-search-filter`: bootstrap 第 1 步對舊版 binary 的描述與回查條件；新增 CR LF 接縫與 literal 含換行兩個 Example

## Impact

- Affected specs: author-search-filter
- Affected code:
  - Modified: plugin/skills/akashic-bootstrap/SKILL.md, Tests/AkashicKitTests/IndexQueryTests.swift, Tests/AkashicCLITests/AuthorSearchFilterProseTests.swift, plugin/CHANGELOG.md, changelog/2026-12-05-author-filter-person-names-720.md, .githooks/plugin-shell-versions.txt
