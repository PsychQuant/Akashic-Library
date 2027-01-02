## Why

第 2 輪驗證（#958）找到 29 項，11 項要修才能合併。其中幾項是第 1 輪的修正帶進來的猜測：以網址當成期別的身分，以分頁的個數與位置推斷自己的分頁去了哪裡。前者讓沒開過的一期算讀完，後者在人開關分頁時說錯、給錯結束碼。

## What Changes

- 期別以年、卷、期別原文、網址四樣認。重取清單時一對一配對，配不上的舊項目留著，讀過的那一行不搬給它。
- 只認自己的記號。記號不見就以 5 停下，這個 profile 有分頁在已知的驗證服務上是 2；不再推斷去向。
- 換頁之前一律先看分頁現況。
- 清單的後續頁沒有新的期別、頁面載完而幾乎沒有文字、重讀比原來少，都停下給人看。
- 停下的那一期不論結束碼都排到最後；等人驗證而分頁還開著的除外。
- 一期只有一篇時，欄位只在不越過標題與分頁列的範圍裡找，`check` 列出這種期別。
- 兩個網站的同一期：名稱可以有巢狀括號，連字號算同一種，括號裡的 `Part 1` 算期別的一部分。
- `mark` 拒絕少打 `Part 1` 的期別，與沒有網址的 `no-articles`。

## Non-Goals (optional)

- 文章標題本身像驗證訊號的一期仍然讀不到：每次以 3 停下，只是不擋住其他期別。
- 分頁到了別的主機而記號不見時，不說它在哪裡。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `journal-catalog`: 改五條要求（讀取、期別清單、停下的原因、檢查、人的判斷）

## Impact

- Affected specs: `journal-catalog`
- Affected code:
  - New: Tests/AkashicKitTests/JournalContentsTabTests.swift
  - New: Tests/AkashicKitTests/JournalCatalogListTests.swift
  - Modified: Sources/AkashicSkillTools/JournalCatalogCheck.swift
  - Modified: Sources/AkashicSkillTools/JournalCatalogFiles.swift
  - Modified: Sources/AkashicSkillTools/JournalContentsPage.swift
  - Modified: Sources/AkashicSkillTools/JournalContentsReader.swift
  - Modified: Sources/AkashicSkillTools/JournalLayout.swift
  - Modified: Sources/AkashicSkillTools/FulltextFetch.swift
  - Modified: Sources/akashic/JournalTocCommands.swift
  - Modified: Sources/akashic/WriteGateRulings.swift
  - Modified: Tests/AkashicKitTests/JournalContentsReaderTests.swift
  - Modified: Tests/AkashicKitTests/JournalContentsStopTests.swift
  - Modified: Tests/AkashicKitTests/JournalCatalogFilesTests.swift
  - Modified: Tests/AkashicKitTests/JournalReaderTestCase.swift
  - Modified: Tests/AkashicKitTests/JournalTocFakes.swift
  - Modified: plugin/skills/akashic-venue-works/references/journal-toc.md
  - Modified: plugin/skills/akashic-venue-works/references/site-access.md
  - Modified: changelog/2027-01-02-journal-toc-command-958.md
  - Modified: .githooks/plugin-shell-versions.txt
