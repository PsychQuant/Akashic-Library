# #854：條目或檔案是 arXiv 預印本時，查出正式發表的版本

`akashic-bootstrap` 與 `akashic-fetch-fulltext` 原本沒有任何一步以「這是 arXiv 預印本」為條件去查正式版：`work-sources.md` 只把 arXiv 預印本列為取作者機構的第 3 順位來源，`take` 分得出正式版、作者稿與補充資料，但取到預印本時流程就停在那裡。這一張補上那一段程序。規格：capability `arxiv-published-version`，經四個 Spectra change（`idd-854-skill-arxiv`，與 verify 之後的三個修正輪 `idd-854-fix1`、`idd-854-fix2`、`idd-854-fix3`），六條 requirement、二十三個 Example，各有一支帶 `spec-example` 標記的測試。

## 改了什麼（現況）

- **完整程序只寫一份**：`plugin/skills/akashic-bootstrap/references/work-sources.md`〈arXiv 預印本：查正式發表的版本〉。兩個 SKILL.md 寫觸發條件、來源順序與處置摘要，指到那一節。
- **觸發條件**（封閉列舉，四個）：`fields.eprinttype` 是 `arxiv`；DOI 以 `10.48550/arXiv.` 開頭；來源網址在 `arxiv.org`；`take` 結束碼 5 之後讀首頁時看到 arXiv 版本戳記。第四個由 Claude 讀首頁判斷，因為 `take` 不回報它（#855）；戳記只說明檔是預印本，戳記上的編號只有在檔已確認是這一篇（讀過首頁、首頁標題與條目標題相符）時才拿來查，被判為別篇的檔不查。條目本身已是正式版時不查。
- **第 0 步**：先從 DataCite 取預印本自己的標題、第一作者與首次投稿日，之後 Crossref 的查詢、入門條件與反向驗證都用它，所以只有 arXiv 編號、沒有作者的條目也查得了；取不到（含 DataCite 的第一位作者沒有姓）時結局是「沒有查完」。條目自己的標題與 DataCite 標題對不上時照常查，回報標「待人工判定」並印出兩個標題（這一點是協調者取的預設，待使用者確認）。
- **三個來源的順序**：arXiv 摘要頁 → DataCite 的 `IsVersionOf`／`IsPreviousVersionOf`（後者沒有量過）→ 只在前兩者都沒有給出任何候選時查 Crossref（issue Expected 1.3），回傳的記錄要過入門條件（標題相似度 ≥ 0.92 或第一作者姓氏相同）才算候選。不打 `export.arxiv.org` 的 API（#844）。
- **反向驗證**：標題、第一作者、期刊、年份、type 五項；沒有摘要頁期刊資訊時期刊只要求不空、年份基準取自 DataCite 的首次投稿日（沒有就不算通過）；標題不到門檻但第一作者與年份都過的列為「待人工判定」。補充資料 DOI 找到時就列；兩版頁數在取正式版全文的那一批比。
- **乾跑分類**：只有來源 1、2 的候選以 DOI 對到既有正式版、補卷期頁與 eprint 欄位可以直接寫（第 0 步標了標題不一致的除外）；新建、以標題對到、來源 3 的候選都先給使用者看。不寫進預印本條目。
- **結局**（封閉列舉，五種）：找到、有候選但沒有通過、查完沒有候選、沒有查完、依規則不查。只有「查完沒有候選」能寫「查過三個來源」。
- **fetch-fulltext**：在第 1 步就查（沒有 DOI 的條目也查；取得檔之後才出現的編號在存檔前補查），批次中不建條目，結果列進第 7 步回報當乾跑；arXiv 檔通過第 6 步確認才存。

## 量過與沒量過

| 項目 | 狀態 | 出處 |
|---|---|---|
| `arxiv.org/abs/<編號>` 在 Safari 裡載入得了 | 量過（1 篇） | #852，2026-12-02 |
| 摘要頁的期刊資訊、相關 DOI 兩欄的標籤與位置 | 沒有量過 | — |
| DataCite `10.48550/arxiv.<編號>` 的頁內 fetch、`IsVersionOf`、`dates[]` 的首次投稿日 | 量過（72 個請求，71 個 200，43 筆有 `IsVersionOf`） | #844 的留言，2026-12-02 |
| `IsPreviousVersionOf` | 沒有量過 | — |
| DataCite 的 `creators[0]` 只有 `name`、沒有 `familyName` | 沒有觀察過（#844 的 71 筆都有） | #844 的留言 |
| 首頁 arXiv 戳記的樣子 | 沒有量過 | — |
| 以「標題加第一作者」向 Crossref 查預印本的正式版 | 沒有量過 | — |
| `export.arxiv.org` API 在 Safari 裡 | 量過：讀不到（分頁不見一次、403 一次） | #844 |

整個程序還沒有實跑過一筆。issue 的驗收條件 1–3（對一筆真的條目跑出乾跑報告）沒有跑，轉到 #856。

## 第一版（`422bf972`、`6cea38b6`、`b73c30b2`）

- 第一版的停止規則是「前一個給出候選就停」，`spectra-verify` 指出三處不一致後改成「候選都沒過就往下一個」；~~那一次改完說「四項 WARNING 都在封存前改掉」~~（撤回：表的第 3 列沒改到，verify 第 1 輪列 2）。
- ~~`IsPreviousVersionOf` 看到時不當候選~~（撤回：與 issue Expected 1.2 不符，verify 第 1 輪列 11）。
- ~~fetch-fulltext「找到時正式版另建一筆、取它的全文」~~（撤回：批次中不建條目，verify 第 1 輪列 1）。

## verify 第 1 輪之後（`idd-854-fix1`）

修 11 項 Blocking（停止規則照 issue Expected 1.3、五種結局、fetch-fulltext 第 1 步就查與批次中不建條目、比第一作者、年份基準、首頁戳記只判斷預印本、arXiv 檔通過確認才存、補欄位的分類、取號與形狀不合、`IsPreviousVersionOf`）。順帶改了同幾句裡的 In-scope 列：候選 DOI 先過形狀檢查、讀回不分大小寫、`rows=5` 寫明範圍、放寬條款不適用、版本號取不到寫「版本未確認」、戳記的樣子與「預印本比正式版早幾年」改成沒有量過、補充資料的 DOI 從哪裡取。spec 五條的 `No executable check` 換成 Example 與測試（列 12）。

## verify 第 2 輪之後（`idd-854-fix2`）

使用者 2026-12-04 看過第 2 輪 verify 後決定照四點再修一輪（#854 的 decision 留言）：Crossref 的回傳要過入門條件才算候選，「查完沒有候選」因此走得到；新增第 0 步，從 DataCite 取預印本自己的書目；spec 補回回報兩版頁數、補充資料 DOI、正式版全文經 fetch-fulltext 取，以及情境〈A published version does not trigger the lookup again〉；戳記上的編號只在檔已確認是這一篇時才用。順帶修了第 2 輪的三個 In-scope 列：幾支測試只釘了 Example 的一半（列 9）、fetch-fulltext 第 7 步漏列「依規則不查」（列 12）、bootstrap 範例寫了手上沒有的頁數（列 15）。

## verify 第 3 輪之後（`idd-854-fix3`）

使用者 2026-12-05 決定再修一輪後開 PR。處理第 3 輪報告的 10 列：幾支測試補成刪掉對應規則就會紅（以刪句的負例確認）；兩版頁數改在取正式版全文的那一批，以 `related` 找到存有 arXiv source 的預印本、用 `akashic fulltext text` 讀兩份的 `pageCount`，補充資料 DOI 找到時就列；第 0 步的標題比對不再擋下查詢（協調者取的預設，待使用者確認）；第一位作者沒有姓時第 0 步算取不到；取得檔之後才出現的 arXiv 訊號在存檔前補查一次；spec 的 Req 1、2、6 收到與程序同寬；兩個 SKILL.md 改指 work-sources.md 那一節的標題；三處入口補 Crossref 筆數；「預印本通常沒有期刊的 DOI」改成不靠頻率的理由；本檔開頭改成現況。

## 驗證

- `Tests/AkashicCLITests/ArxivPublishedVersionProseTests.swift` 十二支：修正前的文字上十支失敗（`dbe13851`；另外兩支釘的文字原本就在），修正後全過；連同讀 SKILL 散文的既有測試五類，136 支全過。
- `.githooks/run-guards.sh`：第一版在 `7b389203` 上跑過一次、修正後在 `9241f3f7` 上再跑一次，兩次結束碼都是 0。
- 修正輪 2（`idd-854-fix2`）：測試增為十五支，先單獨提交（`693589ef`），在那一版的文字上六支失敗；文字修正與封存在 `0d1dff58`，十五支全過，連同 `FulltextDivisionOfLabourTests`、`FulltextClickProcedureTests` 一起跑，0 失敗；`.githooks/run-guards.sh` 在 `0d1dff58` 上結束碼 0。`spectra-verify`（`idd-854-fix2`）沒有 CRITICAL，WARNING 五項：「確認」一詞兩義、404 的去向、紅燈證據、兩支測試仍是全節搜尋、本節沒更新，皆已在封存前處理。
- 修正輪 3（`idd-854-fix3`）：測試增為二十三支，先單獨提交（`c4c6ddec`），在 `58c68557` 的文字上九支失敗；列 1 加強的幾支在那一版會過，改以刪掉對應句子的負例確認會紅（觸發條件第 1 列、封閉列舉句、第 6 步「被判為別篇不查」、取號段「否則屬於沒有查完」、fetch 第 1 步的 DOI 觸發、spec Req 4 的回報句，六次都紅）。`spectra-verify`（`idd-854-fix3`）沒有 CRITICAL，WARNING 七項，在封存前改了六項（含紅燈 commit 之後另加的幾個 needle），第七項是本條紀錄。文字修正與封存在 `2d0cd5b7`，二十三支全過，連同 `FulltextDivisionOfLabourTests`、`FulltextClickProcedureTests` 一起跑，0 失敗；`.githooks/run-guards.sh` 在 `2d0cd5b7` 上結束碼 0。
- `spectra-verify`（`idd-854-fix1`）：兩項 CRITICAL 是 tasks 3.1、3.2 沒勾（照上一句跑完後勾）；WARNING 兩項（RENAMED 沒生效、note 沒寫第五種結局與日期）已改，RENAMED 拿掉、沿用原本的 requirement 名稱。
