## 1. 測試先寫

- [ ] 1.1 （Requirement: The fetch command SHALL prefer the text-layer PDF link on an Internet Archive item page）Tests/AkashicKitTests/FulltextArchiveItemLinkTests.swift：假頁面照瀏覽器把 https 的 `:443` 正規化成空的 `port`；`testOnlyThisItemsDownloadLinksArePreferred` 補 `:8443`、`:443`、`%2F` 三列。驗收：`%2F` 那一列在改 `linkJS` 之前失敗，`:8443` 與 `:443` 兩列通過
- [ ] 1.2 （Requirement: The skill SHALL state how an Internet Archive item page is handled）新增 `testTheSectionHandsOverExitThreeOnAnItemPage`（標記 `spec-example: fulltext-archive-item-link / The section hands over exit 3 on an item page`）。驗收：改 SKILL 之前失敗

## 2. 程式與文件

- [ ] 2.1 [after: 1.1] `linkJS` 在 item 前綴之後的路徑含 `%2F`、`%5C`（不分大小寫）時不收那個連結；型別註解跟著改。驗收：1.1 全過；拿掉這個條件時 `%2F` 那一列失敗
- [ ] 2.2 [after: 1.2] SKILL〈Internet Archive 的 item 頁〉：第 1 項寫明 `fetch` 與 `attempt` 的 `--landing`；第 3 項改寫影像版那一點（照常往下、晚出現的見 #896）、加分冊核對；第 4 項寫明結束碼 3 交給使用者、不走〈一層層按〉；第 6 項跟著改。驗收：1.2 與既有 SKILL 測試通過
- [ ] 2.3 changelog 更正第 13 列的駁回理由、加修正輪 3 一節；plugin/CHANGELOG.md 跟著改。驗收：內容審查

## 3. 檢查

- [ ] 3.1 [after: 2.3] 版號表 0.13.25 那一列換成守衛算出的摘要；嚴格建置與相關測試。驗收：`bash .githooks/run-guards.sh` 結束碼 0；`swift build -Xswiftc -warnings-as-errors` 結束碼 0；Fulltext 相關測試沒有失敗
