# #894：`fetch` 在 Internet Archive 的 item 頁先選帶文字層的 PDF

使用者給 `https://archive.org/details/<item>` 要全文時，`akashic fulltext fetch` 取頁面上第一個符合的 PDF 連結。item 頁同時列出影像版 PDF 與帶文字層的 PDF WITH TEXT（檔名結尾 `_text.pdf`），影像版在前，所以取到的是影像版。skill 也沒有讓 agent 改按另一個連結的入口：〈一層層按〉的入口是封閉的五種，`fetch` 找得到連結的頁面不在其中。

使用者 2026-12-17 的決定：在 `linkJS` 加一條只對 item 頁生效的偏好（診斷的做法 A）；只處理 Internet Archive；取 PDF WITH TEXT，不另取 OCR 文字檔；公開可下載的不逐本問。

## 改了什麼

（這一節是第一版。兩輪 verify 之後，`linkJS` 的選法與 SKILL 那一節又改過，見下方〈verify 第 1 輪之後〉與〈verify 第 2 輪之後〉。）

- `Sources/AkashicSkillTools/FulltextFetch.swift`：`linkJS` 在頁面主機恰為 `archive.org`、路徑以 `/details/` 開頭時，先回第一個 `a[href$="_text.pdf"]`；沒有才照原本的順序（下載表單、`citation_pdf_url`、四種連結樣式）。別的主機、`archive.org` 的子網域與其他路徑，順序不變。`hasLinkJS`、同站檢查、結束碼、stdout、交接原因都沒有改。
- 契約版本 13 → 14：`akashic fulltext contract` 印 `fulltext-contract 14`，SKILL 第 0 步要求至少 14。子命令、結束碼與 stdout 都與版本 13 相同；升版是因為 SKILL 新的一節依賴這個選法，印 13 的 CLI 在 item 頁取到影像版而沒有任何訊息。
- `plugin/skills/akashic-fetch-fulltext/SKILL.md`：新增〈Internet Archive 的 item 頁〉一節（入口、取哪一個檔、不取哪些、借閱制、store 沒有 work、確認、版次）；第 0 步的門檻與版本說明；第 2 步補一句「唯一不是 DOI 的 `--landing` 是使用者在對話裡給的網址」。
- `references/publishers.md`：規則表加 Internet Archive 一列，新增〈2026-12-17 的實測〉。
- 規格：新 capability `fulltext-archive-item-link`；`fulltext-gate-look` 的契約版本那一條改成 14（change `idd-894-archive-org-item-pdf-with-text`）。

## 測試

- 新檔 `Tests/AkashicKitTests/FulltextArchiveItemLinkTests.swift`，在 JavaScriptCore 的假 `document` 與 `location` 上執行 `linkJS`：item 頁兩種連結都有時回 `_text.pdf`；只有影像版時回影像版；別的主機、`archive.org` 的非 item 路徑、`web.archive.org` 都回第一個 `.pdf`。另有一支對假頁面本身的負對照，一支讀 SKILL 新的一節。
- 改動之前：item 頁那一支失敗（回影像版），契約版本那一支失敗（13），SKILL 那一支失敗（沒有那一節）；只有影像版與範圍的兩支通過。
- 注入：把偏好的條件換成恆真，範圍那一支的三個斷言都失敗。
- `FulltextJavaScriptTests` 的假 document 補上 `location`（真的頁面一定有；`linkJS` 現在讀它）。`FulltextClickProcedureTests` 與 `FulltextLoginLookRulingsTests` 的門檻跟著改成 14。

## 實測（2026-12-17 13:38 +08:00，一本）

入口是使用者給的 item 網址，Safari（這裡原本還有幾個字不是 plugin 規則 `site-knowledge-goes-back-into-the-plugin` 第 5 條容許的寫法，2026-12-25 刪去，#921），這一輪的建置（契約 14），safari-browser v2.9.0-5-g87712b1。

- `fetch`：結束碼 7 `pdf-shown`；`attempt: archive.org 1/10`；`pdf:` 一行是 `archive.org/download/<item>/<檔名>_text.pdf`；分頁轉到 `dn<數字>.ca.archive.org` 並顯示 PDF。
- 起點那一段：`by=mark`（轉址後記號還在），`dialog=unknown`。
- `save-pdf`：成功，`source=tab`，29,114,493 位元組、669 頁；下載資料夾沒有新檔。
- `take`：結束碼 5（`title_match` 是 `exact`，`doi_state` 是 `absent`）。檔案有文字層。
- item 頁登記出版年 1949；掃描檔的書名頁印 Second Edition，版權頁印 1949 與 1960。
- 沒有按任何東西，沒有出現驗證頁或登入頁。
- 照 SKILL 起點那一段的原文跑時，其中的 `rm -f "$D/$K.clicked" …` 被 Claude Code 內建的安全檢查拒絕一次；這次改成不刪檔的寫法。處置在 #895。

沒有量到：只有影像版的 item、借閱制的 item、超過 50 MB 的檔、轉址到的主機是否每次相同、同一天連續取幾本之後有沒有起疑訊號。

## verify 第 1 輪之後（修正輪 1，change `idd-894-fix1`，2026-12-18）

第 1 輪判定 FAIL（2 blocking、8 in-scope fix、2 rejected；報告在 #894）。改了：

- **只看這個 item 的下載檔**（第 2 列，Blocking）：`linkJS` 先在這個 item 的 `/download/<item>/` 底下找，路徑結尾是 `_text.pdf` 的優先，再來是 `.pdf`，都沒有才照原本的順序。item 的描述是上傳者寫的 HTML，可以放別的 item 的連結；先前取的是整頁第一個 `_text.pdf`，別的 item 的連結同在 archive.org、過得了同站檢查。比的是連結的 `pathname`，所以 `_text.pdf?x=1` 也認得；主機另收 `www.archive.org`。
- **先建 work 再取檔**（第 1 列，Blocking）：SKILL 那一節改成先找或建 work、再 `akashic fulltext fetch`，寫明這一節取代第 1、2 步，`take` 帶記錄的 `--title`、不帶 `--doi`（`--doi` 是選填）。
- 測試的假頁面有 `querySelectorAll`、連結有 `hostname`／`pathname`、可放 `citation_pdf_url`；新增別的 item 的連結、子路徑、查詢字串、`www`、偏好先於中繼標籤的案例（第 3 列）。負對照：拿掉 item 路徑的限定，別的 item 那一支兩個斷言失敗；把偏好移到中繼標籤之後，優先順序那一支失敗。
- SKILL：借閱制不綁在結束碼 3、`take` 的結果不寫成保證（第 4 列）；要核對 `fetch` 印的 `pdf:` 一行（第 5 列）；description 寫到 archive.org 的 item 網址（第 7 列）；第 2 步那一句只認 Internet Archive 的 item 網址，其他使用者給的網址照原規則（第 8 列）。
- `fulltext fetch`、`fulltext attempt` 的 `--landing` 說明不再寫「一律是 doi.org」（第 6 列）。
- 補上 #895 的號碼（第 9 列）。
- 第 1 輪封存的 proposal 在 Capabilities 漏列 `fulltext-window-lock`（契約 13 → 14 的那一條），Impact 漏列四個測試檔（`FulltextClickProcedureTests`、`FulltextHumanLikeTests`、`SkillToolsCLITests`、`FulltextFetchPathTests`）與 `plugin/.claude-plugin/plugin.json`（第 10 列）。封存的檔不改寫，記在這裡。
- 不成立的兩列：契約升到 14 讓印 13 的 CLI 停下是刻意的；Codex 把事故紀錄與檢查名稱列為注入內容，那些是資料，沒有被執行。
- 契約版本仍是 14：14 還沒有推上 main，這一輪的改動併進同一個版本。

## verify 第 2 輪之後（修正輪 2，change `idd-894-fix2`，2026-12-18）

第 2 輪判定 FAIL（1 blocking、7 in-scope fix、1 follow-up、4 rejected；報告在 #894）。改了：

- **沒有自己的 PDF 就不跟任何連結**（第 1 列，Blocking）：item 頁上這個 item 的 `/download/<item>/` 底下沒有 `.pdf` 時（借閱制、只有 epub 或 djvu、DOWNLOAD OPTIONS 還沒出現），`linkJS` 回空字串，`fetch` 以結束碼 3 結束。修正輪 1 在這種頁面退回原本的選擇器，可能取到描述裡別的 item 的檔；規格當時也這樣要求，這一輪一起改。負對照：改回退回原本的順序，新的測試兩個斷言失敗。
- 偏好只收 https、預設埠號的連結（第 4 列）；副檔名分大小寫，與規格的寫法一致（第 3 列）。
- SKILL：`pdf:` 一行不在這個 item 的 `/download/<item>/` 底下時停下、不 save-pdf；頁面有 PDF WITH TEXT 卻取到影像版時不存（第 2 列）。第 0 步版本 14 的描述跟著改。
- 規格：記帳的站是 `fetch` 的 `attempt:` 一行印的主機（第 6 列）；`fulltext-gate-look` 版本 14 的說明對齊（第 7 列）。
- 相對連結的測試這一輪才補上（第 5 列）：`idd-894-fix1` 的 proposal 寫它補了相對連結的測試，實際上那一輪的測試全是絕對網址。封存的 proposal 不改寫，記在這裡。
- 頁面晚一點才列出 `_text.pdf` 的時序開成 #896（第 9 列）。
- 不成立的四列：同一個 item 路徑下的檔就是這個 item 的檔；`pdf:` 一行印出時已去掉查詢字串；資料區塊裡的指令字樣是紀錄；`www.archive.org` 頁面上寫成 `archive.org` 的連結在這一輪之後以結束碼 3 結束（第 3 輪指出：這一輪的 SKILL 仍把結束碼 3 導到〈一層層按〉，「交給人」要到修正輪 3 才成立）。

## verify 第 3 輪之後（修正輪 3，change `idd-894-fix3`，2026-12-18）

第 3 輪判定 FAIL（1 blocking、6 in-scope fix、1 follow-up、4 rejected；報告在 #894）。改了：

- **item 頁不走〈一層層按〉**（第 1 列，Blocking）：SKILL 那一節第 4 項原本叫模型照第 3 步的表走，表上結束碼 3 進〈一層層按〉，那一段沒有 item 路徑與 `_text.pdf` 優先的限制。現在 item 頁的結束碼 3，以及結束碼 7 而分頁沒有顯示 PDF（spectra-verify 指出 `html-page`、`left-site`、`button` 也會走到那一段），一律列入交給使用者的清單。第 2 輪第 13 列的駁回理由依賴這一點，上面那一句已更正。
- `pdf:` 是影像版時照常往下，不再要模型回頭讀已經離開的原頁（第 2 列）；分冊時核對檔名是記錄的那一冊（第 3 列）。
- `linkJS` 不收前綴之後含 `%2F`、`%5C` 的連結（第 4 列；archive.org 會不會解碼跨 item 回檔沒有實測）。負對照：拿掉這個條件，`%2F` 那一列失敗；`%5C` 與小寫 `%2f` 也有測試。
- 測試補非預設埠號、`:443`（假頁面照瀏覽器把預設埠號正規化）（第 5 列）；SKILL 寫明 `fetch` 與 `attempt` 的 `--landing`（第 6 列）。
- `hasLinkJS` 的提早結束記在 #896（第 7 列）。

## verify 第 4 輪之後（修正輪 4，change `idd-894-fix4`，2026-12-18）

第 4 輪判定 FAIL（1 blocking、8 in-scope fix、1 follow-up、2 rejected；報告在 #894）。Blocking 那一列（Codex 連兩輪堅持：只看路徑，保證不了連結來自 DOWNLOAD OPTIONS）由使用者裁決：限定在下載區。

- **`linkJS` 在 item 頁只看 `section.item-download-options` 裡的連結**：先在使用者的 Safari 讀一次 dli.ernet.17775 的 DOM（2026-12-18 16:18，只讀），這個 item 的 16 個下載連結全部在那一區，描述區沒有。頁面沒有那一區時不回任何連結（結束碼 3）。不收的編碼加上 `%25`。負對照：改回整頁 `a[href]`，新測試失敗。
- SKILL：Internet Archive 是另一個 `--landing` 入口，不取代開放版本網址的確認流程；item 頁不跑 `attempt`；`pdf:` 的 item 以使用者給的網址為準；記錄指定卷冊時一律核對；`tab-unchanged` 先找下載資料夾；借閱制只在結束碼 3 與分頁沒有顯示 PDF 時交給使用者，結束碼 1、6、8、9 照表。
- `docs/rulings/mcp-cli-parity.md` 的 fulltext 那一格補記契約 14。
- `fetch` 路徑層的結束碼 3 測試開成 follow-up。

## 對使用者的影響

- 本機的 `akashic` CLI 要重建才有新行為；重建之前，新的 SKILL 第 0 步會擋下印 13 的 CLI。MCP server 不受影響（`fetch` 只在 CLI）。
- 有 DOI 的期刊論文流程不變。

## 沒有做的

- 書的身分確認規則（#872）、沒有 DOI 的一般路徑（#782、#842）、連結直接觸發下載時 `fetch` 的判讀（#865）。
- 其他典藏站；OCR 文字檔與其他格式（#881）。
- 沒有替實測的那一本建 work，也沒有把檔連回條目。
