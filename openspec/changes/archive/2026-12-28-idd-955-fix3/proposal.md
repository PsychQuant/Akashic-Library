## Why

#955 第 3 輪驗證：三輪都沒有收斂，被擋的多半是 issue 沒有要求、我們自己加的程序。

## What Changes

- 拿掉試讀三期、差異的續跑檔、每一篇那一格的原文。
- 主機改用 `web-access.md` 既有的落地主機檢查，不另寫一套；每個網站的「所有卷期」頁由使用者給。
- 匯入前的停止條件寫成一條共同的要求。
- DOI 比標題、作者與起始頁；`checked:fulltext` 只管全文有印的書目欄位。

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
  - Modified: plugin/skills/akashic-bootstrap/references/web-access.md
  - Modified: Tests/AkashicCLITests/JournalCatalogProseTests.swift
