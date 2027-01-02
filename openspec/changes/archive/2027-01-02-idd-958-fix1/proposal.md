## Why

第 1 輪驗證（#958）找到 37 項。最重要的一類是把沒讀完的說成讀完：`check` 以期號互相抵銷、`list` 重跑時丟掉沒列出的期別、目錄的後續頁少讀。另一類是把網站的狀況當成這台電腦的：腳本把分頁轉走、伺服器回錯誤時，仍重試七次。

## What Changes

- `check` 對清單上的每一項各自判斷；只有不同網站之間才配成同一期，年也要相同，而且只有 `read` 算。
- `read` 認得出分頁被帶走，停下而不重試；網站回錯誤也是。重試只重試失敗的那一頁。
- `read --volume --label` 重讀指定的一期。沒有讀成就留著原來的結果。
- `list` 留著這次沒列出的期別，並列出名字。換了網址的期別不必重讀。
- 停下來要人看的那一期，重跑時排在還沒試過的後面：一個壞掉的連結不擋住整本。
- `mark` 不蓋掉已讀到的文章，多一種判斷 `wrong-heading`。
- 把原本沒寫的行為寫進規格。

## Non-Goals (optional)

- 頁面載完後才用腳本補內容的網站：沒有遇過，只寫進文件。
- 版面檔的樣式事先檢查會不會跑不完：只有每次比對兩秒的時限。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `journal-catalog`: 改六條要求（期別的狀態、讀取、期別清單、停下的原因、檢查、人的判斷）

## Impact

- Affected specs: `journal-catalog`
- Affected code:
  - New: Tests/AkashicKitTests/JournalContentsStopTests.swift
  - New: Tests/AkashicKitTests/JournalReaderTestCase.swift
  - Modified: Sources/AkashicSkillTools/JournalCatalogCheck.swift
  - Modified: Sources/AkashicSkillTools/JournalCatalogFiles.swift
  - Modified: Sources/AkashicSkillTools/JournalContentsPage.swift
  - Modified: Sources/AkashicSkillTools/JournalContentsReader.swift
  - Modified: Sources/AkashicSkillTools/JournalLayout.swift
  - Modified: Sources/AkashicSkillTools/FulltextFetch.swift
  - Modified: Sources/akashic/JournalTocCommands.swift
  - Modified: Tests/AkashicKitTests/JournalContentsReaderTests.swift
  - Modified: Tests/AkashicKitTests/JournalCatalogFilesTests.swift
  - Modified: Tests/AkashicKitTests/JournalTocFakes.swift
  - Modified: Tests/AkashicCLITests/JournalTocCLITests.swift
  - Modified: plugin/skills/akashic-venue-works/references/journal-toc.md
  - Modified: plugin/skills/akashic-bootstrap/references/web-access.md
  - Modified: plugin/CHANGELOG.md
  - Modified: changelog/2027-01-02-journal-toc-command-958.md
  - Modified: .githooks/plugin-shell-versions.txt
