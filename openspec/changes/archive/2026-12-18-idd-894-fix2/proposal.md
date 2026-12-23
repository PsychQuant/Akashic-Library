## Why

#894 verify 第 2 輪判定 FAIL（https://github.com/PsychQuant/Akashic-Library/issues/894#issuecomment-7832176081）。Blocking 一項：item 頁上這個 item 的 `/download/<item>/` 底下沒有 `.pdf` 時（借閱制、只有 epub 或 djvu、DOWNLOAD OPTIONS 還沒出現），`linkJS` 退回原本的選擇器，可能取到描述裡別的 item 的檔。規格 `fulltext-archive-item-link` 當時要求這樣退回，所以規格與程式一起改。另有七項範圍內的修正（第 2–8 列）。

## What Changes

- `linkJS` 在 item 頁只看這個 item 自己的下載連結：https、預設埠號、與頁面同一主機、路徑以 `/download/<item>/` 開頭；先選路徑結尾是 `_text.pdf` 的，再選 `.pdf`（分大小寫）；都沒有就不回任何連結，`fetch` 以結束碼 3（頁面上找不到 PDF 連結）結束。不再退回下載表單、`citation_pdf_url` 與一般的連結樣式。契約版本仍是 14（14 還沒有推上 main）。
- 測試補上：item 頁沒有自己的 PDF 時不回連結（只有別的 item 的檔、只有中繼標籤、只有 epub）、相對連結、`http:` 連結不被偏好、大寫副檔名不被偏好。
- SKILL：第 0 步與〈Internet Archive 的 item 頁〉照新的行為改寫；`pdf:` 一行不在這個 item 的 `/download/<item>/` 底下時停下、不 `save-pdf`；頁面有 PDF WITH TEXT 而取到影像版時不存、交給使用者。
- 規格：記帳的站是 `fetch` 的 `attempt:` 一行印的主機；`fulltext-gate-look` 版本 14 的說明對齊 `fulltext-archive-item-link`。
- changelog「改了什麼」第一條補一句指向後續修正輪；記下 fix1 的 proposal 說補了相對連結的測試而實際沒有。

## Non-Goals (optional)

- 頁面晚一點才列出 `_text.pdf` 的時序（`hasLinkJS` 不動）：開成 #896。
- 封存的 proposal 不改寫。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `fulltext-archive-item-link`: item 頁沒有自己的 PDF 時不回連結；只認 https、預設埠號、分大小寫；SKILL 那一節的 `pdf:` 核對與記帳的站
- `fulltext-gate-look`: 版本 14 的說明對齊

## Impact

- Affected specs: `fulltext-archive-item-link`、`fulltext-gate-look`
- Affected code:
  - Modified: Sources/AkashicSkillTools/FulltextFetch.swift
  - Modified: Tests/AkashicKitTests/FulltextArchiveItemLinkTests.swift
  - Modified: plugin/skills/akashic-fetch-fulltext/SKILL.md
  - Modified: plugin/skills/akashic-fetch-fulltext/references/publishers.md
  - Modified: changelog/2026-12-17-archive-org-item-pdf-with-text-894.md
  - Modified: plugin/CHANGELOG.md
  - Modified: .githooks/plugin-shell-versions.txt
