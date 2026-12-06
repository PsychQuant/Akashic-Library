## 1. 測試先寫

- [x] 1.1 （Requirement: The author filter SHALL match resolved authors by any of their person's names）Tests/AkashicKitTests/IndexQueryTests.swift：`testAuthorValueSpanningTwoNamesDoesNotMatch` 拿掉 CRLF 斷言；新增 `testAuthorCRLFValueDoesNotMatchAcrossCRLFSeam`（標記 `spec-example: author-search-filter / A value with a carriage return and line feed does not match across a CR LF seam`）與 `testAuthorValueWithLineFeedStillMatchesLiteral`（標記 `spec-example: author-search-filter / A value with a line feed still matches a literal author`）。驗收：兩支在現行程式上通過；CR LF 那支在 LF 判斷改用 `Character` 的 `contains("\n")`（真的換行字元）時失敗；literal 那支在「含 LF 時整個 author 條件回空」的注入下失敗
- [x] 1.2 Tests/AkashicCLITests/AuthorSearchFilterProseTests.swift：CLI help 只認去掉前導空白後以 Option 屬性開頭的那一行；akashic-cv 計數行要含 `akashic person <person-key>`；bootstrap 第 1 步的 needles 換成新說法（舊版 key 完全命中、只比對未歸戶的 literal、沒有確認到要找的那一篇、再用 person key 查一次）。驗收：第 1 步那支在改文字前失敗

## 2. 文字

- [x] 2.1 （Requirement: The author filter descriptions SHALL state the three conditions）plugin/skills/akashic-bootstrap/SKILL.md 第 1 步改寫舊版 binary 那一段。驗收：AuthorSearchFilterProseTests 全過

## 3. 紀錄與版號

- [x] 3.1 changelog/2026-12-05-author-filter-person-names-720.md：更正修正輪 1「注入 E 讓測試失敗」那一句並加修正輪 2；plugin/CHANGELOG.md 加一行；.githooks/plugin-shell-versions.txt 的 0.13.23 那一列換成守衛算出的摘要。驗收：`bash .githooks/run-guards.sh` 結束碼 0
