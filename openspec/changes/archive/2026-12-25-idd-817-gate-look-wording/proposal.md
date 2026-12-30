## Problem

#802 verify 留下的措辭（#817 第 1、3 項與 2026-11-21 留言的第 8 列），規格 `fulltext-gate-look` 有兩句與程式的分法不完全對齊：

- `An Atypon showLogin path segment SHALL have the look of a login page` 的括號讀起來是完整列舉，列了三處；`FulltextFetch` 在等完 PDF 連結之後的重判（`followThePagesOwnLink` 呼叫 `judgedArticlePage`）同樣在導航之前以 `(login page)` 整批暫停，括號沒有列。resume 那一處也沒有寫明只在分頁回答成落定的網頁時成立（`watchOnSite`：PDF 先交接，讀不到的交給 `judgeUnreadable`）。
- `An unreadable same-site tab with a human-check marker at a login path SHALL pause the run` 的「such a marker」沒有說是 service marker；`judgeUnreadable` 這一步只看 `BotSignals.serviceMarker`，標題裡的一般暫停字樣不算。

## Root Cause

括號寫成封閉列舉，而程式導航之前判頁面的地方不只一處、分散在幾個函式，逐處抄進規格的句子兩次都沒抄齊（#777、#802）。第二句沿用上文的「such」，指涉沒有寫出來。

## Proposed Solution

- 第一句改成「at any point before navigating to the PDF link (for example …)」：規範的是「導航之前」這個條件，括號只舉例；例子加上「等完 PDF 連結之後的重判」，resume 那一例寫明「once it answers as a settled web page」。
- 第二句改成「also matches a service marker that pauses the whole run」。

## Non-Goals

- 不改程式、測試、SKILL、plugin 殼；契約版本不變。
- 不新增或改動 Scenario、Example。
- 不改 `openspec/changes/archive/` 底下既有的封存檔。

## Success Criteria

- 主規格這兩條 requirement 的 Scenario 與 Example 原樣保留，只有上面兩句改變。

## Impact

- Affected specs: fulltext-gate-look
- Affected code:
  - Modified: openspec/specs/fulltext-gate-look/spec.md（經 archive 併回）, changelog/2026-11-16-fulltext-gate-look-wording-802.md, changelog/2026-11-04-b49-fulltext-613.md
  - New: (none)
  - Removed: (none)
