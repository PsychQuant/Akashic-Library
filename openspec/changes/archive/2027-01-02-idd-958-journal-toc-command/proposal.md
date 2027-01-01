## Why

`references/journal-toc.md` 寫了怎麼從期刊網站逐期讀目錄，但沒有程式，每讀一本期刊都要重寫一支腳本，選擇器也寫死在腳本裡（#958）。2026-12-28 與 2027-01-02 實際讀一本 369 期的期刊，量到：停下來的每一次都是這台電腦太忙，不是網站起疑；超過 20 篇的期別會分頁，當時只讀到第一頁；期別清單在五天內多了一期。

## What Changes

- 新增 `akashic journal-toc` 五個子命令：`layout`、`list`、`read`、`mark`、`check`，都不寫 store。
- 隨網站改變的東西放進版面檔：選擇器、屬性、樣式、標題的寫法。版面檔不收 JavaScript。內建的只有讀過的網站（Cambridge Core）。
- 讀取照現有規格：一個分頁、一次一頁、整個卷期標題相同才採用、分頁全部讀完才算 `read`。
- 結束碼分出「這台電腦讀不到」「網站起疑」「等人驗證」「主機不合」「要人看」。只有第一種會自己等一下再試。
- `check` 列出沒讀到的期別與可能讀錯的地方；給兩個資料夾時，分得出同一期出現在兩個網站，與同一個 DOI 出現在兩期。
- skill 與 references 改成呼叫子命令。

## Non-Goals (optional)

- 沒讀過的出版社不寫內建版面，也不猜。
- 目錄要捲動才載入、或放在 iframe 裡的網站。
- 與 OpenAlex、Crossref 的對照，以及寫進 store：照現有的 skill 步驟。
- 取全文。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `journal-catalog`: 新增讀取子命令、版面檔、期別清單、停下的原因、檢查、人的判斷六條要求

## Impact

- Affected specs: `journal-catalog`
- Affected code:
  - New: Sources/AkashicSkillTools/JournalLayout.swift
  - New: Sources/AkashicSkillTools/JournalCatalogFiles.swift
  - New: Sources/AkashicSkillTools/JournalContentsPage.swift
  - New: Sources/AkashicSkillTools/JournalContentsReader.swift
  - New: Sources/AkashicSkillTools/JournalCatalogCheck.swift
  - New: Sources/akashic/JournalTocCommands.swift
  - New: Tests/AkashicKitTests/JournalContentsReaderTests.swift
  - New: Tests/AkashicKitTests/JournalCatalogFilesTests.swift
  - New: Tests/AkashicCLITests/JournalTocCLITests.swift
  - New: changelog/2027-01-02-journal-toc-command-958.md
  - Modified: Sources/AkashicSkillTools/WebRead.swift
  - Modified: Sources/akashic/CLI.swift
  - Modified: Sources/akashic/WriteGateRulings.swift
  - Modified: Tests/AkashicCLITests/JournalCatalogProseTests.swift
  - Modified: docs/rulings/mcp-cli-parity.md
  - Modified: plugin/skills/akashic-venue-works/SKILL.md
  - Modified: plugin/skills/akashic-venue-works/references/journal-toc.md
  - Modified: plugin/skills/akashic-venue-works/references/site-access.md
  - Modified: plugin/.claude-plugin/plugin.json
  - Modified: plugin/CHANGELOG.md
  - Modified: .githooks/plugin-shell-versions.txt
