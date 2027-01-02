## Why

第 2 輪驗證（#998）找到 3 項。中等的那一項：「文章全在另一期就停下」有死路——另一期那一行記錯、篇數又比較多時，這一期讀不進來，那一行也換不掉。這條規則要擋的是還沒畫出來的舊頁面，重新載入已經解決。

## What Changes

- 拿掉「靠人認可的標題才採用時，文章全在另一期的那一行裡就停下」。清單的兩項通往同一份目錄時，兩項都讀完，由 `check` 列出矛盾，和改動之前一樣。`no-articles` 的定義回到原來的寫法。
- 重新要了一次之後就忘掉換頁之前的文章：網站在重新載入時要人驗證，人做完之後重跑不再載入一次。
- 重新載入時印一行，寫出是哪一期；很多期都這樣時看版面的 `issue.article`。

## Non-Goals

- 已經記錯、篇數又比較多的那一行換不掉：改動之前就是這樣，屬於 #1001。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `journal-catalog`: 改三條要求（狀態、讀取、人的判斷）

## Impact

- Affected specs: `journal-catalog`
- Affected code:
  - New: (none)
  - Modified: Sources/AkashicSkillTools/JournalContentsReader.swift, Sources/AkashicSkillTools/JournalCatalogFiles.swift, Sources/AkashicSkillTools/JournalCatalogCheck.swift, Sources/akashic/JournalTocCommands.swift, Tests/AkashicKitTests/JournalPageBeforeTests.swift, plugin/skills/akashic-venue-works/references/journal-toc.md, plugin/CHANGELOG.md, changelog/2027-01-02-journal-toc-page-before-998.md, .githooks/plugin-shell-versions.txt
  - Removed: (none)
