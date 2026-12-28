## Context

`LooseNameKey.initialsKeys` 對沒有逗號的名字產生「姓在後」與「姓在前」兩把鍵，這是 person-resolution 規格「Initials matching SHALL NOT guess family-name position」要求的。`PersonResolver.resolve` 的 initials 層把 literal 每把鍵在 `initialsMap` 裡的命中併成一個集合，所以看不出某個人是靠哪一把鍵命中的。`J. Stone` 的姓在前鍵是 `j s`，跟 `J. Smith` 的同一把鍵相撞，於是不同姓的人被提名，而且在 CLI 列表、MCP 回應、篩選式批次 `--apply --tier initials` 裡都跟一般的 initials 命中無從分辨。

#624 為「淘汰而得的唯一候選」走過一模一樣的路：`ResolutionCandidate.eliminatedPairings`（必填）、CLI 列表標記、篩選式批次排除並另列、MCP 兩段 id 指到即拒。本 change 在同一組消費點加第二個訊號。

另一個仍開著的 change `per-work-judged-authorship` 以 MODIFIED 改了「Two or more hits within the nominating tier SHALL be reported as ambiguity」。兩個 change 都改同一條 requirement 的話，後封存的會蓋掉先封存的，所以本 change 的規格差異只用 ADDED。

## Goals / Non-Goals

**Goals:**

- 判定者在 CLI 與 MCP 都看得出一筆 initials 提名是否只靠「首字母當姓」的鍵命中，歧義列也看得出名單中誰屬於這一類。
- 篩選式批次 `--apply` 不把這類提名升格；兩段 id 不能指到它們；逐筆 `--judge` 與三段 id 照常可用。
- 提名完全不變：同一份 store 跑出來的提名配對與歧義，改動前後相同。

**Non-Goals:**

- 收窄提名（讓這類鍵不再提名）。#760 的裁決是不收窄；是否收窄取決於 #550 的「命名慣例」那一軸，本 change 不預設那個結論。
- App 的 Adjudication 面顯示這個標記。#624 的 `eliminatedPairings` 也沒有在 App 顯示；App 的接受是逐列顯式操作，不經過篩選式批次。要補就另開 issue，兩個訊號一起做。
- 分辨「真的只有一個字母的姓」與「首字母被讀成姓」。鍵字串分不出來，見 Risks。
- 標記沒有分隔符號的首字母（`HH Liu` 對 `HH Lu`，共用的鍵是 `hh l`）。姓那一段是一段兩個字母，鍵字串分不出它與 `lu`、`wu`、`ng` 這類真的姓，放寬判斷就會標到一般的兩字母姓。這類提名不會被標記，篩選式批次 `--apply --tier initials` 仍會套用它；要不要另外處理（例如回頭看 literal 的原始大小寫），由維護者決定，見 Risks。
- 改 `bootstrap-people` 的寬鬆分組。它用同一組鍵，鍵不變，所以不受影響。

## Decisions

### 判斷只看鍵字串，單一定義放在 LooseNameKey

在 `LooseNameKey` 加一個公開判斷 `isInitialAsFamilyKey(_:)`：把鍵最後一個以空白分開的部分當作首字母、其餘當作姓；姓以空白與連字號切段，每一段都恰好是一個字母時回 true（數字不是字母）。鍵是 literal 與人物別名共用的字串，所以只看鍵就對兩邊對稱，不必回頭看原名。放在 `LooseNameKey` 是照它檔頭的鐵律：鍵的定義只有一份，resolver 與未來的消費端共用。

考慮過的做法：讓 `initialsKeys` 改回傳帶「讀法」標籤的鍵。這要改它的回傳型別與所有呼叫端（含 `bootstrap-people`），而標籤分得出的資訊（姓在前、姓在後）跟「姓是不是只有首字母」不是同一件事，對逗號形也沒有幫助。

### initials 層逐人收集命中的鍵

`PersonResolver.resolve` 的 initials 層改成：對 literal 的每把鍵查 `initialsMap`，把鍵記到命中的每個人名下，得到「person key → 命中的鍵是否全部滿足 `isInitialAsFamilyKey`」。命中集合仍是這張表的 key 集合，所以提名與歧義的判定不變；值為真的那些人屬於這一類。其他 tier 不做這件事。

### 標記是必填欄位，沒有預設值

`ResolutionCandidate` 加 `initialAsFamilyOnly: Bool`，`AmbiguousMatch` 加 `initialAsFamilyOnlyKeys: [String]`（排序，且是 `personKeys` 的子集）。兩者都沒有預設值，理由同 `eliminatedPairings` 與 `tier`：預設 `false` 會往「不是這一類」fail-open，必填讓「忘了帶」變成編譯錯誤。機構與刊物的 resolver 用自己的型別（`OrgResolutionCandidate`、`VenueResolutionCandidate`），沒有 initials 層，不在本 change 範圍內。

### reason 與 CLI 標記的字樣

reason 在既有文字後加「（首字母當姓：共用的鍵裡姓的每一段都只有一個字母，多半是首字母而不是姓）」——說的是鍵的形狀，因為真的只有一個字母的姓（`O, Jin`）也在這一類。CLI 列表的標記是「⟨首字母當姓：--apply 不套用，要逐筆 --judge⟩」，與 #624 的「⟨淘汰而得：…⟩」同一個形狀。歧義列在名單裡把屬於這一類的人標出來，段尾另有一句指引：查證是被標的人時用 `--judge` 逐篇判定，不補 alias（既有的寬鬆層指引是補 alias，那會把一篇的判定變成全庫的 exact 提名）。

### 排除類別的優先序：一列只進一個排除清單

篩選式批次 `--apply` 目前有三個排除清單：無法唯一定位、淘汰而得、查過未決。新增「首字母當姓」一類，優先序是：無法唯一定位 > 淘汰而得 > 首字母當姓 > 查過未決。列表的標記照同一個順序只標第一個成立的類別；標首字母當姓的列若也查過未決，標記裡一併寫出次數。這樣排除清單的筆數相加等於被排除的列數，不會重複計算。淘汰而得排在前面，是因為它帶的資訊更多（這個位置有人被否決過），而三類的處置都是逐筆 `--judge`。tier 閘看的是四類都排除之後的套用集，訊息裡多報一行這一類的筆數。

### 兩段 id 的拒絕沿用 #624 的規則

`AkashicService` 解析候選 id 時，兩段形指到 `eliminatedPairings > 0` 的候選會拒絕；同一個分支加上 `initialAsFamilyOnly` 的條件，訊息說明這是首字母當姓的提名、要用三段形顯式送。apply 與 reject 走同一條解析路徑，CLI `--reject` 也經過它，所以三個入口一起生效。三段形照常。

### MCP 回應的鍵

候選列加 `initialAsFamilyOnly`（布林，每列都帶，與 `eliminatedPairings` 一樣）；歧義列加 `initialAsFamilyOnlyRefs`（`personRefs` 裡屬於這一類的 ref，沒有時是空陣列）。`Server.swift` 的工具說明用一句話點名兩個鍵與兩段 id 的拒絕，並確認整體說明仍在 65,000 bytes 的預算內。

### 規格差異只用 ADDED

新增兩條 requirement，不 MODIFIED 既有的任何一條。既有的「Bulk apply SHALL NOT cross tiers implicitly」只列了淘汰而得等排除；新 requirement 自己寫明它跟那條 tier 閘怎麼疊（先排除、再判 tier）。這讓本 change 與 `per-work-judged-authorship` 的封存先後互不影響。

## Implementation Contract

**行為**

- `akashic resolve-people` 列表：只靠首字母當姓命中的 initials 候選，行尾帶「⟨首字母當姓：--apply 不套用，要逐筆 --judge⟩」；reason 帶揭露字樣；歧義列標出屬於這一類的人。
- `akashic resolve-people --apply`（不論 `--tier`）：這類候選不套用，另列在「只靠首字母當姓命中的候選 N 筆不套用」之下並指向逐筆 `--judge`；排除後沒有可套用的列時不寫入、以非零結束。
- `akashic resolve-people --judge <citekey:authorIndex:personKey>=<理由>`：對這類候選照常寫入。
- `akashic_resolve_people`：候選列帶 `initialAsFamilyOnly`，歧義列帶 `initialAsFamilyOnlyRefs`；apply 或 reject 帶兩段 id 指到這類候選時，回 invalid 錯誤、不寫入。

**介面與資料形狀**

- `LooseNameKey.isInitialAsFamilyKey(_ key: String) -> Bool`
- `ResolutionCandidate.initialAsFamilyOnly: Bool`（建構子必填）
- `AmbiguousMatch.initialAsFamilyOnlyKeys: [String]`（建構子必填，排序，為 `personKeys` 的子集）
- `initialsKeys` 的回傳值不變。

**失敗模式**

- 兩段 id 指到這類候選：拒絕並說明要用三段形，與 #624 的訊息同一形狀；被拒的那一腿不寫任何檔案（MCP 同一次呼叫的 reject 腿先提交、逐腿回報，照舊）。
- 排除後套用集為空：不寫入、非零結束，與 #624 的行為相同。

**驗收**

- 規格裡每個 Example 都有一個測試，測試檔帶 `spectra-scenario: person-resolution / <Scenario 標題> / <Example 標題>` 標記；測新行為的先看到它失敗再寫實作，鎖住既有行為的（例如 `Judge J. Stone for J. Smith`）在骨架上就會通過。
- 全套 `swift test` 通過；`ToolPayloadKeyGuardTests` 通過；工具說明在預算內。
- 在一個實際的 store 上，改動前後各跑一次 `resolve-people`（`--rows` 放大到歧義列全部列出）：去掉標記與新增的 reason 文字之後，提名配對集合與歧義集合逐筆相同；所有被標記的配對都在 initials 層；`bootstrap-people` 的分組數不變。量測結果寫進 issue，不寫進 repo（store 內容不公開）。

**範圍**

- 在範圍內：上面列的 CLI、MCP、resolver、鍵判斷，`docs/rulings/mcp-cli-parity.md`、promote-literals 與 disambiguate 兩個 skill、bootstrap skill 的寫入指引、changelog、plugin CHANGELOG 與版號。
- 不在範圍內：見 Non-Goals。

## Risks / Trade-offs

- [真的只有一個字母的姓（例如 `O, Jin`）也會被標記] → 它仍會被提名，只是不能批次套用、要逐筆 `--judge`；recall 不損失，代價是多一次人工判定。規格的 Example 表把這一列寫明，以免日後被當成 bug 修掉。
- [沒有分隔符號的首字母（`HH Liu`）不被標記，同一種錯仍會被批次套用] → 本 change 不處理。規格的 Example 表把這一列寫成 false，skill 指引寫明「沒有標記不代表安全」：initials 層的批次套用仍要先查證。是否另開 issue 處理由維護者決定。
- [`ResolutionCandidate`、`AmbiguousMatch` 加必填欄位，所有建構處都要補] → 這是刻意的，編譯錯誤會逐一指出漏掉的地方；測試的建構處一起補。
- [MCP 工具說明的位元組預算] → 新增的說明控制在一句，實作後量一次。
- [四類排除的優先序讓人以為某一類漏報] → 列表與排除清單用同一個優先序，tier 閘訊息分別報各類筆數，總和等於被排除的列數。
- [兩個未封存的 change 都帶 person-resolution 的規格差異] → 本 change 只用 ADDED，封存先後不互相覆蓋。
