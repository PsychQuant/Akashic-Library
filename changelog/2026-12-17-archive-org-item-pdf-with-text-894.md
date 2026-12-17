# #894：`fetch` 在 Internet Archive 的 item 頁先選帶文字層的 PDF

使用者給 `https://archive.org/details/<item>` 要全文時，`akashic fulltext fetch` 取頁面上第一個符合的 PDF 連結。item 頁同時列出影像版 PDF 與帶文字層的 PDF WITH TEXT（檔名結尾 `_text.pdf`），影像版在前，所以取到的是影像版。skill 也沒有讓 agent 改按另一個連結的入口：〈一層層按〉的入口是封閉的五種，`fetch` 找得到連結的頁面不在其中。

使用者 2026-12-17 的決定：在 `linkJS` 加一條只對 item 頁生效的偏好（診斷的做法 A）；只處理 Internet Archive；取 PDF WITH TEXT，不另取 OCR 文字檔；公開可下載的不逐本問。

## 改了什麼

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

入口是使用者給的 item 網址，Safari 的個人 profile，這一輪的建置（契約 14），safari-browser v2.9.0-5-g87712b1。

- `fetch`：結束碼 7 `pdf-shown`；`attempt: archive.org 1/10`；`pdf:` 一行是 `archive.org/download/<item>/<檔名>_text.pdf`；分頁轉到 `dn<數字>.ca.archive.org` 並顯示 PDF。
- 起點那一段：`by=mark`（轉址後記號還在），`dialog=unknown`。
- `save-pdf`：成功，`source=tab`，29,114,493 位元組、669 頁；下載資料夾沒有新檔。
- `take`：結束碼 5（`title_match` 是 `exact`，`doi_state` 是 `absent`）。檔案有文字層。
- item 頁登記出版年 1949；掃描檔的書名頁印 Second Edition，版權頁印 1949 與 1960。
- 沒有按任何東西，沒有出現驗證頁或登入頁。
- 照 SKILL 起點那一段的原文跑時，其中的 `rm -f "$D/$K.clicked" …` 被 Claude Code 內建的安全檢查拒絕一次；這次改成不刪檔的寫法。處置另開 issue。

沒有量到：只有影像版的 item、借閱制的 item、超過 50 MB 的檔、轉址到的主機是否每次相同、同一天連續取幾本之後有沒有起疑訊號。

## 對使用者的影響

- 本機的 `akashic` CLI 要重建才有新行為；重建之前，新的 SKILL 第 0 步會擋下印 13 的 CLI。MCP server 不受影響（`fetch` 只在 CLI）。
- 有 DOI 的期刊論文流程不變。

## 沒有做的

- 書的身分確認規則（#872）、沒有 DOI 的一般路徑（#782、#842）、連結直接觸發下載時 `fetch` 的判讀（#865）。
- 其他典藏站；OCR 文字檔與其他格式（#881）。
- 沒有替實測的那一本建 work，也沒有把檔連回條目。
