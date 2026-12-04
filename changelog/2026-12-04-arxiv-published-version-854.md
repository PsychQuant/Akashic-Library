# #854：條目或檔案是 arXiv 預印本時，查出正式發表的版本

`akashic-bootstrap` 與 `akashic-fetch-fulltext` 原本沒有任何一步以「這是 arXiv 預印本」為條件去查正式版：`work-sources.md` 只把 arXiv 預印本列為取作者機構的第 3 順位來源，`take` 分得出正式版、作者稿與補充資料，但取到預印本時流程就停在那裡。這一張補上那一段程序。規格：新 capability `arxiv-published-version`（Spectra change `idd-854-skill-arxiv`），五條 requirement。

## 改了什麼

- **完整程序只寫一份**：`plugin/skills/akashic-bootstrap/references/work-sources.md`〈arXiv 預印本：查正式發表的版本〉。兩個 SKILL.md 寫觸發條件、來源順序與處置摘要，指到那一節。
- **觸發條件**（封閉列舉，四個）：`fields.eprinttype` 是 `arxiv`；DOI 以 `10.48550/arXiv.` 開頭；來源網址在 `arxiv.org`；取得的檔首頁有 arXiv 版本戳記。第四個由 Claude 讀首頁判斷，因為 `take` 不回報它（#855）。
- **三個來源的順序**：arXiv 摘要頁 → DataCite 的 `IsVersionOf` → Crossref 標題查詢；某個來源的候選通過反向驗證就停，沒有候選或都沒過才往下一個。`IsPreviousVersionOf` 沒有量過，不當候選、只在回報列出。不打 `export.arxiv.org` 的 API（#844）。
- **不重複查**：條目本身已是正式版（`periodical-article`、有不以 `10.48550/` 開頭的 DOI）時不查。第四個觸發條件只涵蓋 `take` 結束碼 5 之後讀過首頁的檔；`akashic-fetch-fulltext` 的查詢排在第 5 步存檔之前，note 才帶得上結果。
- `web-access.md`〈插值前先驗形狀〉加 arXiv 編號一列（新式與舊式）。
- **反向驗證的基準**：預印本沒有期刊、正式版的年份常晚，所以期刊與年份改對摘要頁的期刊資訊比，沒有時改用較寬的條件並在回報寫明；標題不到門檻但第一作者與年份吻合的列為「待人工判定」。
- **沒找到時不改條目**：與 issue 的 Expected 第 4 點（寫進 note）一起讀，只有同一次要存預印本檔時才寫進那份 source 的 note。

## 量過與沒量過

| 項目 | 狀態 | 出處 |
|---|---|---|
| `arxiv.org/abs/<編號>` 在 Safari 裡載入得了 | 量過（1 篇） | #852，2026-12-02 |
| 摘要頁的期刊資訊、相關 DOI 兩欄的標籤與位置 | 沒有量過 | — |
| DataCite `10.48550/arxiv.<編號>` 的頁內 fetch、`IsVersionOf` 的欄位 | 量過（72 個請求，71 個 200，43 筆有 `IsVersionOf`） | #844 的留言，2026-12-02 |
| `IsPreviousVersionOf` | 沒有量過 | — |
| 以「標題加第一作者」向 Crossref 查預印本的正式版 | 沒有量過 | — |
| `export.arxiv.org` API 在 Safari 裡 | 量過：讀不到（分頁不見一次、403 一次） | #844 |

整個程序還沒有實跑過一筆。issue 的驗收條件 1–3（對一筆真的條目跑出乾跑報告）這一次沒有跑；驗收是文字可追溯，第一次實跑時照 `site-knowledge-goes-back-into-the-plugin` 寫回。

## 驗證

- `.githooks/run-guards.sh` 全部守衛通過（含 plugin 殼版號）。
- Spectra：`spectra validate`、`spectra analyze` 沒有 Critical 或 Warning；`spectra-verify` 第一次提出四項 WARNING（停止規則三處不一致、fetch-fulltext 的查詢與存檔順序、第四個觸發條件的範圍、正式版會再觸發一次），都在封存前改掉。連結檢查（`spec-change.py links`）見 #854 的 Implementation Complete。
