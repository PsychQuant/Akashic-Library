---
name: akashic-venue-works
description: >-
  venue → works 的外部補完（#423）：給一個期刊（venue key 或 ISSN），把該刊的文章補進
  Akashic store——增量、可重跑、逐筆可審。當使用者說「把某期刊的全部文章收進來」
  「補完這本刊」「這本刊我的庫裡缺哪些」時使用。與 akashic-bootstrap 的分工：那是
  person → works，本 skill 是 venue → works；與 akashic-venue-verify 的分工：那判定
  「這個刊名字串是不是這個 venue」，本 skill 假設 venue 身分已定、補的是它的目錄。

  「寫下的世界斷言要先量過」是本 skill 的執行紀律——見 rules/assertions-must-be-measured.md。
---

# akashic-venue-works — 把一本期刊的目錄補進庫

## 前置：venue 身分要先判定，不在本 skill 內

給的是 ISSN 或刊名時，先把「它對應庫內哪個 venue key、期刊自己的網站在哪裡」
判定掉——那是 `akashic-venue-verify` 的工作（判定、留證）。本 skill 從「(venue key,「所有卷期」頁的網址)
已確立」開始。OpenAlex 的 source ID（SID）只有對照要用，一起判定；**不要**因為 OpenAlex 的搜尋
回了一個像的 SID 就拿來用。

## 本體論前提（#420 裁決，2026-08-28）

收進來的是 **`work:` 記錄＋library membership 標記**——不是新 entity、不是 venue 攜帶
目錄（後者違反 `entity-backlink-completeness` 的「venue 記錄的 works 在不得儲存之列」）。

```
libraries:
- <venue-key>-catalog     ← 期刊目錄（我知道存在的）
```

#420 裁決原文：「我讀過／引用過」那個集合，是**沒有這個 library 標記**的那些，或另一個
顯式 library。`work:` 的既有語意不動——目錄記錄仍要能產出參考文獻
（`apa7-is-the-work-floor`），識別碼、venue 邊、resolve-* 一族原樣適用。

## 收錄邊界

依內容分類，不看資料庫的 `type`（#955）。期刊目錄頁的欄目名稱是線索，欄目對不出內容時點進那一篇看：

| 這一筆是什麼 | 收不收 | 依據 |
|---|---|---|
| 研究論文與回顧（欄目例如 Original Paper、Theory and Methods、Application and Case Studies、Article、Review） | ✅ | 是 work |
| 補充資料 | ❌ **不收**（計數報告） | **已裁決**（#423／#394 多值政策原話：「吸收它等於讓該記錄宣稱自己是另一個物件」）。候選落點是原文的 attachments（#424 審議中——審議定案前這是候選不是定論） |
| 勘誤、編輯的話、讀者來函、前後附頁（欄目例如 Erratum、Editorial、Letter） | ❌ 預設不收（計數報告） | **預設，未經顯式裁決**——要收（或要把 erratum 綁回原文）需要開裁決，不得引本表冒充已裁決 |

欄目名稱每本期刊不同，同一本期刊的不同年代也不同。目錄讀完先列出用過的每一個欄目、篇數與幾個標題，對到上面三類。
**對不上的問使用者，不猜。** 例如 `Report` 可能是研究報告，也可能是學會的會務報告；會議議程與紀錄也在這裡問。

**丟棄必須可見**（`lossless-intake` 執行細節 3）：排除的每一類都要在報告裡帶計數。

## 擷取：篇目、對照、摘要

**篇目（期刊自己的網站）**：這本期刊有哪些文章，看它自己的目錄頁（#955，使用者 2026-12-28）。從「所有卷期」頁取得
期別清單，一期一期慢慢讀，記下欄目、標題、作者、頁碼與 DOI。讀取用 `akashic journal-toc`（`list` 取清單 → `read` 逐期讀 →
`check` 看有沒有讀完），不另外寫腳本；各種期刊網站的差別放在版面檔。程序、每期的狀態與中斷後怎麼接，見
[references/journal-toc.md](references/journal-toc.md)。沒讀到的期別要出現在報告裡，不能當成沒有文章。

**階段 A（對照，API）**：篇目讀完之後才做，拿來找漏掉的，**不直接採用**它的篇目；差異逐筆回期刊網站看。它另外提供
摘要與 PMID。OpenAlex `works?filter=primary_location.source.id:<SID>` 以 `page=<N>` 翻頁（`cursor` 現在要 key，見 site-access.md）
（**經 safari-browser 取**——頁內 fetch、逐頁存檔，程序與中止條款見
[web-access.md](../akashic-bootstrap/references/web-access.md)；`<SID>` 先驗形狀）。
拿到的是「**OpenAlex 在擷取時點、該 filter 視圖下所知的全部**」——不等於真實世界的完整
目錄（primary_location 是 OpenAlex 的視圖）。摘要從 `abstract_inverted_index` 還原。#423 那一批的篇目是從這裡取的。

**還原出的摘要不是摘要的判準（#544）**：還原後的摘要以 Crossref 的無 metadata 樣板開頭——
`This DOI is not currently attached to any metadata records`（與 `akashic abstracts-to-proposals` 的
`AbstractProposals.crossrefNoMetadata`（akashic repo 的 Swift 原始碼，plugin 安裝處讀不到）同一個字串；它在 Swift 裡只有一份，這裡抄的這一份是給讀不到 Swift 原始碼的
plugin 讀者——akashic repo 有一個測試對帳兩處，改字串要一起改）——它是錯誤頁文字，OpenAlex 對沒有 Crossref
metadata 的 DOI 會回這段。**不要把它放進 `create-entry` 的 `fields.abstract`**：該筆照建、只是不帶摘要，
報告的排除計數帶「略過：樣板摘要 N 筆」（`lossless-intake` 執行細節 3：丟棄必須可見）。2026-09-01 的
#423 階段 A 沒有這個判準，21 筆 work 就是這樣帶著錯誤頁當摘要進庫的（live store 的 git 史 `e3b25a6d`；
已進庫的用 `update-entry --remove-field` 移除）。**這是 skill 這一層的判準，核心層
（`create-entry`／`enrich`／`validate`）不過濾**——要不要在核心偵測是 #676 的裁決題。

**階段 B（瀏覽器渲染頁）**：**各站點的判準／坑見
[references/site-access.md](references/site-access.md)**（取得路徑與已量過而不再走的路、
psycnet 的 Incapsula 邊界、節奏——都是量過的）；取得本身一律經 safari-browser，見
web-access.md（PsycNet 的現行取法**沒有量過**：批次前先以 1 筆 PsycNet DOI 試跑，見 site-access.md）。**先做攣生收攏（見下）再現算**
`has_abstract:false` 的清單
——順序錯了會把攣生的無摘要側白白送瀏覽器（Psychological Methods 實測：原始 261 筆，
收攏後真缺 151 筆）。判準**不是 HTTP 狀態碼**——psycnet 對 headless 回 200 的空殼；判準
是**渲染後有沒有摘要節點**。查完仍無 → 記顯式的「已查證、來源無摘要」，不是留白。每次
重跑對清單**現算**。

**遲到摘要的出口（#516）**：conflict＝拒絕覆寫，所以**重跑不會把遲到的摘要補進已建記錄**
——走 add-only 那條路：階段 B 的 NDJSON 先存進 `sources/`（`akashic store-source`），再
`akashic abstracts-to-proposals --library <root> --source sha256:<digest> --out "${TMPDIR:-/tmp}/proposals.json"`
→ `akashic enrich --library <root> --from "${TMPDIR:-/tmp}/proposals.json" --json`（dry-run 先看 counts）

> **`--library` 的解析與 CLI 其他命令同一條**（`--library` → `$AKASHIC_LIBRARY` → `~/.akashic/config.yaml` 的 registry）。#629 之前這支是 Python 腳本，
> 解析鏈只有三段、**不讀** registry 的 `current`（#519 Expected 3 裁決「明寫限制而不是接上去」：在 Python 這一側重新實作解析鏈，會把一份描述的
> 副本換成一份**實作**的副本）；移植成 `akashic` 子命令之後它直接用 CLI 的解析函式，那個限制連同它的理由一起消失。只有 `--source` 是 digest 形
> 時才解析 store；路徑形不需要。`--source` 是 digest 時走內容定址（`sources/<前 2 hex>/<其餘 62>`，路徑由 `LibraryStore` 給）並驗 sha256，
> library 取錯只會「找不到那個 digest」，是可見的失敗。
>
> **`--out` 拒絕寫到非普通檔**（symlink／目錄／FIFO／…），零寫入並具名；寫入走同目錄 temp ＋ `rename` 原子替換，解析後的絕對路徑一律印到 stderr（#519 Expected 1）。**沒有 `--force`**——重跑覆寫這個中間產物是常態動作，把常態放進旗標會養出「反正都 force」的反射。覆寫既有檔後它的權限會變 `0600`（刻意，內容是第三方逐字摘要）。
→ 數字對了才 `--apply`。**`proposals.json` 裝的是第三方逐字摘要（含出版商版權聲明），放 `$TMPDIR`
不要放 repo 內**——本 repo 的 `.gitignore` 另擋 `proposals*.json` 當第二道。轉換只收 `status == got`、
摘要非空、DOI 在場的列，摘要是 Crossref「這個 DOI 沒有 metadata」錯誤頁的也略過（`crossref-no-metadata`，#544——
那 21 筆不是走這個轉換進庫的，是 #423 階段 A，見上；這道守衛擋的是移除之後被排回階段 B 的同一個樣板），其餘逐筆印在 stderr 的
skip 報告（控制字元跳脫、長度截斷）；`doi` 原樣透傳
（正規化由 core 吸收）；同 DOI 兩列而**摘要不同**會被報 `conflicting-duplicate`（取第一列）——那不是冗餘，
要回頭看來源。**讀 counts 時要知道兩件事**（Psychological Methods 2026-09-07 實測，**下一本刊要重量**）：
階段 B 對 keeper 的單／雙斜線兩個 DOI **各抓一列**，所以 148 列只有 82 筆 work（66 對重複，第二列被
core 報 `skipped`）——「這個 `skipped` 不是錯」**只在兩列摘要逐字相同時成立**（本刊實測 0 對相異；轉換
與 core 都不比對摘要，所以先看 skip 報告有沒有 `conflicting-duplicate`）；原已有摘要的 work 也是
`skipped`（`alreadyPresent: [abstract]`）。實跑：`added 73／skipped 75／notFound 0／ambiguous 0`、`written` 73。

## DOI 攣生——收攏是提名，合併是裁決

APA 九〇年代的 DOI 正式形帶**雙斜線**（`10.1037//…`），OpenAlex 對同文常存單／雙斜線
**兩筆記錄**，且摘要常只在一側（Psychological Methods 實測：197 對攣生；第一次執行沒
收攏，建出 195 組近重複——清理見 #456）。

依 `identity-is-judged-not-matched`：斜線折疊是**字串謂詞，只夠提名不夠判定**。所以：

- **diff 階段**：單／雙斜線折疊後相同 → 當**攣生候選**跳過不建，逐對記進報告的
  `twin-candidates` 區（含兩個 DOI 與兩側摘要有無），**留給人審**
- **不**自動合併任何既有記錄——合併（兩個 DOI 都真，正確形是一筆 work 多 DOI，
  #394 先例）是逐筆裁決，屬 #456 的範圍

## 匯入序（全部走既有面——不另寫 importer）

1. **增量 diff**：先確定〈篇目〉的每一期都是 `read` 或 `absent`、兩個資料庫的清單都取完、每一項差異都回期刊網站查過（journal-toc.md 的〈對照〉）。試過而讀不到的期別，把每一期的名稱與為什麼讀不到告訴使用者，他逐期同意不等這一期，才匯入其他期；報告照樣寫明是哪一期、為什麼讀不到。再拿清單裡確認過的 DOI，比對庫內全部 DOI（正規形）；已在庫 → **跳過並記 conflict**
   （`import-wos` 語意：拒絕覆寫——期刊目錄是一次性快照，store 可能比它新，#420 裁決 (c)）。
   攣生候選同上節。沒有確認過的 DOI 的來源記錄：title+year 折疊**只是提名**——不確定就跳過並具名，
   確定要建也要在報告裡逐筆留下比對依據
2. **一次** `create-entry --format json --file <drafts.json>`（#455）：整個陣列一次寫入——
   type `periodical-article`、authors 全部 `.literal`（`literal-first-then-key`：進庫不猜）、
   fields 帶 `journaltitle`／`volume`／`number`／`pages`／`abstract`（樣板摘要不帶，見階段 A）、識別碼 `doi`／`pmid`。對照時沒有確認過的 DOI 不帶、列進報告。
   **可預期的失敗整批擋、零寫入**（type 值域、識別碼形狀、欄位鍵、format 閘——訊息指名第幾筆），
   磁碟層失敗逐筆列出且 exit 非零；批次內同作者同年的 citekey 由 service 消解
3. `migrate-venues` **乾跑逐筆過目** → `--apply`：從 `journaltitle` 回填 venues literal
4. `resolve-venues` **先列候選過目**（歧義、未命中與 `suppressed`——被同 work 同 venue 另一個拼法的否決壓掉的，#712——都要報出來；
   `suppressed` 不是可 apply 的候選、撤回壓住它的否決沒有工具面，報給人）→ `--apply`。exact 命中寫
   confirmed verdict 是該面的既有契約（#304 的 venue-name-exact）；本刊零歧義是
   **這一刊的結果，不外推**——下一刊有歧義就逐筆人裁
5. 目錄 library（#642：**規則型**——成員由「這本刊的 periodical-article」這條規則決定，不由誰點頭決定）：
   `akashic library list`（MCP：`akashic_libraries action:list`）看 `<venue-key>-catalog` 在不在、`kind` 是什麼——
   - **不在** → 本 skill 自己建的全量目錄，依定義就是該 venue 的規則型目錄（這是本 skill 的定義，不是替使用者挑性質）：
     建成規則型，並**告訴使用者**建了什麼（key、規則、來歷）。優先用 MCP 的結構化參數，不經 shell：
     `akashic_libraries {action:"create", key:"<venue-key>-catalog", name:"<刊名>（期刊目錄）", kind:"rule", venue:"<venue-key>", types:["periodical-article"], source:"<「所有卷期」頁的網址>"}`
     （venue 要先在庫，所以這一步排在第 4 步之後；`source` 只記來歷，不作檢查依據）。
     用 CLI 時（`akashic library create … --kind rule --venue <venue-key> --type periodical-article --source '<「所有卷期」頁的網址>'`）：
     命令裡插的值**只從 store 取**——`<venue-key>` 與 `<刊名>` 取自庫內那筆 venue 記錄（不取自 OpenAlex 頁面的原文）；
     網址先寫進檔案、以 `akashic web-read url --file` 驗過才用，並用單引號括起；它拒絕含單引號、反引號、`$` 或空白的網址，所以驗過的值跳不出引號（2026-12-28 之前建的目錄記的是 `openalex:S…`，不必改）；`--name` 的值用單引號括起、值內的 `'` 換成 `'\''`
   - **已存在**——不論 `kind` 是 `未標性質`、`topic`、`document`，或 `rule` 但規則的 venue 不是 `<venue-key>`——
     **停下來問使用者**：說出它現在的 kind 與規則（`akashic library check <key>` 讀出完整規則）。**不代他分類、不改別人標好的性質、
     不改別人的規則**；也**不要為了讓第 6 步通過而 `set-kind` 成 `topic`**（topic 不檢查成員，那正是 #642 起因的狀態）。
     只有 `rule` 且規則的 venue 就是 `<venue-key>` 才繼續（現有成員不符規則的，`library check` 列出、先停下來回報，不代使用者移除）
   - **撞 store format 閘**（create 回「規則型與文件型的成員性質需要 store format ≥ 21」）→ **停下來回報**：store 的 format 由使用者確認
     所有 CLI／MCP／App 都升級後手動升。**不得改標 `topic` 解鎖**——那等於在升級之前把規則型保護換成沒有保護；第 6 步不做，報告寫明
6. **一次** `library add <venue-key>-catalog <citekey>...`，新建的與第 1 步跳過的既有作品都掛（#455；冪等：已是成員即 no-op——
   重跑安全，中斷後重跑會補上漏掉的 membership；任一 citekey 不存在即整批拒絕）。
   規則型 library 只收 venue 已歸戶到 `<venue-key>` 的 `periodical-article`：第 4 步沒歸戶的
   （歧義、未命中）這一步會列成「不符規則、未寫」——**那是對的**，照原樣進報告，不要繞過。
   第 5 步停下來的（library 已存在而不是這本刊的規則型目錄、或撞 format 閘），第 6 步不做
7. OpenAlex 給的 ISSN 若庫內缺：ISSN 寫入是 venue 身分斷言，不是順手動作——**停下來，照
   [`akashic-verify-venue`](../akashic-verify-venue/SKILL.md) Step 3 的 ISSN 那一條走**（為這一本刊單獨產一份含「報告第 4 項」的
   報告，閘見那一份的 Step 3；apply／reject 本管線第 4 步已做、不重做；本管線第 8 步的報告沒有第 4 項）。紀律只寫在那一份，這裡不複述（R3 曾在這裡抄七項、抄漏兩項——R3 verify）。
   這一步曾寫「先核對 print／electronic 角色」——那時角色只能記在報告裡；#587 起兩個寫入面都收得下角色，核對與寫法都在那一份，這裡仍不複述
8. **報告（逐筆可審的實體）**：讀到幾期、哪幾期沒讀到或狀態不是 `read`／與資料庫的差異清單／新增／conflict／twin-candidates／各排除類計數／
   不符目錄規則、未掛的（第 6 步，連原因）／缺摘要清單（階段 B 輸入）——每筆帶 citekey 或 DOI 與處置，不只總數

## 目錄建好之後：逐篇以全文核對

目錄頁回答「有哪些文章」，不回答「每個欄位的值對不對」：期刊網站自己也會印錯（*Psychometrika* 1936 年第 1 期把
Thurstone 印成「Thurstonb」，2026-12-28 看到）。標題、作者、單位、頁碼的值以文章本身為準（使用者 2026-12-28）。

- 庫內有 DOI 的，每一篇都交給 [akashic-fetch-fulltext](../akashic-fetch-fulltext/SKILL.md) 試著取回、存進 store。目錄頁上的權限標示只用來排先後，不用來決定要不要試：有的要點進文章頁才看得到。次數上限與停止規則照那一份。庫內沒有 DOI 的（目錄頁的 DOI 沒通過確認，或只有文章頁）目前沒有取全文的路（#782），列進報告。
- 取回之後以 [`akashic-verify-work`](../akashic-verify-work/SKILL.md) 核對欄位：拿**庫裡存的值**和全文比，不同時以全文為準：作者列照那一份更正；卷、期、頁碼、標題與日期目前記不下「出自哪份全文第幾頁」，列進報告，等 #745。全文有印的書目欄位（不含 DOI 與 PMID），庫裡的值都和它相同（不同的已經更正）才加上標籤 `checked:fulltext`（`akashic tag <citekey> --add checked:fulltext`）。
- 作者歸屬照 [`source-of-truth-over-consent`](../../rules/source-of-truth-over-consent.md) 的〈作者歸屬的兩種狀態〉。
- 拿不到全文的留著目錄頁的值、不加那個標籤，在報告裡寫「未以全文核對」與篇數。沒有 `checked:fulltext` 就是還沒核對，不必另外標。

## 驗收基準（Psychological Methods，2026-09-01 實測——單刊數字，換刊要重量；那時篇目取自 OpenAlex）

1545 新建／11 conflict／0 失敗批；1548 venue 邊歸戶（本刊零歧義）；83%（1295/1556）帶
摘要；攣生 197 對（未收攏的代價＝195 組近重複，#456）；真缺摘要 261 → 151（96% 集中
1996–1999）；electronic ISSN 補 1 個（核對後；「electronic」這個角色是 2026-09-01 那次跑的判定結果，store 裡沒有它——那時兩個寫入面記不下角色，#587；之後寫得進去，這一個號沒有回補）。

**效能事實（#455，2026-09-03 重量）**：先前逐筆走既有面＝每筆 2 個 process × O(n) 全庫 load ＋
O(n) index rebuild → 全批 **O(n²)**（2026-09-01 實測每筆 2 → 6 秒、1545 筆約 3 小時）。#455 的批次
面（一次 load、一次 rebuild）落地後，同一台機器、3,565 筆 entity 的 store 副本、合成 draft：
舊 binary（2026-09-01 build）50 筆 **158 秒**；新 binary（debug build）50 筆 **6 秒**、
1545 筆 **9 秒**（方法與原始輸出見 `changelog/2026-09-03-batch-create-entries.md`）。
大刊（數萬筆）現在可以全量跑；撞到的下一個牆是 venue 側 verdict 的 O(catalog) 增長（#499）。

## 誠實邊界

- **寫下的世界斷言要先量過**——排除計數、覆蓋率、conflict 數都是當場量的，不寫「應該是」；
  見 [`assertions-must-be-measured`](../../rules/assertions-must-be-measured.md)
- 期刊目錄只收本 skill 的篩選規則選中的作品，使用者同意也不加規則外的——目錄收什麼由規則
  決定、不由誰點頭決定；見 [`source-of-truth-over-consent`](../../rules/source-of-truth-over-consent.md)
- 一批做完、回報之前，把這一批量到的期刊網站行為（plugin 還沒有紀錄的、與 [site-access.md](references/site-access.md) 或本檔寫的不同的、本檔照字面做不到或做了會得到它沒料到的結果的一步）寫回 plugin，並在回報列出寫了什麼；見 [`site-knowledge-goes-back-into-the-plugin`](../../rules/site-knowledge-goes-back-into-the-plugin.md)（#822）
- 83/17 的摘要覆蓋、零歧義歸戶、攣生規模都是 Psychological Methods 的數字——**換一份刊
  要重量**，不當通則
- 本次量測中 OpenAlex 的書目欄位（頁碼等）與 Crossref 一致可追溯——**這些欄位**不構成
  獨立第二來源（一個私有下游 repo 2026-08-21 頁碼事件的教訓）；其他欄位的獨立性未量測，不宣稱
- 匯入的 authors 是 literal——歸戶是 `resolve-people`／`akashic-person-verify` 的後續，
  本 skill 不做身分判定（`identity-is-judged-not-matched`）
