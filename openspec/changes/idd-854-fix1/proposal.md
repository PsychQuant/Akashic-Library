## Problem

`arxiv-published-version`（#854）第 1 輪 verify 找到 11 項 Blocking：何時查 Crossref 三處說法不同、待人工判定與「沒找到」混在一起、fetch-fulltext 在批次中途建條目、沒有 DOI 的 arXiv 條目走不到查詢、首頁戳記會拿別篇的編號去查、反向驗證不比作者、年份基準沒定義、取號與形狀不合沒有出口、`IsPreviousVersionOf` 被排除、補欄位的分類太寬、arXiv 檔的存檔條件兩處相反。規格的五條都寫 No executable check，沒有任何測試擋得住這些不一致。

## Root Cause

第一版把程序寫成三份文字（`work-sources.md`、兩個 SKILL.md）加一份 spec，彼此沒有機械檢查；停止規則與結局在封存前改過一次，只改到其中幾處。

## Proposed Solution

- 改寫 `arxiv-published-version` 的五條 requirement，每條帶 Example；Example 由 `Tests/AkashicCLITests/ArxivPublishedVersionProseTests.swift` 釘住文字（repo 既有慣例，例如 `FulltextDivisionOfLabourTests`）。
- 照 issue Expected 1.3：來源 1、2 都沒有給出任何候選時才查 Crossref。
- DataCite 的 `IsVersionOf` 與 `IsPreviousVersionOf` 都當候選。
- 反向驗證加第一作者；年份基準一律取自 DataCite。
- 結局分成封閉的五種。
- fetch-fulltext 在第 1 步查、批次中不建條目；首頁戳記只判斷是不是預印本；arXiv 檔通過第 6 步確認才存。

## Non-Goals

- 不改 `akashic` CLI，不改 `publishers.md`。
- 第 1 輪的 In-scope fix 各列（12–15、19–27）不在這一輪：這次 run 帶 review 旗標，只修 Blocking。
- 不實跑驗收條件 1–3（#856）。

## Success Criteria

- 新測試在修正前的文字上失敗、修正後通過。
- `.githooks/run-guards.sh` 與讀 SKILL 散文的既有測試照樣通過。

## Impact

- Affected specs: arxiv-published-version
- Affected code:
  - New: Tests/AkashicCLITests/ArxivPublishedVersionProseTests.swift
  - Modified: plugin/skills/akashic-bootstrap/references/work-sources.md, plugin/skills/akashic-bootstrap/SKILL.md, plugin/skills/akashic-fetch-fulltext/SKILL.md, plugin/CHANGELOG.md, changelog/2026-12-04-arxiv-published-version-854.md, .githooks/plugin-shell-versions.txt
