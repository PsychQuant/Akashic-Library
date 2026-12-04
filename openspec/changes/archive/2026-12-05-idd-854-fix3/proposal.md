## Problem

#854 第 3 輪 verify 沒有 Blocking，但留下 10 項範圍內要修的列：幾支測試只釘住 Example 的一半；「回報兩個版本的頁數」在流程裡沒有一步走得到；第 0 步把條目標題與 DataCite 標題對不上當成取不到；DataCite 的第一位作者沒有姓時沒有出口；取得檔之後才出現的 arXiv 訊號沒有存檔前的執行點；spec 有幾處字面比程序寬；兩個 SKILL.md 的「第 0 步」與它們既有的第 0 步撞名；「查完沒有候選」的 Crossref 筆數只寫在結局表；changelog 開頭過時；一篇的觀察寫成「通常」。

## Root Cause

修正輪 2 照四點補上規則時，沒有逐一走過每條規則的執行時點（兩版頁數、晚到的訊號）與輸入缺值（姓氏），也沒有讓入口文字與 spec 跟著收窄；第 0 步的標題比對是修正輪自己加的，不在使用者的四點內。

## Proposed Solution

照使用者 2026-12-05 的決定（再修一輪後開 PR）處理第 3 輪報告的 10 列：

- 兩版頁數放在取正式版全文的那一批，以 `related` 找到存有 arXiv source 的預印本、用 `akashic fulltext text` 讀兩份的 `pageCount`；補充資料 DOI 在找到時就列，不等檔。
- 第 0 步的標題比對不再擋下查詢：正規化後對不上時照常查，回報標「待人工判定」並印出兩個標題，不直接寫。ASSUMPTION：這是協調者取的預設，使用者這次沒有回答，待確認。
- `creators[0]` 沒有非空的 `familyName` 時第 0 步算取不到，結局「沒有查完」。
- 取得檔之後才出現的訊號在第 5 步存檔前補查；第 1 步已有結局的不重查；四處都取不到編號時「沒有查完」。
- spec 的 Req 1、2、6 收到與程序同寬；兩個 SKILL.md 改指 work-sources.md 那一節的標題；三處入口補 Crossref 筆數；「通常」改成不靠頻率的理由；changelog 開頭改成現況。
- 測試補成刪掉對應規則就會失敗。

## Non-Goals

- 不新增第六種結局，不另訂新的門檻數字。
- 第 2 輪沒處理的 In-scope 列（5、7、8、11、13、16、17、18）與 Follow-up 列不在範圍。
- 不改 `akashic` CLI、`publishers.md`、`web-access.md`、`plugin/rules/`。

## Success Criteria

- 新與加強的測試在修正前 23 支裡 9 支失敗；列 1 加強的幾支以刪掉對應句子的負例確認會紅；修正並封存後全過。
- `.githooks/run-guards.sh` 結束碼 0。

## Impact

- Affected specs: arxiv-published-version
- Affected code:
  - Modified: plugin/skills/akashic-bootstrap/references/work-sources.md, plugin/skills/akashic-bootstrap/SKILL.md, plugin/skills/akashic-fetch-fulltext/SKILL.md, Tests/AkashicCLITests/ArxivPublishedVersionProseTests.swift, plugin/CHANGELOG.md, changelog/2026-12-04-arxiv-published-version-854.md, .githooks/plugin-shell-versions.txt
