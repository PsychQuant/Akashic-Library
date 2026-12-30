## Why

#925 第 1 輪驗證：同一條規則在四個檔各有一份，彼此矛盾；規則寫的撤回做法工具不接受；批次歸戶會帶到沒有線索的舊作品；ORCID 用顯示名稱認本人。

## What Changes

- 規則檔新增〈每一種情況怎麼寫〉：五種情況、兩種作者位各寫什麼，含撤回的三個步驟。其他檔指過來，拿掉自己的出口。
- `akashic-cv`：批次以 `--citekey` 限在有線索的作品；第三層改指線索清單。
- ORCID 比 iD，不比名稱；OpenAlex 只看印出的單位。

## Non-Goals (optional)

- 撤回與刪除作品的單一指令（#962）。
- 查核流程的 skill（#957）與既有歸屬的稽核（#956）。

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
