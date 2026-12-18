## Why

#894 verify 第 4 輪判定 FAIL（https://github.com/PsychQuant/Akashic-Library/issues/894#issuecomment-7834288954）。Blocking 一項：`linkJS` 在整頁 `a[href]` 裡選這個 item 路徑下的檔，沒有限定在 DOWNLOAD OPTIONS 區，描述區裡同 item 的另一個有效 PDF 可能搶先。使用者 2026-12-18 裁決限定在下載區（https://github.com/PsychQuant/Akashic-Library/issues/894#issuecomment-7834694739）。另有八項範圍內的修正（第 2–9 列）。

## What Changes

- `linkJS` 在 item 頁只看 `section.item-download-options` 裡的連結（2026-12-18 16:18 在 dli.ernet.17775 量到：頁面恰好一個這種 section、19 個連結，PDF WITH TEXT、PDF、JP2 ZIP、torrent 都在裡面）；頁面上沒有這一區時不回任何連結（結束碼 3）。不收的編碼加上 `%25`（雙重編碼）。
- SKILL〈Internet Archive 的 item 頁〉：Internet Archive 是另一個 `--landing` 入口，不取代開放版本網址的確認流程；item 頁不按，所以只有 `fetch` 自己記帳；`pdf:` 的 item 以使用者給的網址為準；記錄指定卷冊時一律核對檔名；`tab-unchanged` 照第 3 步的表先找下載資料夾；借閱制只在結束碼 3 與分頁沒有顯示 PDF 時交給使用者，整批或整站停止的結束碼照表。
- `docs/rulings/mcp-cli-parity.md` 的 fulltext 那一格補記契約 14。
- publishers.md 記下這次 DOM 量測。

## Non-Goals (optional)

- `fetch` 路徑層的結束碼 3 測試（第 10 列）：開成 follow-up。
- `hasLinkJS`（#896）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `fulltext-archive-item-link`: 只看下載區；不收 `%25`；SKILL 那一節的入口、記帳、識別碼、卷冊、`tab-unchanged` 與借閱制

## Impact

- Affected specs: `fulltext-archive-item-link`
- Affected code:
  - Modified: Sources/AkashicSkillTools/FulltextFetch.swift
  - Modified: Tests/AkashicKitTests/FulltextArchiveItemLinkTests.swift
  - Modified: plugin/skills/akashic-fetch-fulltext/SKILL.md
  - Modified: plugin/skills/akashic-fetch-fulltext/references/publishers.md
  - Modified: docs/rulings/mcp-cli-parity.md
  - Modified: changelog/2026-12-17-archive-org-item-pdf-with-text-894.md
  - Modified: plugin/CHANGELOG.md
  - Modified: .githooks/plugin-shell-versions.txt
