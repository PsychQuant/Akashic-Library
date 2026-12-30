// `shell-name-boundary-mutations`：`shell-name-boundary` 真的會開火嗎？（#778）
//
// **為什麼需要它**：一道掃字面的守衛最可能的失效是**永遠綠**，清單讀錯（少讀一個檔、讀到零個）、行的切法不對、名字的邊界算錯，
// 而綠看起來與「沒有人寫 `$X，`」一模一樣。能排除這一種的方法只有故意注入、看它紅不紅。
//
// **格子**（全部在暫存副本裡跑：副本只放規則檔與例外 1 列名的檔）：
//   1. **原樣副本**必須綠。
//   2. **每一個列名的檔各注入一行 `echo "x $Have_1，y"`**：每一格都必須紅，而且**恰好一條**違規、指名注入的檔與行號、名字 `Have_1`。
//      逐檔注入證明每一個列名的檔都真的被掃到（只掃第一個檔、或清單讀短了，其餘格子會綠）。名字刻意多字母、大小寫都有、帶 `_` 與數字
//      （#775 真正出事的是 `$HAVE，`）：守衛被改壞成「名字只吃一個字母」時，單字母的 `$X，` 照樣紅，看不出來（#914 verify 第 2 項）；
//      改壞成「不認小寫字母」時，全大寫的名字照樣紅（#914 第 2 輪 verify；列名的檔裡沒加大括號的名字多半是小寫）。
//   2b. **同一行裡前面有 `#` 與另一個 `$名字`**：`echo "見 #775：$A 與 $X，y"` 必須紅、指名 `X`。守衛被改壞成「行裡有 `#` 就整行跳過」
//      或「每行只看第一個 `$名字`」時，第 2 格照樣紅，只有這一格會綠（#914 verify 第 3 項）。
//   2c. **沒有引號的行**（heredoc 內文的樣子）：`契約 $X，` 必須紅。其餘的紅格都是 `echo "…"`，守衛被改壞成「只看有雙引號的行」時只有這一格會綠。
//   2d. **CRLF 行尾**：整份檔換成 CRLF 再注入，必須紅（切行的寫法在 Linux 不切 CRLF 時，整份檔會被當成一行註解而綠）。
//   3. **不該開火的六種**（各注入第一個列名的檔）：註解行（以 TAB 縮排、`#` 後不空白）`#說明 $X，`、`${X}，`、`$X,`（ASCII 逗號）、`$1，`
//      （特殊參數不是名字）、`\$X，`、`\\\$X，`（三個反斜線，錢號仍被跳脫），都必須綠。
//   4. **非 ASCII 但不是標點**：`$X中` 必須紅（判準是「非 ASCII」，不是「全形標點」的清單）。
//      **界線上的兩個字元**：`$Xé`（U+00E9）、`$X` 接 U+0080（第一個非 ASCII 的 scalar）都必須紅。只有 `，`、`中` 時，
//      把 `> 0x7F` 改成 `> 0xFF`（或 `> 0x80`）的突變活得下來。
//   4b. **偶數個反斜線**：`\\$X，`（反斜線本身被跳脫，`$X` 照樣展開）必須紅；與第 3 格的 `\$X，` 成對。
//   5. **清單對不上**：副本的規則檔裡把第一個列名的檔從那一句拿掉（句子的檔數不改），必須紅，訊息說檔數對不上；
//      反過來多列一個在場的檔而數字不改，也必須紅。
//   6. **輸入不在**（rc 必須是 2，不是 0）：第一個列名的檔被刪掉、其餘乾淨（最可能誤綠的一種）；同樣刪掉，而最後一個列名的檔裡的命中照樣要印；
//      規則檔裡「目前恰為」那一句被改寫；那一句的檔數寫法認不出；規則檔不在；清單裡有一個含 `..`、以 `/` 開頭、或 `../` 後面接組合字元的路徑。
//
// **清單取自守衛的讀法**（`shellNameBoundaryFiles`）：issue 要求清單只有一個來源。讀法本身對不對由第 1 格（讀出的數等於句子的數，
// 否則基準就紅）與第 5 格驗。路徑一律從規則檔讀出來，這裡不寫任何一個殼層檔的字面路徑（六個檔裡只有 `.githooks/run-guards.sh`
// 在受保護集合，其餘五個不在，`trigger-coverage` 會把字面路徑當成這支 harness 讀了一個沒受保護的檔）。
// 印出的字（路徑取自規則檔、守衛的輸出取自副本）一律經 `printShown` 逸出（#914 verify 第 8 項）。
//
// **工作樹**：只讀不寫；最後把規則檔與列名的檔逐位元比對一次。

import Foundation

private struct BoundaryCell {
    let label: String
    let line: String
    let expectRed: Bool
    /// 紅格要指名的名字（不含 `$`）
    var name: String = "X"
    var crlf = false
}

func shellNameBoundaryMutations() -> Int32 {
    let fm = FileManager.default
    let BIN = "\(repoRoot)/.build/debug/akashic-guards"
    guard fm.isExecutableFile(atPath: BIN) else {
        printShown("✗ \(BIN) 不存在，先 swift build --product akashic-guards"); return 2
    }
    guard let rule = readFile(shellNameBoundaryRulePath) else {
        printShown("✗ 讀不到 \(shellNameBoundaryRulePath)"); return 2
    }
    let files: [String]
    switch shellNameBoundaryFiles(ruleText: rule) {
    case .failure(let e): printShown("✗ \(e.text)"); return 2
    case .success(let p): files = p.files
    }
    let watched = [shellNameBoundaryRulePath] + files
    func snapshot() -> [String: Data] {
        var s: [String: Data] = [:]
        for rel in watched { s[rel] = fm.contents(atPath: "\(repoRoot)/\(rel)") ?? Data() }
        return s
    }
    let before = snapshot()

    /// 副本：規則檔與列名的檔。寫的是內容、不是連結：列名的檔若是 symlink，`copyItem` 會照抄連結，之後的注入就可能寫到副本外面。
    /// 複製不起來或 `edit` 套不上時回 nil，該格無效，不算被抓到。
    func withCopy(_ label: String, _ expect: GuardExpectation, _ edit: (String) -> Bool) -> (Int32, String)? {
        let tmp = NSTemporaryDirectory() + "shell-name-boundary-mut-" + UUID().uuidString
        defer { try? fm.removeItem(atPath: tmp) }
        for rel in watched {
            let dst = tmp + "/" + rel
            guard (try? fm.createDirectory(atPath: dirOf(dst), withIntermediateDirectories: true)) != nil,
                  let data = fm.contents(atPath: "\(repoRoot)/\(rel)"), fm.createFile(atPath: dst, contents: data) else { return nil }
        }
        guard edit(tmp) else { return nil }
        let r = runGuardProcess([BIN, "shell-name-boundary"], cwd: tmp, mergeOutput: true, label: label, expect: expect)
        return (r.status, r.combined)
    }

    /// 在副本的 `rel` 檔尾加一行，回傳那一行的行號（獨立算出，不取守衛的輸出）。`crlf` 時整份檔換成 CRLF 行尾。
    func append(_ root: String, _ rel: String, _ line: String, crlf: Bool = false) -> Int? {
        let path = root + "/" + rel
        guard let t = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
        let head = (t.isEmpty || t.hasSuffix("\n")) ? t : t + "\n"
        let n = head.components(separatedBy: "\n").count
        let text = head + line + "\n"
        let out = crlf ? text.replacingOccurrences(of: "\n", with: "\r\n") : text
        guard (try? out.write(toFile: path, atomically: true, encoding: .utf8)) != nil else { return nil }
        return n
    }
    /// 副本的規則檔裡把 `old` 的第一處換成 `new`；套不上回 false。
    func editRule(_ root: String, _ old: String, _ new: String) -> Bool {
        let path = root + "/" + shellNameBoundaryRulePath
        guard let t = try? String(contentsOfFile: path, encoding: .utf8), let r = t.range(of: old) else { return false }
        return (try? t.replacingCharacters(in: r, with: new).write(toFile: path, atomically: true, encoding: .utf8)) != nil
    }

    func violations(_ out: String) -> [String] {
        matches(out, #"(?m)^  ✗ (.+)$"#).map { (out as NSString).substring(with: $0.range(at: 1)) }
    }
    func head(_ out: String) -> String { out.split(separator: "\n").prefix(2).joined(separator: " / ") }

    var passed = 0, total = 0

    // ── 1. 原樣副本 ──────────────────────────────────────────────────────
    total += 1
    if let (rc, out) = withCopy("原樣副本", .green, { _ in true }) {
        if rc == 0 { printShown("✓ 原樣副本 → rc=0（列名 \(files.count) 個檔）"); passed += 1 }
        else { printShown("✗ 原樣副本 → rc=\(rc) ← 基準就是紅的，下面每一格都證明不了什麼：\(head(out))") }
    } else {
        printShown("✗ 原樣副本 → 複製不起來，這一格無效")
    }

    // ── 2、3、4. 注入 ──────────────────────────────────────────────────────
    var cells: [(rel: String, cell: BoundaryCell)] = files.map {
        ($0, BoundaryCell(label: "`$Have_1，` 注入 \($0)", line: "echo \"x $Have_1，y\"", expectRed: true, name: "Have_1"))
    }
    let first = files[0]
    cells += [
        (first, BoundaryCell(label: "同一行前面有 `#` 與 `$A`", line: "echo \"見 #775：$A 與 $X，y\"", expectRed: true)),
        (first, BoundaryCell(label: "沒有引號的行 `契約 $X，`", line: "契約 $X，y", expectRed: true)),
        (first, BoundaryCell(label: "CRLF 行尾的檔", line: "echo \"x $X，y\"", expectRed: true, crlf: true)),
        (first, BoundaryCell(label: "註解行的 `#說明 $X，`（TAB 縮排）", line: "\t#說明 $X，不展開", expectRed: false)),
        (first, BoundaryCell(label: "`${X}，`", line: "echo \"x ${X}，y\"", expectRed: false)),
        (first, BoundaryCell(label: "`$X,`（ASCII 逗號）", line: "echo \"x $X,y\"", expectRed: false)),
        (first, BoundaryCell(label: "`$1，`（特殊參數不是名字）", line: "echo \"x $1，y\"", expectRed: false)),
        (first, BoundaryCell(label: "`\\$X，`（跳脫的錢號）", line: "echo \"x \\$X，y\"", expectRed: false)),
        (first, BoundaryCell(label: "`\\\\\\$X，`（三個反斜線，錢號仍被跳脫）", line: "echo \"x \\\\\\$X，y\"", expectRed: false)),
        (first, BoundaryCell(label: "`$X中`（非 ASCII 的文字，不是標點）", line: "echo \"$X中\"", expectRed: true)),
        (first, BoundaryCell(label: "`$Xé`（U+00E9）", line: "echo \"$X\u{00E9}\"", expectRed: true)),
        (first, BoundaryCell(label: "`$X` 接 U+0080", line: "echo \"$X\u{0080}\"", expectRed: true)),
        (first, BoundaryCell(label: "`\\\\$X，`（偶數個反斜線，錢號沒有被跳脫）", line: "echo \"x \\\\$X，y\"", expectRed: true)),
    ]
    for (rel, c) in cells {
        total += 1
        var lineNo: Int? = nil
        guard let (rc, out) = withCopy(c.label, c.expectRed ? .red : .green, { root in
            lineNo = append(root, rel, c.line, crlf: c.crlf); return lineNo != nil
        }), let n = lineNo else {
            printShown("✗ \(c.label) → 注入套不上，這一格無效"); continue
        }
        let v = violations(out)
        if !c.expectRed {
            if rc == 0 { printShown("✓ \(c.label)（\(rel):\(n)）→ rc=0，不開火"); passed += 1 }
            else { printShown("✗ \(c.label)（\(rel):\(n)）→ rc=\(rc) ← 不該開火：\(head(out))") }
            continue
        }
        let loc = NSRegularExpression.escapedPattern(for: "\(rel):\(n)") + "(?![0-9])"
        let named = v.filter { !matches($0, loc).isEmpty && $0.contains("`$\(c.name)`") && $0.contains("${\(c.name)}") }
        if rc == 1 && v.count == 1 && named.count == 1 {
            printShown("✓ \(c.label):\(n) → rc=1，唯一一條違規指名了檔案、行號與名字"); passed += 1
        } else if rc == 0 {
            printShown("✗ \(c.label):\(n) → 守衛是綠的 ← 它看不見這一行")
        } else {
            printShown("✗ \(c.label):\(n) → rc=\(rc)，違規 \(v.count) 條、指名的 \(named.count) 條：\(pyRepr(Array(v.prefix(2))))")
        }
    }

    // ── 5. 清單對不上 ──────────────────────────────────────────────────────
    total += 1
    if let (rc, out) = withCopy("清單少一個檔", .red, { root in
        editRule(root, "`\(first)`", "（拿掉）")
    }) {
        let v = violations(out)
        if rc == 1, v.count == 1, v[0].contains("殼層檔路徑是 \(files.count - 1) 個") {
            printShown("✓ 規則檔的那一句拿掉 \(first) → rc=1，訊息說檔數對不上"); passed += 1
        } else {
            printShown("✗ 規則檔的那一句拿掉 \(first) → rc=\(rc)，違規 \(v.count) 條：\(head(out))")
        }
    } else {
        printShown("✗ 規則檔的那一句拿掉 \(first) → 套不上，這一格無效")
    }
    total += 1
    let extra = dirOf(first) + "/extra-probe" + ".sh"   // 只存在於副本
    if let (rc, out) = withCopy("清單多一個檔", .red, { root in
        fm.createFile(atPath: root + "/" + extra, contents: Data("#!/bin/bash\n".utf8)) && editRule(root, "`\(first)`", "`\(first)`、`\(extra)`")
    }) {
        let v = violations(out)
        if rc == 1, v.count == 1, v[0].contains("殼層檔路徑是 \(files.count + 1) 個") {
            printShown("✓ 規則檔的那一句多列 \(extra) 而數字不改 → rc=1，訊息說檔數對不上"); passed += 1
        } else {
            printShown("✗ 規則檔的那一句多列 \(extra) 而數字不改 → rc=\(rc)，違規 \(v.count) 條：\(head(out))")
        }
    } else {
        printShown("✗ 規則檔的那一句多列 \(extra) → 套不上，這一格無效")
    }

    // ── 6. 輸入不在：rc 都要是 2 ───────────────────────────────────────────
    let last = files[files.count - 1]
    let outside = "../" + (first as NSString).lastPathComponent
    let combining = "../\u{0301}" + (first as NSString).lastPathComponent   // `/` 接組合字元是一個 Character：以 Character 切時看不見 `..`
    let inputCells: [(label: String, needles: [String], edit: (String) -> Bool)] = [
        ("副本裡刪掉 \(first)，其餘乾淨", ["讀不到 \(first)"], { (try? fm.removeItem(atPath: $0 + "/" + first)) != nil }),
        ("副本裡刪掉 \(first)，\(last) 裡有一個命中", ["讀不到 \(first)", "\(last):"], { root in
            (try? fm.removeItem(atPath: root + "/" + first)) != nil && append(root, last, "echo \"x $X，y\"") != nil
        }),
        ("規則檔的「目前恰為」被改寫", ["找不到「目前恰為…個檔：」"], { editRule($0, "目前恰為", "目前是") }),
        ("那一句的檔數寫法認不出", ["檔數寫法認不出"], { editRule($0, "目前恰為", "目前恰為約") }),
        ("規則檔不在", ["讀不到 \(shellNameBoundaryRulePath)"], { (try? fm.removeItem(atPath: $0 + "/" + shellNameBoundaryRulePath)) != nil }),
        ("清單裡有一個含 `..` 的路徑", ["`\(outside)` 不是 repo 裡的相對路徑"], { editRule($0, "`\(first)`", "`\(outside)`") }),
        ("清單裡有一個以 `/` 開頭的路徑", ["`/\(first)` 不是 repo 裡的相對路徑"], { editRule($0, "`\(first)`", "`/\(first)`") }),
        ("清單裡有一個 `../` 後面接組合字元的路徑", ["`\(combining)` 不是 repo 裡的相對路徑"], { editRule($0, "`\(first)`", "`\(combining)`") }),
    ]
    for c in inputCells {
        total += 1
        guard let (rc, out) = withCopy(c.label, .red, c.edit) else {
            printShown("✗ \(c.label) → 套不上，這一格無效"); continue
        }
        let absent = c.needles.filter { !out.contains($0) }
        if rc == 2, absent.isEmpty { printShown("✓ \(c.label) → rc=2，訊息說得出是哪一個輸入"); passed += 1 }
        else { printShown("✗ \(c.label) → rc=\(rc) ← 應是 2（輸入不在），訊息缺 \(pyRepr(absent))：\(head(out))") }
    }

    // ── 工作樹沒有被寫入 ───────────────────────────────────────────────────
    let untouched = before == snapshot()
    printShown(untouched ? "✓ 工作樹沒有被寫入：規則檔與 \(files.count) 個列名的檔前後逐位元相同"
                    : "✗ 工作樹被改了（規則檔或列名的檔）")

    printShown("\n══ \(passed)/\(total) 格符合預期：原樣副本 1、逐檔注入 \(files.count)、單一檔的注入 \(cells.count - files.count)、清單對不上 2、輸入不在 \(inputCells.count) ══")
    return passed == total && untouched ? 0 : 1
}
