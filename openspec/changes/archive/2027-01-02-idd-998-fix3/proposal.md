## Why

第 3 輪驗證（#998）找到兩項輕微的：重新載入之前的停頓，分頁若被換到別期，那次請求其實是換頁，卻把換頁之前的紀錄忘掉，仍會記錯期；規格有一句過時。把「停頓中分頁被換走」加進隨機測試之後，又找到一條原本就有的：兩次讀取之間被換走時，第二次讀取不看分頁在哪裡，會把別期的文章記下來。

## What Changes

- 送出請求之前分頁就在這個網址，才算重新載入、才忘掉換頁之前的文章。不是的話再重新載入一次；兩次都被換走就以 5 停下，不記錄。
- 第二次讀取之前確認分頁還在這一頁；被換走就重新過去，沒動就不多發請求。

## Non-Goals

- 讀取的那一兩秒之內分頁才被換走：擋不住，與換頁的那一瞬間相同。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `journal-catalog`: 改兩條要求（狀態、讀取）

## Impact

- Affected specs: `journal-catalog`
- Affected code:
  - New: (none)
  - Modified: Sources/AkashicSkillTools/JournalContentsReader.swift, Tests/AkashicKitTests/JournalPageBeforeTests.swift, Tests/AkashicKitTests/JournalTocFakes.swift, plugin/skills/akashic-venue-works/references/journal-toc.md, changelog/2027-01-02-journal-toc-page-before-998.md, .githooks/plugin-shell-versions.txt
  - Removed: (none)
