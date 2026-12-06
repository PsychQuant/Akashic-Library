## Why

`akashic_search(author:)` 與 `akashic query --author` 用名字查不到作者已歸戶成 person 的條目：篩選只比對 person key（整串相同）與未歸戶的 literal，從不讀 index 的 `people.names`。歸戶做得越完整，用名字查到的越少，`akashic-bootstrap` 第 1 步「寫入前先查」因此漏掉已存在的條目、建出重複（#720）。

## What Changes

- `QueryEngine.find` 的 author 條件多比對一支：已歸戶作者所指 person 的所有名字（authorized 與 variant）的子字串，不分大小寫（SQLite `lower()`，與 literal 那一支相同），LIKE 萬用字元照字面比對。
- person key 完全命中與 literal 子字串兩支保留。
- MCP `akashic_search` 的 author 說明、CLI `--author` 的 help、`QueryFilter.author` 的註解、`akashic-bootstrap` 第 1 步與 repo 內 `akashic-cv` skill 的描述改成實際行為。
- 依結果筆數判斷的呼叫者會看到變化：用姓查時，已歸戶作者的條目也會回來。

## Non-Goals

- 團體作者（organization）用名字或 key 查詢：index 沒有 organization 的名字表，另開 #862。
- person key 的子字串比對：Expected 只要求名字；key 照舊整串相同。
- 非 ASCII 的大小寫摺疊：SQLite `lower()` 只處理 ASCII，與 literal 那一支現有行為相同。

## Capabilities

### New Capabilities

- `author-search-filter`: `akashic_search` 與 `akashic query` 的 author 篩選比對哪些作者、怎麼比對

### Modified Capabilities

(none)

## Impact

- Affected specs: author-search-filter（新增）
- Affected code:
  - Modified: Sources/AkashicQuery/QueryEngine.swift, Sources/akashic-mcp/Server.swift, Sources/akashic/QueryCommands.swift, Tests/AkashicKitTests/IndexQueryTests.swift, plugin/skills/akashic-bootstrap/SKILL.md, .claude/skills/akashic-cv/SKILL.md, plugin/.claude-plugin/plugin.json, plugin/CHANGELOG.md
  - New: changelog/2026-12-05-author-filter-person-names-720.md
