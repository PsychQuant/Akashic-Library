## Why

#925 第 3 輪驗證：有線索而全文分不出的作者位，表和狀態定義給不同答案；`akashic-cv` 仍取代原本的 `source` 欄位；兩個 skill 還有表以外的寫法。

## What Changes

- 情況表改成六列互斥：先看全文的結論，再看有沒有線索。線索標籤不論落在哪一列都加。
- 「指名」要對得到一個作者位，寫在線索表前面，不再逐列寫。
- `akashic-cv`：`source` 欄位照原本；三層是取得的順序；全文判定交給 `akashic-verify-person`。
- 規則第 4 條的例外 (b) 納入依線索建檔的作品。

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
