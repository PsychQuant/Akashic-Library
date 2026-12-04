## 1. 測試先行

- [x] 1.1 新增 `Tests/AkashicCLITests/ArxivPublishedVersionProseTests.swift`：每個 Example 一個測試、帶 `spec-example: arxiv-published-version / <Example title>` 標記，釘住五條 requirement（The published-version lookup SHALL run on four triggers；The lookup SHALL read three sources in a fixed order through safari-browser；Every candidate DOI SHALL be reverse-verified against the preprint；A found published version SHALL be recorded beside the preprint, never merged into it；A lookup that finds nothing SHALL leave the work unchanged and say what was searched）要求的文字。驗證：在修正前的文字上跑 `swift test --filter ArxivPublishedVersionProseTests`，除了 arXiv identifier shapes 與 Triggers are listed in the procedure and both skills 以外都失敗（實際 12 支裡 10 支失敗）

## 2. 修正文字

- [x] 2.1 `plugin/skills/akashic-bootstrap/references/work-sources.md`：停止規則照 issue Expected 1.3；DataCite 兩種關係都當候選；反向驗證加第一作者、年份基準取自 DataCite；五種結局（封閉列舉）；取號邊界與形狀不合的出口；乾跑分類只讓來源 1、2 以 DOI 對到正式版的補欄位直接寫；首頁戳記只判斷預印本；arXiv 檔通過確認才存。驗證：1.1 的測試通過
- [x] 2.2 `plugin/skills/akashic-bootstrap/SKILL.md` 第 2 步摘要與第 4 步乾跑列法、`plugin/skills/akashic-fetch-fulltext/SKILL.md` 第 1、5、6、7 步：fetch-fulltext 在第 1 步查、批次中不建條目、note 寫五種結局。驗證：1.1 的測試通過，讀 SKILL 散文的既有測試照樣通過

## 3. 紀錄與守衛

- [x] 3.1 `plugin/CHANGELOG.md`、`changelog/2026-12-04-arxiv-published-version-854.md` 照修正後的內容改；`.githooks/plugin-shell-versions.txt` 最後一列換成守衛印出的摘要。驗證：`akashic-guards plugin-shell-version` 通過
- [ ] 3.2 `bash .githooks/run-guards.sh` 結束碼 0
