## Why

resolve-people 的 initials 層對沒有逗號的名字同時產生「姓在後」與「姓在前」兩把鍵——這是規格要求的，姓的位置不猜。姓在前那一把遇到 `J. Stone`、`H-H Liu` 這種名字，會把只有首字母的 token 放在姓的位置，得到 `j s`、`h-h l`；於是不同姓的人互相提名（`J. Stone` → `J. Smith`、`H-H Liu` → `H-H Lu`）。這類提名在 CLI 列表與 MCP 回應裡跟一般的 initials 命中長得一樣，篩選式批次 `--apply --tier initials` 會把它們一起升格成作者歸戶，錯誤寫進 store。

依 #760 的裁決（2026-11-02，Clarity Surface 第 1 列）不收窄提名：提名負責 recall，判定負責 precision，鍵不變。這次改的是讓判定者看得到這個訊號，並讓它不被批次升格。#624 對「淘汰而得的唯一候選」做過同一件事，本 change 沿用那條路徑加第二個訊號。

## What Changes

- resolver 的 initials 層改為逐人記錄命中的鍵。某人命中的鍵全部是「首字母當姓」的鍵（鍵的姓那一段，每個以連字號分開的段都只有一個字母）時，該候選帶一個新的必填屬性標明這件事；歧義列標出名單中屬於這一類的人。
- 候選的 reason 揭露「共用的鍵只來自首字母當姓的讀法」。
- CLI `resolve-people`：列表在這類候選後面加標記；篩選式批次 `--apply`（含 `--tier initials`）不套用它們，另列並指向逐筆 `--judge`；tier 閘在排除之後才判，排除後什麼都不剩時不寫入並以非零結束。
- MCP `akashic_resolve_people`：候選列多一個布林鍵、歧義列多一個 person ref 清單；兩段 id 指到這類候選時，apply 與 reject 都拒絕，三段 id 照常。工具說明點名新鍵。
- 提名不變：同一份 store 跑出來的提名配對集合與歧義集合，改動前後相同。
- 標記只涵蓋首字母之間有分隔的寫法（`J.`、`H-H`）。`HH Liu` 這種沒有分隔的首字母，姓那一段是兩個字母，鍵分不出它與 `Lu`、`Wu` 這類真的姓，不會被標記；design 的 Non-Goals 與 Risks 寫明這個缺口。
- 回報形狀是 additive；篩選式批次套用的契約變嚴（多一類不套用的候選），呼叫端讀到的既有欄位不變。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `person-resolution`: 新增兩條 requirement——只靠首字母當姓的鍵命中的提名要揭露；這類提名不被篩選式批次套用、不能以兩段 id 指到。既有的 requirement 不改寫。

## Impact

- Affected specs: person-resolution
- Affected code:
  - Modified: Sources/AkashicCore/LooseNameKey.swift, Sources/AkashicEntity/PersonResolver.swift, Sources/AkashicEntity/OrgResolver.swift, Sources/AkashicEntity/VenueResolver.swift, Sources/AkashicMCPKit/OrgJudgedVerdicts.swift, Sources/akashic/Commands.swift, Sources/AkashicMCPKit/AkashicService.swift, Sources/akashic-mcp/Server.swift, .claude/rules/mcp-cli-parity.md, plugin/skills/akashic-promote-literals/SKILL.md, plugin/skills/akashic-disambiguate/SKILL.md, plugin/skills/akashic-bootstrap/references/writing-to-the-store.md, plugin/CHANGELOG.md, plugin/.claude-plugin/plugin.json, .githooks/plugin-shell-versions.txt, Tests/AkashicKitTests/LooseNameKeyTests.swift, Tests/AkashicKitTests/PersonResolverTests.swift, Tests/AkashicKitTests/EntityTests.swift, Tests/AkashicKitTests/JudgedPairingTests.swift, Tests/AkashicKitTests/DuplicateCitekeyOtherWritersTests.swift, Tests/AkashicKitTests/OrgBootstrapResolveTests.swift, Tests/AkashicKitTests/VenueResolverSuppressedTests.swift, Tests/AkashicAppKitTests/DisplayProjectionTests.swift, Tests/AkashicCLITests/ResolveVerdictCLITests.swift, Tests/AkashicMCPTests/ResolutionVerdictServiceTests.swift
  - New: changelog 目錄下一個以實作日期與 #760 命名的變更紀錄
  - Removed: (none)
