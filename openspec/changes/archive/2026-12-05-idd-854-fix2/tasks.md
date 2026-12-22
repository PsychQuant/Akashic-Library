## 1. 釘字測試先寫（修正前要失敗）

- [x] 1.1 在 Tests/AkashicCLITests/ArxivPublishedVersionProseTests.swift 新增或加強測試：第 0 步、Crossref 入門條件、spec 補回的回報契約與情境、戳記編號只在確認後才用；並把第 2 輪列 9 指出只釘一半的幾支（第一作者、年份、乾跑分類、確認後才存、五種結局、形狀不合）改成釘整句或整列。驗收：`swift test --filter ArxivPublishedVersionProseTests` 在改文字之前有 6 支失敗

## 2. 程序與兩個 skill 的文字

- [x] 2.1 work-sources.md：新增〈第 0 步：先取預印本自己的書目〉；來源 2 改用第 0 步同一個回應；Crossref 列加入門條件；反向驗證表的標題、第一作者、年份三列改以第 0 步為基準；觸發條件第 4 列與〈取 arXiv 編號〉寫明戳記編號只在檔已確認是這一篇時才用；〈結局〉的「查完沒有候選」與「沒有查完」補上新的情形。驗收：測試全過（spec 那一支除外，它在封存後才過）
- [x] 2.2 akashic-bootstrap/SKILL.md：第 2 步摘要加第 0 步與入門條件、戳記那一句改成確認後才用；乾跑範例的 lee2023preprint 改寫成手上沒有檔時的回報、chen2024arxiv 寫出 Crossref 回傳都沒過入門條件。驗收：同上
- [x] 2.3 akashic-fetch-fulltext/SKILL.md：第 1 步提到第 0 步；第 6 步戳記那一段改成確認後才用；第 7 步回報列出「依規則不查」。驗收：同上

## 3. 版號與紀錄

- [x] 3.1 plugin/CHANGELOG.md 與 changelog/2026-12-04-arxiv-published-version-854.md 加 verify 第 2 輪之後的修正；.githooks/plugin-shell-versions.txt 最後一列的摘要更新成守衛算出的值。驗收：`bash .githooks/run-guards.sh` 結束碼 0
