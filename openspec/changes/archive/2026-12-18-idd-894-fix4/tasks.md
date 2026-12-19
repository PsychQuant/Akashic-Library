## 1. 測試先寫

- [x] 1.1 （Requirement: The fetch command SHALL prefer the text-layer PDF link on an Internet Archive item page）Tests/AkashicKitTests/FulltextArchiveItemLinkTests.swift：假頁面加 `outside:`（下載區外的連結）與 `noSection:`，`querySelectorAll('section.item-download-options a[href]')` 只回下載區內的連結；新增 `testLinksOutsideTheDownloadSectionAreNotChosen`（標記 `spec-example: fulltext-archive-item-link / Links outside the download section are not chosen`）；`testOnlyThisItemsDownloadLinksArePreferred` 補 `%252F` 一列。驗收：改 `linkJS` 之前新測試與 `%252F` 一列失敗，既有測試通過
- [x] 1.2 （Requirement: The skill SHALL state how an Internet Archive item page is handled）既有的 SKILL 測試在改寫之後仍通過。驗收：改 SKILL 之後跑一次

## 2. 程式與文件

- [x] 2.1 [after: 1.1] `linkJS` 在 item 頁只看 `section.item-download-options a[href]`，不收 `%25`；型別註解跟著改。驗收：1.1 全過；改回整頁 `a[href]` 時新測試失敗
- [x] 2.2 [after: 2.1] SKILL〈Internet Archive 的 item 頁〉與第 146 行照規格改寫；publishers.md 記下 DOM 量測；`docs/rulings/mcp-cli-parity.md` fulltext 那一格補記契約 14；changelog 加修正輪 4 一節、plugin/CHANGELOG.md 跟著改。驗收：1.2 通過、內容審查

## 3. 檢查

- [x] 3.1 [after: 2.2] 版號表 0.13.25 那一列換成守衛算出的摘要；嚴格建置與相關測試。驗收：`bash .githooks/run-guards.sh` 結束碼 0；`swift build -Xswiftc -warnings-as-errors` 結束碼 0；Fulltext 相關測試沒有失敗
