---
name: akashic-bootstrap
description: 把資料補進 Akashic library——給一個人名、citekey、DOI、一份匯出檔或一批任何形式的參照，找出 store 裡已有什麼、外部查得到什麼，驗證後補齊。涵蓋建立缺少的 person／work 實體、歸戶裸字串作者（「這個 literal 是不是這個人」的身分判定與 verdict 落地屬 akashic-verify-person，本 skill 負責把判定後的資料寫進 store）、補 DOI 與書目欄位、蒐集作者機構。當使用者說「把這些補進去」「查一下這個人的所有著作」「這批論文缺 DOI」「這份名單建成實體」「補完某人的 CV」，或給了一份 xlsx/CSV/BibTeX 說要進 Akashic 時使用（整批 WoS 型匯出清單先過 akashic-import-wos 的匯入前 QA 閘，再進本 skill 逐筆補完）。也涵蓋純查詢：「找某位作者的所有文章」「這個人跟誰合作過」——查詢是補完的第一步，同一條路徑。不要求使用者預先說明那是 person 還是 work，看內容判斷。
---

# 把資料補進 Akashic library

給任何指向實體的東西——人名、citekey、DOI、一份匯出檔、一批混雜的參照——找出 store 裡已有什麼、外部查得到什麼，驗證後補齊。

**不要求使用者預先分類。** 「這是 person 還是 work」是看內容就能判斷的事；把它外包給使用者只會讓人卡在自己不該回答的問題上。

**與 akashic-verify-person 的分工**：本 skill 補資料進 store；「這個 literal 是不是這個人」的**身分判定**（含 verdict 落地）是 [akashic-verify-person](../akashic-verify-person/SKILL.md) 的事。查證得出的新事實（ORCID、任期、異名）回到本 skill 寫入。

**與 akashic-import-wos 的分工**：整批 WoS 型書目清單的**匯入前 QA**（DOI 補查、同篇雙列偵測、分母定案）先走 [akashic-import-wos](../akashic-import-wos/SKILL.md)——QA 過、經人確認的清單才進本 skill 或 `import-wos`。跳過那道閘，重複列會直接流進下游統計。

## 為什麼需要紀律

補資料看起來是「呼叫 API、寫檔」，但 store 是 canonical——寫進去的錯誤沒有上游可以對照修正。實測踩過的三類坑：

- **外部 API 會回傳「像但不是」的記錄。** 用標題查 Crossref，同一篇論文的 preprint 版相似度可以是 1.00，比期刊版還高。單一訊號不足以判定。
- **兩個寫入者會產生兩種形狀。** 改完不驗，同一份資料就會出現多種位元組表示，而下次任何正規寫入會靜默重排——產生看起來像資料變更、實際只是排版的 diff（Akashic-Library#69）。
- **建檔的工具不能拿來更新既有記錄。** `akashic_add_person` 對已存在的 key 直接拒寫；`akashic_create_entry` 不會因為那篇已經在庫就拒絕，它另建一筆（citekey 在年份後面多一個字母，DOI 相同時回應帶 `doiHits`）。所以先查在不在（第 1 步），在的話補既有那一筆的欄位，不要重建。

所以本 skill 的骨架是：**先看 store → 再查外部 → 驗證 → 乾跑 → 才寫**。

## Workflow

### 0. 認出手上是什麼

看內容，不要問使用者。判準：

| 看到 | 通常是 |
|---|---|
| 人名、ORCID iD、個人網站 URL、名冊頁 | person |
| 標題、DOI、citekey、期刊名、BibTeX、WoS/Scopus 匯出 | work |
| 機構名、`Academia Sinica` 之類 | organization——但**先停**，見下方紀律 |
| xlsx / CSV 匯出檔 | 兩者都有；讀 header 決定哪些欄對應哪種 |

一份匯出檔通常同時帶著 work（每列一篇）與 person（作者欄）。兩條路徑都要走，順序是 **work 先、person 後**——因為作者是誰要看論文才知道。

### 1. 先看 store 已經有什麼

補之前先查，否則會重複建立或誤判缺漏。

```
akashic_search(author: "Cheng", year_from: 2020)  # 依作者／刊名／年份（year_from／year_to）／tag／type／library 篩
akashic_get_entry(citekey: …)         # 單筆完整內容（含已有哪些 fields）
akashic_person(name: "cheng")         # 模糊姓名 → 候選
akashic_person(key: "cheng-che")      # 確定的人 → 著作 + 合著者
```

`akashic_search` 的 `author` 三種都比：person key 完全命中，或姓名子字串（已歸戶作者比對 person 的所有名字，逐一名字比對；未歸戶作者比對 literal；僅 ASCII 字母不分大小寫）。所以用姓查得到已歸戶成 person 的作者，不必先知道 person key。

這是 #720 改的行為：MCP server 要換成含 #720 的 binary 才有（plugin 殼更新不會帶上 binary，見 `CHANGELOG.md` 的 #720 一節）。在那之前，舊版的 person key 仍是完全命中，但姓名子字串只比對未歸戶的 literal：用名字查，只要結果沒有確認到要找的那一篇（即使回了別的條目），都不能當成 store 沒有；先用 `akashic_person(name:)` 找出 person key，再用 person key 查一次。

**`akashic_search` 沒有標題或 DOI 條件**（#638）。建檔之前這樣查：

- **DOI**：`akashic create-entry --library <store> --dry-run --file <檔>`。輸入就是這一批要建的 JSON（每筆至少有 `type` 與 `title`，DOI 放 `doi` 陣列），零寫入；DOI 已在庫的那幾筆以 `⚠ … 的 DOI … 已在：<citekey>` 列出（#637），DOI 之間只差大小寫或 `https://doi.org/` 前綴也比得到，雙斜線的舊寫法（`10.1037//…`）與單斜線的比不到（#795），所以 `10.1037` 的兩種寫法都要查。同一批裡兩筆 DOI 相同也會印 ⚠，那時〈已在〉後面是這一批稍早那一筆的 citekey，不是在庫的記錄。沒有 ⚠ 只代表庫裡沒有登著同一個寫法的 DOI，不代表那篇不在庫；沒有 DOI 的那幾筆它查不了。
  - **手上只有 DOI、還沒查證型別與標題時**：先跑 `akashic export-tables --library <store> --output <暫存目錄>`，拿 DOI 對 `publication_doi.csv`（那裡的 DOI 是小寫、沒有 `https://doi.org/` 前綴；對到的 `publication_id` 在 `publication.csv` 查得到是哪一筆）；第 2 步查證到型別與標題之後，再跑上面的 `create-entry --dry-run`。不要為了湊滿欄位填假的 `type` 或 `title`。`10.1037` 的另一種寫法也這樣查，或寫進另一個只用在 `--dry-run` 的檔；沒查證過的寫法不留在要建檔的 JSON 裡。
  - **`enrich` 不能拿來只查 DOI**：只帶 `doi` 的提案沒有東西可補，整批被拒、零寫入（#731、#843、#887）。**也不要塞假欄位繞過**：同一份提案被加上 `--apply` 重跑時，假欄位會寫進每一筆命中的 work。只有 MCP、沒有 CLI 時，`akashic_create_entry` 沒有乾跑；等第 2 步驗證過、手上有真的要寫的欄位時，才用 `akashic_enrich`（`dry_run` 預設就是 true）送出帶 `doi` 與**那些核對過的欄位**的提案，回的是命中的 citekey、`ambiguous`（多筆命中）或 `notFound`。
  - **命中了就不要再建**：DOI 相等表示指的是同一篇。例外是 erratum 這類與原文共用 DOI 的另一份文件，它才該另建一筆。
  - 真的建了重複的，`create-entry` 事後也會以 `doiHits`／⚠ 回報，那時走攣生合併。
- **標題（建檔前必做，不論 DOI 查到什麼）**：在庫的那一筆可能沒有登 DOI，作者搜尋回空也不代表不在庫。`akashic export-tables --library <store> --output <暫存目錄>`（只有 CLI 面）之後，逐筆拿標題與年份比對 `publication.csv`；同一張表的 `doi` 欄只放每筆的第一個 DOI，全部的 DOI 在 `publication_doi.csv`（一個 DOI 一列，#657）。沒有 CLI、只有 MCP 時，用 `akashic_search(year_from: <年−1>, year_to: <年+1>)`（只給年份就回那幾年的每一筆，含 `title`、`year`、`citekey`）逐筆比對標題；沒登年份的條目年份篩選查不到，再以期刊或作者補查。真的沒比對的，才在第 4 步的乾跑報告寫明「標題沒有比對」，由使用者決定要不要先建。標題只差大小寫、標點、連字號或副標題的也算候選，列出來判斷是不是同一篇。

`akashic_person(name:)` 會回兩種候選：

- `person_key` 候選＝已解析的人物實體
- `literal` 候選＝尚未歸戶的裸字串作者

**候選永遠交給使用者挑，絕不自動選第一個。** 同名不同人在人物庫還沒記錄第二個人時，歧義偵測不會觸發——那正是自動選定會出錯而且看起來沒出錯的情境。

限定 membership 視角：`akashic_person(key: …, library: "sinica")`。未指定＝全集。

> ⚠️ **`library` 這個參數名承載兩個不同的意思（#315）。** 這裡的 `library:` 是
> **store 內的 membership 分類**（`libraries/` 目錄裡的 key）；而 CLI 的 `--library`
> 是**開哪個 store**（檔案系統路徑，見 `references/writing-to-the-store.md`）。
> **錯用不會報錯**——只會 scope 到錯的東西，然後回一個看起來完全合理的子集。

查無此人（`notFound`）**不等於**資料庫壞了——很可能那個人存在但還是未歸戶的 literal。退一步用 `name:` 模糊查再看一次。

拿到 citekey 之後可以往外走：

```
akashic_relations(citekey: …, kind: "cites" / "cited-by" / "same-author" / …)
akashic_graph(focus: …, depth: …)     # 鄰域圖，person 節點會出現
```

追關係本身不是補完，但它常常**告訴你還缺什麼**——例如某人的合著者裡有一半沒有 `person_key`，那就是下一批要建的實體。

### 2. 外部查詢

依實體種類讀對應的來源指南——它們的可用來源、覆蓋率、與各自的陷阱完全不同：

- **work** → [`references/work-sources.md`](references/work-sources.md)（DOI、卷期頁、作者機構）
- **person** → [`references/person-sources.md`](references/person-sources.md)（ORCID、個人網站、名冊、著作清單）

兩份都記錄了實測的覆蓋率數字與失敗模式，動手前讀對應那份。

**怎麼取**：兩份指南寫的端點網址都是要取的位址，**一律經 safari-browser 取**——程序（問 profile、分頁鎖定、插值前的形狀檢查、頁內 fetch、中止條款）在 [`references/web-access.md`](references/web-access.md)，不要改用 `curl` 或 WebFetch。那些區塊不關分頁（#769）：回報時把自己開的分頁列給使用者、請他自己關（web-access.md〈其他〉的「用完的分頁」）。標題比對用 `akashic crossref-match`（#629 起；原本自己直連 Crossref 的 `scripts/crossref_match.py` 已移除）：它**不連網**，缺的請求由你照 web-access.md 取回、存進它的回應目錄後重跑，中止條款因此涵蓋到它的每一個請求（work-sources.md〈附帶的比對工具〉）。

**Semantic Scholar 是另一條路**：有金鑰走金鑰，沒金鑰最後才用 safari-browser。先跑 `akashic s2 status --json`（MCP：`akashic_s2` 的 `endpoint: status`），**看 `keychain.present` 與 `keychain.readable`，不要只看結束碼**：都是 true → 用 `akashic_s2`，不得經 safari-browser 查 S2；`present` 為 false（keychain 明確說找不到）→ 先請使用者**自己**照 [`references/semantic-scholar.md`](references/semantic-scholar.md) 存金鑰，使用者不存或存不了才最後照 web-access.md、不帶金鑰查；`present` 為 true 但 `readable` 為 false（項目在，現在讀不到：鎖著、權限、內容壞或別的 keychain 錯誤）**不是沒有金鑰**——停下回報，請使用者看查詢子命令的錯誤訊息後自己處理（解鎖與重存都是使用者自己在 Terminal 的動作，登入密碼與金鑰不進對話、agent 不代跑），不要只再跑一次 add（項目已存在會回重複項目），**也不退到 safari-browser**；其他任何結果（`status` 結束碼 1 或 64、MCP 的「未知工具」或 `status` 回 `isError`、`BASE_URL` 生效時 `present`／`readable` 是 null）同樣停下回報（裝的 binary 可能比這份文字舊）；**查詢本身**回結束碼 3、1、64 時，重跑 `status --json` 再選路，不直接退到 safari-browser。鎖著與權限分不出來（同一個狀態碼）：先請使用者解鎖，解鎖後仍讀不到才查權限。它的回應是線索，不是寫入的依據。

**work 是 arXiv 預印本時，要查它的正式發表版本**（#854；程序以 [`references/work-sources.md`](references/work-sources.md)〈arXiv 預印本：查正式發表的版本〉為準）：

- **何時查**：條目的 `fields.eprinttype` 是 `arxiv`、某個 DOI 以 `10.48550/arXiv.` 開頭（不分大小寫）、來源網址在 `arxiv.org`、或 `take` 結束碼 5 之後讀首頁時看到 arXiv 版本戳記（`fulltext take` 不回報這一項，由你讀首頁判斷；戳記只說明檔是預印本；條目沒有 arXiv 編號時，戳記上的編號只有在檔已確認是這一篇——讀過首頁、首頁標題與條目標題相符——時才拿來查，確認不了時結局是「沒有查完」），任一成立。條目本身已是正式版（`periodical-article`、有不以 `10.48550/` 開頭的 DOI）時不查。
- **先取預印本自己的書目**（work-sources.md〈第 0 步：先取預印本自己的書目〉）：從 DataCite（`10.48550/arxiv.<編號>`）取標題、第一作者與首次投稿日，之後 Crossref 的查詢、入門條件與反向驗證都用它；取不到（含第一作者沒有姓，不自己拆）時結局是「沒有查完」。條目自己的標題與它對不上時照常查，回報標「待人工判定」並印出兩個標題，不直接寫。
- **依序查三個來源**：arXiv 摘要頁 `arxiv.org/abs/<編號>` 的期刊資訊與相關 DOI 兩欄（兩欄的樣子沒有量過）→ DataCite 上 `10.48550/arxiv.<編號>` 的 `relatedIdentifiers` 中 `IsVersionOf` 或 `IsPreviousVersionOf` 的 DOI（前者 #844 量過，後者沒有）→ 只在來源 1、2 都沒有給出任何候選時，Crossref `query.bibliographic` 以標題加第一作者、`filter=type:journal-article`、前 5 筆；回傳的記錄要過入門條件（標題相似度 ≥ 0.92，或第一作者姓氏相同）才算候選。候選通過反向驗證就停；來源 1、2 有候選但都沒通過時不查 Crossref，列出那些候選。
- **候選一律反向驗證**：標題、第一作者、期刊、年份、type 五項；正式版標題不到門檻、但第一作者與年份兩項都過的列為「待人工判定」，不寫入。各項拿什麼比什麼見那一節。
- **找到時**：正式版建成（或以 DOI、標題與年份對到）一筆 `periodical-article`，`fields.eprint`／`fields.eprinttype` 記 arXiv 編號與 `arxiv`；預印本也在 store 時以 `related` 相連，不合併、不刪，正式版的欄位不寫進預印本條目。只有「來源 1、2 的候選以 DOI 對到既有正式版、補卷期頁與 eprint 欄位」可以直接寫（第 0 步標了標題不一致的除外）；新建、以標題對到的、來源 3 的候選都先給使用者看乾跑。
- **結局**是封閉的五種：找到、有候選但沒有通過、查完沒有候選、沒有查完、依規則不查。只有「查完沒有候選」寫「查過三個來源，沒有找到正式版」、Crossref 回傳幾筆與查詢日期；不寫成「沒有正式版」。

### 3. 驗證：換路徑，不是換門檻

**相似度高不等於是同一個東西。** 提高信心的方法不是把單一訊號的門檻拉高，而是再走一條**路徑不同**的檢核——路徑不同，錯誤才不會一致地重複。

判定門檻（work，實測有效）：

```
標題相似度 ≥ 0.92   且   期刊名相似度 ≥ 0.75   且   年份差 ≤ 1   且   type == journal-article
```

四個訊號來自不同欄位，preprint 可以在第一項拿滿分卻過不了後三項；單獨把標題門檻拉到 0.99 反而會漏掉真命中（標題常有大小寫、破折號、更正註記的差異）。

**拿到 DOI 之後回查一次**——用那個 DOI 查回標題／期刊／年份。方向與查詢階段相反，所以「選錯候選」不會一致地重複。實測 97 筆抓出 1 筆。

其餘路徑，成本由低到高：

- **手上這份檔案的其他列**——匯出檔常自己帶著校正材料。實測某篇作者名被寫壞，正確寫法就在同一份匯出的 23 列之後（更正啟事記錄）。先在檔內找再往外查，成本差一個量級。
- **另一個獨立的提供者**——Crossref 與 Europe PMC 對同一 DOI 的作者名逐字一致，那個一致本身就是證據。**不一致時不要挑一個相信**，那是要記下來的歧異。
- **同一實體的其他記錄**——作者的著作歷程能揭露「他 16 年前才在那個機構」，那是單看一筆記錄看不到的時間軸。

**反例檢核比多走一條路更有力**：問「如果這個結論是錯的，會長什麼樣」。實測用它分出了「機構字串裡有那個所名」與「那位作者屬於該所」的差別（見 `references/work-sources.md`）。

#### 沒有唯一鍵這回事

DOI、篇名、期刊名都**不是唯一鍵**，因為它們識別的不是同一種對象：

| 訊號 | 反例 |
|---|---|
| DOI | 更正啟事記錄與原文共用同一個 DOI；實測一個 store 裡有 17 組 work 共用 DOI |
| DOI（反向） | 預印本無 DOI、正式版有——同一個作品，一個有一個沒有 |
| 篇名 | 期刊論文與其專書章節重刊同標題、不同出版形式 |
| 期刊名 | 根本不是識別碼，只是提高精確度的合取項 |

DOI 識別「註冊的物件」，篇名識別「作品」，store 的 work 記錄識別「一筆書目記錄」——三者不同層。所以身分是 UUID，其餘都只是**稱呼與線索**。

---

不確定就標為待人工判定，不要猜。**一筆錯的 DOI 比一個缺的 DOI 糟得多**：缺的看得見，錯的看不見。

### 4. 乾跑報告

乾跑**一定要做**，但「做給誰看」取決於**這次寫入裡有沒有使用者該過目的判斷**：

| 這次要寫的值是怎麼來的 | 乾跑做給誰看 |
|---|---|
| **查出來的**——給定輸入只有一個正確答案（記錄已有 DOI，用它查 PMID；已知 DOI，用它取卷期頁） | **做給自己看**。確認 diff 只有預期的改動，然後寫 |
| **挑出來的**——你得從多個候選裡選一個（用標題比對出 DOI、決定 citekey、判定兩個名字是不是同一人、建立新記錄） | **停下來給使用者看**。等明確同意才寫 |

判準不是「幾筆」，也不是「使用者有沒有指名」——是**答案唯一還是多選一**。

「這三篇加進 akashic」看起來範圍很明確（就三篇），但每一篇的 DOI 都得從 Crossref 候選裡**挑**，而那裡住著 preprint、審稿報告 DOI、同前綴的會議摘要（見 `references/work-sources.md`）。citekey 與日期也是你決定的。實測：同一句指令跑三次，同一篇論文產生了三種不同的 citekey 與日期——**那正是使用者該過目的東西，而且事後沒人分辨得出哪個對**。

反過來，「`X` 這筆補上 PMID」的答案由記錄既有的 DOI 決定性推出，沒有可挑的餘地——再要一輪同意是官僚。

**建立任何新實體一律屬於「挑出來的」**，因為 citekey、日期、作者拆分都是判斷。

不確定屬於哪一類，就當作有判斷，停下來。

有判斷時的清單：

```
## 會寫入的內容（乾跑）

### work 欄位補完（97 筆）
  huang2026aipowered   + doi=10.2196/81105  volume=14  pages=e81105  pmid=42275401
  …

### 新建 person（745 筆）
  lin-mao-hsin        ← "Mao-Hsin Lin"、"Lin, Mao-Hsin"   出現 3 次
                        對外名字 latn「Mao-Hsin Lin」（每個書寫系統各一個；這個人只有拉丁字母的名字），"Lin, Mao-Hsin" 留在 variant
  chang-hsiao-ming    ← "Chang, Hsiao-Ming"    出現 1 次
                        對外名字 latn 先不指定：來源只有引用形，請你決定（給一個一般的寫法，或先留空）
  …

### 作者歸戶（1021 個作者槽，標成「未核對」）
  zeng2026ambient[3]  「Liu, Po-Chen」 → liu-po-chen（alias 完全命中；線索 cv：在他的著作列表上）＋標籤 clue:cv:liu-po-chen
  lin2025example[2]   「Chen, Y.」 只有姓名相同，沒有線索 → 不歸戶，留姓名文字
  …

### arXiv 預印本的正式版（3 筆查過）
  lee2023preprint     找到 → 10.xxxx/…  Journal of …, 12(3), 45–68  DataCite IsVersionOf
                        標題 0.95／第一作者 Lee＝Lee／期刊 —（無預印本端刊名）／年份 2023 vs 首次投稿 2021（DataCite）／journal-article
                        新建 periodical-article（挑出來的），與 lee2023preprint 以 related 相連；正式版頁碼 45–68（Crossref `page`），補充資料 10.xxxx/…（Crossref 記錄）；手上沒有檔，兩版頁數未比
  wang2022arxiv       有候選但沒有通過 → 10.yyyy/…（摘要頁的相關 DOI）標題 0.71，第一作者與年份過——待人工判定；沒查 Crossref
  chen2024arxiv       查完沒有候選：摘要頁與 DataCite 沒有候選；Crossref 回傳 5 筆，都沒過入門條件（標題 < 0.92、第一作者不同）
                        查過 arXiv 摘要頁、DataCite、Crossref 三個來源，沒有找到正式版（2026-12-04）——條目不動

### 待人工判定（3 筆）
  wei2025clinical     標題相似度僅 0.51，最佳候選是另一篇論文——未採用
  …

要寫入請說「apply」。
```

報告要讓人能**只看它就發現錯誤**，所以每一列都要帶上判定依據（命中方式、相似度、來源），不能只列結果。作者歸戶那一段照 [`../../rules/source-of-truth-over-consent.md`](../../rules/source-of-truth-over-consent.md) 的〈作者歸屬的兩種狀態〉：有線索指名是誰才歸戶、並加標籤，只有姓名相同的不歸戶。

### 5. 寫入

使用者明確同意後才寫。寫入的機制與安全網見 [`references/writing-to-the-store.md`](references/writing-to-the-store.md)——那份記錄了哪些操作有正規入口、哪些沒有、以及沒有時的正確繞法。

**動手前先確認 store 有退路**（`git status` 乾淨，或先 commit）。批次寫入沒有內建的復原。

**建完 work 之後看回傳的 citekey**（#843）。citekey 是「姓＋年＋標題首個實詞」；年份後面多出一個字母（`tweed2002b…`、`…2002c…`）表示不帶那個字母的 citekey 已經有人用了（`c` 就是不帶字母的與 `b` 都有人用了，往後類推）。當下停下來，把不帶字母的與前面每一個字母的那幾筆都讀出來（`akashic_get_entry`），逐一核對是不是同一篇：是的話不要把新的加進 library，走攣生合併；查過確實是同一年的另一篇，才繼續。

**建完 person 之後指定對外名字（`authorized`）**（#762）。`akashic add-person <key> --name … --name …`（MCP `akashic_add_person`）把給的名字全部放進 `names.variant`、不設 `authorized`；`akashic bootstrap-people --apply` 建的也一樣。這是有意的：#227 起建檔不替人指定對外名字，指定是判斷，要附理由、每個名字留一筆「指定：理由」的記錄（#564）。所以建完、還沒指定之前，`akashic doctor --library <store>` 會把它列在 `no authorized name`。對外名字選哪一個是「挑出來的」（步驟 4）：**每個書寫系統各一個**（漢字、拉丁字母、其他各至多一個）：中英雙名的人兩個都要指定，只指定一個時，`export-bib` 會對英文期刊文章印出另一種書寫系統的名字，而 `doctor` 與 `authorize-names` 都不再提示（PR #911 verify 在暫存 store 量到）。指定一般的寫法（`Su-Yun Huang`），不指定「姓, 名」這種引用形（`Huang, Su-Yun`）；那個書寫系統只有引用形時先不指定，列給使用者問。對外名字和新建的 person 一起列進步驟 4 的乾跑報告（範本「新建 person」每一列下面的「對外名字」），使用者同意後才寫。指定需要 store format ≥ 22：較舊的 store 寫入時整批被拒、不會寫壞（`--dry-run` 以 `blockedByNameClassificationGate` 回報）；這時不要自己改 `store.yaml` 的 `format:`，把訊息轉給使用者。以下的 `<W>` 是暫存目錄（`mktemp -d`，同 [`references/web-access.md`](references/web-access.md)），`<store>` 是這次寫入的 store，每一條命令都帶 `--library <store>`，乾跑、讀回與實跑才是同一份。指定有兩條路：

- **只指定這次建的人（優先走這一條）**：用 MCP `akashic_update_person`，`key`、`fields.names`、`judgement` 都是結構化參數，不經 shell。寫之前先讀出這個人現有的每一個名字（MCP `akashic_person`；CLI `akashic person --library <store> <key> --json` 的 `person.names`）：`names` 是整份替換，每一個現有的名字都要放進 `authorized` 或 `variant`，漏掉的就被拿掉，而 `--dry-run` 只回 `wouldChange: ["names"]`，不列哪些名字會被拿掉，漏列從乾跑看不出來。讀到的名字含 `\u{`、或以「…（已截斷）」結尾時停下，不照抄寫回：那是顯示用的字串，不是 store 裡的原名（反斜線、不換行空格、全形空格這類字元印成字面的 `\u{XXXX}`，超過 200 個字元的截斷），寫回去就取代了原名，乾跑同樣看不出來；把這個人與讀到的字串列給使用者。`fields` 寫成 `{"names":{"authorized":["<漢字對外名字>","<拉丁字母對外名字>"],"variant":[<其餘每一個名字>]}}`（這個人沒有的書寫系統就不放）。沒有 MCP 時走 CLI：姓名與理由是自由文字，不經 shell 引號（同 web-access.md〈插值前先驗形狀〉的自由文字那一條；含撇號的姓名會讓單引號裡的命令壞掉，刻意構造的姓名會執行別的命令）：用 Write 工具把 `fields` 的 JSON 寫進 `<W>/names-<序號>.json`、理由寫進 `<W>/why-<序號>.txt`，key 先過 `^[a-z0-9][a-z0-9-]*$`（store 的 key 形狀），再跑 `akashic update-person --library <store> --key <key> --judgement "$(cat "<W>/why-<序號>.txt")" --dry-run < "<W>/names-<序號>.json"`（不給 `--fields` 時從 stdin 讀；`$(…)` 的輸出不會被 shell 再展開）。乾跑沒有 `blockedBy…`、`judgementsToRecord` 等於這次新放進 `authorized` 的名字數，才去掉 `--dry-run` 實跑。寫完讀回：`person.names` 與寫之前的清單逐一相同（一個不少；使用者替只有引用形的人另外給了名字時，多出的恰好是那一個）；實跑回應的 `judgementsRecorded` 等於這次新放進 `authorized` 的名字數；`akashic doctor --library <store>` 的 `no authorized name` 人數少了這次指定的人數。`akashic person` 不分 `authorized` 與 `variant`，對外名字指定了沒有，靠後兩項核對。
- **`akashic authorize-names`**：**只在使用者同意由工具替他挑名字時用**。工具逐書寫系統挑：唯一候選就採用，不看寫法，**「姓, 名」引用形也照樣採用**；候選多於一個時才消去引用形與縮寫形，恰剩一個就提名。乾跑（不帶 `--apply`：`akashic authorize-names --library <store>`）只印各類的計數與仍有歧義的 key，**不逐人列出要指定哪個名字**，所以這條路寫進去的名字，使用者寫之前看不到，與上面「列進乾跑報告、同意後才寫」不同；某個書寫系統只有一個名字、而且是引用形時，那個引用形會成為對外名字，與上面「只有引用形時先不指定」不同。先把這兩點告訴使用者，他同意了才走。它掃**整個 store**：`--apply` 寫入所有能採用或提名的 person，不只這次建的，整批共用一句理由。所以還要以下兩種之一：這次建的人恰好就是 store 裡全部還沒指定的人（乾跑印的 `person 總數` 減 `已指定（不動）` 等於這次建的人數；或 `akashic doctor --library <store>` 的 `no authorized name: N person` 的 N 等於這次建的人數），或使用者同意整批。理由同樣用 Write 工具寫進 `<W>/why-<序號>.txt`，確認之後跑 `akashic authorize-names --library <store> --apply --judgement "$(cat "<W>/why-<序號>.txt")"`。`--apply` 沒有 `--library` 時要帶 `--yes` 才執行，但 `--yes` 的意思是「確認目標就是設定解析到的那個 store」，不是指名，所以這裡一律帶 `--library`。寫完以 `akashic person --library <store> <key> --json` 逐一讀回這次建的每個人，把每個人的名字列給使用者，並告訴他：哪一個成了對外名字由工具挑，`akashic person` 不分 `authorized` 與 `variant`，只能從 `akashic doctor --library <store>` 的兩個人數看（寫之前先記下來，寫完再比）：`no authorized name` 少了幾個，就是指定了幾個人；`authorized only by citation form: N person` 多了幾個，就是有幾個人的對外名字全是引用形，他們不再列在 `no authorized name`。另有漢字對外名字、拉丁字母只有引用形的人不算在第二個數裡，要從他的名字清單看。實跑印的 `歧異記錄`（整個 store；超過 20 個時只列前 20 個 key 與總數）是至少一個書寫系統仍有多個候選、那個書寫系統留空的人，寫入時就記下來：其中另一個書寫系統已被指定的人不再列在 `no authorized name`，再跑 `authorize-names` 也會略過。把這些人列給使用者選，再以上一條的 `update-person` 補上缺的書寫系統；工具已指定的那個名字要留在 `authorized`，乾跑的 `judgementsToRecord` 只能等於這次補上的名字數（多出來就是把已指定的名字移走了）。

## 紀律

**寧可分割，絕不合併。** 名字變體建成兩筆記錄是可逆的（事後加 alias 即可）；錯誤合併把兩個人的著作永久混在一起且無法還原。實測 745 筆新建裡只出現 1 次分割，代價很低。

**organization 先停。** 機構的建模有未決問題——同一機構的多種寫法要不要正規化、時間點如何表達（見 Akashic-Library#63、#70）。在那些問題有答案之前，機構資料**存成 source 而不建實體**，不要用本 skill 順手建 org。

**取得的原始資料存成 source。** 外部查來的東西（API 回應、機構字串、著作清單）以內容定址存進 `sources/`，附上 provenance：來源、查詢方式、取得日期。這樣「這個欄位憑什麼是這個值」之後查得到。注意 `sources/` 通常被 gitignore 擋住（只留 local），確認過再存。

**保證或檢查，二擇一，不得都無。** store 的不變式是「同一份資料只有一種位元組形式」。守住它有兩條路：走編碼器（形狀由建構保證），或直接改檔後做 round-trip 驗（decode → encode → 比對位元組）。**目前兩者代價相同**——驗證也得寫一次性程式——所以「直接改比較省事」這條路還不存在，預設走編碼器。記錄帶你不認得的欄位時**只能**走編碼器。細節見 `references/writing-to-the-store.md`。

**批次操作要能限定範圍。** 「補完這 100 篇的作者」與「補完全 store 的作者」差兩個量級。動手前確認範圍，並確認你用的工具真的支援那個範圍——有些 CLI 是全 store 掃描、沒有範圍旗標。

**寫下的世界斷言要先量過。** 查得到就寫查到什麼、查不到就寫「查不到」並列出查過的來源，不寫「應該是」——見 [`assertions-must-be-measured`](../../rules/assertions-must-be-measured.md)。乾跑報告裡的每個數字都該是當場量的。

**寫入的依據是 source of truth，不是同意。** 使用者要求的值與作品本身、權威來源對不上時，改成正確的再寫，乾跑報告逐筆寫出「要求／依據／實際寫入」；查不到就不寫——見 [`source-of-truth-over-consent`](../../rules/source-of-truth-over-consent.md)。

**量到的站別做法要寫回 plugin。** 一批做完、回報之前，把這一批量到的網站或 API 行為（plugin 還沒有紀錄的、與 plugin 寫的不同的、流程照字面做不到或做了會得到它沒料到的結果的一步）寫回 plugin，並在回報列出寫了什麼（#822）——見 [`site-knowledge-goes-back-into-the-plugin`](../../rules/site-knowledge-goes-back-into-the-plugin.md)。

## 常見情境

| 使用者說 | 路徑 |
|---|---|
| 「找某位作者的所有文章」 | 步驟 1 就結束——`akashic_person`，不需要寫入 |
| 「這個人跟誰合作過」 | 同上，看 `co_authors`；無 `person_key` 者＝尚未歸戶的 literal |
| 「這批論文缺 DOI」 | 1 → 2（work-sources）→ 3 → 4 → 5 |
| 「把這份 xlsx 匯入」 | **先過 [akashic-import-wos](../akashic-import-wos/SKILL.md) 的 QA 閘**（分母定案）→ 讀 header → work 先進 → 再建 person → 再歸戶 |
| 「補完某人的學術 CV」 | 1 → 2（person-sources）→ 3 → 4 → 5 |
| 「這些作者都建成實體」 | 注意範圍與門檻；見 `references/writing-to-the-store.md` |
