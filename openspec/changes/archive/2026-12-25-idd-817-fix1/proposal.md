## Problem

`idd-817-gate-look-wording` 把 `fulltext-gate-look` 的 `An Atypon showLogin path segment SHALL have the look of a login page` 裡「導航到 PDF 連結之前」的括號改成舉例。#817 第 1 項原本就問維護者要舉例還是列齊，當時還沒有人回答。維護者 2026-12-25 的裁決是「逐一列齊」。

舉例的寫法也還少一處：判過之後分頁的網址變了、再看一次的那一處（`requireTheJudgedPage` 經 `watchOnSite`）。

## Root Cause

裁決在 `idd-817-gate-look-wording` 封存之後才到。

## Proposed Solution

括號拿掉「for example」，改成完整的列舉，共五處；「at any point before navigating to the PDF link」那個條件留著。五處照 `FulltextFetch.swift` 導航之前判斷文章站上 HTML 頁的呼叫列出：

1. DOI 落地頁落定之後：`checkTheArticlePage`。
2. 讀文字時分頁變成的頁：`botCheckPage(beforeNavigation: true)`。
3. 等完 PDF 連結之後的重判：`followThePagesOwnLink` 呼叫 `judgedArticlePage`。
4. 網址不再是判過的那一頁時，分頁落定之後的頁：`requireTheJudgedPage` 經 `watchOnSite` 呼叫 `judgedArticlePage`，在讀完連結之後與導航前一刻各看一次。
5. 導航之前的接續，分頁回答成落定的網頁時：`resume` 的 `.article`。

## Non-Goals

- 不改程式、測試、SKILL、plugin 殼；契約版本不變。
- 不新增或改動 Scenario、Example；第 5 處以 showLogin 網址走 `FulltextFetch` 的測試由 #816 追蹤。
- 不改 `openspec/changes/archive/` 底下的封存檔（封存是歷史），包括 `idd-817-gate-look-wording`。

## Success Criteria

- 主規格那條 requirement 的括號不再有「for example」，五處都列出；Scenario 與 Example 原樣保留。

## Impact

- Affected specs: fulltext-gate-look
- Affected code:
  - Modified: openspec/specs/fulltext-gate-look/spec.md（經 archive 併回）, changelog/2026-11-16-fulltext-gate-look-wording-802.md
  - New: (none)
  - Removed: (none)
