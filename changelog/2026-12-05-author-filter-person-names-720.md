# #720：`akashic_search` 的 author 篩選也比對已歸戶作者的名字

`akashic_search(author:)`（CLI `akashic query --author`）共用 `QueryEngine.find` 的 author 條件。這個條件原本只有兩支：person key 整串相同，或未歸戶 literal 的子字串。index 寫入已歸戶作者時，`authors` 表那一列只有 `person_key`、`literal` 是 NULL，名字另外寫在 `people(key, names)`；條件從不讀 `people`，所以已歸戶作者用名字查不到。歸戶做得越完整，用名字查到的越少，`akashic-bootstrap` 第 1 步「寫入前先查」因此會把已存在的條目判成「store 沒有」。規格：capability `author-search-filter`（Spectra change `idd-720-bug-akashic-search-author-literal`）。

## 改了什麼

- `Sources/AkashicQuery/QueryEngine.swift`：author 條件加一支 `person_key IN (SELECT key FROM people WHERE lower(names) LIKE …)`，沿用 `escapeLike` 與 `ESCAPE '\'`；person key 完全命中與 literal 子字串兩支保留。大小寫規則與 literal 那一支相同（SQLite `lower()`，只摺疊 ASCII）。
- 說明文字：`akashic_search` 的 author 說明（`Sources/akashic-mcp/Server.swift`）、`--author` 的 help（`Sources/akashic/QueryCommands.swift`）、`QueryFilter.author` 的註解、`akashic-bootstrap` 第 1 步、repo 內 `akashic-cv` skill 那一句，都寫成「person key 完全命中，或姓名子字串（已歸戶作者比對 person 的所有名字，未歸戶作者比對 literal）」。
- 測試：`IndexQueryTests` 四支（同一個姓分別在 literal 作者與已歸戶作者、variant 名、萬用字元不當萬用字元、名字含萬用字元時照字面找得到），`AuthorSearchFilterProseTests` 兩支釘住說明文字。兩支萬用字元測試各以一個注入確認會紅（拿掉 names 那一支的 `ESCAPE`、names 那一支綁定未 escape 的值）。

## verify 第 1 輪之後（修正輪 1，change `idd-720-fix1`）

- **名字以單一名字為單位比對**：`people.names` 以 LF 接起各名字，第 1 版對整欄做 LIKE，含換行的查詢值會跨過兩個名字的接縫命中；沒有名字的 person 存成空字串，空查詢值會從名字那一支命中。現在查詢值的 UTF-8 含 LF 時不比對名字，名字那一支另加 `names <> ''`。index 讀端（`GraphBuilder.personLabel`）本來就以 LF 切名字，所以不含 LF 的子字串必定落在單一名字之內。看 UTF-8 位元組而不是 `Character`：Swift 把 CRLF 當成一個 `Character`。
- **不改 index schema**：逐名的表要升 `schemaVersion`；CLI 與 MCP 共用同一個 index 檔，而 MCP 要等下一次 release，兩邊會輪流把 index 判成過期而重建。名字本身含 LF 的 person 不在範圍：index 已把 LF 當名字分隔符。
- **說明文字**：MCP 說明與 `akashic-bootstrap` 第 1 步改寫成「僅 ASCII 字母不分大小寫」（SQLite `lower()`）；第 1 步加上 MCP binary 的條件與舊版的查法；`akashic-cv` 改用 `akashic person <key>` 算篇數（`--author` 也比對名字與 literal，會算進別人）。
- **測試**：新增跨名字、無名字、`%` 與反斜線三支；萬用字元的正例與負例改用自建的虛構 fixture（正例的空格名字屬另一個 person）。五個注入各讓至少一支測試失敗：拿掉名字那一支的 `ESCAPE`、名字那一支綁定未 escape 的值、拿掉 LF 判斷、拿掉 `names <> ''`、把 LF 判斷改成 `Character` 的 `contains`。

## 對使用者的影響

- 用姓查時，已歸戶作者的條目現在也會回來，結果可能比以前多。
- 本機的 `akashic` CLI 要重建才有新行為。MCP server 用的是 `binary_version` 指定的 release binary；這次沒有發版、沒有改 `binary_version`，MCP 要等下一次 release。

## 沒有改的

- 團體作者（`organization_key`）用名字或 key 都查不到：index 沒有 organization 的名字表（#862）。
- person key 的子字串比對：key 照舊要整串相同。
