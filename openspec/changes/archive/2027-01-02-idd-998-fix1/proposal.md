## Why

第 1 輪驗證（#998）找到 9 項，3 項要修才能合併。其中一項是這次改動造成的退步：文章和換頁之前相同就停下，所以清單上有一個連結通往別期時，被連到的那一期永遠讀不到。從內容分不出「還沒畫出來」與「兩個連結通往同一份目錄」，停下給人看也分不出。

## What Changes

- 第一頁有換頁之前就在分頁上的文章時：等一下再讀；仍是這樣就重新載入一次，之後看到的算它自己的。不再為此停下。
- 換頁之前有哪些文章寫進資料夾，撐過中斷；分頁關掉就忘掉。
- 「文章全在另一期」的訊息寫出那一項的網址，並加上「另一期那一行可能是錯的，先重讀它」。
- `check`：同一個網址的每一項都印同一個 DOI 時才不另外列出。
- `no-articles` 的定義加上「文章記在清單的另一項」。

## Non-Goals

- 擋不住一種：換頁之前看分頁的那一眼，與換頁之間的一瞬間，畫面才從更早的一頁換過來。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `journal-catalog`: 改四條要求（狀態、讀取、檢查、人的判斷）

## Impact

- Affected specs: `journal-catalog`
- Affected code:
  - New: (none)
  - Modified: Sources/AkashicSkillTools/JournalContentsReader.swift, Sources/AkashicSkillTools/JournalCatalogFiles.swift, Sources/AkashicSkillTools/JournalCatalogCheck.swift, Sources/akashic/JournalTocCommands.swift, Tests/AkashicKitTests/JournalPageBeforeTests.swift, Tests/AkashicKitTests/JournalTocFakes.swift, Tests/AkashicKitTests/JournalCatalogFilesTests.swift, plugin/skills/akashic-venue-works/references/journal-toc.md, plugin/CHANGELOG.md, changelog/2027-01-02-journal-toc-page-before-998.md, .githooks/plugin-shell-versions.txt
  - Removed: (none)
