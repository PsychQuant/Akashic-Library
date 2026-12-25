## 1. 規格措辭（#817 第 1、3 項）

ASSUMPTION: 兩條 requirement 的 Example 都已有帶 `spec-example` 標記的測試，這個 change 只改敘述句，不新增測試 task。

- [x] 1.1 Atypon showLogin 那一條：括號改成舉例、加「等完 PDF 連結之後的重判」、resume 寫明落定的網頁。驗證：對照 `FulltextFetch.swift` 的 `checkTheArticlePage`、`botCheckPage(beforeNavigation: true)`、`followThePagesOwnLink`、`resume` 的 `.article`
- [x] 1.2 讀不到的同站分頁那一條：「such a marker」改成「a service marker that pauses the whole run」。驗證：對照 `judgeUnreadable` 與 `BotSignals.serviceMarker`

## 2. changelog 措辭（#817 第 2 項與兩則留言）

- [x] 2.1 `changelog/2026-11-16-fulltext-gate-look-wording-802.md`：第 3、7、13、18、28、32、35 行
- [x] 2.2 `changelog/2026-11-04-b49-fulltext-613.md` 第 8 行：已裁決的「待使用者裁決」劃線，指向 #777 的 changelog
