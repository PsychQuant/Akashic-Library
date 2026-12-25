// `shell-name-boundary`：例外 1 的殼層檔裡，`$名字` 後面不得緊接非 ASCII 字元（#778）。
//
// **為什麼有這支**：#775 實機跑 hook 的 bash（issue 沒有記版本）在 UTF-8 locale 下把緊接在變數名後面的非 ASCII 字元的開頭位元組
// 讀進名字，`echo "契約是 $HAVE，要求 …"` 裡的 `$HAVE，` 因此是另一個變數。吃不吃由那個 bash 與 locale 對那個位元組的分類決定：
// Linux 的 bash 5.2.21 在 `C.UTF-8` 下 `X=1; echo "$X，"` 印 `1，`，同一個 bash 在 `localedef` 建的 en_US.ISO-8859-1 下吃掉 `，` 的
// 開頭位元組（0xEF）、不吃 `א` 的（0xD7）（2026-12-25 量）。#914 verify 的審查席量到 macOS 的 `/bin/bash` 3.2.57 與 Homebrew 的
// bash 5.3.15 在 UTF-8 locale 下都會吃（這裡沒有重量；Linux 上沒有那兩個版本）。`${名字}` 在哪一種都對。
// 被吃掉時，沒有 `set -u` 就靜默展開，變數的值不見、印出半個字元；有 `set -u` 時整支腳本中止。
// #775 的 SessionStart hook 第一版就是這樣：XCTest 給 hook 的環境沒有 `LANG`、bash 跑在 C locale，測試全綠；Claude Code 跑 hook 的環境是
// `LANG=C.UTF-8`，實機第一次跑整排亂碼。#775 只修了那一支檔，這支守衛看全部例外 1 的檔。
//
// **掃哪些檔：清單取自 `swift-is-the-implementation-language` 例外 1 的那一句**（issue 的要求：同一個來源，不另寫一份）。
// 讀法：例外 1 那一項裡「目前恰為…個檔：」到「**它們只做串接**」之間，以反引號包住、含 `/`、最後一段沒有副檔名或副檔名是 `.sh` 的路徑。
// 那一句同時寫了檔數（「恰為六個檔」）：讀到的路徑數與它不同就紅，讀法漏讀或多讀、或規則加了一個檔而句子的數字沒改，都看得見。
// 讀不到規則檔、找不到那一句、檔數寫法認不出、讀到零個路徑、或列名的檔讀不到，都是 rc=2（守衛的輸入不在），不是通過。
// 以 `/` 開頭、含 `..` 或含非 ASCII 字元的路徑也是 rc=2：清單取自一份 markdown，這支與它的負對照不照著它的字面去讀寫 repo 外的檔（#914 第 2 輪
// verify；非 ASCII 那一項：斜線後面接組合字元時兩者是同一個 Character，切不開，`..` 因此看不見，#915 第 2 輪 verify 實測）。只看字面：列名的檔是
// symlink、或路徑經過 symlink 時照樣跟著讀。
// 有檔讀不到時，讀得到的檔照掃、命中照印，rc 仍是 2。
//
// **判準**：非註解行（去掉行首空白之後不以 `#` 開頭）裡，`$` 加一個 shell 名字（`[A-Za-z_][A-Za-z0-9_]*`）後面緊接一個非 ASCII 的
// Unicode scalar。`$` 前面緊接奇數個反斜線（`\$X`、`\\\$X`）的是跳脫的錢號，不算；偶數個（`\\$X`：反斜線本身被跳脫）照算。
// 一個命中一行訊息，指出檔名、行號、名字與那個字元，建議改成 `${名字}`；rc=1。
//
// **誠實邊界**：
//   · 只看字面。單引號、引號包住的 heredoc 裡的 `$X，` 不會展開，這裡照樣算，方向是多報。**那種命中不要照訊息改**：那裡印出的是字面，
//     改成 `${X}` 會讓印出的字從 `$X，` 變成 `${X}，`；要改寫成不含 `$名字` 緊接非 ASCII 的字面（例如在兩者之間加一個 ASCII 空白）。
//     2026-12-24 在 #778 的分支上量：例外 1 的檔裡這種命中 0 個。
//   · `$$X，`（`$$` 是行程號，後面的 `X，` 是字面）同樣會被報，方向是多報；照訊息改成 `$${X}`，印出的是行程號加字面的 `{X}`，多一對大括號
//     （`$$` 先被讀走，`X` 不會展開；bash 5.2.21 實測）。
//     遇到時改寫成 `${$}X，` 之類。2026-12-24 在 #778 的分支上量：0 個。
//   · 行尾註解（`cmd # 說明 $X，`）不剝，同樣是多報的方向。2026-12-24 在 #778 的分支上量：例外 1 的檔裡這種形狀 0 個。
//   · `$1`、`$?`、`$@` 這類特殊參數不是名字，後面接什麼都不會被吃掉，不算。
//   · 行首（去掉空白後）是 `#` 的行一律當註解跳過。沒加引號的 heredoc 或跨行的雙引號字串裡，以 `#` 開頭的那一行是會展開的內容，
//     裡面的 `$X，` 這裡看不見，方向是漏報。
//   · 逐行看，不接回續行：雙引號字串裡 `$X` 後面是反斜線加換行、下一行以非 ASCII 字元開頭時，bash 接起來讀，這裡看不見，方向是漏報。
//     2026-12-25 在 #778 的分支上量：例外 1 的檔裡名字後面以反斜線結尾的行 0 個。
//   · 只看例外 1 列名的檔。Swift 字串裡寫給 bash 跑的腳本（例如測試裡的 here-string）與 workflow 的 `run:` 不在掃描範圍；`ci.yml` 有兩處
//     這種形狀（`$MIN`），由 #922 追蹤。
//   · CI：`census-parity.yml` 的 `paths` 涵蓋六個檔所在的 `.githooks/**`、`plugin/**`，以及為這支守衛加的 `scripts/*.sh`（#914 verify 第 5 項；
//     先前 `scripts/` 兩支不在任何 workflow 的 `paths`，只改它們時 CI 不跑這支）。`scripts/` 兩支不在受保護集合，`trigger-coverage` 不看這一對，
//     例外 1 日後加一個不在這三條路徑底下的檔時，要一起加進 `paths`，那支守衛不會報。

import Foundation

/// 例外 1 的檔清單所在的規則檔。
let shellNameBoundaryRulePath = ".claude/rules/swift-is-the-implementation-language.md"

/// 中文的檔數（一到二十）。認不出時回 nil。
func shellNameBoundaryChineseCount(_ s: String) -> Int? {
    let digits: [Character: Int] = ["一": 1, "二": 2, "兩": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9]
    if let n = Int(s) { return n }
    if s.count == 1, let c = s.first { return c == "十" ? 10 : digits[c] }
    if s.count == 2, s.first == "十", let d = digits[s.last!] { return 10 + d }
    if s == "二十" { return 20 }
    return nil
}

/// 逐行切開：以 LF 這個 scalar 切。`components(separatedBy: "\n")` 在 Linux 不切 CRLF（`\r\n` 是一個 Character），整份檔成了一行、
/// 開頭是 `#!`，被當成註解跳過而綠（#914 第 2 輪 verify）。切開後行尾的 CR 是 ASCII，不影響判定。
private func shellNameBoundaryLines(_ text: String) -> [String] {
    text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map { String($0) }
}

/// 從規則檔的文字讀出例外 1 的殼層檔清單與那一句寫的檔數。讀不出來時回說明（rc=2 的理由）。
func shellNameBoundaryFiles(ruleText: String) -> Result<(files: [String], stated: Int), ShellNameBoundaryInputError> {
    let lines = shellNameBoundaryLines(ruleText)
    guard let start = lines.firstIndex(where: { $0.hasPrefix("1. **在 Swift binary 存在之前") }) else {
        return .failure(.init(text: "\(shellNameBoundaryRulePath) 找不到例外 1 那一項（以 `1. **在 Swift binary 存在之前` 開頭的行）"))
    }
    let rest = lines[(start + 1)...]
    let end = rest.firstIndex(where: { $0.hasPrefix("2. **") }) ?? lines.endIndex
    let item = lines[start..<end].joined(separator: "\n")
    guard let head = item.range(of: "目前恰為"), let stop = item.range(of: "**它們只做串接**"), head.upperBound <= stop.lowerBound else {
        return .failure(.init(text: "\(shellNameBoundaryRulePath) 例外 1 那一項裡找不到「目前恰為…個檔：」到「**它們只做串接**」那一句"))
    }
    let sentence = String(item[head.upperBound..<stop.lowerBound])
    guard let word = firstGroup(sentence, #"^(\S+?)個檔"#), let stated = shellNameBoundaryChineseCount(word) else {
        return .failure(.init(text: "\(shellNameBoundaryRulePath) 例外 1 那一句的檔數寫法認不出（要「目前恰為<數>個檔」）"))
    }
    var files: [String] = []
    for token in captures(sentence, "`([^`\\n]+)`") where token.unicodeScalars.contains("/") {
        guard token.unicodeScalars.allSatisfy(\.isASCII), !token.hasPrefix("/"), !token.split(separator: "/").contains("..") else {
            return .failure(.init(text: "\(shellNameBoundaryRulePath) 例外 1 那一句列的 `\(token)` 不是 repo 裡的相對路徑（以 `/` 開頭、含 `..` 或含非 ASCII 字元），不照著它讀檔"))
        }
        let last = (token as NSString).lastPathComponent
        guard !last.contains(".") || last.hasSuffix(".sh") else { continue }
        if !files.contains(token) { files.append(token) }
    }
    guard !files.isEmpty else {
        return .failure(.init(text: "\(shellNameBoundaryRulePath) 例外 1 那一句裡一個殼層檔的路徑都讀不到，掃描零個檔不是通過"))
    }
    return .success((files, stated))
}

struct ShellNameBoundaryInputError: Error { let text: String }

/// 一個檔裡的命中：（行號, 名字, 緊接的字元）。
func shellNameBoundaryHits(_ text: String) -> [(line: Int, name: String, next: Unicode.Scalar)] {
    var hits: [(line: Int, name: String, next: Unicode.Scalar)] = []
    for (i, line) in shellNameBoundaryLines(text).enumerated() {
        if line.drop(while: { $0 == " " || $0 == "\t" }).hasPrefix("#") { continue }
        let s = Array(line.unicodeScalars)
        var k = 0
        while k < s.count {
            guard s[k] == "$", k + 1 < s.count, isShellNameStart(s[k + 1]) else { k += 1; continue }
            var slashes = 0
            while slashes < k, s[k - 1 - slashes] == "\\" { slashes += 1 }
            guard slashes % 2 == 0 else { k += 1; continue }   // 奇數個：跳脫的錢號
            var j = k + 1
            while j < s.count, isShellNameStart(s[j]) || ("0"..."9").contains(s[j]) { j += 1 }
            if j < s.count, s[j].value > 0x7F {
                hits.append((i + 1, String(String.UnicodeScalarView(s[(k + 1)..<j])), s[j]))
            }
            k = j
        }
    }
    return hits
}

private func isShellNameStart(_ u: Unicode.Scalar) -> Bool {
    u == "_" || ("A"..."Z").contains(u) || ("a"..."z").contains(u)
}

func shellNameBoundary() -> Int32 {
    guard let rule = readFile(shellNameBoundaryRulePath) else {
        print("✗ 讀不到 \(shellNameBoundaryRulePath)，例外 1 的檔清單在那裡，守衛無法判定任何事")
        return 2
    }
    let parsed: (files: [String], stated: Int)
    switch shellNameBoundaryFiles(ruleText: rule) {
    case .failure(let e): printShown("✗ \(e.text)"); return 2
    case .success(let p): parsed = p
    }
    var v = Verdict()
    _ = v.check(parsed.files.count == parsed.stated,
                "\(shellNameBoundaryRulePath) 例外 1 那一句寫「恰為 \(parsed.stated) 個檔」，讀到的殼層檔路徑是 \(parsed.files.count) 個"
                + "（\(parsed.files.joined(separator: "、"))），句子的數字與列名的檔對不上，或這裡的讀法漏讀、多讀")
    var unreadable = false
    for rel in parsed.files {
        guard let text = readFile(rel) else {
            printShown("✗ 讀不到 \(rel)（例外 1 列名的檔；不在或不是 UTF-8），守衛無法判定它，不當成乾淨")
            unreadable = true
            continue
        }
        for h in shellNameBoundaryHits(text) {
            _ = v.check(false, "\(rel):\(h.line)：`$\(h.name)` 後面緊接非 ASCII 字元 `\(Character(h.next))`（U+\(String(format: "%04X", h.next.value))）"
                        + "，有的 bash 在 UTF-8 locale 下把它的開頭位元組讀進名字（#775 實機）；改成 `${\(h.name)}`")
        }
    }
    if unreadable {
        if v.failed { _ = v.exitCode("") }   // 讀得到的檔裡的命中照印
        return 2
    }
    return v.exitCode("例外 1 的 \(parsed.files.count) 個殼層檔裡，沒有 `$名字` 緊接非 ASCII 字元（#778）")
}
