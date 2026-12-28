## Why

#955 第 4 輪驗證：遇到等人驗證的頁面會接著走，與使用者的裁決不同；落地主機檢查沒寫比對哪個主機；讀不到連結屬性。

## What Changes

- 有任何訊號就停下這一批，包括等人驗證。
- 落地主機檢查的 `EXPECT` 填這一頁的網址檔；連結與 DOI 另外讀屬性。
- 拿掉「同一期只從一個網站讀」與固定的三種清單。
- 換了「所有卷期」頁就從頭開始；既有作品也掛進目錄；`checked:fulltext` 不含 DOI 與 PMID。

## Non-Goals (optional)

- 逐期讀取做成子命令（#958）。
- 標題與日期的更正入口（#745）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `journal-catalog`: 見上

## Impact

- Affected specs: `journal-catalog`
- Affected code:
  - Modified: plugin/rules/source-of-truth-over-consent.md
  - Modified: .githooks/plugin-shell-versions.txt
  - Modified: plugin/CHANGELOG.md
  - Modified: plugin/skills/akashic-venue-works/SKILL.md
  - Modified: plugin/skills/akashic-venue-works/references/journal-toc.md
  - Modified: plugin/skills/akashic-venue-works/references/site-access.md
  - Modified: Tests/AkashicCLITests/JournalCatalogProseTests.swift
