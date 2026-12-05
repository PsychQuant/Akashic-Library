## Why

#720 第 1 輪 verify：author 篩選的名字那一支對整欄 `people.names`（以換行接起所有名字）做 LIKE，含換行的查詢值會跨兩個名字命中，沒有名字的 person 也會因空查詢值命中；規格要求的是「某一個名字包含查詢值」。另有說明文字沒有寫出 MCP binary 要換新、只摺疊 ASCII，與 `akashic-cv` 拿 `--author` 算著作數。

## What Changes

- 名字那一支只在查詢值不含換行（LF）時比對，並排除 `people.names` 為空字串的 person。index 的 `people.names` 以 LF 分隔名字（讀端 `GraphBuilder.personLabel` 也以 LF 切），所以不含 LF 的子字串必定落在單一名字之內。
- `akashic_search` 的 author 說明與 `akashic-bootstrap` 第 1 步改寫成「僅 ASCII 字母不分大小寫」；第 1 步寫明 MCP 要換成含 #720 的 binary 才有這個行為，舊版用名字查不到時要再用 person key 查。
- `akashic-cv` 改用 `akashic person <key>` 算一個人的著作數。
- 測試：跨名字、無名字、`%` 與反斜線，萬用字元的負例與正例改用自建的虛構 fixture。

## Non-Goals

- 不改 index schema（不新增逐名的表、不升 `schemaVersion`）：CLI 與 MCP 共用同一個 index 檔，MCP 要等下一次 release，升版會讓兩邊輪流把 index 判成過期而重建。
- 名字本身含換行的 person：index 已把 LF 當名字分隔符，這種名字在 index 裡本來就被切開，不在本次範圍。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `author-search-filter`: 名字比對以單一名字為單位；說明文字的大小寫範圍與 MCP 版本條件

## Impact

- Affected specs: author-search-filter
- Affected code:
  - Modified: Sources/AkashicQuery/QueryEngine.swift, Sources/akashic-mcp/Server.swift, plugin/skills/akashic-bootstrap/SKILL.md, .claude/skills/akashic-cv/SKILL.md, Tests/AkashicKitTests/IndexQueryTests.swift, Tests/AkashicCLITests/AuthorSearchFilterProseTests.swift, plugin/CHANGELOG.md, changelog/2026-12-05-author-filter-person-names-720.md, .githooks/plugin-shell-versions.txt
