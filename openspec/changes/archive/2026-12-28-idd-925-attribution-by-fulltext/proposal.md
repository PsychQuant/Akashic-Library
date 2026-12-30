## Why

#925：「這篇作品是不是這個人寫的」目前可以只憑 ORCID 或個人網站就寫入。維護者 2026-12-28 裁決（https://github.com/PsychQuant/Akashic-Library/issues/925#issuecomment-8141617193）：依據是作品自己的全文；ORCID、CV、系所著作表、Crossref、OpenAlex 都是線索；有線索而拿不到全文時，先建檔、先歸戶，標成「未核對」，查核後再升級或撤回。

## What Changes

- `source-of-truth-over-consent`：「身分判定」一列拆出「作者歸屬」，依據是作品全文；新增〈作者歸屬的兩種狀態〉，寫明未核對與已由全文核對各用哪個指令寫，以及線索的封閉列舉。
- `akashic-verify-person`：決定性證據從三類收成一類。CV 匯入標記、論文在資料庫登記的機構、ORCID 本人登錄的著作降為線索。
- `akashic-cv`、`person-sources.md`、`verification-traps.md`、`akashic-promote-literals`、`literal-first-then-key` 對齊；線索清單只有規則檔一份。

不改程式、不改 store format：`nominated` 與 `judged` 兩個判定層級（format 19）已經分得開兩種狀態。

## Non-Goals (optional)

- 查核「未核對」指涉的 skill（#957）。
- 已在庫的歸屬回頭核對（#956）。
- 期刊的篇目清單（#955）。

## Capabilities

### New Capabilities

- `author-attribution`: 作者歸屬以作品全文為依據、兩種狀態與線索的封閉列舉

### Modified Capabilities

(none)

## Impact

- Affected specs: `author-attribution`
- Affected code:
  - New: Tests/AkashicCLITests/AuthorAttributionProseTests.swift
  - Modified: plugin/rules/source-of-truth-over-consent.md
  - Modified: plugin/skills/akashic-verify-person/SKILL.md
  - Modified: plugin/skills/akashic-verify-person/references/verification-traps.md
  - Modified: plugin/skills/akashic-bootstrap/references/person-sources.md
  - Modified: plugin/skills/akashic-promote-literals/SKILL.md
  - Modified: .claude/skills/akashic-cv/SKILL.md
  - Modified: .claude/rules/literal-first-then-key.md
  - Modified: plugin/CHANGELOG.md
  - Modified: plugin/.claude-plugin/plugin.json
  - Modified: plugins/akashic-discovery/.claude-plugin/plugin.json
  - Modified: .githooks/plugin-shell-versions.txt
