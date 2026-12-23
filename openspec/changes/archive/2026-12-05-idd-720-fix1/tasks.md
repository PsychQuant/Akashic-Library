## 1. 測試先寫（修正前要失敗）

- [x] 1.1 Tests/AkashicKitTests/IndexQueryTests.swift：`testAuthorValueSpanningTwoNamesDoesNotMatch`（標記 `spec-example: author-search-filter / A value spanning two names does not match`）與 `testAuthorPersonWithoutNamesIsNotMatchedThroughNames`（標記 `spec-example: author-search-filter / A person without names is not matched through names`）。驗收：在 49646eb1 的 `find` 上兩支都失敗
- [x] 1.2 同檔：`testAuthorNameMatchEscapesLikeWildcards` 改用自建的 `Ada Cree`（先確認 `cree` 查得到）；`testAuthorNameWithLikeMetacharacterIsFoundByThatText` 的空格名字屬另一個 person；新增 `testAuthorNamePercentAndBackslashAreFoundByThatText`（標記 `spec-example: author-search-filter / Percent and backslash in a name are found by that text`）。驗收：三支在修正前後都過，且拿掉 names 那一支的 `escapeLike` 時前兩支至少一支失敗
- [x] 1.3 Tests/AkashicCLITests/AuthorSearchFilterProseTests.swift：needles 加「姓名子字串」；CLI 那支只取 `@Option(` 宣告那一行的 help；新增三支，標記 `spec-example: author-search-filter / The descriptions limit case-insensitivity to ASCII letters`、`... / Step 1 says which MCP binary has name search for resolved authors`、`... / The CV skill counts a person's works by person key`。bootstrap 第 1 步的比對排除 fenced code。驗收：新增的三支在修改文字前失敗

## 2. 修正

- [x] 2.1 （Requirement: The author filter SHALL match resolved authors by any of their person's names）Sources/AkashicQuery/QueryEngine.swift 的 `find`：查詢值的 UTF-8 含 LF 時不加名字那一支；名字那一支加 `names <> ''`；`QueryFilter.author` 的註解寫單一名字與 ASCII。驗收：IndexQueryTests 全過
- [x] 2.2 （Requirement: The author filter descriptions SHALL state the three conditions）Sources/akashic-mcp/Server.swift 的 author 說明與 plugin/skills/akashic-bootstrap/SKILL.md 第 1 步寫「僅 ASCII 字母不分大小寫」；第 1 步加 MCP binary 的條件與「舊版用名字查不到時再用 person key 查」；.claude/skills/akashic-cv/SKILL.md 改用 `akashic person <key>` 算著作數。驗收：AuthorSearchFilterProseTests 全過

## 3. 紀錄與版號

- [x] 3.1 plugin/CHANGELOG.md 與 changelog/2026-12-05-author-filter-person-names-720.md 加修正輪 1；.githooks/plugin-shell-versions.txt 的 0.13.23 那一列換成守衛算出的摘要（同一條 branch 還沒推上 main，不再升版）。驗收：`bash .githooks/run-guards.sh` 結束碼 0
