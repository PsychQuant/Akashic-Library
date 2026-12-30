# 各出版商的已知行為與陷阱

每一條都是**某一天觀察到的站點行為**，不是永久事實——出版商會改版。表中日期是最後一次實測；超過幾個月沒再遇到的，用之前先看一眼頁面。

2026-11-10 之前各批的觀察都在使用者的機構網路下、以使用者自己的 Safari profile 進行；2026-11-10 與 2026-11-19 兩批在哪個 profile、哪個網路下，issue 沒有回報（見〈2026-11-10、2026-11-19 的實測〉；#781 第 4 輪 verify 第 26 列：這一句先前涵蓋了那兩批）。**權限因機構而異**：這裡寫「取得成功」只代表那個機構那一天有權限。

## #613 之後怎麼讀這張表

2026-10-01 起 `akashic fulltext fetch` **只導航，然後交接**（結束碼 7；SKILL.md〈最高原則：跟真人一樣〉）。2026-11-19 起（#781、#780）交接之後預設由 Claude 接手：分頁顯示 PDF 就 `safari-browser save-pdf`，頁面要先按才到得了 PDF 就按這篇自己的連結（每一下先 `akashic fulltext attempt` 記帳），交給使用者的只有 SKILL.md〈人機分工〉的封閉清單。所以：

- **拼網址的規則全部拿掉**（`akashic fulltext url-rule` 與它的三條規則：SAGE `?download=true`、Wiley `pdfdirect`、PsycNet `/fulltext/<id>.pdf`）。`fetch` 只跟頁面自己的連結走；那個連結通到 HTML 閱讀器時，閱讀器上這篇自己的下載鈕由 Claude 照 SKILL.md〈一層層按〉按。
- 下表「觀察」欄裡 2026-09-23／09-28 的「成功」，多數是**頁內 fetch** 量到的——那條路已經不用了，經導航取這些站**大多沒有量過**。遇到了，把新的觀察（日期、做了什麼、看到什麼）補進該列。
- 「做法」欄寫的是 `fetch` 會怎麼處理（結束碼）與交接之後怎麼走，不是可以另外照做的取檔步驟。**2026-11-19 之前寫下的各列裡「請使用者按下載」「請使用者存」是當時的分工**；現在照 SKILL.md〈結束碼 7 之後〉與〈一層層按〉由 Claude 做，表裡的站點行為（哪個連結通到哪裡）仍然有效。
- **PDF 放在另一個主機**（儲存或 CDN 主機：ScienceDirect 的 `pdf.sciencedirectassets.com`、OUP 的 `watermark.silverchair.com` 之類）是正常結果，不是「網站懷疑自動化」：新主機顯示 PDF → 結束碼 7 `pdf-shown`（先判 PDF，不看分頁標題——PDF 分頁的標題常是文章標題）；那裡是 HTML 頁 → 等它載完，沒有命中封閉清單 → 結束碼 7 `left-site`；分頁讀不到（Safari 的 PDF 檢視器可能不跑頁面 JS）→ 結束碼 7 `unverifiable`，不看標題與網址的字樣（#613 R3；b34 起文章站上同一套），但讀不到的分頁停在登入主機上 → 結束碼 6；是登入／驗證／封鎖頁 → 結束碼 6（使用者 2026-10-02）。每站上限仍以**文章頁的主機**計。

## 規則表

| 站 | 已知行為 | `fetch` 的處置／交給人之後 | 觀察 |
|---|---|---|---|
| Taylor & Francis（tandfonline.com）| 跳轉中繼頁先回 `readyState=complete`，文章頁還沒載入，此時找不到 PDF 連結 | `fetch` 等 PDF 連結出現（45 秒）；頁面的 `/doi/pdf/<doi>` 連結 | 2026-09-23，6 篇成功（頁內 fetch；導航未量）。2026-11-20 補：導航之後量到一篇 `pdf-shown`，見〈2026-11-20 的實測〉（「導航未量」是 2026-09-23 的狀態，留著不刪）。2026-12-02 補：一篇結束碼 3（落在 `/doi/abs/`，沒有 PDF 連結），見〈2026-12-02 的實測〉。2026-12-06 補：導航之後一篇 `pdf-shown`，見〈2026-12-06 的實測〉|
| SAGE（journals.sagepub.com）| `citation_pdf_url` 指向 `/doi/reader/`（HTML 線上閱讀器）| 導航後分頁是 HTML → 結束碼 7 `html-page`：閱讀器上這篇自己的下載鈕由 Claude 按（見下方〈2026-11-10、2026-11-19 的實測〉SAGE 兩列） | 2026-09-23，3 篇成功（當時以拼出來的 `?download=true` 頁內 fetch；#613 起不拼）。2026-12-02 補：一篇結束碼 7 `html-page`、沒有取得，見〈2026-12-02 的實測〉。2026-12-06 補：兩篇是結束碼 1 `points off-site`，經閱讀頁的「Download PDF」取得，按了之後兩篇不一樣，見〈2026-12-06 的實測〉|
| SAGE | 頁面 60 秒內 `readyState` 未到 `complete` | `interactive` 即可繼續 | 2026-09-23，1 篇 |
| Wiley（onlinelibrary.wiley.com）| 頁面的 `/doi/pdf/<doi>` 通到 HTML 檢視器 | 導航後分頁是 HTML → 結束碼 7 `html-page`：`snapshot -i` 讀得到這篇自己的下載鈕就由 Claude 按；epdf 閱讀器讀不到任何下載鈕（見下方實測 Wiley 一列）→「取不到」（2026-11-20 補：這一格的「epdf 閱讀器讀不到」也只是 2026-11-10 那一篇；到了 epdf 閱讀器照樣先讀，讀不到這篇自己的下載鈕才是「取不到」，見觀察欄） | 2026-09-23，2 篇成功（當時以拼出來的 `pdfdirect` 頁內 fetch；#613 起不拼）。**「epdf 閱讀器讀不到任何下載鈕」是 2026-11-10 那一篇量到的；2026-11-20 在學會子網域上的另一篇讀得到、也按成了**，見〈2026-11-20 的實測〉。所以到了 epdf 閱讀器先照 SKILL 讀那一頁，讀不到才是「取不到」|
| APA PsycNet（psycnet.apa.org）| 有權限時 DOI 跳到 `/fulltext/<id>.html`；有時停在 `doiLanding?doi=…`、只有 `/record/<id>` 連結 | 頁面沒有 `fetch` 認得的 PDF 連結時 → 結束碼 3。**不拼** `/fulltext/<id>.pdf`；Claude 照〈一層層按〉在頁面上找這篇自己的 PDF 連結 | 2026-09-23，3 篇成功（拼網址＋頁內 fetch）|
| APA PsycNet 無權限 | 書目頁只有 Login／Get Access；`/fulltext/<id>.pdf` 回 HTTP 200、約 8,028 bytes、內容「Loading…」 | 「沒有權限」，不是起疑：「取不到（無權限）」，或改走下方〈EBSCO APA PsycInfo〉 | 2026-09-23，6 篇；2026-09-28，1 篇（Luce & Edwards, 1958）；2026-10-07，1 篇（Marsh et al., 2013；手動開書目頁只有 Get Access。同一篇用 #613 之前的舊 shell 腳本跑，在 `doiLanding` 停於結束碼 6 `cloudflare-challenge`，但訊號網址是 sciencedirect.com 的 `__cf_chl_rt_tk`、不是 psycnet——舊腳本讀到哪一頁未查證）|
| Annual Reviews（annualreviews.org）| 「download PDF」是 `href="#"` 的按鈕，外層是 POST 表單 `form.ft-download-content__form--pdf`；第一個 `.pdf` 連結是**補充資料** | 結束碼 7 `button`：Claude 按那個下載按鈕（只按，不代填、不另外送表單；按之前先確認不是補充資料的連結）；`take` 的驗證會擋下補充資料。**2026-11-19 起的分工，按這個按鈕之後的行為沒有實測過** | 2026-09-23，1 篇（當時以表單頁內送出）|
| Oxford Academic（academic.oup.com）| 頁內 fetch PDF 回 403「Just a moment…」（Cloudflare）| Cloudflare「Just a moment」→ 結束碼 8 **等人驗證**（使用者 2026-09-28 裁決；挑戰頁以 403 回應也一樣）；頁面同時有封鎖句時整批暫停（結束碼 6）。2026-09-23 當時是改找 PMC 作者稿繼續——那是在被懷疑之後換路，2026-09-24 起不再這樣做 | 2026-09-23，1 篇。2026-12-05 補：導航之後一篇 `html-page`（沒有權限，分頁仍在摘要頁）、一篇 `pdf-shown`，見〈2026-12-05 的實測〉。2026-12-06 補：導航之後三篇 `pdf-shown`（PDF 在 `watermark02.silverchair.com`），見〈2026-12-06 的實測〉 |
| PubMed Central（pmc.ncbi.nlm.nih.gov）| 頁內 fetch PDF 回約 1.8 KB 的防爬蟲驗證頁（「preparing to download」、proof of work） | 那個驗證頁是**整批暫停**（使用者 2026-10-01：下載前驗證頁不當成等人驗證）。#613 拿掉了 `--prime`：它只是為了讓之後的頁內 fetch 過得去，導航本來就像讀者點連結 | 2026-09-23，1 篇成功（`--prime`＋頁內 fetch）|
| Springer（link.springer.com）| 頁面自己的 PDF 連結是 `/content/pdf/<doi>.pdf`；curl 取同一個網址回 HTML | `fetch` 照頁面的連結導航；導航後顯示 PDF → 結束碼 7 `pdf-shown` | 2026-09-28，1 篇成功（頁內 fetch；導航未量；bronze OA）。之後補：導航之後的 `pdf-shown` 見下方各批——〈2026-11-02 一批〉一篇（Eur Spine J）、〈2026-11-20 的實測〉一篇書章、〈2026-11-21 的實測〉三篇期刊文章（入口是使用者確認的 `/article/<DOI>`）。「導航未量」是 2026-09-28 的狀態，留著不刪。2026-12-06 補：三篇期刊文章與一本書 `pdf-shown`，見〈2026-12-06 的實測〉 |
| ScienceDirect（sciencedirect.com）| 「View PDF」連結有兩種形狀（`/science/article/pii/<PII>/pdf?md5=…&pid=…` 與 `/pdfft?md5=…&pid=…`），頁面上還有推薦文章的 `pdfft` 連結；由 DOI 猜 PII 不可靠。點 View PDF 先到「**Preparing your download**」中介頁（`cra_js_challenge`），再跳到 `pdf.sciencedirectassets.com` 的 S3 簽章網址（`X-Amz-Expires=300`）；對已顯示的 PDF 再發一次請求會觸發 CAPTCHA | 中介頁 → 結束碼 6 **整批暫停**（使用者 2026-10-01）；文章站上的 CAPTCHA 頁（「Are you a robot?」）→ 結束碼 8（導航之後的驗證另印 `--resume-stage followed`；驗證完分頁到 `pdf.sciencedirectassets.com` 也接得住）。導航之後分頁跑到 `pdf.sciencedirectassets.com`（別的主機）：顯示 PDF → 結束碼 7 `pdf-shown`（使用者 2026-10-02；先前是 6）；**那個主機上出現 CAPTCHA 字樣**（2026-09-28 的第二次 CAPTCHA 就是那樣）→ 結束碼 6，因為它既不是文章站、也不在已知驗證服務清單裡（使用者 2026-10-02）。**這一站目前沒有自動走得完的路**（2026-12-06 補：那一天兩篇走完了，`pdf-shown` 之後 `save-pdf` 取得，見觀察欄；這句是在那之前寫的，留著不刪）；PDF 的網路快取也不留（safari-browser#210 比對 4/4 不在快取裡）| 2026-09-28，3 篇成功（導航到簽章網址後頁內 fetch）；同晚 2 次 CAPTCHA，見 #613。2026-12-06 補：兩篇導航之後 `pdf-shown`、`save-pdf` 取得，沒有出現人類驗證，也沒有出現「Preparing your download」，見〈2026-12-06 的實測〉 |
| Optica（opg.optica.org）| 導航之前先以 curl 打了 DOI 頁與 `viewmedia.cfm`（第二次回「Please wait...」），隨後 Safari 導航即被導到 `/captcha/` | CAPTCHA → 結束碼 8。**不要在 Safari 之外先碰這個站**（最高原則規則 1） | 2026-09-28，1 篇 |
| OSF／PsyArXiv、機構典藏（UvA）| — | 2026-09-23 以一般 HTTP 下載成功；**這條路自 #634 起不是本 skill 的取得方式**（一律經 Safari），經 `fetch` 取這幾站沒有量過——遇到照結束碼處理，新量到的寫在這一列 | 2026-09-23，4 篇成功（一般 HTTP 下載）|
| Internet Archive（archive.org 的 item 頁 `/details/<item>`）| DOWNLOAD OPTIONS 同時列出影像版 PDF 與帶文字層的 `_text.pdf`，影像版在前；頁面沒有 `citation_pdf_url` | `fetch`（契約版本 14 起）只看 DOWNLOAD OPTIONS 區（`section.item-download-options`，2026-12-18 量）裡這個 item 的 `/download/<item>/` 底下的連結，先選 `_text.pdf`、再選 `.pdf`，都沒有就以結束碼 3 結束（沒有量過）；導航之後轉到 `dn<數字>.ca.archive.org` 顯示 PDF → 結束碼 7 `pdf-shown`，`save-pdf` 取得。入口與不取的檔見 SKILL〈Internet Archive 的 item 頁〉 | 2026-12-17，1 本成功，見〈2026-12-17 的實測〉 |

## EBSCO APA PsycInfo（PsycNet 沒有權限時的替代管道）

2026-09-28 的觀察（使用者：「那邊必須要用 safari-browser 取，這是重點」）：PsycNet 對某篇只給 Login／Get Access 時，使用者的機構 EBSCO 入口可能有 APA PsycInfo 的全文。整條路都在**使用者自己的 Safari**、以使用者自己的登入進行；取件網址是加密、短效、綁瀏覽器 session 的，**不能**拿到任何 HTTP 客戶端去取。

**前提（使用者動作）**：使用者自己在 Safari 開好機構的 EBSCO 入口並登入。臺大的入口是 `https://research.ebsco.com/c/rw5enf/search`（`rw5enf` 是臺大的 EBSCO 客戶路徑，資料庫 `db=psyh`＝APA PsycInfo）。**不代替使用者登入。**

**導航的部分**（每一步都是讀者會做的；照 web-access.md 鎖分頁，一次一篇、請求之間跑節奏工具）：

1. **搜尋**：同一個分頁導到 `…/c/rw5enf/search/results?q=%22<完整標題>%22`（標題加引號的精確檢索；標題先照 web-access.md〈插值前先驗形狀〉處理，放進網址前百分比編碼）。2026-09-28 的例子 2 筆結果、第 1 筆即本篇。
2. **詳細頁**：點結果標題 → `…/search/details/<recordId>?db=psyh…`。有全文權限時，頁面有「前往全功能閱讀檢視」連到 `…/viewer/pdf/<recordId>`。結果列表的「存取選項」按鈕在該例展不開，不要依賴它。
3. **閱讀器**：導到 `…/viewer/pdf/<recordId>`。PDF 由閱讀器自己的 JS 載入並繪製，頁面上沒有直接的檔案連結。

**然後**：閱讀器自己的下載鈕是這一篇自己的元件，但這個閱讀器不經 `fetch` 到達，不在 SKILL.md〈一層層按〉封閉的五種入口裡（那五種都是 `fetch` 的結果；沒有 `fetch` 印的位置與主機，就沒有分頁可鎖、沒有 `--site` 可記帳）。所以這一篇列入最後交給使用者的清單、註明不在 (a)–(d) 裡，由使用者自己按閱讀器的下載鈕存檔；要把 EBSCO 閱讀器加成〈一層層按〉的一種入口，需要使用者裁決（#781 verify 第 1 輪第 14 列）。存下的檔交給 `akashic fulltext take`（與 SKILL.md 第 4 步同一條）。

**2026-09-28 的步驟 4–5 不再照做**：當時在閱讀器分頁內頁內 fetch 同源的 `api/researcher-edge-aggregator/v1/records/<id>/fulltext/pdf?…` 取得 JSON 裡的取件網址，再把分頁導到 `content.ebscohost.com/cds/retrieve?content=…`、在那個分頁頁內 fetch `location.href`。前者是頁內以 JS 發請求（最高原則規則 1）；後者**就算改成單純導航**，也是對閱讀器已經載入過的同一份檔再發一次請求（規則 2——ScienceDirect 的第二次 CAPTCHA 就是這個形狀）。所以這一段**沒有只用導航的寫法**：那個取件網址不由 Claude 去取；閱讀器之後只走閱讀器自己的下載鈕。

當時的其他觀察（保留作紀錄）：取回的是 16 頁、對應期刊頁碼 222–237，首頁有期刊名、卷期、標題、作者，另印「This document is copyrighted by the American Psychological Association」；全程沒有 CAPTCHA、驗證頁或起疑字樣；在 research.ebsco.com 頁內直接 fetch `content.ebscohost.com` 是 CORS 失敗。網址跨三個網域（research.ebsco.com → content.ebscohost.com），`--url` 子字串鎖會失配。權限依機構而異：「成功」只代表臺大 EBSCO 訂閱在 2026-09-28 涵蓋這篇。

### 2026-10-07 的觀察（含一次違規）

這一次是**用過期的 skill 版本**做的：本機 plugin 快取的內容停在 #613 修正輪之前，但它的版本號與 marketplace 上的同為 0.13.2——#613 的 skill 修改之後殼版本沒有再升，`claude plugin update` 回報「已是最新」，快取不會換（akashic-mcp 0.13.3 那一次修正；之後每一次 skill 的改動都要再升版才送得到使用者那裡，0.13.3 之後的 skill 改動跟著 0.13.4 起的版號出貨——`akashic-guards plugin-shell-version` 守著這件事）；本機 repo 也落後 origin 229 個 commit。agent 照舊版「頁內取檔」的寫法走，違反了當時上面三步之後「交給人」的規定（現在是「只走閱讀器自己的下載鈕」）。記下來是為了兩件事：留下量到的站點行為，以及讓這個失敗形狀被看見——**舊版 skill 沒有第 0 步的契約版本檢查，所以察覺不到自己過期**。

- **入口**：在機構網路下開 `…/c/rw5enf/search`，頁首直接顯示機構名，沒有出現登入頁（這一天、這個網路下的觀察；其他網路照上面的前提由使用者登入）。
- **搜尋**：`…/search/results?q=DO%20<DOI>`（`DO` 是 EBSCO 的 DOI 欄位）回 1 筆，即本篇；結果頁網址自己補上 `db=psyh`。在搜尋框 `fill`／`type` 之後按 Enter 或點檢索鈕都沒有送出（頁面掛著 Cookie 同意橫幅，未代按）。
- **詳細頁**：直接把分頁導到 `…/search/details/<id>` 回「頁面無法使用，發生錯誤」——詳細頁要從結果列表點進去（與上面第 2 步一致）。
- **「存取選項」**：這一次是**對按鈕派送合成的 pointer 事件**才展開（`click` 沒反應），選單有三項：`PDF`（`…/viewer/pdf/<recordId>`）、`線上全文`（HTML）、機構的 link resolver。**派送合成事件就是「往出版商頁面另外送 JS」（最高原則規則 5），不要照做**；展不開就照上面第 2 步走詳細頁。
- **違規的取檔**：在閱讀器分頁頁內 fetch `api/researcher-edge-aggregator/…/fulltext/pdf?…&intent=view…`（帶 credentials）取得 JSON 的取件網址，再在**同一個 research.ebsco.com 分頁**頁內 fetch `content.ebscohost.com/cds/retrieve?content=…`：**帶** `credentials:"include"` 那次沒有任何結果（沒接 `catch`，錯誤未記錄）；**不帶**的那次回 `200 application/pdf`、500,609 bytes。這與上面 2026-09-28「在 research.ebsco.com 頁內直接 fetch `content.ebscohost.com` 是 CORS 失敗」不同——兩次差在有沒有帶 credentials，但 09-28 那次帶了什麼沒有記錄，所以不能說哪一個是通則。**兩種都是被禁止的做法，記下來只為了不讓下一個人再去試。**
- 取回的檔：21 頁、對應期刊頁碼 108–128，`verify` 結果標題完全相符、首頁印的 DOI 相符、正式版。全程沒有 CAPTCHA、驗證頁或起疑字樣——**沒被擋不代表做法可以**（2026-09-28 ScienceDirect 的兩次 CAPTCHA 也是在同樣形狀的請求之後才出現）。

**這個管道沒有接進 `akashic fulltext fetch`**：`fetch` 從 `https://doi.org/<DOI>` 出發，走不到 EBSCO 的搜尋。上面三步是照 web-access.md 手動導航；到閱讀器之後照上面〈然後〉那一段。

## `fetch` 已內建、不必每次想起的陷阱

- **同一網址兩個分頁**：使用者已開著同一頁時，以網址鎖定會比對到兩個分頁，safari-browser 依設計 fail-closed。`fetch` 以它自己這次執行的記號鎖定（`--profile`＋`--url-endswith`，記號每次不同，不會對到使用者開著的同一頁）；記號不在時以開頭選定的視窗的 id（`--window-id`）與分頁位置鎖，每一步前核對；別的視窗（包括別的 profile 的）開著不影響（#772；#768 當時是有別的 profile 的視窗開著就停）。
- **推薦文章的 PDF 連結**：頁面上可能有別篇的 PDF 連結（ScienceDirect 的推薦文章）。`fetch` 取的是頁面上第一個符合的連結；拿到別篇時 `take` 的驗證（首頁標題、DOI）會擋下，結束碼 5。
- **zsh 保留變數**：`UID` 在 zsh 是唯讀的使用者 ID，賦值會變成「切換使用者」而被拒。這是舊 shell 腳本踩過的；#629 起 `fetch` 是 Swift，不再有這個問題（條目保留當作紀錄：新寫的 shell 片段仍要避開這個名字）。
- **`%PDF` 不等於這篇**：補充資料、作者稿都通過檔頭檢查；`akashic fulltext take`（與 `verify`）比對頁數與首頁標題（門檻與校準資料寫在 akashic repo 內 `FulltextVerify.swift` 的型別註解，plugin 安裝處讀不到）。
- **`pdfinfo` 的 Title 不可靠**：ScienceDirect 版本的 Title 是 `doi:…` 字串，不是論文標題；標題驗證看首頁文字（`take` 就是這樣做的）。

## 2026-11-02 一批（21 篇，pdf-cache 改接之後）

導航仍走 `fetch`；`pdf-shown` 之後用 `pdf-cache get --url` 取快取（#766）。**這是當時的工具**：`pdf-cache` 現在不認 WebKitCache Version 18，SKILL 改用 `save-pdf`（#780），不要照這一段做（#781 第 2 輪 verify 第 23 列）。都在使用者的機構網路、default profile 下。

| 站 | 結果 | 處置 | 觀察 |
|---|---|---|---|
| Oxford Academic（JAC，`watermark02.silverchair.com`）| `pdf-shown`，快取取得；首頁有印 DOI、無 XMP DOI，增刊頁碼 `iii11-iii24` 比不了 → `take` 結束碼 5 | Claude 讀首頁確認 | 1 篇成功 |
| Oxford Academic（CID）| 文章頁找不到 PDF 連結（結束碼 3）；同一批另一次交接時分頁位置對到使用者自己的分頁 | 列入「需要人」 | 1 篇未取得 |
| Deutsches Ärzteblatt | 轉到 `di.aerzteblatt.de` → `left-site` | 使用者存檔 | 1 篇成功 |
| SAGE | `pdf-shown`，網址在 `/history/<uuid>/<doi>.<n>.pdf`，快取取得，`take` 結束碼 0（正式版）| 自動 | 2 篇成功 |
| SAGE | 頁面的 `citation_pdf_url` 指向別的站（引用的德國指引 `awmf.org`）→ 結束碼 1 `points off-site`；文章頁的 `PDF/EPUB` 連結到 `/doi/epub/<doi>` 閱讀頁，閱讀頁的 `Download PDF`（`#favourite-download`）直接下載 | 使用者授權後代按，下載資料夾取檔 | 1 篇成功 |
| SAGE | 文章頁找不到 PDF 連結（結束碼 3）| 列入「需要人」 | 1 篇未取得 |
| Nature（Sci Rep）| `pdf-shown`（`/articles/<id>.pdf`），快取取得，結束碼 0 | 自動 | 1 篇成功 |
| MDPI | 導航到 `/pdf` 之後分頁不變（`tab-unchanged`），Safari 直接下載 `<journal>-<vol>-<id>-v<n>.pdf` 到下載資料夾；article number 比不了頁碼 → 結束碼 5 | 下載資料夾取檔；Claude 讀首頁確認 | 2 篇成功 |
| Wolters Kluwer（Neurosurgery）| DOI 轉到 `www.ovid.com/jnls/neurosurgery/fulltext/...`，找不到 PDF 連結（結束碼 3）| 列入「需要人」 | 1 篇未取得 |
| Wiley | `/doi/pdf/<doi>` 是 HTML 閱讀器（`html-page`）；`snapshot -i` 讀不到任何下載鈕（閱讀器多半在框架裡）| 列入「需要人」 | 1 篇未取得（2026-11-20 另一篇讀得到，見〈2026-11-20 的實測〉）|
| AME（jss.amegroups.org）| `/article/view/<id>/pdf` 是 HTML（`html-page`）；`#pdfDownloadLink`「Download」按下去跳出 Safari 的「要允許在『jss.amegroups.org』上下載嗎？」；`dialog dismiss` 回「無法在預算內檢查所有視窗」| 權限對話框交給使用者親手按 | 1 篇待使用者 |
| J-STAGE | `pdf-shown`（`/_pdf`），快取取得；首頁沒有 DOI 與卷期，第 2 頁起的頁首有 → 結束碼 5 | Claude 確認（頁首）| 1 篇成功 |
| AJNR | `pdf-shown`（`.full.pdf`），快取取得，結束碼 0 | 自動 | 1 篇成功 |
| Springer（Eur Spine J）| `pdf-shown`（`/content/pdf/<doi>.pdf`），快取取得，結束碼 0 | 自動 | 1 篇成功 |
| ScienceDirect | 第一篇落地就是 CAPTCHA（結束碼 8）；使用者驗證後在同一分頁接續，但視窗編號已變，`--resume-tab` 找不到分頁（結束碼 1，已記一次嘗試）。另一篇導航到 `pdf.sciencedirectassets.com` 的 `main.pdf?X-Amz-...` → `pdf-shown`，但 `pdf-cache get` 回 `No cached PDF matches`（不進快取）。在那個分頁以 `fetch(location.href,{cache:'only-if-cached',mode:'same-origin'})` 只讀探測（使用者同意後一次）回 `status=200 bytes=1220093 head=%PDF-`——WebKit 持有位元組，見 safari-browser#338 | 使用者存檔（1 篇）；其餘等 #338 | 1 篇成功、3 篇待 #338 |

## 2026-11-10、2026-11-19 的實測（#780、#781：一層層按與 `save-pdf`）

兩批在哪個 Safari profile、哪個網路下，issue 都沒有回報（#781 第 2 輪 verify 第 17 列：先前這裡寫兩批都在使用者自己的 profile 下）。2026-11-19 那一批 SAGE 的兩下是 Claude 按的，**沒有記進每站每天的帳本**（#780 的 2026-11-19 留言：當天的帳本沒有 `journals.sagepub.com` 的紀錄；當時還沒有 `akashic fulltext attempt`）。2026-11-10 那一批是誰按的，#780 正文沒有寫；當時同樣還沒有 `attempt`，所以那幾下也不可能記進帳本——這是推論，issue 沒有回報（#781 verify 第 1 輪第 18 列：先前這一段寫了兩批都在機構網路、2026-11-10 由 Claude 按，issue 都沒有回報）。環境：safari-browser v2.9.0；2026-11-19 是 macOS 27.3、`akashic fulltext contract` 印 10。**2026-11-20 另有一次在真的 Safari 上的量測**（按了之後分頁開在哪裡、對話框與儲存面板讀起來是什麼），用的是本機的測試頁、沒有連任何出版商網站，所以下表沒有新的一列；結果在 [safari-measurements.md](safari-measurements.md)，SKILL.md 第 3 步的規則以它為依據。

| 站 | `fetch` 的結果 | 之後做了什麼、看到什麼 | 觀察 |
|---|---|---|---|
| Ovid／LWW（`ovid.com/jnls/<刊>/fulltext/…`）| 結束碼 3 | 頁面有「View full text」與「Download PDF」；「Download PDF」是這篇自己的連結，後面才接推薦文章。按下去，同一個分頁導到 `/pdf/…`，`save-pdf` 取得 | 2026-11-10，2 篇成功 |
| Ovid／LWW，沒有權限 | 沒有回報 | 分頁在 `/abstract/`（#780 沒有寫那是 `fetch` 落的還是按了之後到的；#781 第 4 輪 verify 第 26 列），頁面只有「Check Access」「Log in for access」：沒有權限 | 2026-11-10，1 篇未取得 |
| SAGE（journals.sagepub.com）| 結束碼 1 `points off-site`：`citation_pdf_url` 指到 Google Scholar | 文章頁的「PDF/EPUB」連到 `/doi/epub/…` 閱讀頁，閱讀頁上再按 `#favourite-download`（#780 正文的寫法；href 與 aria-label 是 2026-11-19 那一次讀到的，見下一列）。沒有產生下載檔，最後由使用者自己存 | 2026-11-10，1 篇 |
| SAGE，同一條路 | 結束碼 1 `points off-site` | 同上兩下：文章頁的「PDF/EPUB」連結（href `/doi/reader/<DOI>`），閱讀頁上的 `a#favourite-download`（aria-label「Download PDF」，href 的路徑是 `/doi/pdf/<DOI>`）。第二下之後 `click` 結束碼 0、分頁網址不變、之後 18 秒下載資料夾沒有新檔：**Safari 掛著的是「儲存為」面板**（PsychQuant/safari-browser#358），不是下載權限提示；使用者按「儲存」之後檔案才寫入，`take` 結束碼 0（標題、PDF metadata 的 DOI、頁數都相符）。所以這一站目前每一篇最後都要使用者按一次「儲存」（SKILL.md〈人機分工〉的 (c)）。（2026-11-20 補：同一站的另一篇，同樣兩下之後沒有出現面板、檔案直接寫入，見〈2026-11-20 的實測〉。所以「每一篇都要按一次」是從 2026-11-19 這一篇推出來的，2026-11-20 的那一篇不是這樣。使用者說 2026-11-20 那天下載位置設成固定資料夾，2026-11-19 的設定沒有記錄：面板出不出現是不是由這個設定決定，兩天各一篇、沒有同一天改設定前後的對照，沒有量過。這段補註原本寫「只在會跳儲存面板的設定下成立」，說成了一條設定規則，#822 verify 第 1 輪第 6 列收窄。）當時沒有讀 `documents --json` 的 `blocking_dialog`；2026-11-20 在本機測試頁上量到儲存面板開著時它是 `unknown`（[safari-measurements.md](safari-measurements.md) 的 M6），照現在的 SKILL，按了之後讀到 `unknown` 就當場停下請使用者看（落點表第 5 種）——這一站會不會每一篇都這樣停一次，是從 M6 推出來的，沒有在這一站量過。2026-11-10 那一次沒有下載檔可能是同一個面板在等——這是推測，沒有查證 | 2026-11-19，1 篇成功 |
| AME（jss.amegroups）| `.com` 轉到 `.org`，結束碼 7 `left-site` | 文章頁 Article Options 的「PDF」連結（`a.pdf` → `/article/view/<id>/pdf`）開成新分頁（開在視窗的哪個位置當時沒有記）；新分頁裡的 `#pdfDownloadLink`「Download」按下去跳出 Safari 的下載權限提示，那一步由使用者按（這個提示在 `documents --json` 裡是什麼樣子沒有量過：2026-11-20 的量測裡它沒有出現） | 2026-11-10，1 篇 |
| Wiley epdf 閱讀器 | — | `snapshot -i` 讀不到任何下載鈕，由使用者自己存 | 2026-11-10（2026-11-20 另一篇讀得到，見〈2026-11-20 的實測〉）|
| Project Euclid | 結束碼 7 `pdf-shown`（PDF 在文章站本身）| `save-pdf` 以 `--url` 鎖 `fetch` 交接出來的分頁，取得（當時的鎖法；現在照 SKILL 第 3 步〈`fetch` 之後的鎖分頁〉，不用 `--url`） | 2026-11-19，2 篇成功 |
| Oxford Academic | 結束碼 7 `pdf-shown`（PDF 在 `watermark02.silverchair.com`）| `save-pdf` 取得，27 頁 | 2026-11-19，1 篇成功 |
| ScienceDirect | 結束碼 7 `pdf-shown`（PDF 在 `pdf.sciencedirectassets.com`）| `save-pdf` 取得，29 頁；中途兩次人工驗證（#819，處置待使用者裁決） | 2026-11-19，1 篇成功 |

`pdf-cache`：2026-11-10 與 2026-11-19 各試一次，都以同一個錯誤停下——Safari 的網路快取是 WebKitCache Version 18，`safari-browser pdf-cache`（v2.9.0）只認 Version 17（PsychQuant/safari-browser#375）。上表的 `pdf-shown` 都是 `save-pdf` 取得的。2026-11-19 的四篇 `pdf-shown` 是 1970 到 1997 年的文章，首頁都沒有印 DOI，`take` 都回結束碼 5，由 Claude 讀首頁確認後存入（SKILL.md 第 6 步）；當時 acquisition 記成 `browser-cache`，SAGE 那一篇記成 `browser-download`——`browser-save-pdf` 這個值是之後才定的。

## 2026-11-20 的實測（#822：合併後的流程第一次用在真的出版商網站）

一批九篇，使用者自己的 Safari profile、固定一個視窗（`fetch` 以 `--window-id` 鎖定）；網路路徑沒有記錄（這一句先前寫「機構網路」，#822 的紀錄裡沒有這個說法，#822 verify 第 1 輪第 4 列）；plugin 0.13.17、`akashic fulltext contract` 印 13、safari-browser v2.9.0。Safari 的檔案下載位置是固定的「下載項目」資料夾——這是使用者當場的說明，沒有從命令列讀到（讀出這個設定見 PsychQuant/safari-browser#388）。機器當時負載很高（load average 60–100）。**每一列都只有表裡寫的篇數**；「成功」「沒有權限」只代表那個網路、那一天、那個入口。

| 站 | `fetch` 的結果 | 之後做了什麼、看到什麼 | 觀察 |
|---|---|---|---|
| SAGE（`journals.sagepub.com`，APM 2014）| 結束碼 1 `points off-site`：`citation_pdf_url` 指到 `scholar.google.com` | 兩下，各記一次嘗試：文章頁的「PDF/EPUB」（分頁到 `/doi/epub/…` 閱讀頁），閱讀頁的「Download PDF」（href `/doi/pdf/<DOI>?download=true`）。第二下之後分頁網址不變，檔案在約 15 秒內直接出現在下載資料夾，**沒有儲存面板，使用者沒有按任何東西**；`take` 結束碼 0，17 頁。與 2026-11-19 那一篇（等使用者按「儲存」）的差別，使用者的說明是下載位置改成了固定資料夾；11-19 當天的設定沒有記錄，所以這不是同一天改設定前後各量一次的對照 | 1 篇成功 |
| SAGE（同一站，EPM 2014）| 結束碼 7 `html-page`：頁面自己的 `/doi/pdf/<DOI>` 通到 HTML 頁 | 那一頁寫「Restricted access」「Get full access to this article」「Purchase access」：沒有權限、頁面提供購買（落點表第 7 種的 (d)）。沒有按 | 1 篇，留給使用者決定 |
| Wiley 的學會子網域（`bpspsychub.onlinelibrary.wiley.com`，BJMSP 2014）| 結束碼 1 `points off-site`：頁面給的 PDF 連結在 `onlinelibrary.wiley.com`（母站，與文章頁不同主機；同一個樣子見 #726）| 兩下，各記一次嘗試：文章頁上同主機的 PDF 連結（分頁到 `/doi/epdf/…` 閱讀器），**閱讀器上這篇自己的「Download PDF」`snapshot -i` 讀得到**（href `/doi/pdfdirect/<DOI>?download=true`）。第二下之後檔案直接出現在下載資料夾，沒有儲存面板；21 頁。當時 `take` 沒有帶 `--pages`，結束碼 5、讀首頁確認後存入；事後帶上條目的頁碼重跑是結束碼 0 | 1 篇成功 |
| Cambridge Core（`www.cambridge.org`；Psychometrika 2016、1989、1983，DOI 仍是 `10.1007/…`）| 三篇都是結束碼 7 `tab-unchanged`：落地在 `/core/journals/psychometrika/article/abs/…`，頁面的 PDF 連結在 `/core/services/aop-cambridge-core/content/view/…/….pdf`，導航之後分頁沒有離開摘要頁 | 15 秒內下載資料夾沒有新檔；等一次之後落點仍然沒變；`save-pdf` 探測回「text/html, not a PDF」；`bot-signals` 沒有命中。頁面上是「Get access」「Access through your institution」「Log in to your personal account」與「Add article to cart」：沒有權限、頁面提供購買（「沒有權限」是 #822 的紀錄對這些選項的讀法，量到的是頁面上的這些選項；2026-11-22 補，#831 第 3 列）。沒有按。這裡的 `tab-unchanged` 不是「連結直接開始下載」，是沒有權限時被送回摘要頁——這是從頁面上的字推出來的，沒有看到轉址本身 | 3 篇，留給使用者決定。**這三篇隔天從 SpringerLink 的文章頁取得**，見〈2026-11-21 的實測〉：這一列量到的是那一天經 `doi.org` 落到的 Cambridge Core 頁面上是取得權限與購買的選項、導航到頁面的 PDF 連結之後沒有取得 PDF，不是這三篇拿不到（這一句先前寫那一頁「寫沒有權限」，#822 verify 第 2 輪）。與隔天是不是同一條路徑：沒有記錄；同一天也沒有再從 `doi.org` 進一次 |
| Taylor & Francis（`www.tandfonline.com`，JASA 2001）| 結束碼 7 `pdf-shown`：分頁在 `/doi/pdf/<DOI>` 直接顯示 PDF | `save-pdf` 取得 11 頁（出版商封面頁加正文 10 頁）。當天 `take` 沒有帶 `--pages`，結束碼 5（PDF metadata 沒有 DOI，首頁印的 DOI 相符），讀首頁確認後存入；事後帶上條目的頁碼（10 頁）離線重跑，頁數仍判相符、結束碼 0。這一格先前只寫了重跑的結果（#822 verify 第 1 輪第 10 列）| 1 篇成功 |
| Oxford Academic（`academic.oup.com`，Biometrika 1967）| 結束碼 7 `pdf-shown`：PDF 顯示在 `watermark02.silverchair.com`，交接時記號還在 | `save-pdf` 取得 7 頁。首頁沒有印 DOI，`take` 結束碼 5（帶 `--pages` 也是：頁數相符但沒有 DOI 可比），讀首頁以刊名、年份、卷期、起始頁確認後存入。站的行為與〈2026-11-10、2026-11-19 的實測〉Oxford Academic 那一列同一個樣子 | 1 篇成功 |
| SpringerLink（`link.springer.com`，2026 年的書章）| 結束碼 7 `pdf-shown`：分頁在 `/content/pdf/<DOI>.pdf` | `save-pdf` 取得 26 頁。當天這一篇 `take` 的結束碼沒有記在 #822 的紀錄裡（那一批五次 `take` 都沒有帶 `--pages`）；事後帶上頁碼離線重跑是結束碼 0。站的行為與〈2026-11-02 一批〉Springer 那一列同一個樣子 | 1 篇成功 |

**對話框探測在這一批讀起來的樣子**（Safari 本身的行為，不是哪一站的；這一段量到的寫在 [safari-measurements.md](safari-measurements.md) 的 P1，2026-11-21 的量測是 P2）：視窗裡都是 HTML 分頁時，`documents --json` 的 `blocking_dialog` 多數是 `clear`，偶爾一次 `unknown`／`incomplete`，等一次再讀又是 `clear`。第一個顯示 PDF 的分頁出現之後（上表 Taylor & Francis 那一篇；safari-browser#345 記的時間是 17:39），之後每一次讀取整個視窗的每一個分頁都是 `unknown`／`incomplete`、沒有訊息。批次到第 7 篇前後連續四次讀到 `unknown`（其中一次在跑過節奏工具之後），照 SKILL 停下來請使用者看那個視窗；他 17:48 回答畫面上什麼都沒有掛著，之後第 8、9 篇照樣讀成 `unknown`。從這些時間看，那一次停下多半在第一個 PDF 分頁出現之後，逐次的先後沒有記錄。機器當時負載很高，這一點有沒有關係沒有查。這與 PsychQuant/safari-browser#345 記的是同一個樣子。**它碰到 SKILL 第 3 步〈一層層按〉的一條規則**：按之前讀到的不是 `clear` 就不按、仍然是 `unknown` 就停下整批。

（2026-11-21 更正，#822 verify 第 1 輪第 2、11 列。）這一段原本接著寫：「照那條規則，一批裡第一個 `pdf-shown` 的分頁出現之後，同一個視窗後面需要按的每一篇都會停下來問。這一批沒有碰到，是因為需要按的兩篇剛好排在第一個 PDF 分頁之前」。第一句是從這一批的讀數推的、沒有量過；2026-11-21 的唯讀量測指向相反的方向——狀態跟著**作用中的分頁**走（P2 量的那一個視窗裡，作用中分頁顯示 PDF 時讀成 `unknown`，不顯示 PDF 時是 `clear`；那個視窗留著 6 個 PDF 分頁，#822 verify 第 2 輪補上這個範圍），而 `fetch` 為下一篇開的分頁會成為作用中分頁（本機測試頁上的 M1；#828 對照存下的分頁清單，`is_current` 都是 `fetch` 開的那一個）——但出版商網站上、PDF 分頁出現之後還要按的一篇仍然沒有量過。第二句沒有寫到這一批確實停過一次（上面第 7 篇前後那一次）。需要按的兩篇（SAGE、Wiley）排在第一個 PDF 分頁（17:39）之前（#822 2026-11-20 的 Decision 留言 issuecomment-7036791448；那一天有兩則 Decision 留言，寫了這個順序的是這一則，2026-11-22 補，#831 第 12 列），那一次停下從時間看多半在 17:39 之後；但那一次是哪一篇、哪一段（鎖分頁、落點，或按之前的讀取）讀到的 `unknown`，沒有記錄，所以它與第二句說的衝不衝突，從紀錄判斷不出來（這一句先前寫「第二句與上面那一次停下不合」，#822 verify 第 2 輪）。那條規則要不要改，沒有使用者的裁決，在 #828。（2026-11-22 補，#831 第 2 列：這一句寫成之後，維護者 2026-11-21 把 `unknown` 的處置交給 Claude 選，沒有指定做法（#822 的 Decision 留言 issuecomment-7047035668 第 3 項）；Claude 在 #828 的量測留言 issuecomment-7047106376 選的做法是：「按之前不是 `clear` 就不按」不放寬，只改落點表第 5 種（讀到 `unknown` 時先跑 `save-pdf` 探測）。那是 Claude 的選擇、不是使用者的裁決；#828 還開著，落點表第 5 種還沒有改。）

這一批的 `acquisition`：下載資料夾取得的兩篇是 `browser-download`，`save-pdf` 取得的三篇是 `browser-save-pdf`。存進 store 的 note 有兩筆寫了「記錄沒有頁碼」，那是錯的（條目有頁碼，是執行時沒有帶 `--pages`）；note 目前沒有更正的入口，見 #824。

## 2026-11-21 的實測（#822：三篇 Psychometrika 改從 SpringerLink 的文章頁進去）

前一天〈2026-11-20 的實測〉Cambridge Core 那一列的三篇，隔天各再試一次，入口不是 `https://doi.org/<DOI>`，而是 `https://link.springer.com/article/<DOI>`。這個入口是 Claude 把網址列給使用者、使用者在對話裡回覆確認之後才用的。SKILL 第 2 步寫的是 OpenAlex 回應裡的位址：「使用者看了回報、在對話裡自己說要改用那個網址時，它才算『使用者給定』」；web-access.md〈開哪個網址〉寫的是取自回應或頁面的網址：「把那個網址列給使用者、等他回覆確認——確認後才算『使用者給定』」。這個入口兩者都不是：它是 Claude 照 DOI 前綴自己組的，兩份文件都沒有用字涵蓋這一種，當天是把使用者的確認讀成「使用者給定」。這一種入口怎麼定在 #828（#822 verify 第 1 輪第 14 列：這裡先前把 SKILL 的句子轉述成「非 DOI 的入口要使用者確認」）。網址先過 `akashic web-read url`（印 `URL-OK 'https://link.springer.com'`）。使用者自己的 Safari profile、同一個固定視窗；安裝的 plugin 是 0.13.18，執行的區塊是前一天從 0.13.17 取出的（0.13.18 沒有改這些區塊）；`akashic fulltext contract` 印 13、safari-browser v2.9.0。與前一天是不是同一條路徑：沒有記錄（2026-11-22 更正，#831：這裡原本是一句不是 plugin 規則第 5 條容許寫法的句子，已刪去）。機器負載高（load average 約 40）。**只有這三篇**；「取得」只代表那個網路、那一天、那個入口。

| 站 | `fetch` 的結果 | 之後做了什麼、看到什麼 | 觀察 |
|---|---|---|---|
| SpringerLink（`link.springer.com`；Psychometrika 2016、1989、1983，DOI 是 `10.1007/…`）| 三篇都是結束碼 7 `pdf-shown`：落地在 `/article/<DOI>`，頁面自己的 PDF 連結是 `/content/pdf/<DOI>.pdf`，導航之後分頁顯示 PDF；各記一次嘗試（當天 `link.springer.com` 1/10 到 3/10）| `save-pdf` 取得 17、24、13 頁，都與條目的頁碼相符。2016 那一篇 `take`（帶 `--pages`）結束碼 0：檔案的 metadata 與首頁都有 DOI。1989、1983 兩篇是掃描檔，沒有 DOI，`take` 結束碼 5（頁數相符、標題完全相符、`doi_state` 是 `absent`），讀首頁以刊名、卷期、年月、起始頁與作者確認後存入。沒有按任何東西，沒有出現驗證頁或登入頁 | 3 篇成功 |

**這一批說明了什麼、沒有說明什麼。** 同一個 DOI，`doi.org` 解析到 Cambridge Core（期刊現在的出版商），那一頁前一天上面是「Get access」「Add article to cart」這類取得權限與購買的選項，導航到頁面的 PDF 連結之後沒有取得 PDF（〈2026-11-20 的實測〉Cambridge Core 那一列；#822 的紀錄把這些選項讀成沒有權限、頁面提供購買。這一句先前寫那一頁「對這個機構」寫沒有權限，那一天的網路路徑沒有記錄，#822 verify 第 2 輪）；SpringerLink 的文章頁還在，而且給了全文。由此**推**的（推論，不是量到的）：「DOI 的落地頁上取不到 PDF、頁面給的是取得權限與購買的選項」不一定等於「拿不到這一篇」，期刊換過出版商時，舊出版商的站可能還提供舊文章。這個推論比較的是兩天、兩個入口；與前一天是不是同一條路徑：沒有記錄（2026-11-22 更正，#831：這裡原本是一句不是 plugin 規則第 5 條容許寫法的句子，已刪去）；沒有做的反向對照是同一天、同一條路徑再從 `doi.org` 進 Cambridge Core。其他沒有量的事：SpringerLink 上還留著這本期刊的哪些年份；這三篇是機構訂閱給的、還是 SpringerLink 對所有人開放（沒有在確定不帶訂閱權限的情況下對照；這一句先前多寫了一項網路的細節，#822 verify 第 2 輪）；前一天如果也從這個入口進去會怎樣。

**它碰到 SKILL 第 2 步的一條規則**：「第 3 步的 `--landing` 一律是 `https://doi.org/<DOI>`」；別的入口怎麼算「使用者給定」，SKILL 與 web-access.md 的原句見這一節第一段，照 DOI 前綴自己組的入口兩者都沒有涵蓋（#828；這一句先前轉述成「其他入口要使用者逐次確認」，#822 verify 第 2 輪）。照那條規則，Claude 自己不會去試舊出版商的站；這一批是使用者懷疑「沒有權限」的結論、Claude 才提出這個入口並取得確認。要不要讓流程在 DOI 的落地頁上取不到 PDF、頁面給的是取得權限與購買的選項時，自己提出（或自己試）以 DOI 前綴認得的舊出版商入口，沒有使用者的裁決；那是會改變流程怎麼判的句子，這裡只記事實。（2026-11-22 補，#831 第 2、3 列：這一句先前寫「DOI 的落地頁沒有權限時」，改成與上一段相同的寫法。這一句寫成之後，維護者 2026-11-21 回答了「自己提出」那一半：要（#822 的 Decision 留言 issuecomment-7047035668 第 1 項；Claude 的讀法是流程把那個入口列給使用者、等他確認才開）；「不必確認、自己試」沒有給，之後另問。流程的改動在 #828，還開著，SKILL 第 2 步還沒有改。2026-12-24 補，#909 第 1 列：之後另問的那一半，#828 的 Decision 留言 issuecomment-7075172678（2026-11-22）給了：那個 DOI 的落地頁沒有權限（Decision 的原文是 "a DOI whose landing page has no access"）、流程又認出舊出版商的入口（認得的入口是量過的封閉清單）時，自己開、事後回報，不先停下來問。（落地頁沒有權限這個前提，原本漏寫；2026-12-24 補，#909 verify 第 1 輪第 2 項。）SKILL 第 2 步仍然沒有改，改動在 #828。）

**對話框探測**：這一批每一次讀取都是 `unknown`。三篇都是 `pdf-shown`，讀取時作用中的分頁是顯示 PDF 的那一個（#828 對照存下的分頁清單），與 [safari-measurements.md](safari-measurements.md) 的 P2 相符。這一段原本把它讀成「視窗裡留著前一天顯示 PDF 的分頁」所以 `unknown`、與前一天同一個樣子——那是照前一天的推論讀的，P2 指向別的解釋；這一批沒有切換分頁的對照，兩種讀法在這三篇上分不出來。三篇都不需要按，所以沒有碰到「不是 `clear` 就不按」那條規則。

這一批的 `acquisition` 都是 `browser-save-pdf`，`origin` 是 `https://link.springer.com/content/pdf/<DOI>.pdf`；note 寫明入口是使用者確認的 SpringerLink 文章頁、以及 `doi.org` 解析到的站前一天沒有權限（「沒有權限」是 note 的讀法，量到的是頁面上取得權限與購買的選項，見〈2026-11-20 的實測〉Cambridge Core 那一列；2026-11-22 補，#831）。

## 2026-11-22 的實測（#834：dl.acm.org 一篇）

*Communications of the ACM* 1987 年的一篇論文，同一天試了兩次。入口照 SKILL 第 2 步是 `https://doi.org/<DOI>`。使用者自己的 Safari profile；執行的 skill 是 0.13.19 的 `akashic-fetch-fulltext`；safari-browser v2.9.0。第二次跑之前 `akashic fulltext contract` 印 13，第一次跑之前沒有印，所以第一次的契約版本沒有記錄。兩次的網路路徑都沒有記錄。**只有這一篇**；「取得」只代表那個網路、那一天、那個入口。

| 站 | `fetch` 的結果 | 之後做了什麼、看到什麼 | 觀察 |
|---|---|---|---|
| ACM Digital Library（`dl.acm.org`；*Communications of the ACM* 1987，DOI 是 `10.1145/…`）| 兩次都落地在 `/doi/<DOI>`，`fetch` 印的 PDF 連結都是 `/doi/pdf/<DOI>`。第一次結束碼 6，`fetch` 印的是 `SITE SUSPECTS AUTOMATION (page-unreadable: could not check it for suspicion)`，記為當天 `dl.acm.org` 1/10。約六個半小時之後在另一個視窗重跑同一篇，結束碼 7 `pdf-shown`，記為 2/10 | 第一次照結束碼 6 停下：`fetch` 把分頁留給使用者看，之後那個視窗關了，所以分頁當時顯示什麼沒有讀到（這一列引的是 `fetch` 印的字，不是頁面上的字）。第二次 `save-pdf` 從分頁取得 8 頁、1,422,224 bytes。`take`（帶 `--pages`）結束碼 5：頁數相符、標題完全相符，`doi_state` 是 `absent`，檔案的 metadata 與首頁都沒有 DOI；verify JSON 另有 `is_article: false`、`version_of_record: false`。讀首頁以刊名、年月、卷期、起始頁與第一作者確認後存入（store 的一個 commit 把這份檔的 digest 連上條目）。`doi_state` 是 `absent`、`take` 結束碼 5 這兩點，與〈2026-11-21 的實測〉SpringerLink 1989、1983 兩篇掃描檔相同。Claude 兩次都沒有下按的指令（紀錄裡沒有 `akashic fulltext attempt`，也沒有按的指令）；兩次之間使用者有沒有操作過那個視窗，沒有記錄。第二次 `fetch` 沒有回報驗證頁或登入頁，交接之前分頁經過哪些頁面沒有記錄 | 第二次取得 |

**兩次為什麼不同，沒有查出來。** 兩次差在視窗與時間；沒有在第一次的視窗裡重跑，網路路徑兩次都沒有記錄。維護者 2026-11-23 決定只記這一次讀數、不另外重現（#834）。所以這一列不能讀成「這一站換一個視窗就好」，也不能讀成「這一站會懷疑自動化」：`fetch` 回報的是它沒能檢查那一頁有沒有起疑（`page-unreadable`），那一頁為什麼讀不出來沒有查出來。

**對話框探測**：第二次 `save-pdf` 之前讀到 `unknown`（`reason` 是 `incomplete`），並警告那個視窗沒能完整讀取。取鎖時存下的兩份分頁清單（23:39 與 23:40，臺北時間）裡，那個視窗只有兩個分頁，作用中的是顯示 PDF 的那一個，與 [safari-measurements.md](safari-measurements.md) 的 P2 相符；這一次沒有切換分頁的對照。Claude 沒有下按的指令，所以沒有碰到「不是 `clear` 就不按」那條規則。

這一篇的 `acquisition` 是 `browser-save-pdf`，`origin` 是 `https://dl.acm.org/doi/pdf/<DOI>`；note 寫明是 Claude 讀首頁確認的。

## 2026-12-02 的實測（#845、#852）

2026-12-02（+08:00）的兩份回報：#845 是一批三篇（06:05–06:15），#852 是一篇；兩份是不是同一批，回報沒有寫。兩份都照 SKILL 第 3 步跑 `akashic fulltext fetch`，`akashic fulltext contract` 印 13、safari-browser v2.9.0。#845 那一批與先前各批是不是同一條路徑：沒有記錄；#852 那一篇的網路路徑沒有記錄，跑之前視窗裡只有一個分頁。**每一列都只有表裡寫的篇數**；「取得」「沒有權限」只代表那個網路、那一天、那個入口。

| 站 | `fetch` 的結果 | 之後做了什麼、看到什麼 | 觀察 |
|---|---|---|---|
| arXiv（`arxiv.org`；條目是期刊版，arXiv 上的是它的作者稿；#852）| `--landing` 是使用者指定的 `https://arxiv.org/abs/<編號>`。結束碼 7 `pdf-shown`：`page:` 是摘要頁，`pdf:` 是同站的 `/pdf/<編號>`；起點那一段印 `by=mark`（記號在導航之後還在） | 鎖分頁那一段印 `dialog=unknown`，與 [safari-measurements.md](safari-measurements.md) 的 P2（視窗的作用中分頁顯示 PDF）一致；回報寫 `pdf-shown` 不經〈一層層按〉，所以沒有因此停下。SKILL 八種停止的第 (5) 種字面涵蓋鎖分頁那一段，照字面是要停的；還沒有定的是這條規則要不要改（#853 的第 2 項），改之前照 SKILL 停。`save-pdf` 結束碼 0，33 頁、約 1.4 MB，`source` 是 `tab`。`take` 結束碼 5：`doi_state` 是 `absent`、`pages_ok` 是 false（33 頁對期刊版的 15 頁）、`title_score` 1.0 而 `title_match` 是 null、`flags` 是空的。作者稿上沒有期刊的 DOI 與卷期，SKILL 第 6 步〈Claude 讀首頁確認〉的第 2 條不成立；這一篇是使用者指定之後才連上的，note 寫明是 preprint | 1 篇，使用者指定之後連上 |
| Taylor & Francis（`www.tandfonline.com`；*Multivariate Behavioral Research* 1968；#845）| 結束碼 3：落在 `/doi/abs/<DOI>`，沒有 PDF 連結；沒有記嘗試 | `snapshot -i` 與頁面文字：頁首寫「Access provided by <機構>」，文章區只有「Read this article」（`a.grant-access`，href 是同一頁的 `/doi/abs/…`）、引文下載與購物車，沒有這篇自己的 PDF 或下載元件。判「取不到（無權限）」，沒有按。機構身分被認出、這一篇卻沒有 PDF：回報推論是訂閱範圍不含這一卷，沒有對照 | 1 篇未取得 |
| SAGE（`journals.sagepub.com`；*Educational and Psychological Measurement* 1968；#845）| 結束碼 7 `html-page`：`/doi/pdf/<DOI>` 通到 HTML 頁；記 1 次嘗試 | 之後跑起點那一段：帶記號的分頁不在，同一個位置的分頁在 `www.google.com/search`（不是 `/recaptcha/`），元件只有一個「重新載入網頁」的提交鈕（起點那一段只印 `by=` 與主機，元件是另外讀到的；照 SKILL，`by=position` 而主機不同時不讀那個分頁，這一步不要照做）。照起點那一段的規則（主機與交接時不同）判「取不到」。分不出是頁面自己轉走、還是那個分頁被動過；沒有讀那一頁的文字 | 1 篇未取得 |
| SIAM（`epubs.siam.org`；*SIAM J. Matrix Anal. Appl.* 1996；#845）| 結束碼 7 `html-page`，交接網址是網站根目錄 `https://epubs.siam.org/`：`/doi/pdf/<DOI>` 被轉回首頁；記 1 次嘗試 | 頁首是「Register / Sign In」「Access via your Institution」，沒有機構名稱；`bot-signals` 沒有命中。判「取不到（無權限）」。OpenAlex 對這篇列出一個 green OA 位置（機構典藏庫，submittedVersion） | 1 篇未取得 |

**arXiv 這一篇沒有量到的**：有多個版本的條目（`/pdf/<編號>` 給哪一版）、舊式編號（斜線前是學科類別的那一種）、同一天第二篇以後的表現。上面〈規則表〉OSF／PsyArXiv 那一列的「經 `fetch` 取這幾站沒有量過」不變：這一篇是 arXiv，那幾站仍然沒有量過。

**SAGE 這一篇碰到起點那一段的一條規則**：`html-page` 交接之後，帶記號的分頁不在、而同一個位置換成別的主機的分頁時，起點那一段判「取不到」、不讀它（`by=position` 而主機不同；記號還在的分頁換了主機時印 `by=mark`，照常往下讀，見 SKILL 鎖分頁那一段的〈起點〉）。#845 認為：那是頁面自己的轉址（例如導到搜尋頁）時，這個判法沒有錯；是使用者動了分頁時，回報裡應該分得出來。現在的程序分不出來。要不要加判法交給維護者（#845），這裡只記事實，流程沒有改。

## 2026-12-04 的實測（#853：Cambridge Core 上的 Psychometrika，開放取用一篇）

2026-12-04（+08:00），照 `akashic-fetch-fulltext`（plugin 0.13.21）取三篇期刊論文時的一篇；`akashic fulltext contract` 印 13、safari-browser 2.9.0。網路路徑沒有記錄。同一批另一篇（Project Euclid）碰到的對話框探測那一件是 #853 的第 2 項，還沒有定，這一節不寫。**只有這一篇**；「取得」只代表那個網路、那一天、那個入口。

| 站 | `fetch` 的結果 | 之後做了什麼、看到什麼 | 觀察 |
|---|---|---|---|
| Cambridge Core（`www.cambridge.org`；Psychometrika 2023，DOI 是 `10.1007/s11336-…`）| DOI 經 `doi.org` 轉到 `www.cambridge.org`，不是 `link.springer.com`。結束碼 7 `pdf-shown`，PDF 也在 `www.cambridge.org` 本站 | `save-pdf` 取得 26 頁，`take` 結束碼 0（標題完全相符、PDF metadata 的 DOI 相符、`version_of_record` 是 true）。這一篇是開放取用（CC BY 4.0） | 1 篇成功 |

**與〈2026-11-20 的實測〉Cambridge Core 那一列不同**：那一列的三篇（同一本期刊，DOI 也是 `10.1007/…`）頁面上是取得權限與購買的選項、`tab-unchanged`，沒有取得 PDF；這一篇是開放取用、`pdf-shown`、取得。兩天、不同篇；差別是不是只在開放取用，沒有對照。

**這一篇碰到 SKILL 的一條經驗法則**：〈中止條款〉與〈每站每天 10 次嘗試〉把同一個 DOI 前綴當成同一個站。Psychometrika 的 `10.1007/s11336-…` 落在 `www.cambridge.org`，而同前綴的其他 Springer 期刊在 `link.springer.com`（#853）。SKILL 那兩處加註了這個例外，判法沒有改。反方向也沒有處理：不同前綴的 DOI 落在同一個站時（例如 `10.1093` 與原屬 Wiley 的 `10.1111` 都落在 `academic.oup.com`，見〈2026-12-06 的實測〉），那個站先要求驗證之後，這批裡還沒跑到的那一篇照前綴不延後，會再載入那個站一次；這是現行判法原本就有的行為，這次沒有改。要不要改判法由維護者決定（#853）。

## 2026-12-05 的實測（#866：Oxford Academic 沒有權限的一篇）

2026-12-05（+08:00），`akashic fulltext contract` 印 13、safari-browser v2.9.0。**只有表裡這一篇**；「沒有權限」只代表那個網路、那一天、那個入口。

| 站 | `fetch` 的結果 | 之後做了什麼、看到什麼 | 觀察 |
|---|---|---|---|
| Oxford Academic（`academic.oup.com`；Biometrika 2014）| 結束碼 7 `html-page`：落地在 `/biomet/article-abstract/<卷>/<期>/<頁>/<id>`，頁面給的 PDF 連結是 `/biomet/article-pdf/…/<檔名>.pdf`，導航之後分頁顯示的仍是 `/article-abstract/…`（回報寫的是落回摘要頁；交接原因是 `html-page`、不是 `tab-unchanged`，所以分頁的網址變過） | `snapshot -i` 讀到的元件：「Sign in through your institution」「Get access」「Purchase」「Register」（短期取用）「Sign in」「Sign in with a library card」等，沒有這篇自己的 PDF 或下載鈕；`dialog=clear`。回報把它讀成落點表第 7 種：沒有權限、頁面提供購買。沒有按任何東西；這一篇最後從使用者自己文獻庫裡的檔取得（`take` 結束碼 0） | 1 篇，`fetch` 沒有取得 |

同一天、同一站，與這一篇是同一條網路路徑（回報有記錄）的 Biometrika 2022 年一篇是 `pdf-shown`（PDF 在 `watermark02.silverchair.com`），與〈2026-11-10、2026-11-19 的實測〉、〈2026-11-20 的實測〉Oxford Academic 那兩列同一個樣子。

## 2026-12-06 的實測（#872：T&F、Project Euclid、SpringerLink 的期刊與書、Oxford Academic、ScienceDirect、Statistica Sinica、SAGE）

2026-12-06，照 `akashic-fetch-fulltext` 取 16 個 DOI 的一批：一個視窗、逐篇。`akashic fulltext contract` 印 13、safari-browser v2.9.0-5-g87712b1。與先前各批是不是同一條網路路徑：沒有記錄。同一天另一個工作階段對 `projecteuclid.org`、`academic.oup.com` 各取了 1 篇，不在下表；帳本的次數是兩個工作階段合計的。對話框探測的其他讀數記在 #828；其中 13 篇 `pdf-shown` 在鎖分頁那一段都印 `dialog=unknown`，照 SKILL 八種停止的第 (5) 種字面要停下整批，這一批沒有停、照常 `save-pdf`（與〈2026-12-02 的實測〉arXiv 那一列同一件事；這條規則要不要改是 #853 的第 2 項，改之前照 SKILL 停）。**每一列都只有表裡寫的篇數**；「取得」只代表那個網路、那一天、那個入口。

| 站 | `fetch` 的結果 | 之後做了什麼、看到什麼 | 觀察 |
|---|---|---|---|
| Taylor & Francis（`www.tandfonline.com`；DOI 是 `10.1198/…`）| 結束碼 7 `pdf-shown`：同站的 `/doi/pdf/<DOI>` | `save-pdf` 取得。PDF 比記錄多 1 頁（出版商的封面頁），`take` 仍判頁數吻合，結束碼 0。站的行為與〈2026-11-20 的實測〉Taylor & Francis 那一列同一個樣子（`/doi/pdf/<DOI>` 顯示 PDF，多一頁出版商封面頁） | 1 篇成功 |
| Project Euclid（`projecteuclid.org`；DOI 是 `10.1214/…`）| 三篇都是結束碼 7 `pdf-shown`：同站的 `….pdf`，交接時記號都在 | `save-pdf` 取得，`take` 結束碼 0（首頁的 DOI 與頁數）。站的行為與〈2026-11-10、2026-11-19 的實測〉Project Euclid 那一列同一個樣子（PDF 在文章站本身） | 3 篇成功 |
| SpringerLink 的期刊（`link.springer.com`；DOI 是 `10.1007/…`）| 三篇都是結束碼 7 `pdf-shown`：`/content/pdf/<DOI>.pdf` | `save-pdf` 取得。兩篇 `take` 結束碼 0（XMP DOI）；1987 年的一篇是掃描檔，`take` 結束碼 5（`doi_state` 是 `absent`），讀首頁以刊名、卷期與起始頁確認。站的行為與〈2026-11-21 的實測〉SpringerLink 那一列同一個樣子（`/content/pdf/<DOI>.pdf` 顯示 PDF，掃描檔 `take` 結束碼 5） | 3 篇成功 |
| SpringerLink 的書（`link.springer.com`；DOI 是 `10.1007/b…`）| 結束碼 7 `pdf-shown`：落地頁是 `/book/<DOI>`，PDF 在 `/content/pdf/<DOI>.pdf` | `save-pdf` 取得整本書：432 頁、約 3.8 MB。`take` 結束碼 5：`title_match` 是 null、`doi_state` 是 `absent`。第 1 頁是叢書頁，書名頁在第 3 頁，版權頁印 ISBN、沒有 DOI。SKILL 第 6 步〈Claude 讀首頁確認〉的三條是為期刊論文寫的，書名頁與版權頁的 ISBN 與記錄的相同，但不在三條裡；這一批沒有自己確認，交給維護者（#872 的第 1 點） | 1 本，取得檔案，沒有確認 |
| Oxford Academic（`academic.oup.com`；DOI 是 `10.1093/…`，以及原屬 Wiley 的 `10.1111/…`）| 三篇都是結束碼 7 `pdf-shown`：PDF 在 `watermark02.silverchair.com/<檔名>.pdf`，交接時記號都在 | `save-pdf` 取得。2023 年那篇 `take` 結束碼 0（XMP DOI）；2007、2016 年兩篇結束碼 5（檔案與首頁都沒有 DOI），讀首頁以刊頭「(年) 卷, Part 期, pp. 起–訖」確認。站的行為與〈2026-11-10、2026-11-19 的實測〉、〈2026-11-20 的實測〉Oxford Academic 那兩列同一個樣子（PDF 在 `watermark02.silverchair.com`） | 3 篇成功 |
| ScienceDirect（`www.sciencedirect.com`；DOI 是 `10.1016/…`）| 兩篇都是結束碼 7 `pdf-shown`：PDF 在 `pdf.sciencedirectassets.com`，記號掉了（起點那一段印 `by=position`） | `save-pdf` 取得；沒有出現人類驗證，也沒有出現「Preparing your download」。`take` 結束碼 0（XMP DOI） | 2 篇成功 |
| Statistica Sinica（`www3.stat.sinica.edu.tw`；DOI 是 `10.5705/…`）| 結束碼 3：`fetch` 認得的 PDF 連結一個都沒有。落地頁是 `/statistica/J<卷>N<期>/J<卷>N<期><篇>/J<卷>N<期><篇>.html`（由這一篇的網址寫成的範本；這一篇是 22 卷 1 期，其他卷期沒有量） | `snapshot -i` 讀到 8 個連結，都只印 href、沒有標籤；這篇自己的全文連結 href 是 `../../password.asp?vol=<卷>&num=<期>&art=<篇>`。按下去，分頁換成同站的 PDF（`/statistica/oldpdf/A<卷>n<期><篇>.pdf`），沒有出現密碼頁；落點那一段印 `url-changed=true dialog=unknown`。照 SKILL 第 3 步落點表第 5 種，讀到 `unknown` 應停下整批、請使用者看；這一次沒有停：直接跑 `save-pdf` 探測，取得了檔。維護者當天要的是由 Claude 自己看視窗、看不到才問人（#828、#873，還沒有改進 SKILL）；以 `save-pdf` 探測代替看視窗是 Claude 的做法，不是維護者的裁決。記錄沒有頁碼（Crossref 對這個 DOI 沒有 `page`），`take` 結束碼 5，讀首頁確認（刊頭印卷、年、頁與 DOI） | 1 篇成功 |
| SAGE（`journals.sagepub.com`；DOI 是 `10.1177/…`）| 兩篇都是結束碼 1 `points off-site`（指到 `scholar.google.com`） | 文章頁「PDF/EPUB」的 href 是 `/doi/reader/<DOI>`，按了落在 `/doi/epub/<DOI>`（HTML 閱讀頁，`save-pdf` 說 `text/html`）；閱讀頁「Download PDF」的 href 是 `/doi/pdf/<DOI>?download=true`。按了之後兩篇不一樣，見下面一段。兩篇的 `take` 都是結束碼 0（XMP DOI）。這一站這一批用了 4 次嘗試（每篇兩下） | 2 篇成功 |

**SAGE 兩篇按「Download PDF」之後。** 第一篇：落點那一段印 `url-changed=false … dialog=clear`，約 3 秒內下載資料夾出現檔，沒有儲存面板。第二篇：落點那一段印 `url-changed=true`（分頁在 `/doi/pdf/<DOI>`），18 秒內沒有檔，`save-pdf` 探測說 `text/html`；再過約 20 秒，鎖分頁那一段印「對不到分頁」（結束碼 2）。單獨跑落點那一段之後認回來，分頁回到 `/doi/epub/<DOI>`，下載資料夾有檔。之後那個分頁的 `get text` 兩次在 20 秒內沒有回來（`rc=142`），`get url`、`get title`、`snapshot -i` 都正常；第一篇的閱讀頁 `get text` 正常。`get text` 沒有回來碰到 SKILL〈人機分工〉停下整批的第 (5) 種（Safari 沒有回答讀頁面文字的 `get text`）；那兩次發生在這一批最後一篇、檔已經下載之後，沒有停下（回報的理由是已經沒有東西可停，#872 第 3 點）。兩篇為什麼不一樣，沒有查。

**這一批另外回報了四處照 SKILL 字面走不通或沒有寫到的地方**（書的確認、回頭按先前跳過的一篇時怎麼找下載檔、`get text` 的 `rc=142`、第 2 步的 OpenAlex 一次查多個 DOI）。要不要改 SKILL.md 由維護者決定，見 #872；SKILL 沒有改，這一節只記事實：第 1 點在上表 SpringerLink 的書那一列，第 3 點在上一段，第 2、4 點如下。

- **回頭按先前跳過的一篇時找下載檔**：同一批裡一篇先跑了 `fetch`、沒有按，隔了幾篇才回頭按；這時下載資料夾裡另一篇的檔也比它的 `.start` 新。SKILL 第 3 步落點表第 4 種找的是比 `.start` 新的 `*.pdf`，只對「交出去之後再接」寫了改用 `.handover`。這一批是在回頭按之前重新 `touch` 了它的 `.start`。這一點碰到落點表第 4 種那一條。
- **第 2 步的 OpenAlex 一次查多個 DOI**：16 個 DOI 用一個請求查（`/works?filter=doi:<a>|<b>|…&select=id,doi,open_access,best_oa_location&per-page=50`），`|` 要寫成 `%7C` 才過 `web-read url`；回來 16 筆，DOI 集合與請求的相同。SKILL 第 2 步寫的是以 DOI 查單筆（`works/doi:<DOI>`），這一批沒有照那一句。

## 2026-12-07 的實測（APS、IOP、Nature 各一篇）

2026-12-07（+08:00），macOS 的 Safari、safari-browser v2.9.0、`akashic fulltext contract` 印 13。執行指令的程序沒有「輔助使用」權限（[safari-measurements.md](safari-measurements.md) 的 P3）。macOS 與 Safari 的版本、網路路徑沒有記錄。**每一站只有一篇**；「取得」只代表那個網路、那一天、那個入口。

| 站 | `fetch` 的結果 | 之後做了什麼、看到什麼 | 觀察 |
|---|---|---|---|
| APS（`link.aps.org` → `journals.aps.org`；*Physical Review Letters*，DOI 是 `10.1103/…`）| 入口 `https://doi.org/<DOI>`：先落在 `link.aps.org`，再轉到 `journals.aps.org/prl/abstract/<DOI>`，結束碼 7 `left-site`。改以使用者同意的 `journals.aps.org` 摘要頁當 `--landing`：結束碼 1 `points off-site`，頁面宣告的 PDF 連結是 `http://link.aps.org/pdf/<DOI>` | 摘要頁上的「PDF」按鈕，href 是相對路徑 `/prl/pdf/<DOI>`。**使用者親手按**，同一個分頁顯示 PDF；`save-pdf` 取得 6 頁，`take` 結束碼 0（PDF metadata 的 DOI 相符）。這一下有沒有記進帳本，沒有記錄 | 1 篇成功 |
| IOP（`iopscience.iop.org`；*Journal of Physics D*）| 入口 `https://doi.org/<DOI>`：直接到 `/article/<DOI>`，`fetch` 自己走到 `/article/<DOI>/pdf`，結束碼 7 `pdf-shown` | `save-pdf` 取得 11 頁，`take` 結束碼 0。沒有出現驗證頁 | 1 篇成功 |
| Nature（`www.nature.com`）| 入口 `https://doi.org/<DOI>`：到 `/articles/<id>`，`fetch` 導到 `/articles/<id>.pdf`，結束碼 7 `unverifiable`（讀不到分頁）| 約 10 秒內下載資料夾沒有新檔。之後的事沒有記錄 | 1 篇，沒有取得的紀錄 |

**APS 這一篇沒有查的事。** 第一次為什麼是 `left-site` 沒有查。`fetch` 拒絕跟的那個連結既是 `http`、又在另一個主機，`points off-site` 是哪一項造成的，從這一次分不出來。改用的入口不是 `https://doi.org/<DOI>`：它碰到 SKILL 第 2 步「第 3 步的 `--landing` 一律是 `https://doi.org/<DOI>`」那一條，非 DOI 的入口怎麼定在 #828；這裡只記事實。那一天對話框探測的事在 #874。

**Nature 這一篇與先前的列不同。** 〈2026-11-02 一批〉的 Nature 一列（*Scientific Reports*）同樣是 `/articles/<id>.pdf`，交接是 `pdf-shown`；這一次是 `unverifiable`。不是同一天、同一篇，為什麼不同沒有查。

## 2026-12-08 的實測

2026-12-08（+08:00）。safari-browser 與 `akashic fulltext contract` 的版本、網路路徑沒有記錄。APS 約 04:10 那一次之外的觀察來自一個背景 session 的取全文，執行指令的程序沒有「輔助使用」權限（[safari-measurements.md](safari-measurements.md) 的 P4）。**每一站只有一篇**；「取得」只代表那個網路、那一天、那個入口。

| 站 | `fetch` 的結果 | 之後做了什麼、看到什麼 | 觀察 |
|---|---|---|---|
| APS（`link.aps.org`；DOI 是 `10.1103/…`）| 約 04:10，入口 `https://doi.org/<DOI>`：落在 `link.aps.org`，結束碼 6，訊號 `unusual-traffic` | 整批暫停。頁面上的字沒有記錄。稍後使用者自己開頁面下載同一個 DOI（不是經 `fetch`），`take` 結束碼 0 | `fetch` 沒有取得；使用者自己下載取得 |
| ACS（`pubs.acs.org`；一篇在版文章）| 結束碼 7 `pdf-shown` | `save-pdf` 取得。檔案沒有 XMP DOI，`take` 結束碼 5（`doi_state` 是 `page-match`），讀首頁確認 | 1 篇成功 |
| Wiley（`onlinelibrary.wiley.com`）| 結束碼 7 `html-page` | 第一次那一頁是購買／機構存取頁。約兩小時後同一篇再跑，那一頁是內嵌 PDF 閱讀器：頁面文字幾乎是空的，`snapshot` 讀不到下載元件；使用者在閱讀器按下載，`take` 結束碼 0 | 1 篇，使用者按下載取得 |
| IEEE（`ieeexplore.ieee.org`）| 結束碼 3（頁面上沒有 `fetch` 認得的 PDF 連結）| 頁面的 PDF 按鈕 href 是 `/stamp/stamp.jsp?…`。使用者按下並下載，`take` 結束碼 0 | 1 篇，使用者按下載取得 |
| Nature | 同一篇：2026-12-07 約 23:56 結束碼 7 `unverifiable`，2026-12-08 約 04:05 重跑是 `pdf-shown` | 重跑之後 `save-pdf` 取得。第一次就是〈2026-12-07 的實測〉Nature 那一列的那一次 | 1 篇，第二次取得 |

**前一晚同一台機器對 APS 跑過什麼。** 2026-12-07 約 23:12 與 23:55（+08:00）各跑過一次 `fetch`，第二次之後使用者親手按過「PDF」。這些與 12-08 的訊號有沒有關係，沒有查。

**兩次結果不同的原因沒有查。** Wiley 與 Nature 各有一篇前後兩次不一樣。Wiley 閱讀器上讀不到下載元件，與〈2026-11-02 一批〉Wiley 那一列同一個樣子；〈2026-11-20 的實測〉有另一篇讀得到。

## 2026-12-17 的實測（#894：Internet Archive 的 item 頁一本）

2026-12-17 13:38（+08:00），一本掃描書的 item 頁（`https://archive.org/details/<item>`，使用者在對話裡給的網址）。環境：`akashic fulltext contract` 14（這一輪的建置）、safari-browser v2.9.0-5-g87712b1（2026-12-24 更正，#909 第 7 列：這裡原本還有一段不是 plugin 規則第 5 條容許寫法的字，已刪去）。公開可下載，沒有登入。

| 步驟 | 量到的 |
|---|---|
| 改動之前（同一天稍早，只讀頁面）| 把契約 13 的連結選擇器放到這一頁算：第一個符合的是影像版 `….pdf`（頁面標 30.4M），`…_text.pdf`（頁面標 27.8M）排在後面。頁面沒有 `citation_pdf_url` |
| `fetch` | 結束碼 7 `pdf-shown`。`attempt: archive.org 1/10`。`pdf:` 一行是 `https://archive.org/download/<item>/<檔名>_text.pdf`；`handover:` 的網址在 `dn<數字>.ca.archive.org`，路徑 `/0/items/<item>/<檔名>_text.pdf` |
| 起點那一段 | `by=mark`：轉到另一個主機之後記號還在。`dialog=unknown`（分頁顯示 PDF，與 safari-measurements.md 的 P2 一致）|
| `save-pdf` | 成功，`source=tab`，29,114,493 位元組、669 頁。下載資料夾沒有新檔 |
| `take` | 結束碼 5：`title_match` 是 `exact`，`doi_state` 是 `absent`，`is_article` 是 false。檔案有文字層（`pdftotext` 讀得到內文）|
| 版次 | item 頁登記出版年 1949；掃描檔的書名頁印 Second Edition，版權頁印 1949 與 1960 |

沒有按任何東西，沒有出現驗證頁或登入頁。

**沒有量到的**：只有影像版 PDF 的 item；借閱制（只能 Borrow、要登入）的 item；超過 50 MB 的檔（`save-pdf` 的說明寫 50 MB 約 30 秒）；轉址到的主機是否每次相同；同一天對 archive.org 連續取幾本之後有沒有起疑訊號。

**2026-12-18 16:18（+08:00）同一頁的 DOM 量測**（只讀，不下載、不記帳；這個括號原本還有一段不是 plugin 規則第 5 條容許寫法的字，2026-12-24 刪去，#909 第 7 列）：這個 item 自己的下載連結共 16 個，全部在 `section.boxy.white-bg.item-download-options` 裡（頁面恰好一個 `section.item-download-options`、裡面 19 個連結），每個格式有一個 `a.format-summary.download-pill` 與一個 `a.stealth`，另有「SHOW ALL」的連結；描述區沒有指向 `/download/` 的連結。據此 `linkJS` 在 item 頁只看那一區（使用者 2026-12-18 裁決）。沒有量到的：別的 item 頁的 DOM 是否相同；archive.org 改版之後這個 class 是否還在（不在時 `fetch` 以結束碼 3 交給人）。

**照 SKILL 的起點那一段原文跑時被擋了一次**：那一段的 `rm -f "$D/$K.clicked" …` 被 Claude Code 內建的安全檢查拒絕（變數若是空的，路徑會展開到根目錄）。這一次改成不刪檔的寫法（暫存目錄是新的，那幾個檔不存在）。處置在 #895。（2026-12-24 補，#895：plugin 殼 0.13.30 起，SKILL 每一段的 `rm` 目標都寫成 `"${D:?}/${K:?}.…"`；照 SKILL 的原文跑，不要改成不刪檔的寫法。）
