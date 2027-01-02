## Problem

換到下一期之後，畫面可能還是換頁之前分頁上的那一頁。`read` 只靠卷期標題分辨，而標題會印錯、也會兩期相同，所以四種組合會把前一期的文章記到下一期，`check` 算它讀完（#998）。`check` 只比 DOI，沒有 DOI 的文章出現在兩期時沒有提示。

## Root Cause

換頁之前看分頁的那一眼，只拿頁首的文字比停止訊號，沒有留下分頁上是哪些文章。之後只問「標題對不對」，對就當場採用。

## Proposed Solution

- 換頁之前記下分頁上有哪些文章。新的一頁的文章全在裡面，就等一下再讀；仍是這樣以 5 停下，不寫這一期的那一行。
- 靠人認可的標題才採用時，文章若全在清單上另一期的那一行裡，以 5 停下並點名那一期。兩項真的是同一份目錄時，以 `mark --as no-articles` 記下。
- `check` 列出同一個網站的兩期共用的文章網址；已經因為 DOI 列過的不重複。

## Non-Goals

- 不改標題對清單上另一期也對時的處理：照舊停下給人看。
- 不處理已讀完的期別重讀（#1001）、像驗證頁的網址（#1000）、拒絕的網址（#1002）與超過上限的連結（#1003）。

## Success Criteria

- 每個 Example 都有測試，在修正前的程式上會失敗。
- 隨機印錯標題、隨機讀到換頁之前的畫面時，算讀完的每一期，文章都是它自己的，而且最後每一期都讀得完。

## Impact

- Affected specs: `journal-catalog`
- Affected code:
  - New: Tests/AkashicKitTests/JournalPageBeforeTests.swift, changelog/2027-01-02-journal-toc-page-before-998.md
  - Modified: Sources/AkashicSkillTools/JournalContentsReader.swift, Sources/AkashicSkillTools/JournalCatalogCheck.swift, Sources/akashic/JournalTocCommands.swift, Tests/AkashicKitTests/JournalTocFakes.swift, Tests/AkashicKitTests/JournalCatalogFilesTests.swift, plugin/skills/akashic-venue-works/references/journal-toc.md, plugin/CHANGELOG.md, plugin/.claude-plugin/plugin.json, .githooks/plugin-shell-versions.txt
  - Removed: (none)
