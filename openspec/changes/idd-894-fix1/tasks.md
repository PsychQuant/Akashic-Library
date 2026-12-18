## 1. 測試先寫

- [ ] 1.1 （Requirement: The fetch command SHALL prefer the text-layer PDF link on an Internet Archive item page）Tests/AkashicKitTests/FulltextArchiveItemLinkTests.swift 的假頁面改成有 `querySelectorAll`、連結有 `hostname`／`pathname`、可放 `citation_pdf_url`；新增 `testOnlyThisItemsDownloadLinksArePreferred`（標記 `spec-example: fulltext-archive-item-link / Item page links that are not this item's files`，四列各一個斷言）與 `testTheItemPreferenceComesBeforeTheFormAndTheMetaTag`（標記 `spec-example: fulltext-archive-item-link / The item preference comes before the form and the meta tag`）。驗收：兩支在改 `linkJS` 之前失敗；既有三支在新的假頁面上仍通過
- [ ] 1.2 （Requirement: The skill SHALL state how an Internet Archive item page is handled）同一個測試檔：`testTheWorkComesBeforeTheFetch`（標記 `spec-example: fulltext-archive-item-link / The work comes before the fetch`）與 `testTheDescriptionNamesItemAddresses`（標記 `spec-example: fulltext-archive-item-link / The description names item addresses`）。驗收：兩支在改 SKILL 之前失敗

## 2. 程式與說明

- [ ] 2.1 [after: 1.1] `FulltextFetch.linkJS` 在 item 頁只在這個 item 的 `/download/<item>/` 底下先找 `_text.pdf`、再找 `.pdf`，比路徑不比整個 href，主機收 `archive.org` 與 `www.archive.org`。驗收：1.1 的測試、`FulltextJavaScriptTests` 與 Fulltext 相關測試全過；把限定 item 路徑的條件拿掉時 `testOnlyThisItemsDownloadLinksArePreferred` 失敗
- [ ] 2.2 `fulltext fetch` 與 `fulltext attempt` 的 `--landing` 說明不再寫「一律是 doi.org」，改成說明 DOI 落地頁與使用者給的 Internet Archive item 網址兩種。驗收：`.build/debug/akashic fulltext fetch --help` 與 `fulltext attempt --help` 的輸出（內容審查）
- [ ] 2.3 [after: 1.2] SKILL：description 加 archive.org 的 item 網址；第 2 步那一句只認 Internet Archive 的 item 網址；〈Internet Archive 的 item 頁〉改成先找或建 work、再 `akashic fulltext fetch`，這一節取代第 1、2 步，`take` 帶記錄的 `--title`、不帶 `--doi`，核對 `pdf:` 一行，借閱制與 `take` 的結果不寫成保證。驗收：1.2 的測試與 `testTheSkillSectionNamesTheItemAddressTheExcludedFilesAndTheHandOvers` 通過

## 3. 紀錄

- [ ] 3.1 changelog/2026-12-17-archive-org-item-pdf-with-text-894.md 加 verify 第 1 輪之後的一節（兩項 Blocking 與八項修正、第 1 輪 proposal 漏列的 `fulltext-window-lock` 與五個檔），兩處「另開 issue」補上 #895；publishers.md 同樣補上 #895；plugin/CHANGELOG.md 的 0.13.25 一節補一句。驗收：內容審查
- [ ] 3.2 [after: 2.3] 版號表 0.13.25 那一列換成守衛算出的摘要；嚴格建置與相關測試。驗收：`bash .githooks/run-guards.sh` 結束碼 0；`swift build -Xswiftc -warnings-as-errors` 結束碼 0；Fulltext 相關測試沒有失敗
