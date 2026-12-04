## Why

條目或取得的檔是 arXiv 預印本時，`akashic-bootstrap` 與 `akashic-fetch-fulltext` 都沒有任何一步去查它有沒有正式發表的版本。結果是引用停在預印本、正式版改寫過的內容沒人看到，而條目看起來是完整的，不會報錯（#854）。

## What Changes

- `akashic-bootstrap` 的 `work-sources.md` 新增一節，寫完整的程序：四個觸發條件、三個來源的順序（arXiv 摘要頁、DataCite 的 `IsVersionOf`、Crossref 標題查詢）與每個來源量過或沒量過的事實、候選 DOI 的反向驗證基準、找到與沒找到時的處置、乾跑的分類。
- `akashic-bootstrap/SKILL.md` 與 `akashic-fetch-fulltext/SKILL.md` 各寫觸發條件、來源順序與處置摘要，指到那一節。
- plugin 殼 0.13.21 → 0.13.22，CHANGELOG 與 `changelog/` 各記一筆。

## Non-Goals

- 不改 `akashic` CLI。讓 `fulltext take` 自己認出 arXiv 戳記是 #855。
- 不改 `publishers.md`（arXiv 的 `fetch` 實測是 #852）。
- 不處理 arXiv 以外的預印本平台（bioRxiv、PsyArXiv、SSRN）。
- 不合併、不刪除預印本條目。
- ASSUMPTION: 驗收條件 1–3 是實跑行為，這次不實跑；驗收方式是文字可追溯，第一次實跑時照 `site-knowledge-goes-back-into-the-plugin` 寫回。

## Capabilities

### New Capabilities

- `arxiv-published-version`: 兩個 skill 遇到 arXiv 預印本時查正式發表版本的觸發條件、來源順序、反向驗證與處置

### Modified Capabilities

(none)

## Impact

- Affected specs: arxiv-published-version
- Affected code:
  - New: changelog/2026-12-04-arxiv-published-version-854.md
  - Modified: plugin/skills/akashic-bootstrap/references/work-sources.md, plugin/skills/akashic-bootstrap/SKILL.md, plugin/skills/akashic-fetch-fulltext/SKILL.md, plugin/.claude-plugin/plugin.json, .githooks/plugin-shell-versions.txt, plugin/CHANGELOG.md
