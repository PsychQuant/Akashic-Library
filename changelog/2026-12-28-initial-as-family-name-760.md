# 2026-12-28 #760 只靠「首字母當姓」命中的候選：照常提名，標出來，不進批次

無逗號的名字分不出姓在前還是在後，所以 `LooseNameKey.initialsKeys` 兩種讀法各生一把鍵。姓在前那一種會把首字母放在姓的位置：
`J. Stone` 得到 `stone j` 與 `j s`，`J. Smith` 得到 `smith j` 與 `j s`，兩個姓不同的人在 `j s` 相撞。單命中時它以 initials 層的
「唯一候選」出現，`resolve-people --apply --tier initials` 會把它連同其他列一起寫進去。

## 改了什麼

維護者 2026-11-02 的決定：標記，不收窄——提名的集合不動。

- `LooseNameKey.isInitialAsFamilyKey(_:)`：一把 initials 鍵的姓那一段，每個以空白或連字號分開的部分都恰好一個字母（數字不算：`J-2 Stone` 的 `j-2 s` 不屬於這一類）。只有這一個定義。
- `PersonResolver` 的 initials 層逐人判定共用的鍵是不是**全部**都屬於這一類；是的話，候選的 `initialAsFamilyOnly` 是 true、
  歧義的 `initialAsFamilyOnlyKeys` 列出那幾位。只要有一把鍵的姓是真的姓就不標。兩個欄位都是必填，沒有預設值（理由同 `tier`）。
- CLI：候選列與歧義名單標出；篩選式 `--apply` 排除並逐筆列出、指路 `--judge`；全被排除時零寫入、非零結束。
  四種排除合成一個判斷，一列只進一個清單，優先序是無法唯一定位 > 淘汰而得 > 首字母當姓 > 查過未決。標首字母當姓的列同時查過未決時，行尾一併寫出次數。
- MCP：候選列一律帶 `initialAsFamilyOnly`，歧義列帶 `initialAsFamilyOnlyRefs`。
- 歧義段的指引：有人被標時多一句——查證是他就用 `--judge` 逐篇判定，不要補 alias。
- 兩段 id（`citekey:authorIndex`）指到這類候選時拒絕，MCP 的 apply／reject 與 CLI 的 `--reject` 都是；三段 id 照寫。

## 沒有改、也分不出來的

- 真的只有一個字母的姓（`O, Jin`）也會被標：鍵裡看不出差別。它仍被提名，逐筆 `--judge` 就能寫入。
- 沒有分隔符號的首字母（`HH Liu` → `HH Lu`）不會被標：`hh` 在鍵裡與 `lu`、`wu` 沒有差別。這是另一個缺口，#953。
- 機構與刊物的 resolver 用自己的型別，沒有 initials 層，不受影響。
- App 裁決台沒有獨立的標記；候選列的 reason 帶說明。

## 規格

change `idd-760-initial-as-family-name` 對 `person-resolution` 只用 ADDED，兩條新 requirement。沒有改寫 #624 那條「淘汰而得不進批次」的
requirement：那一條的內容沒有變，改寫它會讓同時在改同一條的其他 change 互相覆蓋；兩類的先後順序寫在新的 requirement 裡。
