## 1. 測試

- [x] 1.1 （Requirement: The list of a journal's articles SHALL come from the journal's own website）（Requirement: Every issue SHALL have a state）（Requirement: The pages SHALL be read one at a time with random pauses）（Requirement: Field values SHALL be checked against the article itself）（Requirement: What a catalogue collects SHALL be decided by content）（Requirement: A new catalogue SHALL record where it was read from）Tests/AkashicCLITests/JournalCatalogProseTests.swift。驗收：對修正前的文字失敗

## 2. 文字

- [x] 2.1 [after: 1.1] `akashic-venue-works` 的 SKILL.md、journal-toc.md、site-access.md 與規則第 4 條
- [x] 2.2 [after: 2.1] CHANGELOG 與版號表

## 3. 檢查

- [x] 3.1 [after: 2.2] 驗收：1.1 的測試全過；`bash .githooks/run-guards.sh` 結束碼 0
