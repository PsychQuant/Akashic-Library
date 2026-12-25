## 1. 規格措辭（#817 第 1 項，維護者 2026-12-25 裁決「逐一列齊」）

ASSUMPTION: 這條 requirement 的 Example 都已有帶 `spec-example` 標記的測試，這個 change 只改敘述句，不新增測試 task。

- [x] 1.1 Atypon showLogin 那一條：括號拿掉「for example」，列出五處，補上判過之後網址變了再看的那一處。驗證：對照 `FulltextFetch.swift` 裡 `botCheckPage(site, beforeNavigation: true)`、`judgedArticlePage`、`checkTheArticlePage`、`requireTheJudgedPage` 的每一個呼叫；封存後主規格這一句與 delta 一字不差

## 2. changelog 措辭（#817 verify 第 1 輪）

- [x] 2.1 `changelog/2026-11-16-fulltext-gate-look-wording-802.md` 第 7 行：寫明「都沒有列」說的是 #802 改完時的括號，#817 列齊成五處
- [x] 2.2 同檔〈#817 的更正〉：補上 #802 verify 第 2 輪併進 #817 的兩項（resume 只在落定的網頁時成立、b49 changelog 第 8 行劃線），以及 `idd-817-fix1`
