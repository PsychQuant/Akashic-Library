## Why

第 4 輪驗證（#958）找到 17 項，5 項要修才能合併。「把沒讀完的說成讀完」還剩兩個地方：頁面的標題分不出是哪一期時照樣採用，以及一個網站上看過沒有文章的期別讓另一個網站的同一期算完成。另外，規格不准在有期別讀不到時匯入，skill 卻說問過使用者就可以。

## What Changes

- 標題對清單上的另一期也對時，不採用那一頁，停下給人看；人看過是這一期才採用。
- 有一期讀不到時，使用者逐期同意、報告寫明是哪一期與為什麼，就可以匯入其他期並存檔（維護者 2027-01-02 決定）。
- 兩個網站之間：在一邊讀到文章才算完成；沒有期號的兩邊都要讀；由文章認出同一期時逐篇比；拆成兩期與合成一期不列成矛盾。
- 分頁還停在登入頁時，再跑也不發請求。
- 次序不看時鐘；重新載入沒有回應時不看舊的那一頁；認可過標題之後頁面換了另一個標題，可以再認可。
- `check` 列出沒有文章的期別與說明；拒絕的網址不印帳密與查詢字串。

## Non-Goals (optional)

- 不從文章猜標題分不出的那一頁是哪一期：由人看。
- 不替清單外的期別判斷標題。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `journal-catalog`: 改七條要求（篇目的來源、狀態、來歷、讀取、停下的原因、檢查、人的判斷）

## Impact

- Affected specs: `journal-catalog`
- Affected code:
  - New: Tests/AkashicKitTests/JournalWhichIssueTests.swift
  - Modified: Sources/AkashicSkillTools/JournalCatalogCheck.swift
  - Modified: Sources/AkashicSkillTools/JournalCatalogFiles.swift
  - Modified: Sources/AkashicSkillTools/JournalContentsPage.swift
  - Modified: Sources/AkashicSkillTools/JournalContentsReader.swift
  - Modified: Sources/AkashicSkillTools/JournalLayout.swift
  - Modified: Sources/akashic/JournalTocCommands.swift
  - Modified: Tests/AkashicKitTests/JournalCatalogFilesTests.swift
  - Modified: Tests/AkashicKitTests/JournalContentsOrderTests.swift
  - Modified: Tests/AkashicKitTests/JournalContentsReaderTests.swift
  - Modified: Tests/AkashicKitTests/JournalContentsStopTests.swift
  - Modified: Tests/AkashicKitTests/JournalTocFakes.swift
  - Modified: Tests/AkashicCLITests/JournalCatalogProseTests.swift
  - Modified: plugin/skills/akashic-venue-works/SKILL.md
  - Modified: plugin/skills/akashic-venue-works/references/journal-toc.md
  - Modified: changelog/2027-01-02-journal-toc-command-958.md
  - Modified: plugin/CHANGELOG.md
  - Modified: .githooks/plugin-shell-versions.txt
