## Problem

版面寫了 `issue.position`（頁面說自己是第幾頁、共幾頁），卻沒有 `issue.more`（其他頁的連結）時，`read` 只讀第一頁就把這一期記成 `read`，`layout --check` 也印 `ok`（#999）。

## Root Cause

`readIssue` 只在版面有 `issue.more` 時才看總頁數；`JournalLayout.parse` 也只在那時才檢查 `issue.position` 的寫法。

## Proposed Solution

- 讀得到總頁數就用它；大於 1 而版面沒有 `issue.more` 時以 5 停下，訊息點名 `issue.more`，不寫這一期的那一行。
- 有寫 `issue.position` 就檢查它的寫法，不只在有 `issue.more` 時。

## Non-Goals

- 版面兩欄都沒寫、頁面也沒有印共幾頁時，不猜有沒有別頁：`journal-toc.md` 已經要求逐篇比對與對照資料庫。

## Success Criteria

- `Page 1 of 2`、20 篇、版面沒有 `issue.more`：結束碼 5，沒有那一行；`Page 1 of 1` 照常讀完。

## Impact

- Affected specs: `journal-catalog`
- Affected code:
  - New: (none)
  - Modified: Sources/AkashicSkillTools/JournalContentsReader.swift, Sources/AkashicSkillTools/JournalLayout.swift, Sources/akashic/JournalTocCommands.swift, Tests/AkashicKitTests/JournalPageBeforeTests.swift, plugin/skills/akashic-venue-works/references/journal-toc.md
  - Removed: (none)
