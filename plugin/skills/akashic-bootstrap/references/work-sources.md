# work 的外部來源

補完一筆論文需要的東西通常是：DOI、卷期頁、作者機構。三者的來源不同，覆蓋率差很多。

本檔寫的端點網址都是**要取的位址**，一律經 safari-browser 取——程序、分頁鎖定與中止條款見 [web-access.md](web-access.md)。本檔文末的〈附帶的比對工具〉（`akashic crossref-match`）也不例外：它不連網，缺的請求由你照 web-access.md 取回。

## 決策順序

```
有 DOI？
  ├─ 有 → 直接用 DOI 查 Crossref（書目）與 Europe PMC（機構）
  └─ 無 → 先用標題＋期刊＋年份查出 DOI（見下方「用標題查 DOI」），
           查到後回到上一行
           ⚠ 但**不要用 OpenAlex 的關鍵字搜尋**當這一步的工具——見下
```

### 這一步為什麼不能用 OpenAlex 的關鍵字搜尋

**OpenAlex 的關鍵字／標題搜尋會回傳主題相近的新論文，而不是你要的那一筆。** 相似度排序偏好近期、高被引、metadata 豐富的記錄，而不是你正在找的那筆。

這個失效**不分年代**——使用者 2026-08-20 裁定「不限」：不以出版年份、有無原生 DOI 或被引量設閘，這條路徑對所有缺 DOI 的 work 一律適用。

**改用反向：由你（或 AI）提出候選 DOI，讓 API 判定對錯。**

```
查得到且標題／期刊／年份／type 都對  → 驗證通過
查不到，或任一項對不上              → 標 TODO，不猜
```

候選 DOI 從哪裡來？**從既有的「用標題查 DOI」一族**——Crossref 的 `query.bibliographic`、Europe PMC 的 `TITLE:`。**不得**用 OpenAlex 的關鍵字搜尋產生候選，否則整條路徑循環回本節要避開的那個失效面。

順序是先產生候選、再以 DOI 反向 lookup 判定；方向與查詢階段相反，所以「查詢時選錯候選」這類錯誤不會一致地重複（見下方「回查確認」）。

**這個形狀不限於 DOI。** 使用者 2026-08-20 裁定本節的用詞維持「驗證」而不改叫「DOI 判定」，理由是「**不是所有東西都是 DOI**」——而那句話同時指出了本節的一般化方向：

| 識別碼 | 反向判定長什麼樣 |
|---|---|
| DOI | `api.crossref.org/works/<doi>` — 比對標題／期刊／年份／type |
| ISBN | OpenLibrary／Google Books 查該號 — 比對書名／作者／出版社／版次（OpenLibrary 量過的端點與版次從哪裡來，見〈補回缺的 DOI〉底下的〈書：OpenLibrary 的端點與版次〉，2026-12-06） |
| ISSN | `portal.issn.org` 查該號 — 比對刊名 |
| PMID | `europepmc.org` 查該號 — 比對標題／期刊／年份 |
| ORCID | `pub.orcid.org/v3.0/<id>/record` — 比對姓名／隸屬 |
| ROR | `api.ror.org/organizations/<id>` — 比對機構名 |

**共同結構**：提出候選 → 用識別碼**反向**取回官方記錄 → 以合取判準比對 → 對得上是驗證，對不上或查不到就標 TODO。六種識別碼的型別與正規化見 Akashic repo 的 `Sources/AkashicCore/Identifier.swift`（#394；**它不隨 plugin 出貨，plugin 安裝處讀不到**）。

**但識別碼終結的是「指涉」不是「描述」**：反向查回來的官方記錄本身可能有誤植（本檔自己的實測，見下方 OpenAlex 一節：出版商把 `Institute of Statistical Science` 寫成複數，**OpenAlex** 原樣保留。上一版把這筆觀察掛到 **Crossref** 名下——而本檔對 Crossref 機構欄位的唯一量測是覆蓋率，不是誤植保留。R8 verify 抓到）。

**識別碼例外的判準本身，此處刻意不重述。** 它住在 Akashic repo 的 `.claude/rules/identity-is-judged-not-matched.md`（**它不隨 plugin 出貨，plugin 安裝處讀不到全文**）。重述過一次，被逐句比對後找出走樣，且往同一個方向錯：把原文對**某一條要求**的豁免寫成無條件的充分性，並丟掉原文唯一帶量測數字的但書。（**此處不寫確切筆數**——那個計數只存在於一則讀者多半取不到的 verify comment，寫一個他無法重跑的數字違反被引用那條規則的第 2 題。）讀不到時的出路是**明說讀不到**、請讀得到的人補——不是憑記憶重寫一份縮寫版。

**不論那條例外怎麼說，下方「反向驗證（寫入前必做）」不因識別碼相等而豁免。** 這句寫在這裡是因為上一版的重述就夾在這兩道規定中間，而它讀起來像是允許跳過——下方〈Crossref 會回傳三種「像但不是」的記錄〉那整張表就是在講這件事。（這裡原本寫行號「第 64–74 行」，本檔上方加段落後行號會漂，改指小節。）

追蹤：Akashic-Library#393、#394。

**先拿 DOI 再拿其他。** 有了 DOI，後續每一項都變成查表；沒有 DOI，每一項都是模糊比對。實測一份 100 篇的 WoS 匯出（無 DOI 欄），補完 DOI 後卷期頁與機構幾乎是附帶取得的。

## Crossref — 書目的主力

```
https://api.crossref.org/works?query.bibliographic=<標題>&rows=5&filter=type:journal-article
https://api.crossref.org/works/<doi>
```

免費、免金鑰。Crossref 以 `mailto` 區分禮貌流量，會給比較好的服務。頁內 `fetch` 送的是 Safari 自己的 User-Agent，所以信箱放進查詢字串：`&mailto=<你的信箱>`（Crossref 說明列的標示方式之一，另一種是 User-Agent；這個參數在頁內 fetch 下的效果沒有量過）。請求之間的節奏見 web-access.md。

**回傳的欄位**：`DOI` `title` `container-title` `volume` `issue` `page` `published` `type` `author`。

**biblatex 對應**：`issue` → `number`（不是 `issue`）；`page` 有時是 `e81105-e81105` 這種重複，前後段相同時取一段即可。

### Crossref 會回傳三種「像但不是」的記錄

這是用標題查 Crossref 最大的風險。實測 100 篇裡有 9 篇踩到：

| 型態 | 徵狀 | 處置 |
|---|---|---|
| **審稿報告** | DOI 帶 `/v1/reviewN` 後綴，`type: peer-review`，`container-title` 為空 | 剝掉後綴就是論文本體的 DOI，回查確認 |
| **preprint** | bioRxiv `10.1101/…`、Research Square `10.21203/…`、medRxiv，`type: posted-content` | 查詢加 `filter=type:journal-article` |
| **同前綴的會議摘要** | DOI 與正解只差幾碼（例：`10.1158/0008-5472.30517553` vs 正解 `…can-25-0006`） | 靠期刊名比對揪出；`type` 也常不是 journal-article |

**preprint 的標題相似度可以是 1.00**，比期刊版還高（期刊版常被編輯改標題）。所以標題相似度**單獨用一定會錯**。

### 判定門檻

四個獨立訊號合取：

```
標題相似度 ≥ 0.92  ∧  期刊名相似度 ≥ 0.75  ∧  |年份差| ≤ 1  ∧  type == journal-article
```

比對前把兩邊都正規化（轉小寫、非英數字轉空白、壓縮空白）。期刊名另外處理常見縮寫（`journal of` → `j`、去掉 `the`／`and`／`&`）。

**放寬的時機**：期刊名相似度達 1.0 且年份吻合時，標題門檻降到 0.85 是安全的——那通常是 WoS 標題帶了更正註記或截斷。實測這個放寬救回 2 筆真命中，零誤收。

### 反向驗證（寫入前必做）

拿到 DOI 後，經 safari-browser 取 `https://api.crossref.org/works/<doi>` 回查，比對標題／期刊／年份／type。方向與查詢階段相反，所以「查詢時選錯候選」這類錯誤不會一致地重複。

實測 97 筆有 1 筆未過，人工核對後發現是 WoS 標題內嵌了更正註記：

```
… in a Taiwanese population (Sep, 10.1007/s40620-025-02380-9, 2025)
```

那個 `(月, DOI, 年)` 是 WoS 的 **correction notice** 格式——DOI 反而被來源自己確認了，同時揭露該筆是更正公告而非原始論文（標題該清理）。

**建檔依據存成 source（第 5 項；2026-12-06，#871）**：這一批把建檔依據（Crossref 的書目 JSON、頁面文字）存成 source，只在 source 的 `note` 寫明是哪一筆的依據，沒有用 `update-entry --add-source` 連到條目：`--add-source` 的說明是「宣告已存的內容是這篇的副本」，連了會讓 akashic-fetch-fulltext 以為已有副本（#871 的回報這樣推斷；fetch-fulltext 怎麼判沒有查）。akashic-bootstrap 的 SKILL.md 寫「取得的原始資料存成 source」，沒有寫這種 source 不要用 `--add-source` 連；要不要寫進去、依據的 source 要怎麼連到條目，由維護者決定，SKILL 沒有改。

### `select` 與書的 `edition-number`（2026-12-06，#871 第 1、3 項）

2026-12-06 一批書目建檔（akashic-bootstrap）量到的（#871）：當天、經 safari-browser v2.9.0 的頁內 fetch。**每一列只有寫的次數**。

| 主機 | 請求或讀法 | 幾次 | 結果 |
|---|---|---|---|
| `api.crossref.org` | `/works?query.bibliographic=…&rows=5&filter=type:book&select=DOI,title,…,edition-number` | 2 | HTTP 400，`application/json;charset=utf-8`，本文 `status: failed`、`message-type: validation-failure`、`type: select-not-available`（值是 `edition-number`） |
| `api.crossref.org` | 同一個查詢不帶 `select` | 2 | HTTP 200，`work-list` |
| `api.crossref.org` | `/works/<DOI>`（一本書的 DOI） | 1 | HTTP 200；記錄的 `edition-number` 是 null（一本 Springer 的書，出版商頁寫明是第二版） |

**400（第 1 項）**：本文自己說明是哪個參數不被接受，不是站方懷疑自動化；照 web-access.md〈中止條款〉「其他非 200 的狀態碼」，照字面仍是整批暫停、分頁留著。要不要分出「本文是 API 自己的驗證失敗」這一種，由維護者決定（web-access.md 那一條旁記了同一件事）。

書的版次這一批從哪裡讀到，見〈補回缺的 DOI〉底下的〈書：OpenLibrary 的端點與版次〉。

## 來源檔本身會壞——而校正材料常常也在同一份檔裡

匯出檔不是真理，它是一次匯出。實測 WoS 的 100 筆匯出有兩型系統性損壞：

**型 1：`-I` 結尾的名字被從連字號切開。** `Yang, Hwai-I` 變成 `Yang, Hwai-, I`，5 處 3 人。因為 `I` 單獨看起來像 initial。

**型 2：假姓殘渣。** `Huang, Yen-Tsung` 變成 `Ablm, Yen-Tsung Huang`。

兩者的後果一樣：**姓名比對失效**。一份「歸不到任何所內作者」的論文，原因可能不是缺機構欄，而是名字本身在匯出裡就壞了——補機構欄也救不了。

**校正材料的第一順位是同一份檔的其他列。** 更正啟事（erratum）記錄與原記錄共用 DOI，標題結尾是 `(vol X, pg Y, YYYY)`，而它的作者欄**可能補上原記錄缺的東西**。實測型 2 的正確寫法就躺在 23 列之後。

> **但更正啟事列不是校正基準——它只是第二個觀察。**（#389，2026-08-21 實測）
>
> 同一篇論文（DOI `10.2188/jea.je20240034`）在同一份 WoS 匯出裡有原文列與更正啟事列，**兩列各錯一半**：
>
> | | 第 5 位作者 | 第 7 位作者 |
> |---|---|---|
> | 原文列 | `Lai, Tai-Hsuan` ✓ | `Ablm, Yen-Tsung Huang` ✗（ABLM 是證照被當成姓）|
> | 更正啟事列 | `Lai, Tai-Shuan` ✗ | `Huang, Yen-Tsung` ✓ |
>
> 拿任一列去校正另一列都會引入新的錯。**裁決要回到 DOI**——Crossref 對該 DOI 的作者清單一次確定兩者：`Lai, Tai-Hsuan` 與 `Huang, Yen-Tsung`。
>
> 兩列的用處是**互相揭露有東西不對**（同一篇的兩列不一致 ＝ 至少一列錯），不是互相校正。

先在檔案內找，再往外查——成本差一個量級。

## 補回缺的 DOI：舊文獻有回溯指派

「舊論文沒有 DOI」是錯的假設。實測 store 內 10 組無 DOI 的期刊論文（含 1979／1984／1989 年），**10 組全部查得回來**。

**查詢要帶期刊名。** 只用標題查，10 組中 8 組；`標題 + 期刊名` 一起丟進 `query.bibliographic`，10/10：

```
https://api.crossref.org/works?query.bibliographic=<標題>+<期刊名>&rows=5
```

這與判定門檻的邏輯一致——期刊名是提高精確度的合取項，在**查詢**階段就該用上，不是等命中後才驗。

**書不一定有 DOI**（2026-12-06 那一批有一本 Springer 的書有，見下）：先照上面用 Crossref 查，查不到才以 ISBN 查 OpenLibrary／Google Books；Crossref 對書的覆蓋差。`unpublished` / `misc` / `online` 本來就沒有標準識別碼。

### 書：OpenLibrary 的端點與版次（2026-12-06，#871 第 2、3 項）

2026-12-06 一批書目建檔（akashic-bootstrap）量到的（#871）：當天、經 safari-browser v2.9.0 的頁內 fetch。**每一列只有寫的次數**。

| 主機 | 請求或讀法 | 幾次 | 結果 |
|---|---|---|---|
| `openlibrary.org` | `/api/books?bibkeys=ISBN:<a>,ISBN:<b>&format=json&jscmd=data` | 1 | HTTP 200，`application/json`；回書名、作者、出版社、出版地、年份、頁數、ISBN-10；兩本都沒有版次欄位 |
| `openlibrary.org` | `/isbn/<ISBN-13>.json` | 1 | HTTP 200，`application/json`（版本記錄；同樣沒有 `edition_name`） |

**OpenLibrary 的端點（第 2 項）**：決策表的 ISBN 那一列與本節上面那一段只寫「OpenLibrary／Google Books」，沒有網址，所以先前照 web-access.md〈開哪個網址〉沒有可以開的 OpenLibrary 網址。這一批量過、回 JSON 的兩個端點：

```
https://openlibrary.org/api/books?bibkeys=ISBN:<ISBN>&format=json&jscmd=data
https://openlibrary.org/isbn/<ISBN-13>.json
```

第一個可以一次帶多個號（`bibkeys` 以逗號分隔，2026-12-06 帶了 2 個）；第二個那一次帶的是 ISBN-13，帶 ISBN-10 沒有量過。Google Books 的端點這一批沒有量。寫進本檔之後，這兩個是 web-access.md〈開哪個網址〉第 1 種的「本檔與各 skill 寫的端點」：插進去的 ISBN 過了〈插值前先驗形狀〉就可以開。擋住的只剩那張表沒有 ISBN 的一列，照那一節，驗不了形狀的值不插進網址、先停下來問；加上 ISBN 那一列之後就不必再問。ISBN 的形狀要怎麼定，由維護者決定（#871 沒有提）。

**書的版次（第 3 項）**：決策表的 ISBN 那一列寫「比對書名／作者／出版社／版次」，版次從哪裡來沒有寫。這一批 Crossref 的 `/works/<DOI>` 與 OpenLibrary 的兩個端點都沒有給版次（各 1 筆），是讀出版商頁（`doi.org` 轉到出版商主機）才看到「second edition」。Crossref 的 `/works/<DOI>` 那一筆與 `select` 的 400 見〈Crossref — 書目的主力〉底下的〈`select` 與書的 `edition-number`〉。

### Crossref 沒有記錄時讀頁面：JMLR、JSTOR（2026-12-06，#871 第 4 項）

2026-12-06 一批書目建檔（akashic-bootstrap）量到的（#871）：當天、經 safari-browser v2.9.0 的 DOM 讀取。**每一列只有寫的次數**。

| 主機 | 請求或讀法 | 幾次 | 結果 |
|---|---|---|---|
| `jmlr.org` | 論文頁 `/papers/v<卷>/<id>.html` 的 `innerText` | 2 頁 | 有標題、作者與「<卷>(<期>):<起>−<訖>, <年>.」；**沒有刊名全稱**，只有「© JMLR <年>」。刊名在 `meta[name="citation_journal_title"]`（讀了 1 頁） |
| `www.jstor.org` | `/stable/<id>` 的 `innerText` 前 3,000 字 | 1 頁 | 讀得到標題、作者與「<刊名>, Vol. N, No. N (年), pp. a-b」；首屏沒有起疑訊號。有沒有登入 JSTOR 沒有查 |

**JMLR 的刊名（第 4 項）**：Crossref 沒有這兩篇的記錄（`query.bibliographic` 回的 5 筆都是別篇，各 1 次），刊名全稱只在 `citation_*` meta 裡（`citation_journal_title`）。web-access.md〈讀頁面文字用的運算式與檢查〉只給讀 `innerText` 的運算式；這一批另寫了一個只讀 `meta[name^="citation_"]` 的運算式，交給同一個 `web-read check`。要不要把它列成第二個固定運算式，由維護者決定（web-access.md 那一節旁記了同一件事）。

## 找 store 內部的重複：三個訊號互補

外部查詢之外，store 自己就有互相檢核的材料。實測 636 筆：

| 訊號 | 抓到 | 特性 |
|---|---:|---|
| DOI 相同 | 17 組 | 最硬，但只覆蓋 62%（38% 的記錄沒有 DOI） |
| 正規化標題相同 | 44 組 | 覆蓋最廣，但會把版本沿革一起抓進來 |
| citekey 衝突後綴且 base 存在 | 64 組候選 → 42 組真重複 | **零成本**——生成器撞名時加的 `b`／`c` 就是它已經知道的事 |

**互補而非取代**：標題抓到 31 組 DOI 抓不到的（無 DOI 的舊文獻）；DOI 抓到 4 組標題抓不到的（標題被加了更正註記等尾綴）。

**關鍵：標題相同但年份不同，不是重複。** 實測那 3 組全是版本沿革——

```
預印本（unpublished 2023） → 正式發表（article 2025）
期刊論文（article 1988）   → 專書章節重刊（incollection 2000）
```

它們是 `relations.related` 的東西，**不是消歧的對象**——消歧會刪掉被併記錄，而預印本不該被刪。所以判「同一筆被建兩次」要用 `標題 ∧ 年份 ∧ type`；`標題 ∧ ¬年份` 判的是另一種關係。

## arXiv 預印本：查正式發表的版本（#854）

手上的條目或檔是 arXiv 預印本時，去查它有沒有刊在期刊上的正式版，有就照下面的乾跑分類建檔或補欄位、全文另取，預印本保留為另一份。不查的代價是看不見的：引用停在預印本，正式版的定理編號、頁碼、刪掉的章節、移到補充資料的證明都對不上，而條目看起來是完整的（#854 的實例：期刊版 24 頁、證明在另一份補充資料，arXiv v1 是 65 頁）。

`akashic-bootstrap`（建檔、補書目）與 `akashic-fetch-fulltext`（取全文）都照這一節；兩個 SKILL.md 只寫入口與摘要，程序以這一節為準。

### 什麼時候查（四個觸發條件，任一成立就查）

這是封閉列舉，只有這四個，不得依性質相似類推第五個（例如 bioRxiv、PsyArXiv、SSRN 的欄位不同，不在本節範圍）：

| # | 條件 | 怎麼判 |
|---:|---|---|
| 1 | 條目的 `fields.eprinttype` 是 `arxiv` | 不分大小寫 |
| 2 | 條目的某個 DOI 以 `10.48550/arXiv.` 開頭 | 不分大小寫（DOI 本來就不分大小寫；#844 的請求用小寫 `arxiv`） |
| 3 | 條目或檔的來源網址在 `arxiv.org` | 主機是 `arxiv.org` 或它的子網域；只看主機，不看路徑 |
| 4 | `take` 結束碼 5 之後讀首頁時，首頁有 arXiv 的版本戳記 | **`fulltext take` 不回報這個訊號**（2026-12-04 查過，它的驗證程式沒有 arXiv 的判斷；#852 那一篇 arXiv 作者稿的 verify JSON `flags` 是空的；要它回報是 #855）。所以只在 Claude 本來就讀首頁的時候判斷：`take` 結束碼 5 之後用 Read 讀 `*.unverified.pdf` 的首頁（`akashic-fetch-fulltext` 第 4 步的表、第 6 步〈Claude 讀首頁確認〉）。戳記長什麼樣沒有量過；沒看到戳記不代表不是預印本。**結束碼 0 的檔流程不讀首頁，不在這一條的範圍**：那時是不是預印本沒有人看，等 #855。戳記只用來判斷「這份檔是預印本」：查詢用的書目一律取自第 0 步（DataCite），不取自檔案；戳記上的編號只有在這份檔已確認是這一篇時才拿來查：讀過首頁、首頁標題與條目標題相符；「沒有被判為別篇」不算確認。verify JSON 的 `flags` 有 `supplement`、`doi_state` 是 `metadata-mismatch` 或 `page-mismatch`、或首頁標題不是條目標題時，被判為別篇的檔不查 |

**條目本身已是正式版時不查**：條目的 type 是 `periodical-article`、而且有一個不以 `10.48550/` 開頭的 DOI，它就是正式版，四個條件都不再適用（照本節建的正式版也帶 `fields.eprinttype: arxiv`，不排除的話取它的全文時會再查一次），結局是〈結局〉的「依規則不查」。這時手上的檔若是 arXiv 預印本（條件 3、4，例如 #852 那一篇：條目是期刊版、arXiv 上的是作者稿），不查正式版；那份檔**第 6 步確認通過才存**成另一份 source、note 寫預印本、版本號與結局「依規則不查」，確認不了就照「取不到（驗證不過）」處理——#852 那一篇就確認不了（作者稿上沒有期刊的 DOI 與卷期，第 2 條不成立），是使用者指定之後才連上的。

**取 arXiv 編號**（下面寫成 `<編號>`）從觸發的那個訊號取，順序是條目的 DOI、`fields.eprint`、來源網址；條目三者都沒有、靠條件 4 觸發時，戳記上的編號只有在這份檔已確認是這一篇時才拿來查：讀過首頁、首頁標題與條目標題相符（「沒有被判為別篇」不算確認），否則屬於「沒有查完」。四處都取不到編號時也屬於「沒有查完」。取得檔之後才出現的訊號（取檔的落點在 `arxiv.org`、確認過的戳記編號）在存檔前補查，見 `akashic-fetch-fulltext` 第 6 步。各處的取法：

- DOI：不分大小寫去掉 `10.48550/arXiv.` 前綴。
- `fields.eprint`：去掉開頭的 `arXiv:`（不分大小寫）。
- 網址：`/abs/` 或 `/pdf/` 之後的整段（舊式編號 `<類別>/<七位數>` 跨兩段，一起取），去掉結尾的 `.pdf`。
- 一律去掉結尾的版本號 `v<數字>`，另外記下來給 note 用；任何一處都沒有版本號時，note 寫「版本未確認」，不推測。

編號插進網址之前照 [web-access.md](web-access.md)〈插值前先驗形狀〉的 arXiv 編號一列（新式 `2301.00001`、舊式 `math/0601001`），不符合就不插、不查，**形狀不合的屬於「沒有查完」**（〈結局〉），回報寫「arXiv 編號 <原字串> 形狀不合，沒有查正式版」，不寫成查過三個來源。

### 第 0 步：先取預印本自己的書目

查三個來源之前，先經 safari-browser 取 DataCite 上這篇預印本自己的紀錄 `https://api.datacite.org/dois/10.48550/arxiv.<編號>`（頁內 fetch，web-access.md〈取一次 API〉；回應的 `data.attributes.doi` 與請求的 DOI 相同、不分大小寫才收），從 `data.attributes` 取：

- 標題：`titles[0].title`
- 第一作者：`creators[0]` 的 `familyName`（與 `givenName`）
- 首次投稿日：`dates[]` 裡 `dateType` 是 `Submitted`、`dateInformation` 是 `v1` 的那一筆

這三項就是下面寫的「預印本的書目」，之後 Crossref 的查詢、入門條件與反向驗證都用它，不用條目自己的欄位——條目可能只有 arXiv 編號、沒有作者（#854 的實例）。這幾個欄位與它們在回應裡的位置是 #844 的留言量過的（71 筆的每一位作者都有分開的 `familyName` 與 `givenName`）。同一個回應裡的 `relatedIdentifiers` 就是來源 2，不必再請求一次。

取不到時屬於「沒有查完」（〈結局〉），回報寫停在第 0 步與原因：DataCite 回 404（#844 那一批 72 筆裡有 1 筆）、讀回的 DOI 與請求的不同、回應裡沒有標題或沒有作者、或 `creators[0]` 沒有非空的 `familyName`（只有 `name` 的機構作者或沒拆開的姓名都算，不自己拆；#844 的 71 筆都有 `familyName`，這種情形沒有觀察過）。首次投稿日缺的那一項不算取不到，只影響下面年份那一列。

**條目自己的標題與 DataCite 的標題對不上時不停下**：條目有自己的標題時，兩個標題照〈判定門檻〉正規化後比；相似度不到 0.92 時照常查三個來源、結局照〈結局〉寫，回報另標「待人工判定：條目標題與 DataCite 標題不一致」並印出兩個標題——編號可能指到別篇，也可能條目記的是改過的標題，要人看。這一筆即使結局是「找到」，也一律先給使用者看，不直接寫。

### 依序查三個來源

每一個都經 safari-browser（[web-access.md](web-access.md)），不用 `curl` 或 WebFetch。**停止規則**：來源 1 給出的候選通過下面的反向驗證，就停；否則看來源 2，它的候選通過就停。**來源 3（Crossref）只在來源 1、2 都沒有給出任何候選時才查**（issue Expected 1.3：「前兩者都沒有時」）：來源 1、2 有候選但都沒有通過時，不查 Crossref，照〈結局〉的「有候選但沒有通過」列出那些候選。理由：作者在摘要頁填的、DataCite 登記的關係是宣告過的版本關係；正式版常改標題（#844：43 筆裡 5 筆的標題相似度在 0.54 到 0.90 之間），這種候選沒通過時改用標題搜尋，通過的一定是另一個 DOI，不是宣告的那一篇。

| 順序 | 來源 | 讀什麼 | 量測狀態 |
|---:|---|---|---|
| 1 | arXiv 摘要頁 `https://arxiv.org/abs/<編號>` | 頁面上作者自己填的期刊資訊（journal reference）與相關 DOI（related DOI）兩欄；照 web-access.md〈讀渲染後的頁面〉讀渲染後的文字。相關 DOI 是候選；期刊資訊是下面反向驗證期刊與年份兩列的基準 | 頁面在 Safari 裡載入得了：#852（2026-12-02，`fulltext fetch` 以它為 `--landing`，結束碼 7）。**這兩欄在頁面上的標籤與位置沒有量過**；第一次讀到時照 [`site-knowledge-goes-back-into-the-plugin`](../../../rules/site-knowledge-goes-back-into-the-plugin.md) 寫回這一列 |
| 2 | DataCite `https://api.datacite.org/dois/10.48550/arxiv.<編號>`（第 0 步已取回的同一個回應） | `data.attributes.relatedIdentifiers[]` 裡 `relationType` 是 `IsVersionOf` 或 `IsPreviousVersionOf`、`relatedIdentifierType` 是 `DOI` 的每一筆的 `relatedIdentifier`，都是候選。回應的 `data.attributes.doi` 與請求的 DOI 相同（不分大小寫）才收 | 量過：#844 的留言（2026-12-02，72 個請求開在同一個分頁、頁內 fetch、請求之間跑 `safari-browser wait --jitter cauchy`；71 個 200、1 個 404；71 筆裡 43 筆有 `IsVersionOf`；`dates[]` 的那一筆與舊式編號 2 筆也在那則留言）。**`IsPreviousVersionOf` 這個關係沒有量過**：照樣當候選、照樣反向驗證，回報寫明它出自這個沒量過的關係。404 在第 0 步就以「沒有查完」結束（它不是整批暫停的中止訊號） |
| 3 | Crossref `https://api.crossref.org/works?query.bibliographic=<標題>+<第一作者姓氏>&rows=5&filter=type:journal-article`（標題與姓氏取自第 0 步，照 web-access.md 的自由文字程序各自百分比編碼） | 來源 1、2 都沒有給出任何候選時才查。回傳的前 5 筆（`rows=5`，與本檔其他 Crossref 查詢相同）先過**入門條件**：標題相似度 ≥ 0.92，或第一作者姓氏相同（門檻與正規化都照下面反向驗證表的標題、第一作者兩列）；都不符的不算候選，只記筆數。過了入門條件的才是候選、才做反向驗證；回報寫明只看了前 5 筆 | 端點與 `filter` 見上方〈Crossref — 書目的主力〉；以「標題加第一作者」查預印本的正式版這個用法沒有量過 |

**不打 `export.arxiv.org` 的 API**：在 Safari 裡讀不到（#844：一次開了分頁卻不見、一次帶 72 個編號回 403 頁），所以來源 1 讀摘要頁、書目改由 DataCite 取。

### 候選 DOI 一律反向驗證

候選 DOI 是第三方字串（摘要頁上作者填的、DataCite 或 Crossref 回應裡的），插進網址之前照 web-access.md〈插值前先驗形狀〉的 DOI 一列（DataCite 給的若是 `https://doi.org/…` 形式，先去掉前綴再驗），不符合就不查，該候選算沒通過、寫明「DOI 格式異常」。然後經 safari-browser 取 `https://api.crossref.org/works/<候選 DOI>`，回應的 DOI 要等於請求的那個（不分大小寫；web-access.md〈取一次 API〉的讀回核對）。上方〈判定門檻〉的四項本來是拿 Crossref 記錄比「手上的書目」；手上是預印本時，期刊與年份沒有同一個東西可比，所以這裡的基準是：

| 項目 | 拿 Crossref 記錄的 | 對什麼比 | 過的條件 |
|---|---|---|---|
| 標題 | `title` | 預印本的標題（第 0 步） | 正規化（同〈判定門檻〉）後相似度 ≥ 0.92 |
| 第一作者 | `author[0].family` | 預印本第一作者的姓氏（第 0 步） | 正規化後相同。每一個候選都要過這一列：沒有期刊資訊時，期刊與年份兩列只剩寬鬆的條件，來源 1 的候選與那兩列的基準又出自同一份作者自填資料 |
| 期刊 | `container-title` | 來源 1 讀到的期刊資訊（有的時候） | 相似度 ≥ 0.75；**沒有**期刊資訊時只要求 `container-title` 不空，回報寫「沒有預印本端的刊名可比」 |
| 年份 | `published` 的年 | 來源 1 期刊資訊裡的年份（有的時候） | 差 ≤ 1；**沒有**時，出版年不早於預印本首次投稿年減一，差幾年照實列出。**年份需要首次投稿日時一律讀 DataCite**（第 0 步的 `dates[]` 那一筆，查詢在來源 1 就停下時也已經取到），**沒有這筆紀錄時年份不算通過**——預印本與正式版相隔幾年沒有量過，不拿別的值頂替 |
| type | `type` | — | `journal-article` |

五項全過才算驗證通過。〈判定門檻〉的放寬條款（刊名 1.0 且年份吻合時標題降到 0.85）在這裡不適用：正式版改標題正是要人看的情形。**標題不到 0.92、但第一作者與年份兩列都過** → 列為「待人工判定」，不自動採用、不寫入：正式版常改標題（#844 的 5 筆），這時要人看兩份首頁才判得了。其他沒過的候選照〈這一步為什麼不能用 OpenAlex 的關鍵字搜尋〉的規矩不猜，在〈結局〉的「有候選但沒有通過」列出它沒過的是哪幾項。

### 找到時

1. **條目**：正式版建成一筆 `periodical-article`（`akashic_create_entry`），或對到 store 裡已有的那一筆——照 SKILL.md 第 1 步，DOI 與標題都查（標題比對不論 DOI 查到什麼都要做：拿標題與年份對 `export-tables` 的 `publication` 表，store 裡可能已有一筆沒有 DOI 的正式版）。預印本的 arXiv 編號記在正式版的 `fields.eprint`、`fields.eprinttype` 記 `arxiv`（新建時放進 `fields`；既有條目用 `enrich` 補，它只補不存在的鍵，既有而值不同的不覆寫、列進乾跑給使用者看，見 [writing-to-the-store.md](writing-to-the-store.md)）。這兩個欄位寫進期刊條目之後，`akashic export-bib` 匯出的參考文獻會怎麼排沒有量過（#857）。
2. **兩筆都在 store 時**以 `akashic_link` 的 `related` 連起來（上方〈找 store 內部的重複〉：版本沿革不是消歧的對象），**不合併、不刪預印本**，正式版的 DOI、卷期頁與其他欄位一律不寫進預印本條目。
3. **全文**：正式版的全文照 `akashic-fetch-fulltext` 取。已經在手的 arXiv 檔，照那個 skill 第 6 步確認通過才存成另一份 source，`note` 寫「preprint（arXiv <編號> v<版本>）」，不讓它看起來像正式版；確認不了照「取不到（驗證不過）」處理。
4. **回報**：有證據的才寫。補充資料的 DOI 在找到時就從 Crossref 記錄的欄位取、列進回報，不等檔；要讀出版商頁面時只經 `https://doi.org/<正式版 DOI>`，不開 Crossref 回應裡的網址（web-access.md〈開哪個網址〉）。兩個版本的頁數要兩份檔都存進 store 才比得了，所以在取正式版全文的那一批比：正式版的全文存好之後，用 `akashic_relations` 看它有沒有以 `related` 連著一筆預印本條目、那一筆有沒有存著 arXiv 的 source；有就以 `akashic fulltext text --citekey <citekey> [--source <digest>] --out <git 工作樹以外、還不存在的檔>` 各讀一次兩份，把兩個 `pageCount` 寫進回報。頁數差很多時，兩份都讀過才寫差在哪裡（例如證明移到補充資料），沒讀就寫「差 N 頁，差在哪裡沒有看」。「找到正式版」與「取到正式版全文」分開寫。

**乾跑的分類**（SKILL.md 第 4 步）：

- **查出來的**（確認 diff 後可以直接寫）只有一種：候選出自來源 1 或 2、通過驗證，以那個 DOI 對到 store 裡既有的正式版條目，替它補卷、期、頁與 `fields.eprint`／`fields.eprinttype`。第 0 步標了「待人工判定：條目標題與 DataCite 標題不一致」的條目不在此列，一律改列挑出來的。
- **挑出來的**（先給使用者看乾跑、同意後才寫）：新建正式版條目（citekey、日期、作者拆分都是判斷）；以標題與年份對到的既有條目（替它補 DOI 也是）；**來源 3 的候選一律是挑出來的**（那是「用標題比對出 DOI」）。
- 不論哪一種，**不寫進預印本條目**。

### 結局

每一次查詢以下面其中一種結束，回報（與同一次要存的 source 的 `note`）寫出是哪一種。這是封閉列舉，只有這五種，不得依性質相似類推第六種：

| 結局 | 什麼時候 | 寫什麼 | 條目 |
|---|---|---|---|
| 找到 | 有候選通過驗證 | 正式版的 DOI、刊名卷期頁、五項的比對結果、出自哪個來源 | 照〈找到時〉與乾跑的分類 |
| 有候選但沒有通過 | 來源 1、2（或 3）給了候選，都沒通過 | 每個候選的 DOI、來源、沒過的是哪幾項；符合條件的標「待人工判定」 | 不動 |
| 查完沒有候選 | 三個來源都查了，都沒有給出任何候選（Crossref 回傳的記錄都沒過入門條件也算） | 「查過 arXiv 摘要頁、DataCite、Crossref 三個來源，沒有找到正式版」、Crossref 回傳幾筆（都沒過入門條件）與查詢日期（帶 `+08:00`）；不寫成「沒有正式版」——可能只是還沒登記，或作者沒有填 | 不動 |
| 沒有查完 | 中途停下：中止條款、每日上限、頁面讀不到、arXiv 編號形狀不合、四處都取不到 arXiv 編號、第 0 步取不到預印本的書目、戳記的編號沒有確認是這一篇 | 「沒有查完：停在 <第 0 步或哪一個來源>，<原因>」；戳記的編號沒有確認時寫「戳記上的編號沒有確認是這一篇，沒有查」；四處都取不到時寫「沒有 arXiv 編號（條目的 DOI、`fields.eprint`、來源網址與確認過的戳記都沒有），沒有查」 | 不動 |
| 依規則不查 | 條目本身已是正式版 | 「條目已是正式版，沒有查」 | 不動 |

只有「查完沒有候選」能寫「查過三個來源」。第 0 步的「待人工判定：條目標題與 DataCite 標題不一致」標在這一筆條目上、不改變結局，回報裡與候選的「待人工判定」分開列。這一次同時要把 arXiv 檔存成 source（取全文的流程）時，結局與查詢日期也寫進那份 source 的 `note`（五種都寫，含「依規則不查」）；沒有要存的檔（只是建檔、補書目）時只寫在回報裡（要不要另留持久紀錄是 #858）。

### 這一節的誠實邊界

這一節是 2026-12-04 依 #854 寫的，**整個程序還沒有實跑過一筆**（實跑是 #856）。上面寫「量過」的只有表裡註明的那幾項；第一次照做時量到的站別行為（摘要頁兩欄的樣子、首頁戳記的樣子、DataCite 對剛投稿的預印本有沒有紀錄、Crossref 查詢的命中情形），照 [`site-knowledge-goes-back-into-the-plugin`](../../../rules/site-knowledge-goes-back-into-the-plugin.md) 寫回這一節。

## Europe PMC — 作者機構的主力

```
https://www.ebi.ac.uk/europepmc/webservices/rest/search?query=DOI:"<doi>"&format=json&resultType=core
```

`resultType=core` 才會帶 `authorList`。機構在 `author[].authorAffiliationDetailsList.authorAffiliation[].affiliation`，舊記錄則在 `author[].affiliation`——兩處都要看。

**覆蓋特性（實測 97 篇）**：命中 62 篇；命中的當中 **59 篇每位作者都有機構、0 篇完全沒有**。也就是說 Europe PMC 是全有全無——查得到就齊全，查不到就完全沒有。

**只涵蓋生醫。** 統計、數學、CS、環境類期刊查不到（`Statistics and Computing`、`Mathematics of Computation`、`Advances in Applied Probability` 等實測全滅）。

同時它也提供 `journalInfo.volume` / `issue`、`pageInfo`、`pmid`，可以補 Crossref 缺的卷期頁。

### 用 Europe PMC 查 Crossref 查不到的論文

Crossref 的 `query.bibliographic` 對很新的、作者數上百的大型合作論文常常失手。Europe PMC 的欄位搜尋更精準：

```
query=TITLE:"<標題的獨特片段>"
query=TITLE:"<片段A>" AND TITLE:"<片段B>"
```

實測三篇 Crossref 全查不到的大型論文（作者 124–143 位），用 `TITLE:` 一次命中。注意搜尋結果裡**同一篇的 preprint 版也會出現**，靠 `journalInfo` 與年份區分。

## 非生醫論文的機構：一條有明確順序的路

Europe PMC 不收的那些（統計、數學、CS、環境），要一條一條試。以下順序來自三組獨立作業各自撞出來的結果——**它們互不知情卻收斂到同一組結論**，所以這個順序可信。每一條都經 safari-browser：API 以頁內 fetch、頁面讀 DOM（web-access.md），PDF 交給 akashic-fetch-fulltext（它的下載也經 safari-browser）：

| 順位 | 路徑 | 實測 |
|---:|---|---|
| 0 | **先用 Unpaywall 問「有沒有合法免費版本」** | `https://api.unpaywall.org/v2/<doi>?email=<你的信箱>`。`is_oa=false` 且 `oa_locations` 為空 → **沒有任何開放版本**，別再找 PDF，直接跳到順位 2 |
| 1 | **出版商的 open-access PDF**（`link.springer.com/content/pdf/<doi>.pdf` 之類；取 PDF 走 akashic-fetch-fulltext，用法見表後） | 最可信——讀到的就是印刷版的作者註腳 |
| 2 | **出版商頁的 DOM**（在 safari-browser 的分頁裡讀，web-access.md 的〈讀渲染後的頁面〉） | **這條路在 headless 工具全滅時仍然通**。見下方 |
| 3 | **arXiv 預印本 PDF**（取法同順位 1；arXiv 網址若是從 OpenAlex 回應取出的，要列給使用者確認才開，見 web-access.md〈開哪個網址〉） | 數學／統計論文常有，含完整機構與地址。**但那是預印本版本**，與出版版本可能有差異，要標明 |
| 4 | **DOAJ API**（開放取用的 Elsevier 文章） | Elsevier 自己餵的 metadata feed，離印刷版一步之遙 |
| 5 | **OpenAlex `raw_affiliation_strings`** | 最後手段。見下方的重要區分 |

**順位 1、3 的「取 PDF 走 akashic-fetch-fulltext」是只讀不存的用法**：機構查證只需要讀註腳，不需要那個 skill 為 Find Full Text 做的整條流程。只用它〈開始前〉的第 0–3 步（契約版本、節奏工具、選視窗與 profile、載 safari-browser skill；`fetch` 的 `--window` 與 `--expect-profile` 從第 2 步來）與〈流程〉的第 3、4 步（`fetch`、`take`）——兩份清單各自編號：**先照〈開始前〉第 0 步確認 `akashic` CLI 的契約版本**（`akashic fulltext contract`；版本不夠新的 `fetch` 不照那個 skill 的中止條款走，更舊的還在頁內取檔——確認不了就不跑），再以 `akashic fulltext fetch` 在使用者自己的 Safari 裡走到頁面自己的 PDF 連結（#613 起它只導航，一樣受它的中止條款與每站每日上限管），之後照那個 skill 的〈人機分工〉與第 3 步〈結束碼 7 之後〉：分頁顯示 PDF 由你以 `safari-browser save-pdf` 取得、要先按一下才到得了的由你照〈一層層按〉按這篇自己的連結，只有它的封閉清單（人類驗證、登入、Safari 的權限對話框與儲存面板、付費）交給使用者。取得的檔交給 `akashic fulltext take`（`--title` 必填，2026-10-02 起沒給是結束碼 64）放進暫存目錄，**讀完不 `store-source`、不連回記錄**（除非你本來就要它當承重存檔，那時才照該 skill〈流程〉的第 5、6 步）。它的驗證照看但不當門檻：正式版通常帶 DOI 可過；**arXiv 預印本的 PDF 沒印出版版 DOI，驗證會停在結束碼 5、檔案存成 `*.unverified.pdf`**——檔案仍可讀，但那份機構證據要在結論裡標明「預印本、身分未驗證」，不當成印刷版的證據。這個用法沒有實跑過。

### 真的瀏覽器 session 能過 Cloudflare

headless 工具（WebFetch、curl 不論什麼 UA、r.jina.ai proxy）對 ScienceDirect 全部 403；**同一個 URL 在真的 Safari 分頁裡正常載入**——因為那是帶著使用者 cookie 與（可能的）機構訂閱的真實 session。這是本 plugin 一律經 safari-browser 的理由之一；那幾個工具只留在這裡當量測紀錄，不是可選的路徑。

更好的是：**ScienceDirect 把出版商自己的結構化機構資料嵌在頁面的 `<script>` JSON 裡**，包含逐字的 `source-text`：

在出版商頁的分頁裡執行：照 web-access.md 的〈讀渲染後的頁面〉鎖定分頁、查過中止訊號，再以 `safari-browser js "${LOCK[@]}" "<下面這段>"` 跑（結果只有幾筆字串，不需要 `--large`）。

```js
for (const s of document.querySelectorAll("script")) {
  const t = s.textContent || "";
  if (!t.includes("source-text")) continue;
  const out = [];
  const re = /"#name":"source-text","\$":\{"id":"[a-z]+\d+"\},"_":"([^"]+)"/g;
  let m; while ((m = re.exec(t)) !== null) if (!out.includes(m[1])) out.push(m[1]);
  if (out.length) return out;
}
```

Springer 則在 DOM：`[data-test='author-affiliation']` / `.c-article-author-affiliation__address`。

**兩個實作注意**：正則會連參考文獻裡被引用論文的機構一起撈到——**該篇自己的機構是最前面幾筆**，後面的要丟掉。以及上標編號（作者↔機構的對應）常常抽不可靠；抽不到就把機構列成「未對應」，**不要靠順序猜**。

**先別碰的**：

| 來源 | 實測 |
|---|---|
| ScienceDirect / Elsevier 網頁（headless） | **全路徑被 Cloudflare 擋**——WebFetch、帶瀏覽器 UA 的 curl、帶 Googlebot UA 的 curl、r.jina.ai proxy 全部 403。**不要反覆重試**；本 plugin 一律走 safari-browser，在那裡被擋就是中止條款 |
| AMS 的文章頁 | JS 渲染的 SPA，headless 抓到的是空殼 |
| PubMed E-utilities（非生醫論文） | 統計／數學／CS／環境期刊實測 0/4 收錄，與 Europe PMC 一致 |
| 出版商頁面的 `citation_author_institution` meta | 0/4（Springer、Elsevier、AMS、Cambridge 抽樣）——這個 Google Scholar 標準多數出版商沒實作 |
| Semantic Scholar `authors.affiliations` | 0/6 抽樣，這類論文完全沒有 |
| Crossref `author[].affiliation` | 44/97 篇有、且常只有部分作者。當補充不當主力 |

### OpenAlex：要區分「原始字串」與「推論出的機構」

OpenAlex 有兩層資料，可信度完全不同：

- **`raw_affiliation_strings`** —— 出版商提交的原始文字，OpenAlex 原樣保留。這層本質上是**鏡像**，不是判斷
- **`institutions`**（已消歧、對到 ROR ID 的機構）—— 那是 OpenAlex 的**推論**，會出錯

補機構字串時只取 `raw_affiliation_strings`，不要用它推論出的機構對應。用了要在 provenance 註明來源是 OpenAlex 而非印刷版。

**實測的兩種結果**（拿 OpenAlex 與同一篇的出版商頁面逐字比對）：

- **忠實的情形**：兩篇完全一致，包含出版商端的誤植——有一筆把「Institute of Statistical Science」寫成複數「Sciences」，出版商自己的排版資料就是那樣，OpenAlex 原樣保留。那是出版商／作者端的錯，不是 OpenAlex 的問題，但也不是該機構的正式名稱。
- **多出來的情形**：一篇的某位作者，出版商頁面列 2 個機構，**OpenAlex 給了 3 個**（多一個大學）。多出來那個無從查證。

所以 OpenAlex 可以當最後手段，但**只要出版商頁面拿得到就以它為準**——不是因為 OpenAlex 不可信，而是因為它多一層來源，而那一層會加東西。

### OpenAlex 有兩個陷阱，而它們在**不同的維度**上（#393）

這一節談的是**機構欄位**的陷阱。本文件開頭還有另一個，兩者容易被讀成同一件事：

| 陷阱 | 在哪一層 | 失效的樣子 | 在本文件的哪裡 |
|---|---|---|---|
| **關鍵字搜尋找錯作品** | **作品查詢層** | 回傳主題相近的**新論文**，而不是你要的那一筆 | 開頭「這一步為什麼不能用 OpenAlex 的關鍵字搜尋」 |
| **`institutions` 是推論** | **機構欄位層** | 找對了作品，但機構欄位被過度歸戶（實測多出一個大學）| 本節 |

**兩者互不蘊含，所以要分開記**：

- 用 DOI 反向 lookup（避開第一個陷阱）**不會**讓第二個消失——你找對了那一筆，它的
  `institutions` 照樣是推論。
- 只取 `raw_affiliation_strings`（避開第二個）**不會**讓第一個消失——你原樣取回的是
  **錯的那篇論文**的機構字串，而那比沒有更糟：它看起來像查證過的資料。

把兩者混為一談的具體後果：以為「我只用 `raw_affiliation_strings`，所以 OpenAlex 這條路
是安全的」——那句話對機構層為真、對作品層為假，而合起來的結論是錯的。

### 機構字串裡出現機構名 ≠ 那是作者的隸屬

拿到機構字串之後，判定「這位作者屬於某機構」**不能只看字串裡有沒有那個名字**。實測 146 個「字串含某研究所」的作者槽，逐條讀完之後是四類：

| 類型 | 判定 |
|---|---|
| 該機構是**唯一**機構 | 隸屬 ✓ |
| 該機構**排第一**、另有其他 | 大致可判隸屬 ✓ |
| 該機構排在**其他機構之後** | ⚠ 合聘與掛名在字串上長得一樣，分不出來 |
| 該機構名出現在**學程／中心／計畫的名稱裡** | ✗ **不是隸屬** |

第四類最容易誤收。真實例子：

```
Bioinformatics Program, Institute of Statistical Science,
Taiwan International Graduate Program, Academia Sinica
```

這裡的研究所名是**學程主辦單位**。同一位作者的另一條機構字串是別的所，且那條才是他的研究單位——他是學程的合聘師資，不是該所人員。

**判準**：機構名後面（或前面）緊接 `Program` / `Graduate Program` / `Center` / `Initiative` 這類詞時，先假定它是**單位名稱的一部分**而非隸屬，再用作者的其他訊號確認：其他機構字串的排序、該人的其他論文、機構自己的名冊。

**email domain 多半沒有鑑別力**——一個評測跑抓到我原本寫錯的地方：`@gate.sinica.edu.tw` 是中研院的**院級共用網域**，跨所通用，分不出植微所與統計所。只有當網域是**所級**（例如 `@stat.sinica.edu.tw`）時它才是證據。用之前先確認那是哪一級。

這是 SKILL.md 「反例檢核」的典型場合：問「如果他不是這個所的人，字串會長什麼樣」，答案就是上面那一條。

### 先問值不值得

這條路慢且每篇都要人看。**若目的只是判定「某作者是否屬於某機構」，該機構自己的名冊或作者的 ORCID employment 往往更快更準**——而且是當事人或機構自己維護的，不必穿過出版商的排版。走出版商路線的理由應該是「需要發表當下的機構」（名冊只有現況），不是「想要更權威」。

## 附帶的比對工具：`akashic crossref-match`

`akashic crossref-match` 實作了上面的比對＋反向驗證流程（#629 起；原 `scripts/crossref_match.py` 自己以 `urllib` 直連 Crossref、不經 safari-browser，已移除）。它讀一份 `[{citekey, title, journal, year}]` 的 JSON，輸出每筆的判定（`confident` / `probable` / `needs_review` / `no_result`）與候選明細。比對與計分邏輯原封搬過來（四訊號合取、門檻、三段式解決、反向驗證；30 個種子、1,860 筆作品對舊實作，結果檔逐位元相同，見 changelog）。

**它不連網，取得是你的事（經 safari-browser，程序見 [web-access.md](web-access.md)）。** 它是「重播式」的：每次都從頭重算，狀態就是一個放回應的目錄，所以任何時候中止、重跑都安全：

1. 建回應目錄 `<W>/cr`（`<W>` 是 web-access.md 的暫存目錄）。
2. `akashic crossref-match --works <works.json> --responses "<W>/cr" -o <result.json> [--mailto <你的信箱>]`（`--no-verify` 跳過反向驗證，不建議）。
3. **結束碼 3＝還有請求要取**：stdout 是 `{"pending": [{"id": "…", "url": "…"}, …], "resolved": N, "total": M}`。對每個 pending 請求：把 `url` 寫進 `<W>/url-<序號>.txt`，照 web-access.md〈取一次 API〉取（頁內 fetch、逐筆、請求之間跑節奏工具；`url` 是 CLI 自己組的——標題與信箱已百分比編碼、DOI 已過形狀檢查——仍要過〈插值前先驗形狀〉的「完整網址」一列）。**狀態碼決定存法**：200 → 把 `<W>/r-<序號>.json` 存成 `<W>/cr/<id>.json`；**404 → 建一個空檔 `<W>/cr/<id>.404`**（查無此筆，不是中止訊號）；403、429、5xx、逾時、連線錯誤、200 但本文不是 JSON → **中止條款，整批停，不存檔、不重跑**。
4. 存好這一輪所有請求的回應，重跑第 2 步；每輪至少推進一個請求，每筆作品最多四個請求（一般查詢 → 剝審稿後綴的單筆查詢 → 限定 journal-article 重查 → 反向驗證的單筆查詢）。**結束碼 0＝全部判定完成、結果檔已寫**；1＝輸入或回應檔壞了（訊息具名）。
5. 回應檔以 URL 的雜湊命名（`id`），所以換 `--mailto` 不讓已取的回應失效；同一個請求同時有 `.json` 與 `.404` 會被拒絕。

**怎麼讀它的輸出**（與 web-access.md〈中止條款〉同一個判斷順序：先看狀態碼）：

- `reverse.error` 是 `HTTPError: HTTP Error 404: Not Found`——DOI 不在 Crossref（DataCite、mEDRA 註冊的 DOI 常見）。那是**查無此筆，不是中止訊號**：該筆本來就因反向驗證未過而是 `needs_review`，其餘照跑、照讀。（字串與舊腳本相同。）
- `reverse.error` 是 `IdentityMismatch: …`（#629 新增）：以 DOI 單筆查詢的回應，裡面的 DOI 不是請求的那個——web-access.md〈取一次 API〉「讀回後核對身分」由這個命令替你做（PsychQuant/safari-browser#190 的形狀）。該筆維持 `needs_review`；同一個請求的回應若整批都是這樣，回頭查你的取得步驟（變數名、鎖）。
- `reverse.error` 是 `UnsafeDOI: …`（#629 新增）：候選的 DOI 缺少或形狀不合格（含 `#`、`?`、`%`、空白，或有 `.`／`..` 的路徑段），**不拿去組請求**。該筆維持 `needs_review`，人工核對。舊腳本會把它百分比編碼後照送。
- 查詢端點（一般查詢與限定 journal-article 的重查）的回應是 404 或形狀不對：這個命令以結束碼 1 具名中止（訊息含請求 id）。查詢端點不會 404，那是你的取得步驟出了問題——照中止條款的精神停下回報，不要重跑。
- **搜尋類請求沒有單一 id 可核對**：存完一個搜尋回應，與上一個搜尋回應比對（`cmp -s`）；逐位元相同而且不是空結果，就是 #190 的形狀，照中止條款停（見 web-access.md）。

