# 2026-11-02 #761 檢視面的 verdict 狀態加 `applied`：已套用的 confirmed 判定不再標成 stale

person 檢視（CLI `akashic person`、MCP `akashic_person`）與 venue 檢視（`akashic venue`、`akashic_venue`）的每一筆 verdict 都帶一個現算的
`state`。#761 之前它只看「literal 還在不在 holder 的對應列」：在 → `observed`，不在 → `stale`。`resolve-people --apply`（與 `--judge`）、
`resolve-venues --apply` 做的事就是把那個 literal 換成 key，所以每一筆套用成功的 confirmed 判定都落在 `stale`，CLI 印成「stale——配對已不可觀測」。

這照 #270 的定義是對的（stale＝literal 已移除），venue 那處的註解也寫明「已升格成 key ⇒ stale」。問題在於同一個值同時裝了兩件相反的事：

- 已套用：判定已落實，是最正常的終點
- 失效：holder 不在，或作者位被改歸給別人

一個實際 store（2026-11-02 量測）有 6222 筆 confirmed，全部是已套用、全部顯示 stale；真正失效的出現時會混在裡面看不出來。

## 修法

照 #619 對未決記錄的前例（判定後被讀成 stale → 另立 `history`，「看實際的判定，不看觀測」），另立一值：

| state | 條件 |
|---|---|
| `observed` | literal 仍在 holder 的對應列 |
| `applied` | literal 不在，判定是 confirmed，對應列已是這個實體的 key |
| `stale` | 其餘：holder 不在、那一列不是這個實體、或否決判定的 literal 已不在 |
| `history` | 未決記錄、而配對已被判定（#619，不變） |

- 判定只有一份：`AkashicService.verdictObservationState`（新檔 `Sources/AkashicMCPKit/VerdictObservationState.swift`），person 與 venue
  兩處呼叫它，各自從自己的邊（`authors`／`venues`）算出 literal 在不在、這個實體的 key 在不在。
- `observed` 的定義不動。沒選「把已套用併入 observed」：observed 是「literal 還看得到」，把已歸戶也叫 observed 會讓一個值代表兩件事。
  `history` 是另一回事：它看同一配對實際持有的判定，不看觀測（R2 verify 的裁決，`ResolutionVerdictStatesR2Tests` 釘住）。
- literal 仍在時一律 observed，即使同一列另一位已是這個實體的 key：那個 literal 還沒套用。
- CLI：`akashic person` 對 `applied` 印「（已套用——作者位已歸戶）」；不認得的值照原字串印出，不再印成空白（先前的 `default` 會讓它看起來和 observed 一樣）。
  `akashic venue` 原本就直接印 `[kind/state]`，不改。
- MCP 工具說明不列 `state` 的值，`state` 也不是新鍵：描述預算不動。只認 observed／stale／history 的呼叫端會看到一個新值，記在 `plugin/CHANGELOG.md`。
- `changelog/2026-08-25-venue-read-surface.md` 寫的「8 條全是 stale 是正確的——判定已套用，literal 已升格成 key」自本變更起不再成立：
  那 8 條現在是 applied。舊檔不改，以本檔為準。

判斷「這個實體的 key 在不在」看的是整列，不看位置（verdict 不記 index）。同一個實體在同一筆 work 佔兩個位置、其中一位之後被改歸給別人時，
那一位的判定仍會讀成 applied。這個形狀的前提是同一個實體對同一筆 work 持有兩筆以上 confirmed；一個實際 store（2026-11-02 08:55 +0800，
以 YAML 逐筆解析 4576 個 person 記錄、讀不到的檔 0）有 confirmed 的 (person, work) 共 6223 組，其中持有兩筆以上的為 0 組。
逐位判定要 verdict 帶索引，屬資料模型的變更，另開 follow-up。

## 測試

- `ServiceTests.testPersonPayloadMarksAppliedConfirmedVerdictAsApplied`：經 `resolvePeople(apply:)` 真的套用後是 `applied`（修正前為 `stale`）
- `ServiceTests.testPersonPayloadKeepsStaleWhenThePositionIsNotThisPerson`：作者位是別人的 key、或否決判定，仍是 `stale`
- `VenueAuthorizedWriteTests.testVenuePayloadMarksAppliedConfirmedVerdictAsApplied`：`resolveVenues(apply:)` 後 `applied`，`demote` 後回到 `observed`
- `PersonCLITests.testAppliedVerdictIsLabelledAppliedNotStale`：CLI 印「已套用」、不印 stale
- 既有的 `testPersonPayloadListsVerdictsWithObservedAndStaleStates` 與 `ResolutionVerdictStatesR2Tests`（history）不改、照樣綠
