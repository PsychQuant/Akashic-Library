## Why

使用者給 `https://archive.org/details/<item>` 要全文時（#894），`akashic fulltext fetch` 取頁面上第一個符合的 PDF 連結。Internet Archive 的 item 頁同時列出影像版 PDF 與帶文字層的 PDF WITH TEXT（檔名結尾 `_text.pdf`），影像版排在前面，所以取到的是影像版。2026-12-17 在 `https://archive.org/details/dli.ernet.17775` 上以同一組選擇器量過：第一個符合的是影像版（頁面標 30.4M），`_text.pdf`（27.8M）在後。現有的 skill 也沒有讓 agent 改按另一個連結的入口：〈一層層按〉的入口是封閉的五種，`fetch` 找得到連結的頁面不在其中。

使用者 2026-12-17 的決定：做法 A（在 `linkJS` 加一條只對 item 頁生效的偏好）；只處理 Internet Archive；取 PDF WITH TEXT、不另取 OCR 文字檔；公開可下載的不逐本問。

## What Changes

- `FulltextFetch.linkJS`：頁面主機恰為 `archive.org`、路徑以 `/details/` 開頭時，先找 `a[href$="_text.pdf"]`；找不到才照原本的順序。其他頁面的順序不變。`hasLinkJS`、同站檢查、結束碼、stdout、交接原因都不變。
- 契約版本 13 → 14：`akashic fulltext contract` 印 `fulltext-contract 14`，skill 第 0 步要求至少 14。裝著舊 CLI 的機器照新 skill 跑會取到影像版而沒有任何訊息，升版讓第 0 步擋下來。
- `plugin/skills/akashic-fetch-fulltext/SKILL.md` 加一節〈Internet Archive 的 item 頁〉，寫明這種網址怎麼走。
- `plugin/skills/akashic-fetch-fulltext/references/publishers.md` 加 archive.org 的實測。

## Non-Goals (optional)

- 書的身分確認規則（#872）、沒有 DOI 的一般路徑（#782、#842）、連結直接觸發下載時 `fetch` 的判讀（#865）。
- 其他典藏站（HathiTrust、Google Books）：使用者 2026-12-17 定為不在範圍。
- 取 OCR 文字檔（FULL TEXT）與其他格式：使用者 2026-12-17 定為不取。
- 做法 B（`fetch` 加只落地、不跟連結的模式）：使用者 2026-12-17 選了做法 A；做法 B 要動 CLI 介面，每本多一輪讀與按。
- 替實測的那一本書建 work 或把檔連回條目。

## Capabilities

### New Capabilities

- `fulltext-archive-item-link`: Internet Archive item 頁上 `fetch` 選哪一個 PDF 連結，以及 skill 對這種頁面寫明的走法

### Modified Capabilities

- `fulltext-gate-look`: 契約版本那一條 requirement 從 13 改成 14

## Impact

- Affected specs: `fulltext-archive-item-link`（新）、`fulltext-gate-look`（契約版本）
- Affected code:
  - Modified: Sources/AkashicSkillTools/FulltextFetch.swift
  - Modified: Tests/AkashicKitTests/FulltextLoginLookRulingsTests.swift
  - New: Tests/AkashicKitTests/FulltextArchiveItemLinkTests.swift
  - Modified: plugin/skills/akashic-fetch-fulltext/SKILL.md
  - Modified: plugin/skills/akashic-fetch-fulltext/references/publishers.md
  - Modified: plugin/CHANGELOG.md
  - Modified: .githooks/plugin-shell-versions.txt
  - New: changelog/2026-12-17-archive-org-item-pdf-with-text-894.md
