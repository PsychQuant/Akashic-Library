## 1. 測試先寫（修正前要失敗）

- [x] 1.1 Tests/AkashicKitTests/IndexQueryTests.swift 新增測試，標記 `spec-example: author-search-filter / A surname returns the literal entry and the resolved entry`：在 fixture 之外加一筆 literal 作者 `Ada Ferrand` 的條目、一筆作者歸戶到 person `ferrand-ada`（名字 `Ada Ferrand`）的條目，重建 index 後以 author `Ferrand` 查詢，兩筆 citekey 都要回來。驗收：修正前這支失敗（只回 literal 那一筆）
- [x] 1.2 同檔新增測試，標記 `spec-example: author-search-filter / A variant name of the person matches`：person `ferrand-ada` 的名字為 `Ada Ferrand` 與 `Ada Ferrand-Lowe`，以 author `lowe` 查詢回傳歸戶那一筆。驗收：修正前失敗
- [x] 1.3 同檔新增測試，標記 `spec-example: author-search-filter / LIKE metacharacters in the value do not act as wildcards on names`：用既有 fixture（person 名字含 `Che`、`Chen`），以 author `c_e` 查詢回空。驗收：在修正後的 SQL 若 names 那一支綁定未 escape 的值，這支會失敗（注入一次確認，見 1.6）
- [x] 1.4 Tests/AkashicCLITests 下新增讀原始碼的測試（Swift 檔），標記 `spec-example: author-search-filter / The MCP description and the CLI help name person names and literals`：讀 Sources/akashic-mcp/Server.swift 的 `akashic_search` author 說明與 Sources/akashic/QueryCommands.swift 的 `--author` help，兩者都要提到 person key、已歸戶作者的 person 名字、literal。驗收：修正前失敗
- [x] 1.5 同一個測試檔新增測試，標記 `spec-example: author-search-filter / The bootstrap skill's step 1 says name search covers resolved authors`：讀 plugin/skills/akashic-bootstrap/SKILL.md 第 1 步那一節，要寫明 author 篩選以 person 的名字比對已歸戶作者、也比對 literal。驗收：修正前失敗

- [x] 1.6 同檔新增測試，標記 `spec-example: author-search-filter / A name containing a LIKE metacharacter is found by that text`：person `ferrand-ada` 的 variant 名為 `Ada_Ferrand`，以 author `a_f` 查詢回傳歸戶那一筆。驗收：修正後若拿掉 names 那一支的 ESCAPE，這支失敗；1.3 則在拿掉 names 那一支的 `escapeLike` 時失敗（兩個注入各做一次）

## 2. 修正

- [x] 2.1 （Requirement: The author filter SHALL match resolved authors by any of their person's names）Sources/AkashicQuery/QueryEngine.swift 的 `find`：author 條件加 `OR person_key IN (SELECT key FROM people WHERE lower(names) LIKE '%' || lower(?) || '%' ESCAPE '\')`，綁定 `escapeLike(author)`；`QueryFilter.author` 的註解寫三種條件。驗收：1.1–1.3 與既有 IndexQueryTests 全過
- [x] 2.2 （Requirement: The author filter descriptions SHALL state the three conditions）說明文字：Sources/akashic-mcp/Server.swift 的 author 說明、Sources/akashic/QueryCommands.swift 的 `--author` help、plugin/skills/akashic-bootstrap/SKILL.md 第 1 步、.claude/skills/akashic-cv/SKILL.md 那一句，改成三種條件。驗收：1.4、1.5 通過

## 3. 版號與紀錄

- [x] 3.1 plugin/.claude-plugin/plugin.json 的 version 0.13.22 → 0.13.23（binary_version 不動：MCP 的 release binary 要另外發版）；plugin/CHANGELOG.md 加一節、changelog/2026-12-05-author-filter-person-names-720.md 寫細節，寫明要重建本機 `akashic` CLI 與 MCP server 才生效；.githooks/plugin-shell-versions.txt 加一列，摘要用守衛算出的值。驗收：`bash .githooks/run-guards.sh` 結束碼 0
