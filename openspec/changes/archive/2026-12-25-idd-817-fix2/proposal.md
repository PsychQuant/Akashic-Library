## Problem

`idd-817-fix1` 把 `fulltext-gate-look` 的 Atypon showLogin 那一條的括號改成完整的五處。#817 verify 第 2 輪逐一追過呼叫，五處都對，但有兩處寫得比程式窄：

- 第二處「the page the tab turned into while its text was being read」：`settleLanding` 讀到網址之後、`botCheckPage` 讀第一份快照之前分頁就換到同站的登入頁時，`checkTheArticlePage` 比的是舊網址而放行，`botCheckPage` 對新的那一頁以 `(login page)` 整批暫停。這時分頁不是在讀文字的當中換的。
- 第四處「after the PDF link is read」：`requireTheJudgedPage` 排在「有沒有找到連結」的判斷之前，頁面上沒有 PDF 連結時同樣會看一次。

## Root Cause

第二處在括號還是舉例時寫得窄不影響正確，改成完整列舉之後窄就是漏；第四處是 `idd-817-fix1` 新加的，一開始就寫窄了。

## Proposed Solution

- 第二處改成「the page the tab has moved to by the time its text is read」。
- 第四處改成「after the page's PDF link is looked for or right before navigating」。

## Non-Goals

- 不改程式、測試、SKILL、plugin 殼；契約版本不變。
- 不新增或改動 Scenario、Example。
- 不改 `openspec/changes/archive/` 底下的封存檔。

## Success Criteria

- 主規格那一句的五處都涵蓋程式會走到的情形；Scenario 與 Example 原樣保留。

## Impact

- Affected specs: fulltext-gate-look
- Affected code:
  - Modified: openspec/specs/fulltext-gate-look/spec.md（經 archive 併回）, changelog/2026-11-16-fulltext-gate-look-wording-802.md
  - New: (none)
  - Removed: (none)
