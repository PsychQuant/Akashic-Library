## Why

第 3 輪驗證（#958）找到 18 項，5 項要修才能合併。「把沒讀完的說成讀完」這一類連續三輪出現，都來自同一件事：程式在猜兩種寫法是不是同一期。網站的寫法列不完，每一輪補上一種，下一輪就找到另一種。

## What Changes

- 一條性質取代逐種寫法的規則：**兩項是不是同一期，只看字是不是逐字相同**（期號的位置、標點、大小寫、連字號的種類不算）。有一個字不同就要讀。
- 兩項其實是同一期時，由讀到的文章認出來：期號相同、一項的文章全在另一項裡，就只算一期，兩個名稱都列出來。
- 試過的期別照上一次試的時間排，最久的先：不論幾期打不開，重跑都會輪到每一期。
- 年、卷、期別都相同的不只一項時，`read` 與 `mark` 可以用網址指定。
- 重新載入的頁面，在伺服器回應之前不算載完。
- 登入頁上有驗證字樣也是整批暫停；停下的訊息不印網址的查詢字串。
- 人認可過的標題不因為一次讀到別的標題就丟掉。
- `mark --as absent` 寫不進任何一個檔時，兩個檔都和原來一樣。

## Non-Goals (optional)

- 不替改了寫法的期別省下重讀：多讀一頁，換來不會把沒讀過的算讀完。
- 要點開年代才載入期別的網站不支援；說明寫明怎麼看出來。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `journal-catalog`: 改六條要求（狀態、讀取、期別清單、停下的原因、檢查、人的判斷）

## Impact

- Affected specs: `journal-catalog`
- Affected code:
  - New: Tests/AkashicKitTests/JournalContentsOrderTests.swift
  - Modified: Sources/AkashicSkillTools/JournalCatalogCheck.swift
  - Modified: Sources/AkashicSkillTools/JournalCatalogFiles.swift
  - Modified: Sources/AkashicSkillTools/JournalContentsReader.swift
  - Modified: Sources/akashic/JournalTocCommands.swift
  - Modified: Tests/AkashicKitTests/JournalCatalogFilesTests.swift
  - Modified: Tests/AkashicKitTests/JournalCatalogListTests.swift
  - Modified: Tests/AkashicKitTests/JournalContentsReaderTests.swift
  - Modified: Tests/AkashicKitTests/JournalContentsStopTests.swift
  - Modified: Tests/AkashicKitTests/JournalReaderTestCase.swift
  - Modified: Tests/AkashicKitTests/JournalTocFakes.swift
  - Modified: Tests/AkashicCLITests/JournalTocCLITests.swift
  - Modified: plugin/skills/akashic-venue-works/SKILL.md
  - Modified: plugin/skills/akashic-venue-works/references/journal-toc.md
  - Modified: changelog/2027-01-02-journal-toc-command-958.md
  - Modified: .githooks/plugin-shell-versions.txt
