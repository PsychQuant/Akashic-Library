## Why

#724：來源可靠度的排序散在兩份文件，Google Scholar、Semantic Scholar 與查重都不在裡面。維護者 2026-12-28 裁決（https://github.com/PsychQuant/Akashic-Library/issues/724#issuecomment-8141617858）：原典是作品的正式版，紙本與出版社 PDF 同級；Google Scholar 最低，書目資料與「查無」都不能當依據；排序寫在 Akashic 的規則檔。

## What Changes

- `source-of-truth-over-consent` 新增〈來源可靠度的排序〉：依問題分四列，各寫依據與其次的順序；寫明原典在最上面的理由、來源數量不等於證據數量、查重的結論要附覆蓋範圍。

## Non-Goals (optional)

- `akashic-venue-works` 改成以期刊網站為依據（#955）。
- 改 che-zotero-mcp 的 `DATA_SOURCE_CREDIBILITY.md`。

## Capabilities

### New Capabilities

- `source-reliability-order`: 依問題類型排列來源的可靠度

### Modified Capabilities

(none)

## Impact

- Affected specs: `source-reliability-order`
- Affected code:
  - New: Tests/AkashicCLITests/SourceReliabilityOrderTests.swift
  - Modified: plugin/rules/source-of-truth-over-consent.md
  - Modified: plugin/CHANGELOG.md
  - Modified: .githooks/plugin-shell-versions.txt
