## Why

#955 第 1 輪驗證：多頁的期別讀一頁就算完成；網站確定沒有的期別記不下來；進度檔沒有固定位置；條款看舊紀錄；`Report` 整欄排除；目錄頁的值先寫進庫沒有規格。

## What Changes

- 每期四種狀態，完成的是 `read` 與 `absent`；多頁要全部讀完。
- 進度檔的固定位置、完整網址、只試讀一次。
- 先看現行條款；開新主機前先確認。
- 收錄邊界依內容；對照處理沒有 DOI 的。
- 目錄頁的值可以先寫；全文核對過的加標籤 `checked:fulltext`。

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
