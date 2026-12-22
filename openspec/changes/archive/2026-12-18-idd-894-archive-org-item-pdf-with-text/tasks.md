## 1. 測試先寫

- [x] 1.1 （Requirement: The fetch command SHALL prefer the text-layer PDF link on an Internet Archive item page）新檔 Tests/AkashicKitTests/FulltextArchiveItemLinkTests.swift，照 `FulltextJavaScriptTests.testTheSnippetsEvaluateOnAStubDocument` 的做法在 JavaScriptCore 的假 `document` 與 `location` 上執行 `FulltextFetch.linkJS`。`testItemPageWithBothFilesYieldsTheTextLayerPDF`（標記 `spec-example: fulltext-archive-item-link / An item page with both files yields the text-layer PDF`）。驗收：改 `linkJS` 之前這一支失敗，回的是影像版的網址
- [x] 1.2 [after: 1.1] 同一個測試檔：`testItemPageWithOnlyTheImagePDFYieldsThatPDF`（標記 `spec-example: fulltext-archive-item-link / An item page with only the image PDF yields that PDF`）與 `testPagesThatAreNotItemPagesKeepTheOldOrder`（標記 `spec-example: fulltext-archive-item-link / Pages that are not item pages keep the old order`，三列各一個斷言）。驗收：兩支在改 `linkJS` 之前與之後都通過；把偏好的條件拿掉主機或路徑的判斷時 `testPagesThatAreNotItemPagesKeepTheOldOrder` 失敗
- [x] 1.3 （Requirement: The fetch contract version SHALL be 14）Tests/AkashicKitTests/FulltextLoginLookRulingsTests.swift 的契約版本測試改成 14，標記改成 `spec-example: fulltext-gate-look / Skill and CLI agree on contract 14`。驗收：改 `contractVersion` 與 SKILL 第 0 步之前這一支失敗
- [x] 1.4 （Requirement: The skill SHALL state how an Internet Archive item page is handled）Tests/AkashicKitTests/FulltextArchiveItemLinkTests.swift：`testTheSkillSectionNamesTheItemAddressTheExcludedFilesAndTheHandOvers`（標記 `spec-example: fulltext-archive-item-link / The section names the item address, the excluded files and the hand-overs`）讀 SKILL.md 的〈Internet Archive 的 item 頁〉一節，斷言含規格 Example 列的六個字串。驗收：加那一節之前這一支失敗

## 2. 程式

- [x] 2.1 [after: 1.2] `FulltextFetch.linkJS` 在頁面主機恰為 `archive.org`、路徑以 `/details/` 開頭時先回第一個 `a[href$="_text.pdf"]`，其餘情形照原本的順序；`hasLinkJS` 不動；五段注入的 JS 仍然都能當運算式解析。驗收：1.1、1.2 的測試與 `FulltextJavaScriptTests` 全過
- [x] 2.2 [after: 1.3] `FulltextFetch.contractVersion` 是 14，型別註解寫明版本 14 的意思；`akashic fulltext contract` 印 `fulltext-contract 14`。驗收：`swift build --product akashic` 之後 `.build/debug/akashic fulltext contract` 印 `fulltext-contract 14`

## 3. skill 與實測

- [x] 3.1 [after: 2.2] plugin/skills/akashic-fetch-fulltext/SKILL.md 第 0 步要求契約版本至少 14 並加一句版本 14 的意思；第 2 步「`--landing` 一律是 `https://doi.org/<DOI>`」補上使用者給定的 item 網址這一種。驗收：1.3 的測試通過
- [x] 3.2 [after: 2.1] 在真的 Safari 上對 `https://archive.org/details/dli.ernet.17775` 跑一次 `akashic fulltext fetch`（用這次建置的 binary）→ 取檔 → `akashic fulltext take`，記下每一步的結束碼、stdout 的 `handover:`／`attempt:` 行、導航之後分頁的主機與是否顯示 PDF、取得的檔的頁數。驗收：紀錄寫在 changelog 的實測一節，量不到的項目寫明沒有量到
- [x] 3.3 [after: 3.2] SKILL.md 新增〈Internet Archive 的 item 頁〉一節，內容照規格那一條 requirement 列的七項，Safari 的行為只寫 3.2 量到的。驗收：1.4 的測試通過
- [x] 3.4 [after: 3.2] plugin/skills/akashic-fetch-fulltext/references/publishers.md 規則表加 archive.org 一列，並加一節記 3.2 的實測（日期、篇數、每一步的結果）。驗收：內容與 3.2 的紀錄逐項一致（內容審查）

## 4. 紀錄與版號

- [x] 4.1 [after: 3.4] changelog/2026-12-17-archive-org-item-pdf-with-text-894.md 寫改了什麼、為什麼、實測結果與沒有做的事；plugin/CHANGELOG.md 加一行；plugin 殼版號升一號，.githooks/plugin-shell-versions.txt 加上守衛算出的摘要。驗收：`bash .githooks/run-guards.sh` 結束碼 0
- [x] 4.2 [after: 4.1] 嚴格建置與全套測試。驗收：`swift build -Xswiftc -warnings-as-errors` 結束碼 0；`swift test` 沒有失敗
