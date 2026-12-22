## 1. 測試先寫

- [x] 1.1 （Requirement: The fetch command SHALL prefer the text-layer PDF link on an Internet Archive item page）Tests/AkashicKitTests/FulltextArchiveItemLinkTests.swift 的假頁面：連結帶 `protocol`、`port`，相對連結以頁面主機解析、`href` 屬性保留原字串；`testOnlyThisItemsDownloadLinksArePreferred` 補相對連結、`http:`、大寫副檔名三列；新增 `testAnItemPageWithoutItsOwnPDFYieldsNoLink`（標記 `spec-example: fulltext-archive-item-link / Item pages that list no PDF of their own`，三列各一個斷言）。驗收：新增的三列與新測試在改 `linkJS` 之前至少各有一個斷言失敗；既有測試在新的假頁面上仍通過
- [x] 1.2 （Requirement: The skill SHALL state how an Internet Archive item page is handled）同一個測試檔：`testTheSectionStopsOnAPdfLineOutsideTheItem`（標記 `spec-example: fulltext-archive-item-link / The section stops on a pdf line outside the item`）。驗收：改 SKILL 之前失敗

## 2. 程式與文件

- [x] 2.1 [after: 1.1] `FulltextFetch.linkJS` 在 item 頁只看這個 item 的下載連結（https、預設埠號、同主機、`/download/<item>/`），先 `_text.pdf` 再 `.pdf`（分大小寫），都沒有就回空字串；型別註解跟著改。驗收：1.1 的測試、`FulltextJavaScriptTests` 與 Fulltext 相關測試全過；把「都沒有就回空字串」改回退回原本的順序時，`testAnItemPageWithoutItsOwnPDFYieldsNoLink` 失敗
- [x] 2.2 [after: 1.2] （Requirement: The fetch contract version SHALL be 14，以及上面那條 SKILL 的 requirement）SKILL 第 0 步版本 14 的描述與 `FulltextFetch.contractVersion` 的註解、〈Internet Archive 的 item 頁〉第 3、6 項照新行為改寫，寫明 `pdf:` 一行不在這個 item 的路徑底下時停下、不 save-pdf，以及有 PDF WITH TEXT 卻取到影像版時不存。驗收：1.2 的測試與既有 SKILL 測試通過
- [x] 2.3 publishers.md 的 Internet Archive 一列、changelog（第一條補指向修正輪的一句、加修正輪 2 一節、記下 fix1 proposal 的相對連結說法不成立）、plugin/CHANGELOG.md。驗收：內容審查

## 3. 檢查

- [x] 3.1 [after: 2.3] 版號表 0.13.25 那一列換成守衛算出的摘要；嚴格建置與相關測試。驗收：`bash .githooks/run-guards.sh` 結束碼 0；`swift build -Xswiftc -warnings-as-errors` 結束碼 0；Fulltext 相關測試沒有失敗
