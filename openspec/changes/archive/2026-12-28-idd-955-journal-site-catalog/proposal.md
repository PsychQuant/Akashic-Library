## Why

#955：`akashic-venue-works` 的篇目清單只來自 OpenAlex，漏收看不出來。維護者 2026-12-28 裁決：期刊有哪些文章以期刊自己的網站為依據，逐期翻目錄頁；資料庫只用來事後對照；欄位的值以文章本身為準。

## What Changes

- `akashic-venue-works`：新增〈篇目〉一段，從期刊網站的「所有卷期」頁取得期別清單，逐期讀目錄頁；OpenAlex 與 Crossref 改成對照；收錄邊界看目錄頁的欄目；目錄 library 的 `source` 記網站的網址；匯入之後逐篇以全文核對。
- 新檔 `references/journal-toc.md`：逐期讀取的程序、每期的狀態、進度檔的格式。
- `references/site-access.md`：Cambridge Core 一節。
- 規則檔 (c) 列：拿掉「這是要求，不是現況」。

## Non-Goals (optional)

- 把逐期讀取的迴圈做成 `akashic` 子命令（另開 issue）。
- 調整全文每站每天的次數上限。
- 核對已經用 OpenAlex 建好的目錄。

## Capabilities

### New Capabilities

- `journal-catalog`: 期刊的篇目以期刊網站為依據、每期有狀態、資料庫只供對照

### Modified Capabilities

(none)

## Impact

- Affected specs: `journal-catalog`
- Affected code:
  - New: plugin/skills/akashic-venue-works/references/journal-toc.md
  - New: Tests/AkashicCLITests/JournalCatalogProseTests.swift
  - Modified: plugin/skills/akashic-venue-works/SKILL.md
  - Modified: plugin/skills/akashic-venue-works/references/site-access.md
  - Modified: plugin/rules/source-of-truth-over-consent.md
  - Modified: plugin/CHANGELOG.md
  - Modified: .githooks/plugin-shell-versions.txt
