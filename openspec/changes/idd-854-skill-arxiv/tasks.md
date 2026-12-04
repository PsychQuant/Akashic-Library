## 1. 完整程序（work-sources.md）

- [x] 1.1 在 `plugin/skills/akashic-bootstrap/references/work-sources.md` 新增〈arXiv 預印本：查正式發表的版本〉：讀者照這一節就能判定要不要查（四個觸發條件）、依序查哪三個來源（每個來源寫明量過或沒量過，引 #844、#852）、怎麼反向驗證（四項各對什麼比、門檻、待人工判定的條件）、找到與沒找到各寫什麼、哪些寫入要先給使用者看乾跑。驗證：逐條對照 spec `arxiv-published-version` 的五條 requirement，每條都指得到這一節的某一句——The published-version lookup SHALL run on four triggers；The lookup SHALL read three sources in a fixed order through safari-browser；Every candidate DOI SHALL be reverse-verified against the preprint；A found published version SHALL be recorded beside the preprint, never merged into it；A lookup that finds nothing SHALL leave the work unchanged and say what was searched

## 2. 兩個 SKILL.md 的入口

- [ ] 2.1 `plugin/skills/akashic-bootstrap/SKILL.md`：第 2 步加一段，列出觸發條件、三個來源的順序、找到與沒找到的處置摘要並指到 1.1 那一節；第 4 步的乾跑清單加「正式版」與「沒找到」的列法。驗證：讀過 SKILL.md 的人不打開 work-sources.md 也知道何時要查、查哪三個、結果怎麼處置
- [ ] 2.2 `plugin/skills/akashic-fetch-fulltext/SKILL.md`：第 1 步把 arXiv 預印本列為觸發、第 4 步結束碼 5 讀首頁看到 arXiv 戳記也觸發、第 5 步預印本檔的 note 寫版本號與查詢結果、第 7 步回報列出正式版查詢結果，都指到 1.1 那一節。驗證：同 2.1，並確認沒有改到 `references/publishers.md`

## 3. 版號與紀錄

- [ ] 3.1 plugin 殼版號 0.13.21 → 0.13.22：`plugin/.claude-plugin/plugin.json`、`.githooks/plugin-shell-versions.txt` 接一列（摘要照守衛印出的值）、`plugin/CHANGELOG.md` 頂端一節、`changelog/2026-12-04-arxiv-published-version-854.md`。驗證：`akashic-guards plugin-shell-version` 通過
- [ ] 3.2 跑 `.githooks/run-guards.sh`，全部守衛通過（含規則覆蓋與 plugin 殼版號）。驗證：結束碼 0
