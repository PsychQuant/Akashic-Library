## Why

#925 第 4 輪驗證：撤回流程的第一筆寫入早於同意；依線索建檔的例外沒排除 Google Scholar 與 Semantic Scholar；`akashic-cv` 沒有系所著作表的路。

## What Changes

- 撤回的三步先一起列給使用者，同意之後才開始。
- 例外 (b) 排除兩個爬蟲聚合。
- `akashic-cv`：系所著作表照 Tier 2；批次沒帶走的逐筆送。
- `akashic-verify-person`：已歸戶的從作品讀作者位；手上有全文就用手上的。

## Non-Goals (optional)

- 撤回與刪除的指令（#962）。
- 既有歸屬的稽核（#956）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `author-attribution`: 見上

## Impact

- Affected specs: `author-attribution`
- Affected code:
  - Modified: plugin/rules/source-of-truth-over-consent.md
  - Modified: .githooks/plugin-shell-versions.txt
  - Modified: plugin/CHANGELOG.md
  - Modified: plugin/skills/akashic-verify-person/SKILL.md
  - Modified: plugin/skills/akashic-promote-literals/SKILL.md
  - Modified: .claude/skills/akashic-cv/SKILL.md
  - Modified: Tests/AkashicCLITests/AuthorAttributionProseTests.swift
