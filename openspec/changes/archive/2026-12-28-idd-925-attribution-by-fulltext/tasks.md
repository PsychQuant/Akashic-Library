## 1. 測試先寫

- [x] 1.1 （Requirement: The source-of-truth rule SHALL name the work's own full text as the basis of an author attribution）（Requirement: The rule SHALL define two states of an author attribution and how each is written）（Requirement: The kinds of clue SHALL be one closed list, kept in the rule）Tests/AkashicCLITests/AuthorAttributionProseTests.swift：每個 Example 一個測試。驗收：改文字之前全部失敗

## 2. 文字

- [x] 2.1 [after: 1.1] `plugin/rules/source-of-truth-over-consent.md`：表格拆列、〈作者歸屬的兩種狀態〉、〈線索的種類〉
- [x] 2.2 [after: 2.1] `akashic-verify-person` 的 SKILL 與 `verification-traps.md`
- [x] 2.3 [after: 2.1] `person-sources.md`、`akashic-cv`、`akashic-promote-literals`、`literal-first-then-key`
- [x] 2.4 [after: 2.3] plugin 殼升版、版號表、CHANGELOG

## 3. 檢查

- [x] 3.1 [after: 2.4] 驗收：1.1 的測試全過；`bash .githooks/run-guards.sh` 結束碼 0
