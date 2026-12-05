# #720：`akashic_search` 的 author 篩選也比對已歸戶作者的名字

`akashic_search(author:)`（CLI `akashic query --author`）共用 `QueryEngine.find` 的 author 條件。這個條件原本只有兩支：person key 整串相同，或未歸戶 literal 的子字串。index 寫入已歸戶作者時，`authors` 表那一列只有 `person_key`、`literal` 是 NULL，名字另外寫在 `people(key, names)`；條件從不讀 `people`，所以已歸戶作者用名字查不到。歸戶做得越完整，用名字查到的越少，`akashic-bootstrap` 第 1 步「寫入前先查」因此會把已存在的條目判成「store 沒有」。規格：capability `author-search-filter`（Spectra change `idd-720-bug-akashic-search-author-literal`）。

## 改了什麼

- `Sources/AkashicQuery/QueryEngine.swift`：author 條件加一支 `person_key IN (SELECT key FROM people WHERE lower(names) LIKE …)`，沿用 `escapeLike` 與 `ESCAPE '\'`；person key 完全命中與 literal 子字串兩支保留。大小寫規則與 literal 那一支相同（SQLite `lower()`，只摺疊 ASCII）。
- 說明文字：`akashic_search` 的 author 說明（`Sources/akashic-mcp/Server.swift`）、`--author` 的 help（`Sources/akashic/QueryCommands.swift`）、`QueryFilter.author` 的註解、`akashic-bootstrap` 第 1 步、repo 內 `akashic-cv` skill 那一句，都寫成「person key 完全命中，或姓名子字串（已歸戶作者比對 person 的所有名字，未歸戶作者比對 literal）」。
- 測試：`IndexQueryTests` 四支（同一個姓分別在 literal 作者與已歸戶作者、variant 名、萬用字元不當萬用字元、名字含萬用字元時照字面找得到），`AuthorSearchFilterProseTests` 兩支釘住說明文字。兩支萬用字元測試各以一個注入確認會紅（拿掉 names 那一支的 `ESCAPE`、names 那一支綁定未 escape 的值）。

## 對使用者的影響

- 用姓查時，已歸戶作者的條目現在也會回來，結果可能比以前多。
- 本機的 `akashic` CLI 要重建才有新行為。MCP server 用的是 `binary_version` 指定的 release binary；這次沒有發版、沒有改 `binary_version`，MCP 要等下一次 release。

## 沒有改的

- 團體作者（`organization_key`）用名字或 key 都查不到：index 沒有 organization 的名字表（#862）。
- person key 的子字串比對：key 照舊要整串相同。
