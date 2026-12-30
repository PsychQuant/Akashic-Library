## 1. 測試先寫

- [x] 1.1 （Requirement: The list of a journal's articles SHALL come from the journal's own website）（Requirement: Every issue SHALL have a state）（Requirement: The pages SHALL be read one at a time with random pauses）（Requirement: Field values SHALL be checked against the article itself）Tests/AkashicCLITests/JournalCatalogProseTests.swift：每個 Example 一個測試。驗收：改文字之前全部失敗

## 2. 文字

- [x] 2.1 [after: 1.1] `references/journal-toc.md` 與 `SKILL.md`
- [x] 2.2 [after: 2.1] `site-access.md` 的 Cambridge Core 一節、規則 (c) 列
- [x] 2.3 [after: 2.2] CHANGELOG 與版號表

## 3. 檢查

- [x] 3.1 [after: 2.3] 驗收：1.1 的測試全過；`bash .githooks/run-guards.sh` 結束碼 0
