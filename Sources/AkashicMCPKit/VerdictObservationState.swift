import Foundation
import AkashicEntity

/// 檢視面上 verdict 的 `state`（#270 加 observed／stale；#619 加 history；#761 加 applied）。
///
/// person 檢視看 work 的 `authors`、venue 檢視看 work 的 `venues`——兩面判的是同一件事，只是看的邊不同，
/// 所以判定只有這一份（`entity-backlink-completeness`：一個讀取面只有一條實作路徑）。呼叫端負責從各自的邊
/// 算出兩個事實，這裡只決定它們合起來是哪一個值。
///
/// | 值 | 條件 |
/// |---|---|
/// | `observed` | 該 literal 仍出現在 holder 的對應列——這條 verdict 描述的配對還看得到 |
/// | `applied` | literal 已不在，且判定是 confirmed、對應列已是這個實體的 key——判定已落實（#761） |
/// | `stale` | 其餘：holder 不在、literal 被移除而那一列不是這個實體、或否決判定的 literal 已不在 |
///
/// `history`（未決記錄在配對被判定之後）由呼叫端在這之後覆寫，不在本函式內——它看的是同一筆記錄上的
/// 其他判定，不是 holder 的邊。
///
/// **為什麼另立 applied 而不併入 observed**：observed 的定義是「literal 還看得到」；把「已歸戶」也叫
/// observed 會讓同一個值同時代表兩件事。#619 對未決記錄碰過同構的問題（判定後被讀成 stale），當時的修法
/// 同樣是另立一值：`history` 看同一配對實際持有的判定（`decidedPairingKeys`），不看觀測
/// （`ResolutionVerdictStatesR2Tests.testHistoryStateFollowsTheDecisionNotObservability`）。
/// **為什麼不併入 stale**（#761 之前的行為）：一個實際 store 6222 筆 confirmed 全部落在 stale，真正失效的
/// 那一類（holder 被刪、作者位被改歸給別人）混在裡面看不出來。
///
/// **observed 先於 applied**：literal 仍在就是 observed，即使同一列另一位已是這個實體的 key——那個 literal
/// 還沒套用，讀成 applied 會蓋掉一個待處理的配對。
///
/// **applied 看整列，不看位置**：verdict 只記 (holder, literal)，不記作者位或 venue 邊的索引，所以這裡判的是
/// 「literal 已不在，且這個實體的 key 出現在該列某處」，不是「這個 literal 那一位變成了這個 key」。同一個實體
/// 在同一筆 work 佔兩個位置、其中一位之後改歸給別人時，那一位的判定仍會讀成 applied。這個形狀的前提是同一個
/// 實體對同一筆 work 持有兩筆以上 confirmed；一個實際 store（2026-11-02，以 YAML 逐筆解析 person 記錄）
/// 6223 組 (person, work) 中為 0 組。逐位判定要 verdict 帶索引，屬資料模型的變更，不在本函式處理。
extension AkashicService {

    static func verdictObservationState(kind: ResolutionLedger.VerdictKind,
                                        literalPresent: Bool,
                                        ownKeyPresent: Bool) -> String {
        if literalPresent { return "observed" }
        if kind == .confirmed && ownKeyPresent { return "applied" }
        return "stale"
    }
}
