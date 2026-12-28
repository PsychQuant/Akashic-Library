## Why

#955 第 2 輪驗證：試讀中斷後會被跳過；清單沒列也算確定沒有；完成的期別能不能為了查差異重開沒寫；Crossref 的清單沒寫怎麼取完；開主機與驗網址的兩道檢查只寫在分支裡；加「已核對」標籤前沒比庫裡的值。

## What Changes

- 前置檢查放在所有開頁動作之前；試讀沒完成就先補。
- `absent` 只算網站明說沒有的；每次重跑重讀期別清單。
- 對照：Crossref 取完、DOI 先確認、查過就記。
- 開網址的總規則（`web-access.md`）加上第三種：目錄頁上同一個、使用者確認過的主機的連結。
- 腳本與停頓數值改成建議；存檔前拿掉原文。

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
  - Modified: plugin/skills/akashic-bootstrap/references/web-access.md
  - Modified: .claude/rules/web-access-via-safari-browser.md
  - Modified: Tests/AkashicCLITests/JournalCatalogProseTests.swift
