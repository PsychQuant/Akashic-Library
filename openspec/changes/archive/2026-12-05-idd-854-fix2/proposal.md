## Problem

#854 第 2 輪 verify 的 4 項 Blocking 都是第 1 輪修正帶出來的：Crossref 回傳的每一筆都算候選，「查完沒有候選」幾乎走不到；條目沒有作者或只有 arXiv 編號時，比對與 Crossref 查詢都沒有基準；改寫 spec 時拿掉了回報兩版頁數、補充資料 DOI、正式版全文經 fetch-fulltext 取的條文與一個情境；首頁戳記的編號用法前後矛盾。

## Root Cause

第 1 輪修正為了讓三份文字一致而收緊規則，但沒有回頭對照每條規則走不走得到（結局 3）、需要哪些輸入（第一作者）、改寫時拿掉了什麼（spec 第 4 條），也沒有把戳記的兩種用法分開寫。

## Proposed Solution

照使用者 2026-12-04 的決定（#854 的 decision 留言）：

- Crossref 的回傳要過入門條件（標題相似度 ≥ 0.92，或第一作者姓氏相同）才算候選。
- 新增第 0 步：先從 DataCite 取預印本自己的標題、第一作者與首次投稿日，之後的比對與查詢都用它；取不到時結局是「沒有查完」。
- spec 補回回報契約、全文那一句與情境。
- 戳記上的編號只有在檔已確認是這一篇（讀過首頁、首頁標題與條目標題相符）時才拿來查。

## Non-Goals

- 不新增第六種結局，不另訂新的門檻數字。
- 第 2 輪的 In-scope fix 只順手修列 9、12、15；其餘不動。
- 不改 `akashic` CLI，不改 `publishers.md`。

## Success Criteria

- 新與加強的釘字測試在修正前 15 支裡 6 支失敗，修正並封存後全過。
- `.githooks/run-guards.sh` 結束碼 0。

## Impact

- Affected specs: arxiv-published-version
- Affected code:
  - Modified: plugin/skills/akashic-bootstrap/references/work-sources.md, plugin/skills/akashic-bootstrap/SKILL.md, plugin/skills/akashic-fetch-fulltext/SKILL.md, Tests/AkashicCLITests/ArxivPublishedVersionProseTests.swift, plugin/CHANGELOG.md, changelog/2026-12-04-arxiv-published-version-854.md, .githooks/plugin-shell-versions.txt
