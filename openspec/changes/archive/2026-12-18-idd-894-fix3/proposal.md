## Why

#894 verify 第 3 輪判定 FAIL（https://github.com/PsychQuant/Akashic-Library/issues/894#issuecomment-7832886957）。Blocking 一項：item 頁上 `fetch` 以結束碼 3 結束時，SKILL 那一節叫模型照第 3 步的表走，表上結束碼 3 進〈一層層按〉，那裡沒有 item 路徑與 `_text.pdf` 優先的限制，記帳的 `--landing` 也只寫了 doi.org。另有五項範圍內的修正（第 2–6 列）。

## What Changes

- SKILL〈Internet Archive 的 item 頁〉：item 頁的結束碼 3 一律交給使用者，不走〈一層層按〉；`fetch` 與 `attempt` 的 `--landing` 都是使用者給的 item 網址；`pdf:` 是影像版時照常往下（`linkJS` 已在頁面上找過 `_text.pdf`，晚一點才列出的情形見 #896），不再要模型讀已經離開的原頁；item 列出多個 PDF（分冊）時核對檔名是記錄的那一冊，不確定就交給使用者。
- `linkJS`：`/download/<item>/` 之後的路徑含 `%2F` 或 `%5C`（不分大小寫）的連結不收。
- 測試：非預設埠號不被偏好、`:443` 照瀏覽器正規化成預設埠號仍可選、`%2F` 不被偏好；SKILL 的結束碼 3 一句。
- changelog：更正第 2 輪第 13 列的駁回理由（「以結束碼 3 交給人」的前提在這一輪才成立），加修正輪 3 一節。

## Non-Goals (optional)

- `hasLinkJS` 的提早結束（第 7 列）：記在 #896。
- 封存的 proposal 不改寫。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `fulltext-archive-item-link`: 路徑含編碼斜線的連結不收；SKILL 寫明 item 頁的結束碼 3 交給使用者、`--landing`、分冊核對

## Impact

- Affected specs: `fulltext-archive-item-link`
- Affected code:
  - Modified: Sources/AkashicSkillTools/FulltextFetch.swift
  - Modified: Tests/AkashicKitTests/FulltextArchiveItemLinkTests.swift
  - Modified: plugin/skills/akashic-fetch-fulltext/SKILL.md
  - Modified: changelog/2026-12-17-archive-org-item-pdf-with-text-894.md
  - Modified: plugin/CHANGELOG.md
  - Modified: .githooks/plugin-shell-versions.txt
