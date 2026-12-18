## Why

#894 verify 第 1 輪判定 FAIL（https://github.com/PsychQuant/Akashic-Library/issues/894#issuecomment-7831528958），兩項 Blocking：

1. `linkJS` 在 Internet Archive 的 item 頁取整頁第一個結尾是 `_text.pdf` 的連結，沒有限定是這個 item 自己的下載檔。item 的描述是上傳者寫的 HTML，可以放別的 item 的連結；它同在 archive.org，過得了同站檢查，`fetch` 就會取到別的檔。issue 的 Expected 2 要的是「按 DOWNLOAD OPTIONS 的連結」。
2. SKILL〈Internet Archive 的 item 頁〉把建 work 放在 `fetch` 之後、連檔之前；issue 的 Expected 3 是先建 work 再取檔。照現在的順序，`fetch` 之後各段要用的 `<citekey>` 暫存檔名與 `take` 的 `--title` 在那時還沒有。

同一份報告另有八項範圍內的修正（第 3–10 列）。

## What Changes

- `FulltextFetch.linkJS` 在 item 頁（主機是 `archive.org` 或 `www.archive.org`、路徑以 `/details/<item>` 開頭）只在這個 item 的 `/download/<item>/` 底下找：先找路徑結尾是 `_text.pdf` 的連結，再找路徑結尾是 `.pdf` 的連結，都沒有才照原本的順序。比的是連結的路徑（不含查詢字串與片段），所以 `…_text.pdf?x` 也認得。其他頁面的順序不變。契約版本仍是 14（14 還沒有推上 main）。
- 測試的假頁面改成有 `querySelectorAll`、連結有 `hostname`／`pathname`，並能放下載表單與 `citation_pdf_url`，補上優先順序、別的 item 的連結、相對連結、查詢字串與 `www.archive.org` 的案例。
- SKILL 那一節改成：先找或建 work，再 `fetch`；這一節取代第 1、2 步；`take` 帶記錄的 `--title`、不帶 `--doi`；核對 `fetch` 的 `pdf:` 一行；借閱制與 `take` 的結果不再寫成保證。第 2 步那一句只認 Internet Archive 的 item 網址。description 加上 archive.org 的 item 網址。
- `fulltext fetch` 與 `fulltext attempt` 的 `--landing` 說明不再寫「一律是 doi.org」。
- changelog 與 publishers.md 補上 #895；changelog 補記第 1 輪封存的 proposal 漏列的 `fulltext-window-lock` 與五個檔。

## Non-Goals (optional)

- 頁面先出現影像版連結、`_text.pdf` 連結晚一點才出現的時序（`hasLinkJS` 不動）：由 SKILL 要求核對 `pdf:` 一行補上，不改等待條件。
- 第 1 輪封存的 proposal 不改寫；漏列的範圍記在 changelog。
- 沒有 DOI 的一般路徑（#782、#842）、書的確認（#872）、直接下載的判讀（#865）、#895。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `fulltext-archive-item-link`: 連結選擇限定這個 item 的下載路徑、比路徑不比整個 href；SKILL 那一節先建 work、核對 `pdf:` 一行

## Impact

- Affected specs: `fulltext-archive-item-link`
- Affected code:
  - Modified: Sources/AkashicSkillTools/FulltextFetch.swift
  - Modified: Sources/akashic/FulltextCommands.swift
  - Modified: Tests/AkashicKitTests/FulltextArchiveItemLinkTests.swift
  - Modified: plugin/skills/akashic-fetch-fulltext/SKILL.md
  - Modified: plugin/skills/akashic-fetch-fulltext/references/publishers.md
  - Modified: changelog/2026-12-17-archive-org-item-pdf-with-text-894.md
  - Modified: plugin/CHANGELOG.md
  - Modified: .githooks/plugin-shell-versions.txt
