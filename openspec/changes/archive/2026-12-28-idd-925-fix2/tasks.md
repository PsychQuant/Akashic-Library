## 1. 測試

- [x] 1.1 （Requirement: The rule SHALL define two states of an author attribution and how each is written）（Requirement: The kinds of clue SHALL be one closed list, kept in the rule）（Requirement: The rule SHALL hold the only table of what to write in each case）（Requirement: A batch attribution SHALL be limited to the works that a clue names）Tests/AkashicCLITests/AuthorAttributionProseTests.swift。驗收：對修正前的文字失敗

## 2. 文字

- [x] 2.1 [after: 1.1] 規則、`akashic-verify-person`、`akashic-promote-literals`、`akashic-bootstrap`、`akashic-cv`、`literal-first-then-key`
- [x] 2.2 [after: 2.1] CHANGELOG 與版號表

## 3. 檢查

- [x] 3.1 [after: 2.2] 驗收：1.1 的測試全過；`bash .githooks/run-guards.sh` 結束碼 0
