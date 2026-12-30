## Why

#925 第 2 輪驗證：第 1 輪只改了被點名的檔，同一件事在別的檔還有舊說法；那張表漏了「查過仍判不出來而拿不到全文」「明顯不合」與「已經歸給別人」；狀態表與情況表對「看過仍判不出來」給不同的寫法；批次先歸戶再加標籤，中斷會留下沒有線索的歸屬。

## What Changes

- 那張表改成六種情況，`akashic-promote-literals` 自己的三個出口刪掉、指到表。
- ORCID 一律比 iD，OpenAlex 的單位要對得到唯一一位作者。
- `akashic-cv`：先加線索標籤再歸戶、恢復 `source` 欄位、系所的著作表不受 `--allow-tier3` 限制。

## Non-Goals (optional)

- 撤回與刪除的單一指令（#962）。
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
  - Modified: plugin/skills/akashic-verify-person/references/verification-traps.md
  - Modified: plugin/skills/akashic-promote-literals/SKILL.md
  - Modified: plugin/skills/akashic-bootstrap/references/person-sources.md
  - Modified: .claude/rules/literal-first-then-key.md
  - Modified: .claude/skills/akashic-cv/SKILL.md
  - Modified: Tests/AkashicCLITests/AuthorAttributionProseTests.swift
