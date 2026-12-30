// `akashic-guards <name>` —— 守衛的 Swift 實作（#433）。
//
// **為什麼是一個 executable ＋ 子命令，而不是 21 個 target**：21 個 target 會讓
// `Package.swift` 與建置時間都不成比例地成長，而每支守衛的入口都只是「讀幾個檔、
// 印判定、回 exit code」。共用一個 process 也讓它們能共用下面那組小工具。
//
// **`run-guards.sh` 是唯一的呼叫點**（#432）：那裡一行 `python3 X.py` 換成
// `.build/debug/akashic-guards X`，hook 與 CI 因此同時切換。
//
// ## 遷移紀律（#433）
//
// 每一支的 Swift 版都要對照 **`guards-python-final`** 這個 tag 的 Python 版：
// 乾淨樹上同 verdict、既有負控下兩版都紅、**同一批 mutation 上逐一比對**，
// 以及**各自對照該守衛明說的契約**（第 3b 步——刺激意義相同不蘊含意義相同）。

import Foundation

// MARK: - 共用的最小工具

/// 判定累積器。**印出來的每一行都是一個可否證的宣稱**，而不是進度回報。
struct Verdict {
    private var failures: [String] = []
    private(set) var checks = 0
    var failed: Bool { !failures.isEmpty }

    mutating func check(_ ok: Bool, _ whenFalse: @autoclosure () -> String) -> String {
        checks += 1
        if ok { return "✓" }
        failures.append(whenFalse())
        return "✗"
    }

    /// 具名列出不成立的宣稱後回 1；全成立回 0。
    /// **不印「全部通過」以外的成功摘要**——那會讓輸出隨守衛數量膨脹（#394 R9 的
    /// pipe 死鎖正是輸出成長越過 8 KB 造成的）。
    func exitCode(_ summary: String) -> Int32 {
        // 每一則都是一行，經 `shownFromTree`（#613 b47，b46 LOW 12）：訊息裡的根名、路徑、manifest 的名字取自被推送的樹
        if failures.isEmpty {
            FileHandle.standardOutput.write(Data("══ \(shownFromTree(summary)) ══\n".utf8))
            return 0
        }
        var out = "══ \(failures.count) 個宣稱不成立 ══\n"
        for f in failures { out += "  ✗ \(shownFromTree(f))\n" }
        FileHandle.standardError.write(Data(out.utf8))
        return 1
    }
}

/// 印出之前逸出終端機的控制字元——**守衛共用的一個出口**（#613 b45，b44 第 15 則起在 `plugin-shell-version`；b47，b46 LOW 12 起所有印出樹裡的名字的
/// 守衛都經過它）：根名、檔路徑、symlink 目標、manifest 裡的名字都取自被推送的樹（別人的分支簽出之後推送），名字裡的 ESC 會把終端機控制序列原樣
/// 印到終端機與 agent 讀到的輸出裡。C0（TAB 除外：訊息裡要照抄的那一列以 TAB 分欄）、DEL、C1 寫成 `\u{XXXX}`；LF 也是 C0，這裡一併逸出——
/// 訊息本身要換行的，用 `shownLines`。冪等：逸出之後只多了可印的 ASCII。
///
/// **只擋終端機的控制序列，不擋顯示偽造**（b46 INFO 18、20）：方向控制（U+202E 等）、零寬字元、LS／PS 照原樣印——它們不操作終端機，只讓顯示的字
/// 與位元組不同。`akashic-guards` 刻意零依賴，不用 AkashicCore 的 `displaySafe`（那一份逸出更多類）。
func shownFromTree(_ s: String) -> String {
    var out = String.UnicodeScalarView()
    for u in s.unicodeScalars {
        if u.value != 0x09, u.value < 0x20 || (0x7F...0x9F).contains(u.value) {
            out.append(contentsOf: String(format: "\\u{%04X}", u.value).unicodeScalars)
        } else {
            out.append(u)
        }
    }
    return String(out)
}

/// 多行的訊息逐行過 `shownFromTree`：訊息自己的換行留著，每一行裡的控制字元逸出。名字裡的 LF 因此照樣換行（那是顯示偽造，不是終端機控制序列——
/// 同上一段的邊界）。
func shownLines(_ s: String) -> String {
    // 以 scalar 切：CRLF 是一個 Character，以 Character 切時不斷行，引用 CRLF 檔的多行訊息會併成一行
    s.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map { shownFromTree(String(Substring($0))) }.joined(separator: "\n")
}

/// `print` 經 `shownLines`：印出樹裡的名字的守衛用它（b47，b46 LOW 12 的同判斷掃描：`rule-coverage`、`protected-ratchet`、`rule-prose-guards`、
/// `trigger-coverage`）。#767 起下面的 `print` 本身就經過逸出，這個名字留著是因為呼叫點多、意思相同。
func printShown(_ s: String) { print(s) }

/// **守衛印出的每一條路都經過逸出；`print` 與 `writeStderrShown` 是預設的兩個出口，都經 `shownLines`**（#767 A，#613 b48 verify 的 LOW：b47 只把六支守衛接到 `shownFromTree`，`workflow-run-scripts` 的
/// workflow 檔名與 `run:` 裡的腳本路徑、`measured-numbers-audit` 的規則檔路徑與它引的那一行、`network-confinement` 讀不到檔的那條分支、
/// `decision-matrix-drift` 的表列、`parity-table-drift` 的表裡的名字、`backlink-field-ratchet` 的宣告型別仍原樣印出 ESC／BEL）。
///
///   · stdout：本模組的 `print` 遮住 `Swift.print`。這個 target 裡每一處 `print(…)` 都解析到這一個，新守衛不必記得接逸出。
///     `print(…, to: &stream)` 不經過它（模組裡沒有這種呼叫點）；要原樣印的（`__shlex-probe` 以 U+001F 分欄）明寫 `Swift.print`。
///   · stderr：`writeStderrShown`。#767 把未逸出、直接寫 `FileHandle.standardError` 的呼叫點換成它。
///   · 還直接寫 `FileHandle` 的五處各自先逸出：`Verdict.exitCode` 的兩處（stdout、stderr，`shownFromTree`）、`ProtectedRatchet`、
///     `RuleCoverage`（stderr）、`ZeroInstanceRowsAudit`（stdout）（`shownLines`）。新的呼叫點用上面兩個出口。
///
/// 冪等：逸出之後只多了可印的 ASCII，所以已經逸出過的字串再經過一次不變。驗它的：`output-escape-mutations`（上面六支各一格；只驗輸出，以 `declareOutputCheck` 宣告，不算那六支的負控）。
func print(_ items: Any..., separator: String = " ", terminator: String = "\n") {
    Swift.print(shownLines(items.map { "\($0)" }.joined(separator: separator)), terminator: terminator)
}

/// stderr 的出口（見上）。
func writeStderrShown(_ s: String) {
    FileHandle.standardError.write(Data(shownLines(s).utf8))
}

/// repo 根目錄。**由 cwd 決定**——`run-guards.sh` 保證在根目錄執行，
/// 而寫死路徑會讓守衛在 worktree（#433 的 oracle 比對要用）裡指到錯的地方。
let repoRoot = FileManager.default.currentDirectoryPath

func readFile(_ rel: String) -> String? {
    try? String(contentsOfFile: "\(repoRoot)/\(rel)", encoding: .utf8)
}

// MARK: - regex 小工具
//
// **每支守衛都在做同一件事**：抽 capture group、數命中。寫成共用的三個函式，
// 而不是每支各自 `try!` 一次——那會讓「regex 寫錯」的失敗方式在每支各不相同。

func matches(_ s: String, _ pattern: String, multiline: Bool = false,
             dotAll: Bool = false) -> [NSTextCheckingResult] {
    var opts: NSRegularExpression.Options = []
    if multiline { opts.insert(.anchorsMatchLines) }
    if dotAll { opts.insert(.dotMatchesLineSeparators) }
    guard let re = try? NSRegularExpression(pattern: pattern, options: opts) else { return [] }
    return re.matches(in: s, range: NSRange(location: 0, length: (s as NSString).length))
}

/// 每個命中的第 1 個 capture group。
func captures(_ s: String, _ pattern: String, multiline: Bool = false,
              dotAll: Bool = false) -> [String] {
    let ns = s as NSString
    return matches(s, pattern, multiline: multiline, dotAll: dotAll).compactMap {
        $0.numberOfRanges > 1 && $0.range(at: 1).location != NSNotFound
            ? ns.substring(with: $0.range(at: 1)) : nil
    }
}

/// 第一個命中的第 1 個 capture group；沒命中回 nil。
func firstGroup(_ s: String, _ pattern: String, multiline: Bool = false,
                dotAll: Bool = false) -> String? {
    captures(s, pattern, multiline: multiline, dotAll: dotAll).first
}

func swiftSources() -> [String] {
    guard let e = FileManager.default.enumerator(atPath: "\(repoRoot)/Sources") else { return [] }
    return e.compactMap { ($0 as? String).flatMap { $0.hasSuffix(".swift") ? "Sources/\($0)" : nil } }
}

// MARK: - 分派

let args = CommandLine.arguments
guard args.count >= 2 else {
    writeStderrShown("用法：akashic-guards <守衛名>\n")
    exit(64)
}

// **執行期證據**（#707）：`AKASHIC_GUARD_RUN_LOG` 設定時，這個行程在分派之前寫一筆 `start`，經 `finishGuard` 結束時寫 `end`。
// `migrated-guard-control` 讀這份紀錄判定「這次跑了哪些守衛、哪支負控真的讓它們變紅過」——不讀任何原始碼。
// 下面每個分派都走 `finishGuard(...)` 而不是 `exit(...)`：直接 `exit` 的行程沒有 `end`，它執行過的東西不算數。
recordGuardStart()

switch args[1] {
case "zero-instance-rows-audit":
    finishGuard(zeroInstanceRowsAudit())
case "__shlex-probe":   // 內部：tokenizer 對照用，不在 run-guards 裡
    while let line = readLine(strippingNewline: true) {
        if line.isEmpty { continue }
        if let t = try? shellLex(line) { Swift.print(t.joined(separator: "\u{1F}")) }   // 原樣：U+001F 是分欄，不逸出
        else { Swift.print("<ValueError>") }
    }
    finishGuard(0)
case "protected-ratchet":
    finishGuard(protectedRatchet(argv: Array(CommandLine.arguments.dropFirst(2))))
case "workflow-run-scripts":
    finishGuard(workflowRunScriptsGuard())
case "trigger-coverage":
    finishGuard(triggerCoverage(argv: Array(CommandLine.arguments.dropFirst(2))))
case "rule-prose-guards":
    finishGuard(ruleProseGuards(argv: Array(CommandLine.arguments.dropFirst(2))))
case "measured-claims-audit":
    finishGuard(measuredClaimsAudit())
case "migrated-guard-control":   // #707：讀 `--log` 指的執行紀錄（run-guards.sh 最後一行才跑它）
    finishGuard(migratedGuardControl(argv: Array(CommandLine.arguments.dropFirst(2))))
case "migrated-guard-control-mutations":   // #707：它的負控——迷你 runner、掏空的 scratch 建置、改壞的紀錄
    finishGuard(migratedGuardControlMutations())
case "spawn-probe":   // #707：內部——`runGuardProcess` 對沒跑起來的子行程怎麼記（不在 run-guards 裡，由上一支帶自己的紀錄檔執行）
    finishGuard(spawnProbe())
case "decision-matrix-mutations":
    finishGuard(decisionMatrixMutations())
case "rule-prose-guards-mutations":
    finishGuard(ruleProseGuardsMutations())
case "trigger-coverage-mutations":
    finishGuard(triggerCoverageMutations())
case "plugin-roots":   // #625：plugin 根目錄的唯一來源，給 shell 端用
    finishGuard(pluginRootsCommand())
case "official-validate":   // #625：claude plugin validate ＋ 只有一項的封閉允許清單
    finishGuard(officialValidate())
case "official-validate-mutations":   // #689：假的 claude 印出錯的報告，official-validate 會紅嗎
    finishGuard(officialValidateMutations())
case "marketplace-consistency":   // #625：plugin 根與 marketplace manifest 雙向一致
    finishGuard(marketplaceConsistency())
case "plugin-roots-mutations":   // #625：plugin/ 以外的 plugin 根，守衛看得見嗎
    finishGuard(pluginRootsMutations())
case "plugin-store-format-parity":   // #408／#629：宣告的 store format 必須等於 StoreVersion.supported
    finishGuard(pluginStoreFormatParity())
case "rule-coverage":   // #407／#629：plugin 根的每條規則被每個 skill 掛到（`rule-coverage [plugin-root]`）
    finishGuard(ruleCoverage(argv: Array(CommandLine.arguments.dropFirst(2))))
case "plugin-shell-version":   // #729／#613 b41：plugin 殼的內容改了就升版——版號表 ＋ 已發布的 main（推上 main 就是發布；b43 起 pre-push 比被推送的 commit 與推送時遠端回報的 main）
    finishGuard(pluginShellVersion())
case "plugin-shell-version-mutations":   // #613 b41：在暫存的 git repo 裡逐格注入，plugin-shell-version 會紅嗎
    finishGuard(pluginShellVersionMutations())
case "network-confinement":   // #664：網路與 keychain API 只准出現在 Sources/AkashicS2/
    finishGuard(networkConfinement())
case "network-confinement-mutations":   // #664：九個字樣各注入一次，守衛會紅嗎
    finishGuard(networkConfinementMutations())
case "shell-name-boundary":   // #778：例外 1 的殼層檔裡 `$名字` 不得緊接非 ASCII 字元
    finishGuard(shellNameBoundary())
case "shell-name-boundary-mutations":   // #778：每個列名的檔各注入一次「名字緊接全形逗號」，守衛會紅嗎
    finishGuard(shellNameBoundaryMutations())
case "output-escape-mutations":   // #767 A：六支守衛印出取自樹的字時，ESC／BEL 經過逸出嗎
    finishGuard(outputEscapeMutations())
case "audit-guards-mutations":
    finishGuard(auditGuardsMutations())
case "oracle-precondition-control":
    finishGuard(oraclePreconditionControl())
case "measured-numbers-audit":
    finishGuard(measuredNumbersAudit())
case "backlink-field-ratchet":
    finishGuard(backlinkFieldRatchet())
case "parity-table-drift":
    finishGuard(parityTableDrift())
case "decision-matrix-drift":
    // 第二個參數可覆寫要讀的 markdown——**唯一的用途是負控**（在 pristine copy 上
    // mutate，不得就地改出貨檔）。由 `decision-matrix-mutations.py` 實際行使。
    finishGuard(decisionMatrixDrift(args.count > 2 ? args[2] : nil))
default:
    // **不預設通過**：未知名字回非零。一個打錯的守衛名若靜默回 0，
    // `run-guards.sh` 會照樣往下跑而那一格等於不存在。
    writeStderrShown("✗ 未知的守衛：\(args[1])\n")
    exit(64)
}
