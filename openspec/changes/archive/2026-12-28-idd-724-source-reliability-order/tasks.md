## 1. 測試先寫

- [x] 1.1 （Requirement: The rule SHALL order sources by the kind of question asked）（Requirement: Crawled aggregators SHALL be the lowest source）（Requirement: A statement that nothing was found SHALL carry its coverage）Tests/AkashicCLITests/SourceReliabilityOrderTests.swift：每個 Example 一個測試。驗收：改文字之前全部失敗

## 2. 文字

- [x] 2.1 [after: 1.1] 規則檔新增〈來源可靠度的排序〉；CHANGELOG 與版號表

## 3. 檢查

- [x] 3.1 [after: 2.1] 驗收：1.1 的測試全過；`bash .githooks/run-guards.sh` 結束碼 0
