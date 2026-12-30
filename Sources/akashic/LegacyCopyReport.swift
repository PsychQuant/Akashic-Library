import Foundation
import AkashicStoreIO
import AkashicMCPKit

/// #705：寫進 `entities/`、#631 搬移後的 legacy 拷貝沒刪掉的那一筆——CLI 面的兩個出口。
///
/// 使用者 2026-09-30 裁決 (a)：記在成功那一側的 `writtenWithLegacyCopy`，不算失敗、不進任何失敗清單。
///
/// - **CLI 進入點**（`AkashicCLI.main`）把每一個命令包在收集範圍裡，命令結束後（成功或擲錯）用 `printLines` 印在輸出末尾、
///   錯誤訊息之前。印人可讀文字的寫入命令因此都涵蓋到，新命令不必記得接。
/// - **直接印 service JSON 的寫入命令**（`update-person`、`update-entry`、`tag`、`link`、`set-status`、`resolve-venues`、
///   `enrich --json`）**必須**用 `payload`：鍵進那份 JSON，stdout 仍是一份合法 JSON——不接的話，進入點會把人可讀報告接在 JSON 後面
///   （#705 R2 verify 第 4 列）。`LegacyCopyPayloadScanTests` 掃 `Sources/akashic/`：寫入命令直接印 service JSON 而沒經這裡的，除了
///   具名的豁免（寫不到既有 work／person 的命令）都紅。擲錯時沒有 JSON 可放——收到的轉交進入點的範圍（沒有外層範圍時附在擲出的錯誤上，
///   `LegacyCopyLedger.get`；#705 R1 verify 第 17／36 列），進入點看到這個命令的 stdout 是 JSON，就改印一份只有這三個鍵的 JSON（`printTrailer`）。
///
/// **失敗時 stderr 的第一行也說寫了**（#705 R2 verify 第 16／19 列）：報告在 stdout、錯誤在 stderr，只擷取 stderr 與結束碼的呼叫端
/// （cron、CI）先前只讀到 UNIQUE 失敗，不知道那幾筆其實寫了、重跑會被 #631 拒絕。
///
/// **結束碼 0 而之後的寫入沒套用時 stderr 也說一行**（使用者 2026-10-05 裁決）：`successStderrLine`，進入點在命令成功之後印。
///
/// CLI 一個 process 跑一個命令，所以三個狀態放在 static（`nonisolated(unsafe)`：那個命令從頭到尾依序執行，沒有第二個寫入者）：這一趟的 stdout 是不是 service JSON、
/// stdout 上已經報了幾筆、其中幾筆之後的寫入沒有套用。
enum LegacyCopyReport {
    /// `payload` 進入時設下：這個命令的 stdout 是一份 service JSON。
    nonisolated(unsafe) private(set) static var stdoutIsJSON = false
    /// 這一趟在 stdout 上已經報告的筆數（JSON 的鍵、人可讀報告，含 `import-zotero` 自己印的那一段）。
    nonisolated(unsafe) private(set) static var reportedOnStdout = 0
    /// 其中標了 `laterWriteRefused` 的筆數——同一個操作之後對那一筆的寫入沒有套用，刪掉 legacy 那份之後**要重跑**（#705 R2 verify 第 13／25 則）。
    nonisolated(unsafe) private(set) static var notAppliedOnStdout = 0

    private static func count(_ items: [LegacyCopyLeft]) {
        reportedOnStdout += items.count
        notAppliedOnStdout += items.filter(\.laterWriteRefused).count
    }

    static func payload(_ body: () throws -> String) throws -> String {
        stdoutIsJSON = true
        let (result, written) = LegacyCopyLedger.collecting(body)
        let out = AkashicService.reportingWrittenWithLegacyCopy(try LegacyCopyLedger.get(result, written: written), written,
                                                                isError: false, limit: nil)   // CLI 全列（MCP 才截）
        count(written)
        return out
    }

    /// 兩面共用的人可讀報告（`LegacyCopyLeft.reportLines`）；沒有就不印。CLI 全列。
    static func printLines(_ items: [LegacyCopyLeft]) {
        for line in LegacyCopyLeft.reportLines(items) { print(line) }   // display-safe-exempt: line：reportLines 由已消毒的 message 組成
        count(items)
    }

    /// 進入點的尾段：命令失敗而它的 stdout 是 service JSON 時，印一份只有 `writtenWithLegacyCopy` 三個鍵的 JSON（stdout 仍是一份 JSON——
    /// 命令自己擲錯、沒印出它的 JSON）；其餘印人可讀報告。
    static func printTrailer(_ items: [LegacyCopyLeft], commandFailed: Bool) {
        guard !items.isEmpty else { return }
        guard commandFailed, stdoutIsJSON else { return printLines(items) }
        print(AkashicService.reportingWrittenWithLegacyCopy("{}", items, isError: false, limit: nil))   // display-safe-exempt: 序列化器逐項消毒（reportingWrittenWithLegacyCopy 走 escapingUnsafeScalars）
        count(items)
    }

    /// 命令失敗時 stderr 的內容（`errorText` 是已消毒的錯誤訊息，可以是空的）。stdout 上已經報告過寫了的筆數時，第一行說這件事（只含筆數，
    /// 沒有 store 字串）；沒有報告過就原樣回傳。
    ///
    /// **錯誤訊息是空的也要說**（#705 R3 verify）：`throw ExitCode(1)`（import-zotero 的 `writeFailed`／未記下的 DOI 提名、`enrich-from-zotero` 等）
    /// 沒有訊息，先前 `!safe.isEmpty` 的守衛讓這一格 stderr 整個是空的——只擷取 stderr 與結束碼的呼叫端（cron、CI）讀不到「不要重跑」。
    ///
    /// **依情形措辭，不一律說「不要重跑」**（#705 R2 verify 第 13／25 則）：先前第一行無條件寫「那幾筆不是寫入失敗，不要重跑；刪掉 legacy 那份即可」，
    /// 而它恰好在兩種需要重跑的情形出現——(1) 那幾筆裡有 `laterWriteRefused` 的（之後的寫入沒套用，刪掉拷貝之後要重跑才補得上）；(2) 沒有訊息的
    /// 非零結束（例如 import-zotero 的 `writeFailed`：有記錄沒寫成功）。只擷取 stderr 與結束碼的呼叫端讀到「不要重跑」就不會重跑。
    /// 現在：「不必重跑」只說給**已經寫了、沒有後續被拒**的那幾筆；有沒套用的就說要重跑幾筆；失敗本身（有訊息或沒有）另說「要另外處理」。
    ///
    /// 刪 legacy 那份帶「確認 entities/ 那份是新的之後」（#705 第四次 verify LOW 20）：標題（`LegacyCopyLeft.explanation`）上一輪加了這個前提——
    /// 兩份可能已經分岔、手改過的 legacy 那份 index 看不到——而這一行是 cron／CI 唯一讀到的一行，先前仍無條件說「要刪掉 legacy 那份」。
    static func stderrText(errorText: String) -> String {
        stderrText(errorText: errorText, reported: reportedOnStdout, notApplied: notAppliedOnStdout)
    }

    /// 純函式版本——兩個計數由呼叫端給（測試不依賴 process 內累積的 static）。
    static func stderrText(errorText: String, reported: Int, notApplied: Int) -> String {
        guard reported > 0 else { return errorText }
        // 不以 `writtenWithLegacyCopy` 開頭：那是 stdout 報告的標題，合併兩個串流讀的呼叫端找它時不該先找到這一行
        var lead = "已寫入 \(reported) 筆、搬移後的 legacy 拷貝沒刪掉（writtenWithLegacyCopy，清單在 stdout）"   // display-safe-exempt: Int
            + "——那幾筆的寫入不是失敗；確認 entities/ 那份是新的之後刪掉 legacy 那份（兩份並存時 #631 拒絕同一筆的下一次寫入）；"
        lead += notApplied > 0
            ? "其中 \(notApplied) 筆之後的寫入沒套用，\(rerunAdvice)。"   // display-safe-exempt: Int；rerunAdvice：本型別的字面常量
            : "它們不必為了自己重跑。"
        return errorText.isEmpty
            ? lead + "這次以非零結束碼結束、沒有錯誤訊息——非零的原因在 stdout 的報告裡（例如沒寫成功的記錄），那一部分要依報告處理，可能需要重跑。"
            : lead + "以下是這次失敗的原因（它要另外處理）：\n" + errorText
    }

    /// 之後的寫入沒套用時要不要重跑——兩條 stderr 訊息（非零結束的第一行、結束碼 0 的那一行）同一句，判準同一個（有沒套用的就要重跑）。
    ///
    /// 不自己再說一次刪除（#709 b36 verify LOW 16）：先前是「刪掉 legacy 那份之後要重跑才補得上」——同一行前面已經說了帶前提的刪除，這一句又說一次無前提的。
    /// 兩條訊息都在它前面說帶前提的刪除，這一句只說重跑。
    static let rerunAdvice = "那幾筆在拷貝處理掉之後要重跑才補得上"

    /// 結束碼 0 時 stderr 的那一行（#705，使用者 2026-10-05 裁決：結束碼 0 時使用者最可能不看 stdout 的報告與 JSON）。stdout 上報告過、
    /// 標了 `laterWriteRefused` 的筆數 > 0 才有；沒有就回 nil、不印。進入點（`AkashicCLI.main`）在命令成功之後呼叫——每一個命令都經過那裡，
    /// 所以新命令不必記得接（同 `printTrailer`）。2026-10-05 走得到這一格的只有 `import-zotero`（同一趟先清 orphan 標記、再更新書目欄位，
    /// 第二步被 #631 拒絕而 `guardedWrite` 接住）；其他寫入者對同一筆在一次呼叫裡只寫一次，第二次寫入被拒時以非零結束、走 `stderrText`。
    static func successStderrLine() -> String? {
        successStderrLine(notApplied: notAppliedOnStdout, stdoutIsJSON: stdoutIsJSON)
    }

    /// 純函式版本——兩個狀態由呼叫端給（測試不依賴 process 內累積的 static）。只含筆數與字面，沒有 store 字串。
    static func successStderrLine(notApplied: Int, stdoutIsJSON: Bool) -> String? {
        guard notApplied > 0 else { return nil }
        let place = stdoutIsJSON
            ? "stdout 那份 JSON 的 writtenWithLegacyCopy（各列的 laterWriteNotApplied；筆數在 writtenWithLegacyCopyNotApplied）"
            : "stdout 的 writtenWithLegacyCopy 段（列尾寫「同一個操作之後對這一筆的寫入沒有套用」的那幾列）"
        return "⚠ 結束碼 0，但有 \(notApplied) 筆之後的寫入沒套用：同一個操作稍早已寫入那幾筆、搬移後的 legacy 拷貝沒刪掉，"   // display-safe-exempt: Int
            + "兩份並存時 #631 拒絕同一筆的下一次寫入。清單在 \(place)——確認 entities/ 那份是新的之後刪掉 legacy 那份；\(rerunAdvice)。"   // display-safe-exempt: place、rerunAdvice：本函式與本型別的字面
    }
}
